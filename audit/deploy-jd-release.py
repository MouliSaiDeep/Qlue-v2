"""Deploy the JD session migration to the existing CloudFormation stack."""

import argparse
import base64
import copy
import hashlib
import io
import json
import os
from pathlib import Path
import re
import subprocess
import tempfile
import urllib.request
import zipfile


ROOT = Path(__file__).resolve().parent.parent
STACK = "qlue-dev"
REGION = "us-east-1"
TABLE = "JdMatchSessionsTable"
DEPLOYMENT = "JdMatchReleaseApiDeployment"
STAGE = "RestApiprodStage"
MATCH = "AnalyzeJobMatchFunction"
WORKER = "AnalysisWorkerFunction"
INIT = "InitializeSessionFunction"
DELETE = "DeletionWorkerFunction"
JD_FILES = (
    "handlers/jd/analyzeJobMatch.js",
    "handlers/jd/jobMatchSession.js",
    "lib/analysisJobs.js",
    "lib/jdMatchSession.js",
    "lib/dynamodb.js",
)
PACKAGES = {
    MATCH: JD_FILES,
    WORKER: JD_FILES,
    INIT: ("handlers/interview/initializeSession.js", "lib/jdMatchSession.js", "lib/dynamodb.js"),
    DELETE: ("lib/accountDeletion.js",),
    "SyncUserFunction": ("handlers/auth/syncUser.js", "models/user.js"),
    "UpdateUserProfileFunction": ("handlers/auth/updateUserProfile.js",),
}
ROUTES = {"/jd/session": ("get", "post"), "/jd/sessions": ("get",)}
NEW_SOURCES = {"handlers/jd/jobMatchSession.js", "lib/jdMatchSession.js"}


def aws(*arguments):
    result = subprocess.run(
        ["aws", *arguments, "--region", REGION, "--output", "json", "--no-cli-pager"],
        check=True, capture_output=True, text=True, timeout=900,
    )
    return json.loads(result.stdout) if result.stdout.strip() else None


def original():
    body = aws("cloudformation", "get-template", "--stack-name", STACK,
               "--template-stage", "Original")["TemplateBody"]
    template = json.loads(body) if isinstance(body, str) else body
    if template.get("Transform"):
        raise RuntimeError("Expected the live processed application template.")
    return template


def ref(logical_id):
    return {"Ref": logical_id}


def policy(actions, resource):
    return {"Effect": "Allow", "Action": actions, "Resource": {"Fn::GetAtt": [resource, "Arn"]}}


def grant(resources, function, *statements):
    role = resources[function]["Properties"]["Role"]["Fn::GetAtt"][0]
    resources[role]["Properties"].setdefault("Policies", []).append({
        "PolicyName": "QlueJdMatchSessions",
        "PolicyDocument": {"Version": "2012-10-17", "Statement": list(statements)},
    })
    return role


def add_session_resources(template, codes):
    template = copy.deepcopy(template)
    resources = template["Resources"]
    paths = resources["RestApi"]["Properties"]["Body"]["paths"]
    if TABLE in resources or any(path in paths for path in ROUTES):
        raise RuntimeError("The live template already contains part of the JD session migration.")

    resources[TABLE] = {
        "Type": "AWS::DynamoDB::Table",
        "DeletionPolicy": "Retain",
        "UpdateReplacePolicy": "Retain",
        "Properties": {
            "BillingMode": "PAY_PER_REQUEST",
            "SSESpecification": {"SSEEnabled": True},
            "PointInTimeRecoverySpecification": {"PointInTimeRecoveryEnabled": True},
            "AttributeDefinitions": [
                {"AttributeName": key, "AttributeType": "S"}
                for key in ("userId", "sessionKey")
            ],
            "KeySchema": [
                {"AttributeName": "userId", "KeyType": "HASH"},
                {"AttributeName": "sessionKey", "KeyType": "RANGE"},
            ],
        },
    }

    for function, code in codes.items():
        properties = resources[function]["Properties"]
        properties["Code"] = code
        if function in (MATCH, WORKER, INIT, DELETE):
            properties["Environment"]["Variables"]["JD_MATCH_SESSIONS_TABLE"] = ref(TABLE)

    read = policy(["dynamodb:GetItem", "dynamodb:Query"], TABLE)
    write = policy(["dynamodb:PutItem", "dynamodb:UpdateItem"], TABLE)
    match_role = grant(resources, MATCH, read, write)
    worker_role = grant(
        resources, WORKER, read, write, policy(["dynamodb:GetItem", "dynamodb:UpdateItem"], "UsageTable"),
    )
    init_role = grant(resources, INIT, read)
    delete_role = grant(resources, DELETE, policy(["dynamodb:Query", "dynamodb:BatchWriteItem"], TABLE))

    previous_route = paths["/jd/analyze"]
    permissions = []
    for path, methods in ROUTES.items():
        paths[path] = {method: copy.deepcopy(previous_route["post"]) for method in methods}
        options = copy.deepcopy(previous_route["options"])
        for response in options["x-amazon-apigateway-integration"]["responses"].values():
            headers = response.get("responseParameters", {})
            cors = "method.response.header.Access-Control-Allow-Headers"
            if cors in headers and "x-qlue-protocol" not in headers[cors].lower():
                headers[cors] = headers[cors][:-1] + ",X-Qlue-Protocol'"
        paths[path]["options"] = options
        for method in methods:
            name = "JdMatchPermission" + method.title() + path.split("/")[-1].title()
            permissions.append(name)
            resources[name] = {
                "Type": "AWS::Lambda::Permission",
                "Properties": {
                    "Action": "lambda:InvokeFunction",
                    "FunctionName": ref(MATCH),
                    "Principal": "apigateway.amazonaws.com",
                    "SourceArn": {"Fn::Sub":
                        "arn:${AWS::Partition}:execute-api:${AWS::Region}:${AWS::AccountId}:${RestApi}"
                        f"/*/{method.upper()}{path}"},
                },
            }

    resources[DEPLOYMENT] = {
        "Type": "AWS::ApiGateway::Deployment",
        "DependsOn": [*PACKAGES, match_role, worker_role, init_role, delete_role, *permissions],
        "Properties": {"RestApiId": ref("RestApi"), "Description": "Qlue v1.0.18 JD session API"},
    }
    resources[STAGE]["Properties"]["DeploymentId"] = ref(DEPLOYMENT)
    return template


def git_base(source):
    return subprocess.check_output(
        ["git", "show", f"v1.0.17:backend/src/{source}"], cwd=ROOT,
    ).replace(b"\r\n", b"\n")


def read_package(function_name):
    result = aws("lambda", "get-function", "--function-name", function_name)
    with urllib.request.urlopen(result["Code"]["Location"], timeout=45) as response:
        data = response.read(32 * 1024 * 1024 + 1)
    if len(data) > 32 * 1024 * 1024:
        raise RuntimeError("Deployed Lambda zip exceeds the expected size.")
    return data, result["Configuration"]["CodeSha256"]


def overlay_package(package, sources):
    mismatches = []
    updated = io.BytesIO()
    with zipfile.ZipFile(io.BytesIO(package)) as live, zipfile.ZipFile(updated, "w") as release:
        remaining = set(sources)
        for item in live.infolist():
            content = live.read(item)
            if item.filename in remaining:
                remaining.remove(item.filename)
                proposed = (ROOT / "backend/src" / item.filename).read_bytes()
                normalized = content.replace(b"\r\n", b"\n")
                if normalized != proposed.replace(b"\r\n", b"\n") and (
                    item.filename in NEW_SOURCES or normalized != git_base(item.filename)
                ):
                    mismatches.append(item.filename)
                content = proposed
            release.writestr(item, content)
        for source in sources:
            if source not in remaining:
                continue
            if source not in NEW_SOURCES:
                mismatches.append(source)
            release.writestr(source, (ROOT / "backend/src" / source).read_bytes(), zipfile.ZIP_DEFLATED)
    return updated.getvalue(), mismatches


def upload(bucket, key, data, directory):
    file = Path(directory, "package")
    file.write_bytes(data)
    aws("s3api", "put-object", "--bucket", bucket, "--key", key, "--body", str(file))


def verify_change_set(change_set, previous, candidate):
    detail = aws("cloudformation", "describe-change-set", "--change-set-name", change_set)
    expected = {
        name: "Add" if name not in previous["Resources"] else "Modify"
        for name, resource in candidate["Resources"].items()
        if previous["Resources"].get(name) != resource
    }
    updated = set(expected)
    for item in detail["Changes"]:
        change = item["ResourceChange"]
        name, action = change["LogicalResourceId"], change["Action"]
        if name not in expected and action == "Modify" and change.get("Replacement") == "False":
            dependencies = change.get("Details", [])
            if dependencies and all(
                dependency.get("ChangeSource") == "ResourceAttribute"
                and dependency.get("CausingEntity", "").split(".")[0] in updated
                for dependency in dependencies
            ):
                continue
        if name not in expected or expected.pop(name) != action:
            raise RuntimeError(f"Unexpected CloudFormation change to {name}.")
        if action == "Modify" and change.get("Replacement") != "False":
            raise RuntimeError(f"CloudFormation may replace {name}.")
        print(f"{action} {name}", flush=True)
    if expected or original() != previous:
        raise RuntimeError("Change set differs from the reviewed live template.")


def run(dry_run, review_only, revision):
    state = aws("cloudformation", "describe-stacks", "--stack-name", STACK)["Stacks"][0]
    if state["StackStatus"] not in ("UPDATE_COMPLETE", "UPDATE_ROLLBACK_COMPLETE"):
        raise RuntimeError("Expected the existing app stack to be stable before deployment.")
    live = original()
    resources = {
        item["LogicalResourceId"]: item["PhysicalResourceId"]
        for item in aws("cloudformation", "list-stack-resources", "--stack-name", STACK)["StackResourceSummaries"]
    }
    if live["Resources"][STAGE]["Properties"]["DeploymentId"] == ref(DEPLOYMENT):
        verify_live(resources["RestApi"])
        return

    packages, codes, mismatches = {}, {}, {}
    bucket = live["Resources"][MATCH]["Properties"]["Code"]["S3Bucket"]
    if not isinstance(bucket, str):
        raise RuntimeError("Expected the existing deployment artifact bucket.")
    prefix = f"{STACK}/jd-sessions/{revision}"
    for function, sources in PACKAGES.items():
        package, digest = read_package(resources[function])
        if base64_digest(package) != digest:
            raise RuntimeError(f"Live zip download failed checksum verification for {function}.")
        data, differences = overlay_package(package, sources)
        if differences:
            mismatches[function] = differences
        key = f"{prefix}/{function}-{hashlib.sha256(data).hexdigest()}.zip"
        packages[function] = data
        codes[function] = {"S3Bucket": bucket, "S3Key": key}
    if mismatches:
        raise RuntimeError(f"Live source differs from the reviewed base: {mismatches}")
    candidate = add_session_resources(live, codes)
    print("Verified live package bases and prepared the scoped JD template.", flush=True)
    if dry_run:
        return
    with tempfile.TemporaryDirectory() as directory:
        for function, package in packages.items():
            upload(bucket, codes[function]["S3Key"], package, directory)
        template_key = f"{prefix}/template.json"
        upload(bucket, template_key, json.dumps(candidate).encode(), directory)
        parameters = [
            {"ParameterKey": parameter["ParameterKey"], "UsePreviousValue": True}
            for parameter in state.get("Parameters", [])
        ]
        change_set = aws(
            "cloudformation", "create-change-set", "--stack-name", STACK, "--change-set-type", "UPDATE",
            "--change-set-name", f"jd-sessions-{revision[:12]}-{os.environ.get('GITHUB_RUN_ATTEMPT', 'review')}",
            "--template-url", f"https://{bucket}.s3.{REGION}.amazonaws.com/{template_key}",
            "--parameters", json.dumps(parameters), "--capabilities", "CAPABILITY_IAM",
        )["Id"]
        try:
            aws("cloudformation", "wait", "change-set-create-complete", "--change-set-name", change_set)
            verify_change_set(change_set, live, candidate)
        finally:
            if review_only:
                aws("cloudformation", "delete-change-set", "--change-set-name", change_set)
        if review_only:
            return
        aws("cloudformation", "execute-change-set", "--change-set-name", change_set)
        aws("cloudformation", "wait", "stack-update-complete", "--stack-name", STACK)
    if original() != candidate:
        raise RuntimeError("The updated stack template differs from the reviewed template.")
    for function, package in packages.items():
        sha = aws("lambda", "get-function-configuration", "--function-name", resources[function])["CodeSha256"]
        if sha != base64_digest(package):
            raise RuntimeError(f"Deployed Lambda checksum differs for {function}.")
    verify_live(resources["RestApi"])


def base64_digest(data):
    return base64.b64encode(hashlib.sha256(data).digest()).decode("ascii")


def verify_live(api_id):
    resources = aws("apigateway", "get-resources", "--rest-api-id", api_id)["items"]
    for path, methods in ROUTES.items():
        resource = next(resource for resource in resources if resource["path"] == path)
        for method in methods:
            declaration = aws("apigateway", "get-method", "--rest-api-id", api_id,
                              "--resource-id", resource["id"], "--http-method", method.upper())
            if declaration.get("authorizationType") != "CUSTOM":
                raise RuntimeError(f"Missing authorizer on {method.upper()} {path}.")
        try:
            with urllib.request.urlopen(f"https://{api_id}.execute-api.{REGION}.amazonaws.com/prod{path}", timeout=20):
                raise RuntimeError(f"Anonymous requests must be rejected on {path}.")
        except urllib.error.HTTPError as failure:
            if failure.code != 401:
                raise RuntimeError(f"Production {path} returned an unexpected HTTP {failure.code}.") from None
    print("Verified the deployed JD session routes and their authorizer.", flush=True)


if __name__ == "__main__":
    args = argparse.ArgumentParser(__doc__)
    modes = args.add_mutually_exclusive_group()
    modes.add_argument("--dry-run", action="store_true", help="Read and validate the live stack and packages only")
    modes.add_argument("--review-only", action="store_true", help="Create, verify, and discard a review change set")
    args.add_argument("--revision", default=os.environ.get("GITHUB_SHA", "local"))
    options = args.parse_args()
    try:
        run(options.dry_run, options.review_only, options.revision)
    except subprocess.CalledProcessError as error:
        # Avoid configuration data and signed download URLs from CLI responses.
        detail = " ".join(error.cmd[:3])
        code = re.search(r"An error occurred \((\w+)\)", error.stderr)
        reason = code.group(1) if code else f"exit code {error.returncode}"
        raise SystemExit(f"{detail} failed with {reason}.") from None
    except RuntimeError as error:
        raise SystemExit(str(error)) from None

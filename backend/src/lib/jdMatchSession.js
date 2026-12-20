const {randomUUID} = require('node:crypto');
const {PutCommand, TransactWriteCommand, UpdateCommand} = require('@aws-sdk/lib-dynamodb');
const {fencedSend, get, query} = require('./dynamodb');
const {digest} = require('./contextIdentity');
const {getUserById} = require('../models/user');
const response = require('./response');

const USERS = process.env.USERS_TABLE || 'qlue-users';
const TABLE = process.env.JD_MATCH_SESSIONS_TABLE || 'qlue-jd-match-sessions';
const REGENERATION_LIMIT = 3;
const orderedId = /^jd-(\d{13}-[0-9a-f-]{36})$/;
const validId = value => typeof value === 'string' && /^[a-zA-Z0-9_-]{1,120}$/.test(value);
const sessionKey = id => orderedId.exec(id)?.[1] || `0000000000000-${id}`;

function cacheKey(sourceDigest, revision, contentDigest) {
  return digest({sourceDigest, revision, contentDigest});
}

async function clearExpired(user) {
  const pending = user.jdMatchPending;
  if (!pending?.expiresAt || pending.expiresAt > Date.now()) return user;
  try {
    await fencedSend(new UpdateCommand({
      TableName: USERS, Key: {userId: user.userId},
      UpdateExpression: 'SET jdMatchError = :error REMOVE jdMatchPending',
      ConditionExpression: 'attribute_exists(userId) AND jdMatchPending.jobId = :job',
      ExpressionAttributeValues: {
        ':job': pending.jobId,
        ':error': {analysisId: pending.analysisId || null, message: 'The analysis did not finish. Try again.'}
      }
    }), user.userId);
  } catch (error) {
    if (error.name !== 'ConditionalCheckFailedException') throw error;
  }
  return getUserById(user.userId);
}

function savedAnalysis(user) {
  if (user.jdMatchSession) return user.jdMatchSession;
  const legacy = user.latestJdAnalysis;
  if (!legacy?.resumeId || !legacy.jdSummary) return null;
  const threshold = Number(process.env.JD_MATCH_THRESHOLD || 60);
  return {
    ...legacy,
    analysisId: legacy.analysisId || `legacy-${digest(legacy)}`,
    jobContent: legacy.jdSummary,
    regenerationCount: 0,
    threshold,
    eligible: legacy.matchScore >= threshold,
    matchedSkills: legacy.matchedSkills || [],
    missingSkills: legacy.missingSkills || [],
    expectedQuestions: legacy.expectedQuestions || [],
    verdict: legacy.verdict || legacy.jdSummary
  };
}

function status(user, id) {
  const pending = user.jdMatchPending;
  const error = user.jdMatchError;
  const isPendingHere = pending && (!id || pending.analysisId === id);
  return {
    pending: isPendingHere ? pending.kind : null,
    pendingAnalysisId: pending?.analysisId || null,
    problem: !isPendingHere && error && (!id || error.analysisId === id)
      ? {message: error.message, canPasteText: error.canPasteText === true} : null
  };
}

function summary(saved) {
  return {
    analysisId: saved.analysisId,
    roleTitle: saved.roleTitle,
    createdAt: saved.createdAt || saved.analyzedAt || null,
    matchScore: saved.matchScore
  };
}

function state(user, saved = savedAnalysis(user), id) {
  const analysis = saved && {
    ...summary(saved),
    resumeId: saved.resumeId,
    resumeName: saved.resumeName,
    threshold: saved.threshold,
    eligible: saved.eligible,
    verdict: saved.verdict,
    matchedSkills: saved.matchedSkills,
    missingSkills: saved.missingSkills,
    expectedQuestions: saved.expectedQuestions,
    suggestedAnswers: saved.suggestedAnswers || [],
    regenerationsRemaining: Math.max(0, REGENERATION_LIMIT - saved.regenerationCount)
  };
  return {analysis, ...status(user, id)};
}

async function readRecord(userId, id) {
  const result = await get(TABLE, {userId, sessionKey: sessionKey(id)}, {consistentRead: true});
  if (!result.success) throw result.error;
  return result.data || null;
}

async function find(user, id) {
  if (!validId(id)) return null;
  const latest = savedAnalysis(user);
  if (latest?.analysisId === id) return latest;
  return readRecord(user.userId, id);
}

function stored(userId, saved) {
  return {...saved, userId, sessionKey: sessionKey(saved.analysisId), historySaved: true};
}

// Accounts from the single-session release still have their result on the profile.
async function archiveLatest(user) {
  const latest = savedAnalysis(user);
  if (!latest || latest.historySaved || await readRecord(user.userId, latest.analysisId)) return;
  try {
    await fencedSend(new PutCommand({
      TableName: TABLE,
      Item: stored(user.userId, {...latest, createdAt: latest.createdAt || latest.analyzedAt || null}),
      ConditionExpression: 'attribute_not_exists(sessionKey)'
    }), user.userId);
  } catch (error) {
    if (error.name !== 'ConditionalCheckFailedException') throw error;
    if (!await readRecord(user.userId, latest.analysisId)) throw error;
  }
}

async function list(user, cursor) {
  await archiveLatest(user);
  const page = await query(TABLE, 'userId = :uid', {
    values: {':uid': user.userId},
    projection: 'sessionKey, analysisId, roleTitle, createdAt, analyzedAt, matchScore',
    scanIndexForward: false,
    consistentRead: true,
    limit: 20,
    ...(cursor && {exclusiveStartKey: {userId: user.userId, sessionKey: cursor}})
  });
  if (!page.success) throw page.error;
  return {...status(user), sessions: page.data.map(summary), nextCursor: page.lastEvaluatedKey?.sessionKey || null};
}

async function admit(user, input, {previous, sourceDigest}) {
  const jobs = require('./analysisJobs');
  const userId = user.userId;
  const jobId = randomUUID();
  const createdAt = Date.now();
  const updatesLatest = !previous || savedAnalysis(user)?.analysisId === previous.analysisId;
  const pending = {
    jobId,
    analysisId: previous?.analysisId || `jd-${createdAt}-${jobId}`,
    kind: previous ? 'regeneration' : 'initial',
    sourceDigest,
    updatesLatest,
    createdAt: previous ? previous.createdAt || previous.analyzedAt || null : new Date(createdAt).toISOString(),
    // Beyond the worker's 15-minute recovery window plus its longest lease.
    expiresAt: createdAt + 18 * 60 * 1000,
    regenerationCount: previous ? previous.regenerationCount + 1 : 0
  };
  const job = {
    jobId, userId, kind: 'jd', jdSession: pending, body: JSON.stringify(input),
    status: 'PENDING', createdAt, expiresAt: Math.floor(createdAt / 1000) + 86400
  };
  const values = {':pending': pending};
  let set = 'SET jdMatchPending = :pending';
  let condition = 'attribute_exists(userId) AND attribute_not_exists(jdMatchPending)';
  if (user.jdMatchSession) {
    const {analysisId, regenerationCount} = user.jdMatchSession;
    condition += ' AND jdMatchSession.analysisId = :id AND jdMatchSession.regenerationCount = :count';
    values[':id'] = analysisId;
    values[':count'] = regenerationCount;
    if (previous && updatesLatest) {
      set += ', jdMatchSession.regenerationCount = :next';
      values[':next'] = pending.regenerationCount;
    }
  } else {
    condition += ' AND attribute_not_exists(jdMatchSession)';
    if (previous && updatesLatest) {
      condition += ' AND latestJdAnalysis = :legacy';
      values[':legacy'] = user.latestJdAnalysis;
      set += ', jdMatchSession = :session';
      values[':session'] = {...previous, historySaved: true, regenerationCount: pending.regenerationCount};
    }
  }
  try {
    await fencedSend(new TransactWriteCommand({TransactItems: [
      {Update: {
        TableName: USERS, Key: {userId}, UpdateExpression: `${set} REMOVE jdMatchError`,
        ConditionExpression: condition, ExpressionAttributeValues: values
      }},
      {Put: {TableName: jobs.table(), Item: job, ConditionExpression: 'attribute_not_exists(jobId)'}},
      ...(previous ? [{Update: {
        TableName: TABLE, Key: {userId, sessionKey: sessionKey(previous.analysisId)},
        UpdateExpression: 'SET regenerationCount = :next',
        ConditionExpression: 'attribute_exists(sessionKey) AND regenerationCount = :count',
        ExpressionAttributeValues: {':next': pending.regenerationCount, ':count': previous.regenerationCount}
      }}] : [])
    ]}), userId);
  } catch (error) {
    if (error.name !== 'ConditionalCheckFailedException') throw error;
    await require('./quota').refundQuota(userId, 'analysisAdmission');
    const current = await getUserById(userId);
    require('./quota').assertAccountActive(current);
    if (current.jdMatchPending && previous && current.jdMatchPending.analysisId !== previous.analysisId) {
      return response.conflict('Another job match is already processing.', 'JD_ANALYSIS_IN_PROGRESS');
    }
    return response.success(previous
      ? state(current, await find(current, previous.analysisId), previous.analysisId)
      : state(current), current.jdMatchPending ? 202 : 200);
  }
  // The same durable job can also be picked up by the worker's table stream.
  await jobs.publish(jobId, 1500).catch(() => {
    require('./logger').safeConsole.warn('Job Match publication deferred to the table stream.');
  });
  const current = {...user, jdMatchPending: pending};
  return response.success(previous
    ? state(current, {...previous, regenerationCount: pending.regenerationCount}, previous.analysisId)
    : state(current), 202);
}

async function finish(job, jobUpdate, result, saved) {
  const payload = JSON.parse(result.body);
  const values = {':jobId': job.jobId};
  let expression;
  let savedRecord;
  if (saved) {
    const {analysisId, sourceDigest, regenerationCount} = job.jdSession;
    const inputDigest = cacheKey(sourceDigest, saved.resumeRevision, saved.resumeContentDigest);
    const analyzedAt = new Date().toISOString();
    const session = {...saved, analysisId, sourceDigest, inputDigest, regenerationCount,
      createdAt: job.jdSession.createdAt !== undefined ? job.jdSession.createdAt
        : saved.createdAt !== undefined ? saved.createdAt : analyzedAt,
      analyzedAt, historySaved: true};
    savedRecord = stored(job.userId, session);
    expression = 'REMOVE jdMatchPending, jdMatchError';
    if (job.jdSession.updatesLatest !== false) {
      values[':session'] = session;
      expression = `SET jdMatchSession = :session ${expression}`;
    }
  } else {
    values[':problem'] = {
      analysisId: job.jdSession.analysisId,
      message: payload.data?.reason || payload.error || 'Job match analysis could not finish. Try again.',
      canPasteText: payload.data?.canPasteText === true
    };
    expression = 'SET jdMatchError = :problem REMOVE jdMatchPending';
  }
  await fencedSend(new TransactWriteCommand({TransactItems: [
    {Update: jobUpdate.input},
    {Update: {
      TableName: USERS, Key: {userId: job.userId}, UpdateExpression: expression,
      ConditionExpression: 'attribute_exists(userId) AND jdMatchPending.jobId = :jobId',
      ExpressionAttributeValues: values
    }},
    ...(savedRecord ? [{Put: {TableName: TABLE, Item: savedRecord}}] : [])
  ]}), job.userId);
}

module.exports = {TABLE, REGENERATION_LIMIT, validId, cacheKey, clearExpired, savedAnalysis, archiveLatest, find, list, state, admit, finish};

jest.mock('../../src/models/user');
jest.mock('../../src/models/resume');
jest.mock('../../src/lib/analysisJobs', () => ({table: () => 'jobs', publish: jest.fn()}));
jest.mock('../../src/lib/dynamodb', () => ({fencedSend: jest.fn(), get: jest.fn(), query: jest.fn()}));
jest.mock('../../src/lib/paidWork', () => ({assertRuntimeEnabled: jest.fn()}));
jest.mock('../../src/lib/quota', () => ({
  assertAccountActive: jest.fn(), getUserTier: () => 'free',
  reserveQuota: jest.fn(), refundQuota: jest.fn()
}));

const {handler} = require('../../src/handlers/jd/jobMatchSession');
const sessions = require('../../src/lib/jdMatchSession');
const {getUserById} = require('../../src/models/user');
const {getResumeById} = require('../../src/models/resume');
const {fencedSend, get, query} = require('../../src/lib/dynamodb');
const {publish} = require('../../src/lib/analysisJobs');
const {reserveQuota, refundQuota} = require('../../src/lib/quota');
const {digest, resumeRevision} = require('../../src/lib/contextIdentity');
const {UpdateCommand} = require('@aws-sdk/lib-dynamodb');
const response = require('../../src/lib/response');

const resume = {resumeId: 'r1', userId: 'u1', status: 'PARSED', parsedData: {skills: ['Dart']}};
const input = {resumeId: 'r1', jobText: 'Develop Flutter applications, own their release process and help a small team test performance and accessibility.'};
const saved = {
  analysisId: 'a1', resumeId: 'r1', roleTitle: 'Flutter engineer', eligible: true,
  matchScore: 80, threshold: 60, jobContent: input.jobText, jdSummary: 'Develop Flutter apps.',
  historySaved: true, createdAt: '2026-12-16T00:00:00.000Z',
  expectedQuestions: ['How do you profile startup time?'], regenerationCount: 0,
  matchedSkills: ['Dart'], missingSkills: ['Release management'],
  sourceDigest: digest(input), inputDigest: sessions.cacheKey(digest(input), resumeRevision(resume), digest(resume.parsedData))
};
const request = (body, method = 'POST', params, path = '/jd/session') => handler({httpMethod: method,
  path, queryStringParameters: params, body: JSON.stringify(body), requestContext: {authorizer: {uid: 'u1'}}});
const payload = result => JSON.parse(result.body).data;

beforeEach(() => {
  jest.clearAllMocks();
  getUserById.mockResolvedValue({userId: 'u1', jdMatchSession: saved});
  getResumeById.mockResolvedValue(resume);
  reserveQuota.mockResolvedValue({allowed: true});
  fencedSend.mockResolvedValue({});
  get.mockResolvedValue({success: true});
  query.mockResolvedValue({success: true, data: []});
  publish.mockResolvedValue({});
});

it('reopens the saved result with questions without submitting paid work', async () => {
  const result = await request({}, 'GET');
  expect(payload(result).analysis).toMatchObject({analysisId: 'a1', expectedQuestions: saved.expectedQuestions});
  expect(payload(result).analysis).not.toHaveProperty('jobContent');
  expect(getResumeById).not.toHaveBeenCalled();
  expect(reserveQuota).not.toHaveBeenCalled();
  expect(publish).not.toHaveBeenCalled();
});

it('lists summaries newest first and reads an older result by the authenticated owner and ID', async () => {
  const older = {...saved, analysisId: 'jd-1765843200000-12345678-1234-1234-1234-123456789abc',
    roleTitle: 'Mobile developer', matchScore: 72, createdAt: '2025-12-16T00:00:00.000Z',
    expectedQuestions: ['How would you ship an app update?'],
    suggestedAnswers: [['Explain how you would stage and monitor the rollout.']]};
  const cursor = '1765843200000-12345678-1234-1234-1234-123456789abc';
  query.mockResolvedValueOnce({success: true, data: [saved, older], lastEvaluatedKey: {sessionKey: cursor}});
  const page = payload(await request({}, 'GET', undefined, '/jd/sessions'));
  expect(page.sessions).toEqual([
    {analysisId: 'a1', roleTitle: 'Flutter engineer', createdAt: saved.createdAt, matchScore: 80},
    {analysisId: older.analysisId, roleTitle: older.roleTitle, createdAt: older.createdAt, matchScore: 72}
  ]);
  expect(page.nextCursor).toBe(cursor);
  expect(query).toHaveBeenCalledWith(sessions.TABLE, 'userId = :uid', expect.objectContaining({
    scanIndexForward: false, consistentRead: true, values: {':uid': 'u1'}
  }));
  await request({}, 'GET', {cursor}, '/jd/sessions');
  expect(query.mock.calls[1][2].exclusiveStartKey).toEqual({userId: 'u1', sessionKey: cursor});
  get.mockResolvedValueOnce({success: true, data: older});
  const detail = payload(await request({}, 'GET', {analysisId: older.analysisId}));
  expect(detail.analysis).toMatchObject({roleTitle: older.roleTitle, expectedQuestions: older.expectedQuestions,
    suggestedAnswers: older.suggestedAnswers});
  expect(get).toHaveBeenCalledWith(sessions.TABLE, {userId: 'u1', sessionKey: cursor}, {consistentRead: true});
  expect((await request({}, 'GET', {analysisId: 'unknown'})).statusCode).toBe(404);
  expect(reserveQuota).not.toHaveBeenCalled();
  expect(publish).not.toHaveBeenCalled();
});

it('copies the single-session release result into history with its original date', async () => {
  getUserById.mockResolvedValueOnce({userId: 'u1', jdMatchSession: {...saved, historySaved: false}});
  await request({}, 'GET', undefined, '/jd/sessions');
  const archived = fencedSend.mock.calls[0][0].input;
  expect(archived).toMatchObject({TableName: sessions.TABLE, ConditionExpression: 'attribute_not_exists(sessionKey)',
    Item: {userId: 'u1', analysisId: 'a1', createdAt: saved.createdAt, expectedQuestions: saved.expectedQuestions}});
  expect(publish).not.toHaveBeenCalled();
});

it('reuses an identical job description and resume revision', async () => {
  expect(payload(await request(input)).analysis.analysisId).toBe('a1');
  expect(fencedSend).not.toHaveBeenCalled();
  expect(reserveQuota).not.toHaveBeenCalled();
});

it('keeps the last result during a new analysis and reopens the pending request', async () => {
  const different = {...input, jobText: `${input.jobText} Mentor engineers and lead mobile architecture.`};
  const started = await request(different);
  expect(started.statusCode).toBe(202);
  expect(payload(started)).toMatchObject({pending: 'initial', analysis: {analysisId: 'a1'}});
  const pending = fencedSend.mock.calls[0][0].input.TransactItems[1].Put.Item.jdSession;
  getUserById.mockResolvedValue({userId: 'u1', jdMatchSession: saved, jdMatchPending: pending});
  expect(payload(await request({}, 'GET'))).toEqual(payload(started));
  expect(payload(await request(different))).toEqual(payload(started));
  expect(publish).toHaveBeenCalledTimes(1);
});

it('allows recovery from an orphaned job without discarding the saved result', async () => {
  const problem = {message: 'The analysis did not finish. Try again.'};
  getUserById.mockResolvedValueOnce({userId: 'u1', jdMatchSession: saved,
    jdMatchPending: {jobId: 'j1', kind: 'regeneration', expiresAt: Date.now() - 1}})
    .mockResolvedValueOnce({userId: 'u1', jdMatchSession: saved, jdMatchError: problem});
  expect(payload(await request({}, 'GET'))).toMatchObject({pending: null, problem, analysis: {analysisId: 'a1'}});
  const repair = fencedSend.mock.calls[0][0].input;
  expect(repair.ConditionExpression).toContain('jdMatchPending.jobId = :job');
  expect(repair.UpdateExpression).not.toContain('jdMatchSession');
});

it('atomically reserves one of three regenerations and submits a durable job', async () => {
  const result = await request({analysisId: 'a1', regenerationsRemaining: 3});
  expect(result.statusCode).toBe(202);
  expect(payload(result)).toMatchObject({pending: 'regeneration', analysis: {regenerationsRemaining: 2}});
  const [update, insert, sessionCounter] = fencedSend.mock.calls[0][0].input.TransactItems;
  expect(update.Update.ConditionExpression).toContain('attribute_not_exists(jdMatchPending)');
  expect(update.Update.ConditionExpression).toContain('jdMatchSession.regenerationCount = :count');
  expect(update.Update.ExpressionAttributeValues[':next']).toBe(1);
  expect(JSON.parse(insert.Put.Item.body)).toEqual({resumeId: 'r1'});
  expect(insert.Put.Item.jdSession.analysisId).toBe('a1');
  expect(sessionCounter.Update).toMatchObject({TableName: sessions.TABLE,
    Key: {userId: 'u1', sessionKey: '0000000000000-a1'},
    ExpressionAttributeValues: {':count': 0, ':next': 1}});
  expect(publish).toHaveBeenCalledWith(insert.Put.Item.jobId, 1500);
});

it('rejects the fourth regeneration before any quota use or job submission', async () => {
  getUserById.mockResolvedValue({userId: 'u1', jdMatchSession: {...saved, regenerationCount: 3}});
  expect((await request({analysisId: 'a1', regenerationsRemaining: 0})).statusCode).toBe(429);
  expect(reserveQuota).not.toHaveBeenCalled();
  expect(publish).not.toHaveBeenCalled();
});

it('joins a concurrent request without publishing a second job', async () => {
  fencedSend.mockRejectedValueOnce({name: 'ConditionalCheckFailedException'});
  getUserById.mockResolvedValueOnce({userId: 'u1', jdMatchSession: saved})
    .mockResolvedValueOnce({userId: 'u1', jdMatchSession: {...saved, regenerationCount: 1}, jdMatchPending: {kind: 'regeneration', analysisId: 'a1'}});
  const result = await request({analysisId: 'a1', regenerationsRemaining: 3});
  expect(payload(result)).toMatchObject({pending: 'regeneration', analysis: {regenerationsRemaining: 2}});
  expect(refundQuota).toHaveBeenCalledWith('u1', 'analysisAdmission');
  expect(publish).not.toHaveBeenCalled();
});

it('commits the saved result together with completion of the worker lease', async () => {
  const job = {jobId: 'j1', userId: 'u1', jdSession: {analysisId: 'a1', sourceDigest: saved.sourceDigest, regenerationCount: 1}};
  const jobUpdate = new UpdateCommand({TableName: 'jobs', ConditionExpression: 'leaseOwner = :owner'});
  await sessions.finish(job, jobUpdate, response.success({analyzed: true}), saved);
  const [leased, profile, row] = fencedSend.mock.calls[0][0].input.TransactItems;
  expect(leased.Update.ConditionExpression).toBe('leaseOwner = :owner');
  expect(profile.Update.ConditionExpression).toContain('jdMatchPending.jobId = :jobId');
  expect(profile.Update.ExpressionAttributeValues[':session']).toMatchObject({analysisId: 'a1', regenerationCount: 1, expectedQuestions: saved.expectedQuestions});
  expect(row.Put.Item).toMatchObject({analysisId: 'a1', userId: 'u1', expectedQuestions: saved.expectedQuestions});
});

it('regenerates a historical analysis without replacing the latest analysis or changing its date', async () => {
  const older = {...saved, analysisId: 'older', createdAt: '2025-10-10T00:00:00.000Z'};
  get.mockResolvedValueOnce({success: true, data: older});
  const admitted = await request({analysisId: 'older', regenerationsRemaining: 3});
  expect(admitted.statusCode).toBe(202);
  expect(payload(admitted)).toMatchObject({pendingAnalysisId: 'older', analysis: {analysisId: 'older', regenerationsRemaining: 2}});
  const job = fencedSend.mock.calls[0][0].input.TransactItems[1].Put.Item;
  await sessions.finish(job, new UpdateCommand({TableName: 'jobs'}), response.success({analyzed: true}), older);
  const writes = fencedSend.mock.calls[1][0].input.TransactItems;
  expect(writes[1].Update.UpdateExpression).not.toContain('jdMatchSession');
  expect(writes[2].Put.Item).toMatchObject({analysisId: 'older', createdAt: older.createdAt, regenerationCount: 1});
});

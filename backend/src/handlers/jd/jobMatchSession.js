const response = require('../../lib/response');
const {digest, resumeRevision} = require('../../lib/contextIdentity');
const {getUserById} = require('../../models/user');
const {getResumeById} = require('../../models/resume');
const {assertAccountActive, getUserTier, reserveQuota} = require('../../lib/quota');
const sessions = require('../../lib/jdMatchSession');

function initialInput(body, userId) {
  if (typeof body.resumeId !== 'string' || !body.resumeId.trim()) return null;
  const input = {resumeId: body.resumeId};
  if (typeof body.jobPdfKey === 'string' && body.jobPdfKey.startsWith(`jd/${userId}/`)) {
    return {...input, jobPdfKey: body.jobPdfKey};
  }
  if (typeof body.jobText === 'string' && body.jobText.trim().length >= 100) {
    return {...input, jobText: body.jobText.trim()};
  }
  if (typeof body.jobUrl === 'string') {
    try {
      const url = new URL(body.jobUrl);
      if (!['http:', 'https:'].includes(url.protocol)) return null;
      url.hash = '';
      return {...input, jobUrl: url.href};
    } catch (_) { return null; }
  }
  return null;
}

exports.handler = async event => {
  const authorizer = event.requestContext?.authorizer;
  const userId = authorizer?.uid || authorizer?.principalId || authorizer?.claims?.sub;
  if (!userId) return response.unauthorized('Please sign in.');
  try {
    let user = await getUserById(userId);
    assertAccountActive(user);
    user = await sessions.clearExpired(user);
    assertAccountActive(user);
    if (event.httpMethod === 'GET') {
      const {analysisId, cursor} = event.queryStringParameters || {};
      if ([event.resource, event.path].includes('/jd/sessions')) {
        if (cursor !== undefined && (typeof cursor !== 'string' || !/^\d{13}-[a-zA-Z0-9_-]{1,120}$/.test(cursor))) {
          return response.badRequest('Invalid saved analysis cursor.');
        }
        return response.success(await sessions.list(user, cursor));
      }
      if (analysisId === undefined) return response.success(sessions.state(user));
      if (!sessions.validId(analysisId)) return response.notFound('Saved analysis not found.');
      const analysis = await sessions.find(user, analysisId);
      const current = sessions.state(user, analysis, analysisId);
      if (!analysis && !current.pending && !current.problem) return response.notFound('Saved analysis not found.');
      return response.success(current);
    }
    if (Buffer.byteLength(event.body || '') > 30000) return response.badRequest('Analysis input is too large.');
    let body;
    try { body = JSON.parse(event.body || '{}'); }
    catch (_) { return response.badRequest('Invalid analysis request.'); }
    if (!body || typeof body !== 'object' || Array.isArray(body)) return response.badRequest('Invalid analysis request.');
    if (user.jdMatchPending) {
      if (body.analysisId !== undefined) {
        if (user.jdMatchPending.analysisId !== body.analysisId) {
          return response.conflict('Another job match is already processing.', 'JD_ANALYSIS_IN_PROGRESS');
        }
        return response.success(sessions.state(user, await sessions.find(user, body.analysisId), body.analysisId), 202);
      }
      if (user.jdMatchPending.kind === 'regeneration') {
        return response.conflict('Another job match is already processing.', 'JD_ANALYSIS_IN_PROGRESS');
      }
      return response.success(sessions.state(user), 202);
    }

    let previous;
    let input;
    let sourceDigest;
    const saved = sessions.savedAnalysis(user);
    if (body.analysisId !== undefined) {
      previous = await sessions.find(user, body.analysisId);
      if (!previous) return response.notFound('Saved analysis not found.');
      if (previous.regenerationCount >= sessions.REGENERATION_LIMIT) {
        return response.tooManyRequests('The three regenerations for this analysis have been used.', 'JD_REGENERATION_LIMIT');
      }
      const expectedRemaining = sessions.REGENERATION_LIMIT - previous.regenerationCount;
      if (body.regenerationsRemaining !== expectedRemaining) return response.success(sessions.state(user, previous, previous.analysisId));
      input = {resumeId: previous.resumeId};
      sourceDigest = previous.sourceDigest || digest({legacy: previous.analysisId});
    } else {
      input = initialInput(body, userId);
      if (!input) return response.badRequest('Select a resume and provide a job posting link, PDF, or full description.');
    }

    const resume = await getResumeById(input.resumeId);
    if (!resume || resume.userId !== userId) return response.notFound('Resume not found.');
    if (resume.status !== 'PARSED' || !Object.keys(resume.parsedData || {}).length) {
      return response.badRequest('Choose a resume that has finished processing.');
    }
    if (!previous) {
      sourceDigest = digest(input);
      const inputDigest = sessions.cacheKey(sourceDigest, resumeRevision(resume), digest(resume.parsedData));
      if (inputDigest === saved?.inputDigest) return response.success(sessions.state({...user, jdMatchError: null}));
    }

    await require('../../lib/paidWork').assertRuntimeEnabled('jdAnalysis');
    await sessions.archiveLatest(user);
    const quota = await reserveQuota(userId, 'analysisAdmission', getUserTier(user));
    if (!quota.allowed) return response.tooManyRequests('Daily analysis request limit reached.');
    return await sessions.admit(user, input, {previous, sourceDigest});
  } catch (error) {
    if (error.code === 'ACCOUNT_DELETING') return response.conflict('Account deletion is in progress.', error.code);
    if (error.code === 'SERVICE_PAUSED') return response.serviceUnavailable('Analysis is temporarily paused.', error.code);
    require('../../lib/logger').safeConsole.error('Job Match session request failed', error);
    return response.internalError('Job Match could not be loaded. Try again.');
  }
};

const { randomUUID } = require('node:crypto');
const { UpdateCommand } = require('@aws-sdk/lib-dynamodb');
const ddb = require('./dynamodb');
const eligibility = require('./feedbackEligibility');
const table = () => process.env.SESSIONS_TABLE || 'qlue-sessions';
async function currentAttempt(event) {
  await require('./deletionJob').assertNotDeleting(event.userId);
  const session = await require('../models/session').getSession(event.sessionId);
  if (!eligibility.eligible(session) || session.userId !== event.userId) return null;
  if (session.feedbackAttemptId && event.attemptId !== session.feedbackAttemptId) return null;
  return session;
}
async function claim(session, options={}) {
  const attemptId = randomUUID();
  const isCoachingRefresh = Boolean(options.retryReportId);
  const payload = { sessionId: session.sessionId, userId: session.userId, moduleType: session.moduleType, attemptId, reason: 'REGENERATED',...(options.retryReportId?{retryReportId:options.retryReportId}:{}) };
  const values = { ':pending':'PENDING', ':state':'GENERATING_FEEDBACK', ':attempt':attemptId, ':job':{status:'PENDING',attempts:0,payload}, ':now':Date.now(), ':observed':session.currentState, ...(!isCoachingRefresh ? {':zero':0, ':one':1, ':maxRetries':3} : {}) };
  let condition = 'attribute_exists(sessionId) AND currentState = :observed';
  if (session.feedbackAttemptId) { condition += ' AND feedbackAttemptId = :old'; values[':old']=session.feedbackAttemptId; }
  else condition += ' AND attribute_not_exists(feedbackAttemptId)';
  if (session.feedbackStatus) { condition += ' AND feedbackStatus = :status'; values[':status']=session.feedbackStatus; }
  else condition += ' AND attribute_not_exists(feedbackStatus)';
  if (!isCoachingRefresh) condition += ' AND (attribute_not_exists(feedbackRetryCount) OR feedbackRetryCount < :maxRetries)';
  const retryExpr = isCoachingRefresh ? '' : ', feedbackRetryCount = if_not_exists(feedbackRetryCount, :zero) + :one';
  try {
    await ddb.fencedSend(new UpdateCommand({TableName:table(), Key:{sessionId:session.sessionId},
      UpdateExpression:`SET currentState = :state, feedbackStatus = :pending, feedbackAttemptId = :attempt, feedbackJob = :job, feedbackDispatchPending = :pending, feedbackJobUpdatedAt = :now, feedbackAttemptStartedAt = :now${retryExpr} REMOVE feedbackId`,
      ConditionExpression:condition,ExpressionAttributeValues:values}),session.userId);
    return {attemptId,payload};
  } catch(error) { if(error.name==='ConditionalCheckFailedException') return null; throw error; }
}
async function promote(event, report) {
  const parent = eligibility.parentCheck(event);
  const values = { ...parent.ExpressionAttributeValues, ':status':report.analysisStatus==='UNAVAILABLE'?'FAILED':'COMPLETE', ':id':report.feedbackId, ':ended':'TERMINATED' };
  const condition = parent.ConditionExpression;
  let expression='SET feedbackStatus = :status, feedbackId = :id, currentState = :ended';
  if(report.analysisStatus!=='UNAVAILABLE'&&report.dimensionScores) { expression+=', accumulatedScores = :scores';values[':scores']=report.dimensionScores; }
  if(report.analysisStatus==='OK'&&report.reportVersion==='content-rubric-v2') {
    expression+=', assessmentOverallScore = :overall';values[':overall']=report.overallScore;
  }
  if(report.deliveryMeasurements) {expression+=', deliveryMeasurements = :delivery';values[':delivery']=report.deliveryMeasurements;}
  if(process.env.ANSWER_AUDIO_BUCKET) {expression+=', answerAudioClosed = :audioClosed, answerAudioCleanupPending = :audioClosed';values[':audioClosed']=true;}
  expression+=' REMOVE feedbackDispatchPending';
  // A failed final assessment must not leave earlier provisional scores in
  // dashboard averages. Canonical report/attempt fencing still owns this write.
  if (report.analysisStatus === 'UNAVAILABLE') expression += ', accumulatedScores, assessmentOverallScore';
  await ddb.fencedSend(new UpdateCommand({TableName:table(),Key:{sessionId:event.sessionId},UpdateExpression:expression,ConditionExpression:condition,ExpressionAttributeValues:values}),event.userId);
}
module.exports={currentAttempt,claim,promote};

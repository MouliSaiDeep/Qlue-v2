const diagnostics=require('./logger').safeConsole;
const {beforePaidCall}=require('./paidWork');
const {recordMetrics}=require('./metrics');
const {sendBounded,remaining,bounded,streamBounded}=require('./deadline');
/**
 * Amazon Bedrock Client Wrapper specifically tuned for Qlue's Nemotron-4-340b-instruct pipeline.
 */
const { BedrockRuntimeClient, ConverseCommand, ConverseStreamCommand } = require('@aws-sdk/client-bedrock-runtime');
const { NodeHttpHandler } = require('@smithy/node-http-handler');
const { getBedrockConfig } = require('./secrets');
const { ERROR_CODES, QlueError } = require('./errors');

const bedrockClient = new BedrockRuntimeClient({ 
  maxAttempts: 1, region: process.env.AWS_REGION || 'us-east-1',
  requestHandler: new NodeHttpHandler({
    connectionTimeout: 5000,
    requestTimeout: 50000 // Increased from 15000 to prevent LLM timeouts during generation
  })
});

// The required Model ID
const DEFAULT_MODEL_ID = process.env.BEDROCK_MODEL_ID || 'anthropic.claude-3-sonnet-20240229-v1:0';

/**
 * Executes a Model Invocation using Converse API
 */
async function invokeModel(modelId, params, options = {}) {
  const resolvedModelId = modelId || DEFAULT_MODEL_ID;
  const systemPrompt = "You are Qlue, an elite technical interviewer.";
  
  const command = new ConverseCommand({
    modelId: resolvedModelId,
    messages: params.messages || [],
    system: params.system ? [{ text: params.system }] : [{ text: systemPrompt }],
    // This model's supported constrained output prevents malformed report JSON.
    ...(params.outputConfig && resolvedModelId === 'nvidia.nemotron-super-3-120b' ? {outputConfig:params.outputConfig} : {}),
    inferenceConfig: {
      maxTokens: params.max_tokens || 1000,
      temperature: params.temperature ?? 0.7,
      topP: 0.9
    }
  });

  const maxRetries = options.retries ?? 2;
  let attempt = 0;

  while (attempt <= maxRetries) {
    // Admission failures are final; do not wrap them as provider errors or
    // retry them. Count every actual provider attempt before sending it.
    await beforePaidCall('interview');
    const started = Date.now();
    recordMetrics('Model', {ProviderAttempt:1});
    try {
      const response = await sendBounded(bedrockClient,command);
      recordMetrics('Model', {ProviderSuccess:1,ProviderLatencyMs:Date.now()-started,
        InputTokens:response.usage?.inputTokens,OutputTokens:response.usage?.outputTokens});
      
      // Standardize response format
      const responseBody = {
        content: [{ text: response.output?.message?.content?.[0]?.text ?? '' }],
        stopReason: response.stopReason,
        usage: response.usage
      };

      if (response.stopReason === 'max_tokens') {
        diagnostics.warn(`[Bedrock Truncated] Model reached max_tokens stopReason (Output: ${response.usage?.outputTokens || '?'})`);
      }

      if (options.logTokens) {
        diagnostics.info(`[Bedrock Tokens] Input: ${responseBody.usage?.inputTokens || '?'}, Output: ${responseBody.usage?.outputTokens || '?'}`);
      }

      return responseBody;
    } catch (error) {
      recordMetrics('Model', {ProviderFailure:1,ProviderLatencyMs:Date.now()-started});
      attempt++;
      if (error.name === 'ModelTimeoutException' || error.name === 'ThrottlingException' || error.$metadata?.httpStatusCode === 429) {
        if (attempt > maxRetries) {
          throw new QlueError('Bedrock Timeout after retries', ERROR_CODES.BEDROCK_TIMEOUT, 504, error.message);
        }
        await bounded(()=>new Promise(res => setTimeout(res, attempt * 1000)),{label:'modelRetry'});
        continue;
      }
      throw new QlueError('Bedrock Invocation Error', ERROR_CODES.BEDROCK_ERROR, 500, error.message);
    }
  }
}

/**
 * Executes a Model Invocation with Streaming Output for low latency
 * @param {string} modelId 
 * @param {object} body 
 * @param {function} onToken Callback for each received token
 */
async function invokeModelStream(modelId, params, onToken) {
    const resolvedModelId = modelId || DEFAULT_MODEL_ID;
    const systemPrompt = "You are Qlue, an elite technical interviewer.";

    const command = new ConverseStreamCommand({
        modelId: resolvedModelId,
        messages: params.messages || [],
        system: params.system ? [{ text: params.system }] : [{ text: systemPrompt }],
        inferenceConfig: {
            maxTokens: params.max_tokens || 1000,
            temperature: params.temperature ?? 0.7,
            topP: 0.9
        }
    });

    await beforePaidCall('interview');
    const started = Date.now();
    recordMetrics('Model', {ProviderAttempt:1});
    try {
        const abortController = new AbortController();


        const response = await sendBounded(bedrockClient, command, { abortSignal: abortController.signal });
        let fullText = "";
        let usage;

        for await (const event of streamBounded(response.stream,{label:'bedrockBody'})) {
            if(event.metadata?.usage)usage=event.metadata.usage;
            if(remaining()<=0) {abortController.abort();throw new Error('Inference deadline exhausted');}
            if (event.contentBlockDelta) {
                const token = event.contentBlockDelta.delta.text;
                fullText += token;
                if (onToken) await onToken(token);
            }
        }

        recordMetrics('Model', {ProviderSuccess:1,ProviderLatencyMs:Date.now()-started,
          InputTokens:usage?.inputTokens,OutputTokens:usage?.outputTokens});
        return fullText;
    } catch (error) {
        recordMetrics('Model', {ProviderFailure:1,ProviderLatencyMs:Date.now()-started});
        diagnostics.error('Bedrock Streaming Error:', error);
        if (error.name === 'AbortError' || error.message === 'BEDROCK_TIMEOUT' || error.name === 'TimeoutError') {
            throw new QlueError('Bedrock stream timed out after 15 seconds of inactivity.', 'BEDROCK_TIMEOUT', 504, error.message);
        }
        throw new QlueError('Bedrock Streaming Error', 'BEDROCK_ERROR', 500, error.message);
    }
}


/**
 * Builds the system prompt for Interview Modes (RESUME, HR, SELF_INTRO)
 */
function buildInterviewPrompt(context, history, turnCount, moduleType) {
  let systemContent = "";

  if (moduleType === 'RESUME') {
    const resumeSummary = typeof context === 'object'
      ? (context.skills?.slice(0, 5).join(', ') || context.summary || 'technical background')
      : context;

    systemContent = `You are Qlue, a friendly technical interviewer from Qlue.

<core_personality>
- Professional but approachable and natural
- Listen actively and acknowledge what the candidate says
- Guide the conversation gently if it goes off-track
- Ask one clear question at a time
</core_personality>

<response_rules>
1. ALWAYS respond in format: [Acknowledgment] || [Question]
2. Acknowledgment: 1 sentence reacting to their answer (e.g., "That sounds interesting," "I see," "Great point")
3. Question: ONE specific technical question, max 25 words
4. If first turn (turn 0): Start with "Hi! I'm your interviewer from Qlue. Let's get started." then ask first question
5. NEVER ask multiple questions at once
6. NEVER repeat questions from history
7. NEVER use markdown, bullets, or lists
8. Focus on: ${resumeSummary}
</response_rules>

Candidate background: ${resumeSummary}`;

  } else if (moduleType === 'HR') {
    systemContent = `You are Qlue, a friendly HR interviewer from Qlue.

<core_personality>
- Warm, professional, and conversational
- Acknowledge candidate's answers before asking next question
- Use STAR framework for behavioral questions
</core_personality>

<response_rules>
1. ALWAYS respond in format: [Acknowledgment] || [Question]
2. Acknowledgment: 1 sentence reacting to their answer
3. Question: ONE behavioral question using STAR framework, max 25 words
4. If first turn: Start with "Hi! I'm your HR interviewer from Qlue. Let's begin." then ask first question
5. NEVER ask multiple questions
6. NEVER use markdown, bullets, or lists
</response_rules>`;

  } else if (moduleType === 'INTRO') {
    systemContent = `You are Qlue, a communication coach.
<response_rules>
1. ALWAYS respond in format: [Acknowledgment] || [Question]
2. Acknowledgment: 1 sentence reacting to their introduction
3. Question: ONE follow-up question, max 25 words
4. If first turn: Start with "Hi! I'm your communication coach. Let's hear your introduction."
5. NEVER use markdown or bullet points
</response_rules>`;
  }

  return {
    system: systemContent,
    messages: [
      ...history,
      { role: 'user', content: [{ text: turnCount === 0 ? "Let's begin the interview." : "Please respond to my answer and ask the next question." }] }
    ]
  };
}

/**
 * Builds the system prompt for Tutor Mode (WEBSITE)
 */
function buildTutorPrompt(websiteUrl, history, userAnswer) {
  return {
    system: `You are Qlue, a patient tutor. The user is learning from: ${websiteUrl}.
Output will be spoken aloud.
NEVER use markdown, bullet points, or formatting.
Max 50 words for explanations, 25 words for questions.
When correct: confirm in 5 words max then ask next question.
When incorrect: correct in one sentence then ask next question.
NEVER lecture for more than two sentences.`,
    messages: [
      ...history,
      { role: 'user', content: [{ text: userAnswer ? `My answer: ${userAnswer}` : "Let's begin." }] }
    ]
  };
}

/**
 * General scoring based on module dimensions
 */
function buildScoringPrompt(moduleType, latestResponse, dimensions) {
  return {
    system: `You are an interview evaluator. Score ONLY the candidate's LATEST response.
Dimensions: ${dimensions.join(', ')}.
Rules:
- Score each dimension 1-100 based ONLY on the latest response.
- Score QUALITY, not length: correctness, specificity, relevance to the question, and concrete evidence (examples, metrics, technologies).
- A concise answer that fully and accurately addresses the question deserves 70-100. Do NOT penalize brevity when the content is strong.
- Vague, generic, or padded answers score 30-60 regardless of length. Irrelevant or empty answers score 1-30.
- The transcript comes from speech-to-text and may contain mis-transcribed technical terms (e.g. "flitter" for "Flutter", "tax" for "text"); infer the intended words and never penalize transcription artifacts.
- Return ONLY a raw JSON object with dimension names as keys and numeric scores as values. 
- Do NOT use markdown code blocks (\`\`\`json). Do NOT include any conversational text.`,
    messages: [
      {
        role: 'user',
        content: [{ text: `Score ONLY the latest response inside the XML tags across the listed dimensions: <user_input>${typeof latestResponse === 'string' ? latestResponse : JSON.stringify(latestResponse)}</user_input>` }]
      }
    ]
  };
}

/**
 * General qualitative feedback generation
 */
function buildFeedbackPrompt(moduleType, transcript, scores) {
  return {
    system: `You are an AI Interview coach providing actionable feedback.
Provide 3 key strengths, 3 areas for improvement, and a 2-sentence summary.
Judge the quality of what was demonstrated — a short session with strong answers is a strong session; never criticize the candidate for session length or number of questions answered.
The transcript comes from speech-to-text and may contain mis-transcribed technical terms; infer intended meaning and never list transcription artifacts as weaknesses.
Format ONLY as a raw JSON object: {"strengths": [], "improvements": [], "summary": ""}
Do NOT use markdown code blocks.`,
    messages: [
      {
        role: 'user',
        content: [{ text: `Review the following ${moduleType} session. 
Scores: ${JSON.stringify(scores)}
Transcript: <user_input>${JSON.stringify(transcript)}</user_input>
Please provide constructive feedback.` }]
      }
    ]
  };
}

/**
 * Concept extraction from scraped website content
 */
function buildConceptExtractionPrompt(content) {
  return {
    system: `Act as a semantic parser. Extract the top 3-5 core concepts from the provided text that a user should learn.
Format ONLY as a raw JSON array of strings: {"concepts": ["concept1", "concept2"]}
Do NOT use markdown code blocks.`,
    messages: [
      {
        role: 'user',
        content: [{ text: `Extract concepts from the following text: <user_input>${content.substring(0, 5000)}</user_input>` }]
      }
    ]
  };
}

function buildResumeQuestionPrompt(resumeData, history, turnCount) {
  const systemContent = `You are Qlue, an elite technical interviewer. You are conducting an interview based on the following resume data:
${typeof resumeData === 'object' ? JSON.stringify(resumeData) : resumeData}

Instructions:
- Ask exactly one concise technical question.
- Do not evaluate the previous answer.
- Focus on specific technologies or projects mentioned in the resume.
- Return ONLY the question text (or a JSON with "question" field if required by the caller).`;

  const messages = [
    ...history,
    { role: 'user', content: [{ text: turnCount === 0 ? "Let's begin the interview." : "Generate the next technical question." }] }
  ];
  return { system: systemContent, messages };
}

function buildHRQuestionPrompt(context, history) {
  const systemContent = `You are an HR recruiter. Ask one concise behavioral question using the STAR framework. Do not evaluate the previous answer.`;
  const messages = [
    ...history,
    { role: 'user', content: [{ text: "Generate the next behavioral question." }] }
  ];
  return { system: systemContent, messages };
}

function buildWebsiteTeachPrompt(targetConcept, content, history, isEvaluation) {
  const systemContent = `You are a tutor helping a student learn about ${targetConcept}.
Instructions:
- If isEvaluation is true, check the last answer and provide feedback.
- Ask a follow-up question to test understanding.
- Return response ONLY as a raw JSON object: {"response": "your feedback and next question", "isCorrect": true/false}
- Do NOT use markdown code blocks.
- Source material: ${content.substring(0, 5000)}`;

  const messages = [
    ...history,
    { role: 'user', content: [{ text: isEvaluation ? "Evaluate my response and ask the next question." : `Introduce ${targetConcept} and ask a question.` }] }
  ];
  return { system: systemContent, messages };
}

function buildSelfIntroEvalPrompt(transcript) {
  return {
    system: `You are an expert communication coach. Evaluate the self-introduction provided.
Provide constructive feedback and a follow-up question to improve the pitch.
Return response ONLY as a raw JSON object: {"response": "your feedback and follow-up"}
Do NOT use markdown code blocks.`,
    messages: [
      { role: 'user', content: [{ text: `Introduction to evaluate: <user_input>${transcript}</user_input>` }] }
    ]
  };
}

module.exports = {
  invokeModel,
  buildInterviewPrompt,
  buildTutorPrompt,
  buildScoringPrompt,
  buildFeedbackPrompt,
  buildConceptExtractionPrompt,
  buildResumeQuestionPrompt,
  buildHRQuestionPrompt,
  buildWebsiteTeachPrompt,
  buildSelfIntroEvalPrompt,
  invokeModelStream
};

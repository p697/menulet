import { boundedBody, HTTPError, object, parseJSON } from './protocol';
import { MODEL } from './model';
import { prompt, SCHEMA } from './recognition-schema';
import { ORIGIN_NAME } from './origin';

const errorTypes = new Set(['invalid_request_error', 'authentication_error', 'permission_error', 'forbidden',
  'not_found_error', 'request_too_large', 'rate_limit_error', 'api_error', 'overloaded_error', 'insufficient_quota', 'tokens']);
const errorCodes = new Set(['unsupported_country_region_territory', 'invalid_api_key', 'insufficient_quota',
  'credit_balance_exhausted', 'rate_limit_exceeded']);

// Only fixed categories leave memory: provider messages may echo user input or credentials.
function reason(message: unknown): string {
  if (typeof message !== 'string') return 'unspecified';
  if (/credit balance|billing|insufficient (credits|funds)/i.test(message)) return 'billing';
  if (/country|region|geographic/i.test(message)) return 'region';
  if (/api.?key|authentication|credential/i.test(message)) return 'authentication';
  if (/image|jpeg|base64|pixel/i.test(message)) return 'image';
  if (/schema|output_config|thinking/i.test(message)) return 'request_configuration';
  if (/model/i.test(message)) return 'model';
  if (/permission|access|not allowed|forbidden/i.test(message)) return 'permission';
  return 'unspecified';
}

export async function openai(path: 'responses' | 'responses/input_tokens', payload: unknown, env: Pick<Env, 'ORIGIN'>, requestID: string, deadline=Date.now()+35_000) {
  const controller = new AbortController();
  let result: Response;
  try { result = await env.ORIGIN.jurisdiction('us').getByName(ORIGIN_NAME).fetch('http://origin/v1/' + path, {
    method: 'POST', headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify(payload), signal: AbortSignal.any([AbortSignal.timeout(Math.max(1, deadline-Date.now())), controller.signal])
  }); } catch (error) {
    if (Date.now()>=deadline || error instanceof Error && ['AbortError','TimeoutError'].includes(error.name)) throw new HTTPError(504,'model_timeout');
    throw new HTTPError(503,'model_unavailable');
  }
  return readProviderResult(result, path, requestID, controller);
}

export async function readProviderResult(result: Response, path: string, requestID: string, controller = new AbortController()) {
  if (!result.ok) {
    let errorType = 'unavailable', errorReason = 'unspecified', creditExhausted = false, errorCode: string | undefined;
    const timeout = setTimeout(() => controller.abort(), 1000);
    try {
      const error = object(parseJSON(await boundedBody(result, 4096)).error);
      errorType = typeof error.type === 'string' && errorTypes.has(error.type) ? error.type : 'unknown';
      errorReason = reason(error.message);
      errorCode = typeof error.code === 'string' && errorCodes.has(error.code) ? error.code : undefined;
      if (errorCode === 'unsupported_country_region_territory') errorReason = 'region';
      creditExhausted = ['insufficient_quota', 'credit_balance_exhausted'].includes(String(error.code));
    } catch { /* Oversized, malformed or slow errors must not mask the upstream status. */ }
    finally {
      clearTimeout(timeout);
      await result.body?.cancel().catch(() => {});
    }
    const id = result.headers.get('x-request-id');
    const ray = result.headers.get('cf-ray');
    console.log(JSON.stringify({ event: 'vision_provider_rejected', provider: 'openai', requestID, stage: path,
      providerStatus: result.status, providerErrorType: errorType, providerReason: creditExhausted ? 'billing' : errorReason,
      ...(errorCode ? {providerErrorCode:errorCode} : {}),
      ...(ray && /^[a-f0-9]{16,32}-[A-Z]{3}$/.test(ray) ? {providerRay:ray} : {}),
      ...(id && /^req_[A-Za-z0-9_-]{1,100}$/.test(id) ? {providerRequestID:id} : {}) }));
    if (result.status===504) throw new HTTPError(504,'model_timeout');
    throw new HTTPError(503, errorReason === 'region' ? 'provider_region_unavailable'
      : creditExhausted || result.status === 402 || errorReason === 'billing' ? 'provider_credit_unavailable'
      : [401,403].includes(result.status) ? 'provider_access_unavailable' : 'model_unavailable');
  }
  return parseJSON(await boundedBody(result, 200_000));
}

export function recognitionPayload(imageURL: string, locale: string) {
  return { model: MODEL, input: [{ role: 'user', content: [
    { type: 'input_image', image_url: imageURL, detail: 'high' },
    { type: 'input_text', text: prompt(locale) }
  ] }], text: { format: { type: 'json_schema', name: 'bottles', strict: true, schema: SCHEMA } } };
}

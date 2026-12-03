import { verifyAttestation } from 'node-app-attest';
import { X509Certificate } from 'node:crypto';
import cbor from 'cbor';
import { HTTPError, boundedBody, challengeFor, checkChallenge, jpeg, keyID, object, parseJSON, recognition, sha256, signingPayload, text } from './protocol';
import { recognitionLocale } from './recognition-schema';
import { MODEL, type Settings } from './control';
import { admin } from './admin';
import { openai, recognitionPayload } from './provider';
import { MAX_INPUT_TOKENS, MAX_OUTPUT_TOKENS } from './model';
export { DeviceAccess } from './access';
export { VisionBudget } from './budget';
export { VisionControl } from './control';
export { VisionOrigin } from './origin';

function reply(value: unknown, status = 200): Response {
  return Response.json(value, { status, headers: { 'Cache-Control': 'no-store', 'X-Content-Type-Options': 'nosniff', ...(status === 429 ? { 'Retry-After': '3600' } : {}) } });
}
export default {
  async fetch(request, env, ctx): Promise<Response> {
    const url = new URL(request.url), path = url.pathname;
    if (url.hostname === 'admin.menulet.app') return admin(request, env);
    if (url.hostname !== 'api.menulet.app') return reply({ error: 'not_found' }, 404);
    if (path === '/health' && request.method === 'GET') return reply({ status: 'ok', service: 'menulet-vision', protocol: 1 });
    const requestID = crypto.randomUUID(), started=Date.now();
    let budget: ReturnType<Env['BUDGETS']['getByName']> | null=null;
    let device: ReturnType<Env['DEVICES']['getByName']> | null=null;
    let settings: Settings | null=null, authenticated=false, reserved=false;
    let chargedUsage: {input:number;output:number}|null=null;
    let stage = 'validation', stageStarted = started;
    const timings: Record<string, number> = {};
    const advance = (next: string) => { const now = Date.now(); timings[stage] = now-stageStarted; stage = next; stageStarted = now; };
    try {
      if (!['/v1/attest/challenge', '/v1/attest/register', '/v1/recognize'].includes(path)) return reply({ error: 'not_found' }, 404);
      if (request.method !== 'POST') throw new HTTPError(405, 'method_not_allowed');
      if (request.headers.get('Content-Type')?.split(';')[0] !== 'application/json') throw new HTTPError(415, 'unsupported_media_type');
      const ip = request.headers.get('CF-Connecting-IP') ?? 'local';
      if (!(await env.IP_LIMIT.limit({ key: sha256(ip) })).success) throw new HTTPError(429, 'rate_limit');
      if (path === '/v1/recognize' && (!request.headers.get('X-App-Attest-Key-Id') || !request.headers.get('X-App-Attest-Assertion'))) throw new HTTPError(401, 'unauthorized');
      advance('upload');
      const raw = await boundedBody(request, path === '/v1/recognize' ? 4_500_000 : 64_000);
      advance('authorization');
      const body = parseJSON(raw);
      if (path === '/v1/attest/challenge') return reply({ challenge: challengeFor(keyID(body.keyID), env.CHALLENGE_SECRET) });
      if (path === '/v1/attest/register') {
        const id = keyID(body.keyID), challenge = text(body.challenge, 2000), attestation = text(body.attestation, 60_000);
        checkChallenge(challenge, id, env.CHALLENGE_SECRET);
        let publicKey: unknown;
        try {
          // The library checks the Apple chain and nonce; also reject certificates outside their validity window.
          const decoded: unknown = cbor.decodeFirstSync(Buffer.from(attestation, 'base64'));
          const certificates = object(object(decoded).attStmt).x5c;
          if (!Array.isArray(certificates) || certificates.length !== 2) throw new Error('certificates');
          for (const certificate of certificates) {
            if (!Buffer.isBuffer(certificate)) throw new Error('certificate');
            const cert = new X509Certificate(certificate);
            if (Date.parse(cert.validFrom) > Date.now() || Date.parse(cert.validTo) <= Date.now()) throw new Error('expired_certificate');
          }
          const result = verifyAttestation({ attestation: Buffer.from(attestation, 'base64'), challenge, keyId: id,
            teamIdentifier: env.APPLE_TEAM_ID, bundleIdentifier: env.APPLE_BUNDLE_ID, allowDevelopmentEnvironment: false });
          publicKey = result.publicKey;
          if (result.environment !== 'production' || typeof publicKey !== 'string') throw new Error('attestation');
        } catch { throw new HTTPError(401, 'invalid_attestation'); }
        if (!await env.DEVICES.getByName(sha256(id)).register(publicKey as string)) throw new HTTPError(409, 'key_conflict');
        return reply({ registered: true });
      }
      const image = jpeg(body.image);
      const locale = recognitionLocale(body.locale);
      settings=(await env.CONTROL.getByName('menulet').state()).settings;
      {
        const id = keyID(request.headers.get('X-App-Attest-Key-Id'));
        const assertion = text(request.headers.get('X-App-Attest-Assertion'), 4000);
        const candidate = env.DEVICES.getByName(sha256(id));
        const auth = await candidate.authorize(assertion, signingPayload(raw), settings.deviceDailyLimit, requestID);
        if (auth.status !== 200) throw new HTTPError(auth.status, auth.code);
        device=candidate;
        authenticated=true;
      }
      budget = env.BUDGETS.getByName(new Date().toISOString().slice(0, 7));
      if (!settings.enabled) throw new HTTPError(503,'cloud_disabled');
      const payload = recognitionPayload('data:image/jpeg;base64,' + image, locale);
      const providerDeadline=Date.now()+35_000;
      advance('token_count');
      console.log(JSON.stringify({event:'vision_input_ready',requestID,elapsedMs:Date.now()-started,timings,imageBase64Chars:image.length,locale}));
      // Count the same image, prompt and output schema before reserving a generation.
      const count = await openai('responses/input_tokens', payload, env, requestID, providerDeadline);
      if (!Number.isSafeInteger(count.input_tokens) || Number(count.input_tokens) > MAX_INPUT_TOKENS || Number(count.input_tokens) < 0) throw new HTTPError(413, 'image_too_complex');
      advance('reservation');
      const reservation=await budget.reserve(requestID,settings);
      if (!reservation.ok) throw new HTTPError(reservation.code==='cloud_disabled'?503:429, reservation.code);
      reserved=true;
      advance('generation');
      const result = await openai('responses', { ...payload, reasoning: { effort: 'low' }, max_output_tokens: MAX_OUTPUT_TOKENS,
        prompt_cache_options: { ttl: '30m' }, store: false }, env, requestID, providerDeadline);
      advance('validation_result');
      const usage = object(result.usage);
      if (Number.isSafeInteger(usage.input_tokens) && Number.isSafeInteger(usage.output_tokens) && Number(usage.input_tokens)>=0 && Number(usage.output_tokens)>=0) chargedUsage={input:Number(usage.input_tokens),output:Number(usage.output_tokens)};
      if (result.status !== 'completed' || !Array.isArray(result.output)) throw new HTTPError(502, 'incomplete_result');
      const content = result.output.map(object).filter(b => b.type === 'message').flatMap(b => Array.isArray(b.content) ? b.content.map(object) : []);
      if (content.some(b => b.type === 'refusal')) throw new HTTPError(502, 'invalid_model_result');
      const output = content.filter(b => b.type === 'output_text');
      let answer;
      try {
        if (output.length !== 1) throw new Error('unexpected_output');
        answer = recognition(JSON.parse(text(output[0].text, 100_000)));
      } catch { throw new HTTPError(502, 'invalid_model_result'); }
      advance('settlement');
      await budget.finish(requestID,true,'ok',Date.now()-started,chargedUsage);
      reserved=false;
      try { await device?.finish(requestID, answer.bottles.length>0); }
      catch { console.log(JSON.stringify({event:'vision_quota_settlement_failed',requestID})); }
      timings[stage] = Date.now()-stageStarted;
      console.log(JSON.stringify({ event: 'vision_completed', requestID, model: MODEL, inputTokens: usage.input_tokens, outputTokens: usage.output_tokens,
        elapsedMs:Date.now()-started,timings,bottleCount:answer.bottles.length,reviewCount:answer.bottles.filter(b=>b.needsReview).length,hasNote:answer.note.length>0 }));
      return reply({ ...answer, locale });
    } catch (error) {
      timings[stage] = Date.now()-stageStarted;
      const status = error instanceof HTTPError ? error.status : 503;
      const code = error instanceof HTTPError ? error.code : 'service_unavailable';
      try { await device?.finish(requestID,false); } catch { /* The single pending slot expires after 90 seconds. */ }
      try {
        if (budget && reserved) await budget.finish(requestID,false,code,Date.now()-started,chargedUsage);
        else if(budget && authenticated && settings) await budget.rejected(code,settings);
      } catch { /* An unconfirmed settlement retains its reservation; alarms recover it. */ }
      console.log(JSON.stringify({ event: 'vision_rejected', requestID, status, code, stage, elapsedMs:Date.now()-started,timings }));
      return reply({ error: code, requestID }, status);
    }
  },
  async scheduled(_event,env,ctx) { ctx.waitUntil(env.CONTROL.getByName('menulet').checkProvider()); }
} satisfies ExportedHandler<Env>;

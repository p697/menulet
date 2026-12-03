import { env } from 'cloudflare:test';
import { beforeEach, afterEach, describe, expect, it, vi } from 'vitest';
import { mockOrigin } from './origin-mock';
import { openai, readProviderResult } from '../src/provider';

beforeEach(mockOrigin);
afterEach(() => { vi.restoreAllMocks(); vi.unstubAllGlobals(); });

describe('provider failure diagnostics', () => {
  it.each(['insufficient_quota','credit_balance_exhausted'])('classifies 429 billing exhaustion (%s) without logging raw errors', async code => {
    const log=vi.spyOn(console,'log').mockImplementation(()=>{});
    vi.stubGlobal('fetch',vi.fn(async()=>Response.json({error:{type:'insufficient_quota',code,message:'private input'}},{status:429})));
    await expect(openai('responses',{},env,'request')).rejects.toMatchObject({code:'provider_credit_unavailable'});
    expect(JSON.parse(log.mock.calls[0][0]).providerReason).toBe('billing');
    expect(JSON.stringify(log.mock.calls)).not.toContain('private input');
  });

  it.each([
    [400, 'invalid_request_error', 'Invalid image data: private-photo', 'image'],
    [401, 'authentication_error', 'Invalid x-api-key: secret-key', 'authentication'],
    [403, 'permission_error', 'Requests from this region are not supported', 'region'],
    [400, 'invalid_request_error', 'Your credit balance is too low', 'billing'],
    [400, 'invalid_request_error', 'Invalid output_config schema', 'request_configuration'],
    [429, 'rate_limit_error', 'private customer detail', 'unspecified'],
    [500, 'api_error', 'Overloaded', 'unspecified'],
  ])('records safe diagnostics for status %i and %s', async (status, type, message, category) => {
    const log = vi.spyOn(console, 'log').mockImplementation(() => {});
    const network = vi.fn(async () => Response.json({ error: { type, message } }, {
      status, headers: { 'x-request-id': 'req_123abc' }
    }));
    vi.stubGlobal('fetch', network);
    await expect(openai('responses/input_tokens', { privatePhoto: 'do-not-log' }, env, 'our-request')).rejects.toMatchObject({
      status: 503, code: category === 'region' ? 'provider_region_unavailable' : category === 'billing' ? 'provider_credit_unavailable'
        : [401,403].includes(status) ? 'provider_access_unavailable' : 'model_unavailable'
    });
    expect(network).toHaveBeenCalledTimes(1);
    expect(log).toHaveBeenCalledExactlyOnceWith(JSON.stringify({ event: 'vision_provider_rejected',
      provider: 'openai', requestID: 'our-request', stage: 'responses/input_tokens', providerStatus: status,
      providerErrorType: type, providerReason: category, providerRequestID: 'req_123abc' }));
  });

  it.each(['not-json', JSON.stringify({error:{type:'private detail',message:'private detail'}}), 'x'.repeat(4097)])(
    'keeps unknown and malformed error content out of logs', async body => {
      const log = vi.spyOn(console, 'log').mockImplementation(() => {});
      vi.stubGlobal('fetch', vi.fn(async () => new Response(body, {status:400, headers:{'x-request-id':'secret-key'}})));
      await expect(openai('responses', {}, env, 'our-request')).rejects.toMatchObject({status:503});
      const diagnostic = JSON.parse(log.mock.calls[0][0]);
      expect(diagnostic.providerStatus).toBe(400);
      expect(diagnostic.providerReason).toBe('unspecified');
      expect(diagnostic.providerRequestID).toBeUndefined();
      expect(JSON.stringify(diagnostic)).not.toContain('private detail');
      expect(JSON.stringify(diagnostic)).not.toContain('secret-key');
    });

  it('cancels oversized responses and preserves the provider failure', async () => {
    const cancel = vi.fn();
    vi.spyOn(console, 'log').mockImplementation(() => {});
    const body = new ReadableStream({pull(controller) { controller.enqueue(new Uint8Array(4097)); }, cancel});
    await expect(readProviderResult(new Response(body, {status:403}), 'responses', 'our-request')).rejects.toMatchObject({status:503,code:'provider_access_unavailable'});
    expect(cancel).toHaveBeenCalledOnce();
  });

  it('returns successful payloads without diagnostic logs or extra calls', async () => {
    const log = vi.spyOn(console, 'log').mockImplementation(() => {});
    const network = vi.fn(async () => Response.json({input_tokens:123}));
    vi.stubGlobal('fetch', network);
    expect(await openai('responses/input_tokens', {}, env, 'our-request')).toEqual({input_tokens:123});
    expect(network).toHaveBeenCalledOnce();
    expect(log).not.toHaveBeenCalled();
  });

  it('stops reading a stalled error body after one second', async () => {
    vi.spyOn(console, 'log').mockImplementation(() => {});
    let aborted = false;
    const abort = new AbortController();
    const body = new ReadableStream({ start(controller) {
      abort.signal.addEventListener('abort', () => { aborted = true; controller.error(new Error('aborted')); });
    } });
    await expect(readProviderResult(new Response(body, {status:403}), 'responses', 'our-request', abort)).rejects.toMatchObject({status:503});
    expect(aborted).toBe(true);
  });

});

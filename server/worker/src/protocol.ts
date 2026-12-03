import { MODEL } from './model';
import { createHash, createHmac, timingSafeEqual } from 'node:crypto';

export class HTTPError extends Error {
  constructor(public status: number, public code: string) { super(code); }
}
export function object(value: unknown): Record<string, unknown> {
  if (!value || typeof value !== 'object' || Array.isArray(value)) throw new HTTPError(400, 'invalid_request');
  return value as Record<string, unknown>;
}
export function text(value: unknown, max: number): string {
  if (typeof value !== 'string' || value.length > max) throw new HTTPError(400, 'invalid_request');
  return value;
}
export function keyID(value: unknown): string {
  const key = text(value, 64);
  if (!/^[A-Za-z0-9+/]{43}=$/.test(key)) throw new HTTPError(400, 'invalid_key');
  return key;
}
export const sha256 = (value: string | Uint8Array) => createHash('sha256').update(value).digest('hex');
export const signingPayload = (body: Uint8Array) => `POST\n/v1/recognize\n${sha256(body)}`;
export function equalSecret(a: string, b: string): boolean {
  const left = Buffer.from(a), right = Buffer.from(b);
  return left.length === right.length && timingSafeEqual(left, right);
}
export function challengeFor(id: string, secret: string, now = Date.now()): string {
  const content = Buffer.from(JSON.stringify({ key: id, expires: now + 300_000, nonce: crypto.randomUUID() })).toString('base64url');
  return content + '.' + createHmac('sha256', secret).update(content).digest('base64url');
}
export function checkChallenge(challenge: string, id: string, secret: string, now = Date.now()): void {
  const [content, signature, extra] = challenge.split('.');
  if (!content || !signature || extra || !equalSecret(signature, createHmac('sha256', secret).update(content).digest('base64url'))) throw new HTTPError(401, 'invalid_challenge');
  const data = object(JSON.parse(Buffer.from(content, 'base64url').toString()));
  if (data.key !== id || typeof data.expires !== 'number' || data.expires <= now || data.expires > now + 300_000) throw new HTTPError(401, 'invalid_challenge');
}
export async function boundedBody(message: Request | Response, max: number): Promise<Uint8Array> {
  if (Number(message.headers.get('Content-Length')) > max) throw new HTTPError(413, 'image_too_large');
  const reader = message.body?.getReader();
  if (!reader) throw new HTTPError(400, 'empty_body');
  const chunks: Uint8Array[] = []; let count = 0;
  try {
    while (true) {
      const { done, value } = await reader.read(); if (done) break;
      count += value.byteLength;
      if (count > max) { await reader.cancel(); throw new HTTPError(413, 'image_too_large'); }
      chunks.push(value);
    }
  } finally { reader.releaseLock(); }
  const result = new Uint8Array(count); let offset = 0;
  for (const chunk of chunks) { result.set(chunk, offset); offset += chunk.byteLength; }
  return result;
}
export function parseJSON(bytes: Uint8Array): Record<string, unknown> {
  try { return object(JSON.parse(new TextDecoder().decode(bytes))); }
  catch { throw new HTTPError(400, 'invalid_json'); }
}
export function jpeg(value: unknown): string {
  const encoded = text(value, 4_400_000);
  if (!encoded || encoded.length % 4 !== 0 || !/^[A-Za-z0-9+/]+={0,2}$/.test(encoded)) throw new HTTPError(400, 'invalid_image');
  const bytes = Buffer.from(encoded, 'base64');
  if (bytes.length > 3_300_000 || bytes.length < 10 || bytes[0] !== 255 || bytes[1] !== 216 || bytes[2] !== 255) throw new HTTPError(400, 'invalid_image');
  return encoded;
}
export function recognition(value: unknown) {
  const result = object(value);
  if (!Array.isArray(result.bottles) || result.bottles.length > 30) throw new HTTPError(502, 'invalid_model_result');
  return {
    bottles: result.bottles.map(value => {
      const b = object(value);
      if (typeof b.needsReview !== 'boolean') throw new HTTPError(502, 'invalid_model_result');
      return { displayName: text(b.displayName, 1000), brand: text(b.brand, 1000), product: text(b.product, 1000), category: text(b.category, 1000), labelText: text(b.labelText, 1000), needsReview: b.needsReview };
    }), note: text(result.note, 2000), model: MODEL
  };
}

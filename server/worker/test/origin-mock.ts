import { env, runInDurableObject } from 'cloudflare:test';
import { ORIGIN_NAME } from '../src/origin';
import { vi } from 'vitest';

// Replace only the VM transport. Authentication, limits, parsing and settlement stay real.
export async function mockOrigin() {
  // workerd has no geographic scheduling; preserve the real RPC boundary.
  vi.spyOn(env.ORIGIN, 'jurisdiction').mockReturnValue(env.ORIGIN);
  const stub = env.ORIGIN.getByName(ORIGIN_NAME);
  await runInDurableObject(stub, instance => {
    instance.fetch = async request => fetch('https://api.openai.com' + new URL(request.url).pathname, {
      method: request.method, headers: {'Content-Type': 'application/json'}, body: await request.text(), signal: request.signal
    });
  });
}

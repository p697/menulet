import { defineConfig } from 'vitest/config';
import { cloudflareTest } from '@cloudflare/vitest-plugin';
export default defineConfig({
  plugins: [cloudflareTest({ wrangler: { configPath: './wrangler.jsonc' }, miniflare: {
    bindings: { OPENAI_API_KEY: 'unit-test-key', CHALLENGE_SECRET: 'unit-test-challenge-secret-32-characters', ACCESS_AUD: 'a'.repeat(64) }
  } })],
  test: { include: ['test/**/*.test.ts'] }
});

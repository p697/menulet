import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import test from 'node:test';
import { runInNewContext } from 'node:vm';

const source = await readFile(new URL('../public/analytics.js', import.meta.url), 'utf8');
function visit({ hostname = 'menulet.app', navigator = {}, storage = new Map() } = {}) {
  const document = new EventTarget();
  document.visibilityState = 'hidden';
  document.documentElement = { lang: 'ja' };
  const requests = [];
  runInNewContext(source.replace('__MENUlet_PROJECT_TOKEN__', 'phc_test'), {
    crypto, navigator, document, location: { hostname, pathname: '/r/negroni', search: '?private=text' },
    sessionStorage: { getItem: key => storage.get(key), setItem: (key, value) => storage.set(key, value) },
    fetch: async (_url, init) => requests.push(JSON.parse(init.body))
  });
  assert.equal(requests.length, 0);
  document.visibilityState = 'visible';
  document.dispatchEvent(new Event('visibilitychange'));
  document.dispatchEvent(new Event('visibilitychange'));
  return requests;
}

test('counts a visible recipe once and retains only the tab ID between views', () => {
  const storage = new Map();
  const events = visit({ storage });
  assert.equal(events.length, 1);
  const { event, properties } = events[0];
  assert.equal(event, 'page_viewed');
  assert.deepEqual(properties, {
    distinct_id: visit({ storage })[0].properties.distinct_id, platform: 'web', page: 'recipe',
    language: 'ja', $process_person_profile: false, $geoip_disable: true
  });
});

test('privacy signals and preview hosts suppress capture', () => {
  for (const config of [{ hostname: 'localhost' }, { navigator: { doNotTrack: '1' } },
    { navigator: { globalPrivacyControl: true } }]) assert.equal(visit(config).length, 0);
});

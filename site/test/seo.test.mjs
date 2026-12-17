import test from 'node:test';
import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import worker from '../src/worker.mjs';
import { locales, localizedHref } from '../src/locales.mjs';
import { localized } from '../src/localized.mjs';
const env = { ASSETS: { fetch: async request => new Response(await readFile(new URL('../dist' + new URL(request.url).pathname, import.meta.url))) } };
const get = (path, options, assets = env) => worker.fetch(new Request('https://menulet.app' + path, options), assets);

test('dictionary failure is retryable and never produces an English page under a foreign canonical', async () => {
  const response = await get('/?lang=ja', undefined, { ASSETS: { fetch: async () => new Response('', { status: 503 }) } });
  assert.equal(response.status, 503);
  assert.equal(response.headers.get('Cache-Control'), 'no-store');
  assert.equal(response.headers.get('Retry-After'), '60');
  assert.equal((await get('/?lang=ja')).status, 200);
});

test('canonical and reciprocal hreflang links describe the same content in all 19 languages', async () => {
  for (const page of ['/', '/r/margarita', '/support']) {
    for (const {id:lang} of locales) {
      const path = localizedHref(page, lang);
      const response = await get(path);
      assert.equal(response.status, 200, path);
      assert.equal(response.headers.get('Content-Language'), lang);
      const html = await response.text();
      assert.ok(!html.includes('undefined'), path);
      assert.ok(html.includes(`<link rel="canonical" href="https://menulet.app${path}">`), path);
      const alternates = [...html.matchAll(/<link rel="alternate" hreflang="([^"]+)" href="([^"]+)">/g)];
      assert.equal(alternates.length, 20, path);
      for (const {id} of locales) assert.ok(alternates.some(([,l,url]) => l === id && url === 'https://menulet.app' + localizedHref(page, id)), path + ' ↔ ' + id);
      assert.ok(alternates.some(([,l,url]) => l === 'x-default' && url === 'https://menulet.app' + page));
      assert.equal((html.match(/<h1(?:\s[^>]*)?>/g) ?? []).length, 1);
      assert.match((html.match(/<script[^>]*>/g) ?? []).join(''), /^<script src="\/assets\/lang\.js\?v=[a-f0-9]{8}"><script defer src="\/assets\/motion\.js\?v=[a-f0-9]{8}"><script defer src="\/assets\/analytics\.js">$/, 'All core content and language links are server rendered');
      assert.equal(html.includes('dir="rtl"><head>'), lang === 'ar');
      if (page === '/' && localized[lang]) {
        assert.ok(html.includes(localized[lang].intro));
        for (const key of ['cabinet','menu','mixing','create','journal']) assert.ok(html.includes(localized[lang][key][2]));
      }
    }
  }
});

test('aliases normalize once, existing language URLs stay stable, and browser language does not redirect', async () => {
  for (const [input, target] of [
    ['/?lang=en-US','/'], ['/?lang=fr-FR','/?lang=fr'],
    ['/r/margarita?lang=es-419','/r/margarita?lang=es-MX'],
    ['/?lang=pt-pt','/?lang=pt-PT'], ['/?lang=unsupported','/']
  ]) {
    const response = await get(input);
    assert.equal(response.status, 308);
    assert.equal(response.headers.get('Location'), 'https://menulet.app' + target);
    assert.equal((await get(target)).status, 200);
  }
  const root = await get('/', { headers: { 'Accept-Language': 'ja' } });
  assert.equal(root.status, 200);
  assert.equal(root.headers.get('Content-Language'), 'en');
  const chinese = await get('/r/margarita?lang=zh-Hans');
  assert.equal(chinese.status, 200);
});

test('policy language and error pages cannot create misleading localized index entries', async () => {
  for (const page of ['/privacy','/terms']) {
    assert.equal((await get(page + '?lang=ja')).headers.get('Location'), 'https://menulet.app' + page);
    assert.equal((await get(page + '?lang=zh-Hant')).headers.get('Location'), 'https://menulet.app' + page + '?lang=zh-Hans');
    const html = await (await get(page)).text();
    assert.equal((html.match(/<link rel="alternate"/g) ?? []).length, 3);
    assert.ok(!html.includes('hreflang="ja"'));
  }
  for (const path of ['/unknown?lang=ar','/sitemaps/unknown.xml']) {
    const response = await get(path);
    assert.equal(response.status,404);
    const html=await response.text();
    assert.ok(html.includes('name="robots" content="noindex"'));
    assert.ok(!html.includes('rel="canonical"'));
    assert.ok(!html.includes('rel="alternate"'));
  }
});

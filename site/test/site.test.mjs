import test from 'node:test';
import assert from 'node:assert/strict';
import { readFile, readdir } from 'node:fs/promises';
import worker, { association, assetLinks } from '../src/worker.mjs';
import { recipes, recipeByID, drinks, escape, amount, recipePage, garnishNames } from '../src/pages.mjs';
import sources from '../showcase-sources.json' with { type: 'json' };
import { showcaseFiles } from '../src/showcase.mjs';
import { locales, localizedHref } from '../src/locales.mjs';
const request = (path, method = 'GET') => new Request('https://menulet.app' + path, { method });
const env = { ASSETS: { fetch: async input => new Response(await readFile(new URL('../dist' + new URL(input.url).pathname, import.meta.url))) } };
const fetchPage = (path, method) => worker.fetch(request(path, method), env);
test('every App recipe ID has a page in all 19 languages, including alternative versions', async () => {
  const dir = new URL('../../Kit/Sources/Catalog/Resources/', import.meta.url);
  const source = (await Promise.all((await readdir(dir)).filter(f => /^recipes.*\.json$/.test(f)).map(async f => JSON.parse(await readFile(new URL(f, dir), 'utf8'))))).flat();
  assert.deepEqual([...recipeByID.keys()].sort(), source.map(r => r.id).sort());
  assert.equal(drinks.length, new Set(source.map(r => r.cocktailID ?? r.id)).size);
  const dictionaries = Object.fromEntries(await Promise.all(locales.filter(l => !['en','zh-Hans'].includes(l.id)).map(async l => [l.id, JSON.parse(await readFile(new URL('../dist/assets/catalog/' + l.id + '.json', import.meta.url)))])));
  for (const recipe of recipes) for (const {id:lang} of locales) {
    const response = await fetchPage(localizedHref('/r/' + recipe.id, lang));
    assert.equal(response.status, 200, recipe.id);
    const html = await response.text();
    assert.ok(html.includes(`<html lang="${lang}"`));
    assert.ok(html.includes(`<h1>${escape(lang === 'en' ? recipe.nameEn : lang === 'zh-Hans' ? recipe.name : dictionaries[lang][recipe.name])}</h1>`), recipe.id);
    assert.ok(!html.includes('undefined'), recipe.id);
    assert.match((html.match(/<script[^>]*>/g) ?? []).join(''), /^<script src="\/assets\/lang\.js\?v=[a-f0-9]{8}"><script defer src="\/assets\/motion\.js\?v=[a-f0-9]{8}"><script defer src="\/assets\/analytics\.js">$/, recipe.id);
    assert.ok(!html.includes('apple-itunes-app'), 'Do not invent an App Store ID');
    assert.ok(!html.includes('apps.apple.com'), 'Recipe pages link to TestFlight and Google Play, not an invented App Store page');
    assert.ok(html.includes('https://testflight.apple.com/join/C57sk5zc'), recipe.id);
    assert.ok(html.includes('https://play.google.com/store/apps/details?id=com.ziweiliu.xiaojiudan'), recipe.id);
  }
});
test('AASA has the exact app identity and recipe-only scope, with no redirect', async () => {
  assert.deepEqual(association.applinks.details, [{ appID: 'C8TM82D73W.com.ziweiliu.xiaojiudan', paths: ['/r/*'] }]);
  for (const path of ['/.well-known/apple-app-site-association', '/apple-app-site-association']) {
    const response = await fetchPage(path);
    assert.equal(response.status, 200);
    assert.equal(response.headers.get('Location'), null);
    assert.match(response.headers.get('Content-Type'), /^application\/json/);
    assert.deepEqual(await response.json(), association);
  }
});
test('Digital Asset Links verify only the Play-signed Android app, with no redirect', async () => {
  assert.deepEqual(assetLinks, [{ relation: ['delegate_permission/common.handle_all_urls'], target: { namespace: 'android_app', package_name: 'com.ziweiliu.xiaojiudan', sha256_cert_fingerprints: ['36:CD:FB:06:30:CD:F8:27:14:75:AA:96:DF:10:98:AD:7A:49:15:F4:5A:20:AD:FD:17:8F:62:C2:33:05:58:7F'] } }]);
  const response = await fetchPage('/.well-known/assetlinks.json');
  assert.equal(response.status, 200);
  assert.equal(response.headers.get('Location'), null);
  assert.match(response.headers.get('Content-Type'), /^application\/json/);
  assert.deepEqual(await response.json(), assetLinks);
  for (const path of ['/assetlinks.json', '/.well-known/assetlinks.json/']) assert.equal((await fetchPage(path)).status, 404, path);
  const manifest = await readFile(new URL('../../android/app/src/main/AndroidManifest.xml', import.meta.url), 'utf8');
  assert.match(manifest, /android:autoVerify="true"[\s\S]*?android:scheme="https" android:host="menulet.app" android:pathPrefix="\/r\/"/);
});
test('unknown, encoded and injected recipe paths never reflect data or serve another route', async () => {
  for (const path of ['/r/missing', '/r/negroni/', '/r/%6eegroni', '/r/negroni%2Fprivate', '/r/%3Cscript%3E', '/admin', '/v1/recognize', '/assets/../private', '/.env']) {
    const response = await fetchPage(path);
    assert.equal(response.status, 404, path);
    assert.equal(response.headers.get('Cache-Control'), 'no-store');
    assert.match(await response.text(), /name="robots" content="noindex"/);
  }
  const html = await (await fetchPage('/?lang=%22%3E%3Cscript%3Eevil')).text();
  assert.ok(!html.includes('evil'));
});
test('read-only methods, HEAD semantics and security headers apply to public responses', async () => {
  for (const path of ['/', '/privacy', '/terms', '/support', '/r/negroni', '/.well-known/apple-app-site-association', '/.well-known/assetlinks.json', '/sitemap.xml', '/robots.txt', '/not-found']) {
    const get = await fetchPage(path);
    const head = await fetchPage(path, 'HEAD');
    assert.equal(head.status, get.status);
    assert.equal(await head.text(), '');
    assert.equal(head.headers.get('Content-Type'), get.headers.get('Content-Type'));
    assert.equal(get.headers.get('X-Content-Type-Options'), 'nosniff');
    assert.equal(get.headers.get('Referrer-Policy'), 'no-referrer');
    assert.match(get.headers.get('Content-Security-Policy'), /default-src 'none'/);
  }
  for (const method of ['POST', 'DELETE', 'PUT', 'OPTIONS']) {
    const response = await fetchPage('/privacy', method);
    assert.equal(response.status, 405);
    assert.equal(response.headers.get('Allow'), 'GET, HEAD');
  }
});
test('escaping covers content, attributes, and untrusted source URLs', () => {
  assert.equal(escape('<a href="a&b">\'x\'</a>'), '&lt;a href=&quot;a&amp;b&quot;&gt;&#39;x&#39;&lt;/a&gt;');
  const recipe = { ...recipeByID.get('negroni'), nameEn: '<script>alert(1)</script>', tagline: '<img onerror="alert(1)">', sourceURL: 'javascript:alert(1)' };
  const html = recipePage(recipe, 'en');
  assert.ok(!html.includes('<script>'));
  assert.ok(!html.includes('<img onerror'));
  assert.ok(!html.includes('javascript:'));
  assert.ok(html.includes('&lt;script&gt;'));
});
test('assets are allowlisted, query parameters are stripped and security headers are retained', async () => {
  let received;
  const response = await worker.fetch(request('/assets/style.css?private=token'), { ASSETS: { fetch: async input => { received = input; return new Response('body{}', { headers: { 'Content-Type': 'text/css' } }); } } });
  assert.equal(received.url, 'https://menulet.app/assets/style.css');
  assert.equal(response.headers.get('Content-Type'), 'text/css');
  assert.equal(response.headers.get('X-Content-Type-Options'), 'nosniff');
  assert.equal(await response.text(), 'body{}');
  assert.equal((await fetchPage('/assets/secret.txt')).status, 404);
});
test('privacy distinguishes local storage, optional processors and retained security records', async () => {
  const page = await (await fetchPage('/privacy')).text();
  for (const text of ['private Apple iCloud', 'third-party cloud AI service', 'Response storage for later retrieval is disabled', 'Cloudflare', 'App Attest', 'does not automatically expire', 'not a guaranteed 48-hour', 'does not itself delete', 'Gmail', 'hello@menulet.app']) assert.ok(page.includes(text), text);
  assert.ok(!page.includes('No data is collected'));
  const support = await (await fetchPage('/support')).text();
  assert.ok(support.includes('one-time non-consumable purchase'));
  assert.ok(page.includes('StoreKit'));
  assert.ok(page.includes('do not run a separate purchase-account'));
  for (const text of ['Android app', 'ML Kit', 'runs on your device', 'not sent to us, a cloud recognition service, or Google', 'does not use our cloud recognition service or App Attest', 'Google Play Billing', 'purchase token', 'Android backup', 'not real-time sync', '25 MB', 'android-data-disclosure', 'PostHog', 'Last updated December 3, 2026']) assert.ok(page.includes(text), text);
  const zh = await (await fetchPage('/privacy?lang=zh-Hans')).text();
  for (const text of ['Android App', 'ML Kit', '不会发送给我们、云端识别服务或 Google', 'Google Play 结算服务', '不是实时同步', '25 MB', 'App Attest', 'PostHog', '更新于 2026 年 12 月 3 日']) assert.ok(zh.includes(text), text);
  for (const lang of ['', '?lang=zh-Hans']) assert.ok(!(await (await fetchPage('/support' + lang)).text()).includes('iPhone or iPad model') );
  for (const lang of ['', '?lang=zh-Hans']) {
    const terms = await (await fetchPage('/terms' + lang)).text();
    assert.ok(terms.includes('US$9.99'));
    assert.ok(terms.includes('reportaproblem.apple.com'));
    assert.ok(terms.includes('stdeula'));
    assert.ok(terms.includes('play.google.com/about/play-terms'));
    assert.ok(!terms.includes('undefined'));
  }
});
test('volume is converted as US fluid ounces with exact metric quantities retained', () => {
  assert.match(amount({ value: 30, unit: 'ml' }, 'en'), /30 ml .*1.01 US fl oz/);
  assert.match(amount({ value: 120, unit: 'topUp' }, 'en'), /120 ml .*4.06 US fl oz.*to top up/);
  assert.equal(amount({ value: 2, unit: 'dash' }, 'en'), '2 dashes');
  assert.equal(amount({ value: 3, unit: 'leaf' }, 'en'), '3 leaves');
  for (const r of recipes) for (const item of r.items) assert.doesNotThrow(() => amount(item.amount, 'en'));
});
test('garnish labels cover the complete app catalog', () => {
  for (const recipe of recipes) for (const lang of ['en', 'zh-Hans']) assert.doesNotThrow(() => garnishNames(recipe, lang));
});
test('sitemap index covers all 19 languages and every public recipe version', async () => {
  const index = await (await fetchPage('/sitemap.xml')).text();
  assert.equal((index.match(/<sitemap>/g) ?? []).length, locales.length);
  for (const {id:lang} of locales) {
    assert.ok(index.includes(`/sitemaps/${lang}.xml`));
    const xml = await (await fetchPage(`/sitemaps/${lang}.xml`)).text();
    assert.equal((xml.match(/<loc>/g) ?? []).length, recipes.length + (['en','zh-Hans'].includes(lang) ? 5 : 3));
    for (const r of recipes) assert.ok(xml.includes('https://menulet.app' + localizedHref('/r/' + r.id, lang) + '</loc>'));
    assert.ok(!xml.includes('admin.menulet.app'));
  }
});

test('all localized homepage links, native screenshots and static assets stay connected', async () => {
  for (const language of locales) {
    const locale=language.image ?? language.id;
    const query=language.id==='en'?'':'?lang='+language.id;
    const html = await (await fetchPage('/' + query)).text();
    assert.ok(!html.includes('undefined'));
    assert.match((html.match(/<script[^>]*>/g) ?? []).join(''), /^<script src="\/assets\/lang\.js\?v=[a-f0-9]{8}"><script defer src="\/assets\/motion\.js\?v=[a-f0-9]{8}"><script defer src="\/assets\/analytics\.js">$/);
    assert.ok(!html.includes(' style="'), 'Strict CSP forbids inline style attributes');
    assert.ok(!html.includes('apple-itunes-app'), 'Do not invent an App Store ID');
    assert.ok(html.includes('https://testflight.apple.com/join/C57sk5zc'), 'Homepage links to TestFlight public beta');
    assert.ok(html.includes('https://apps.apple.com/app/testflight/id899247664'), 'Homepage 3-step guide links to TestFlight on App Store');
    assert.ok(html.includes('https://play.google.com/store/apps/details?id=com.ziweiliu.xiaojiudan'), 'Homepage links to Google Play release');
    const ids = new Set([...html.matchAll(/\bid="([^"]+)"/g)].map(m => m[1]));
    for (const [, target] of html.matchAll(/href="#([^"]+)"/g)) assert.ok(ids.has(target), target);
    for (const [, path] of html.matchAll(/(?:src|href)="(\/assets\/[^"]+)"/g)) {
      let requested;
      const response = await worker.fetch(request(path), {
        ASSETS: { fetch: async input => {
          requested = new URL(input.url).pathname;
          const bytes = await readFile(new URL('../dist' + requested, import.meta.url));
          return new Response(bytes);
        } }
      });
      assert.equal(response.status, 200, path);
      assert.equal(requested, new URL(path, 'https://menulet.app').pathname);
    }
    const images = [...html.matchAll(/<img\b[^>]+>/g)].map(m => m[0]);
    const showcaseImgs = images.filter(tag => tag.includes('/assets/showcase/'));
    const otherImgs = images.filter(tag => !tag.includes('/assets/showcase/'));
    assert.equal(showcaseImgs.length, 9);
    assert.ok(!showcaseImgs.some(tag => tag.includes('/bar.webp')));
    assert.ok(html.includes('property="og:image" content="https://menulet.app/assets/showcase/bar.webp"'));
    for (const name of ['home','cabinet','menu','mixing','create','journal','ipad']) {
      const file = name + '-' + locale + '.webp';
      const { width, height, bytes } = sources.assets.find(asset => asset.file === file);
      assert.ok(showcaseImgs.some(tag => tag.includes(`${file}?v=${bytes}" width="${width}" height="${height}"`)), file);
    }
    assert.equal(otherImgs.filter(tag => tag.includes('/assets/edition/')).length, 4);
    assert.equal(otherImgs.filter(tag => tag.includes('/assets/qr-invite.svg')).length, 2);
    assert.ok(html.includes(`href="/explore${query}"`));
    assert.ok(html.includes(`data-count="${drinks.length}"`));
    assert.equal((html.match(/<li data-q="/g) ?? []).length, drinks.length);
    assert.ok(html.includes('id="recipe-search"'));
    for (const tag of images) {
      assert.match(tag, /width="\d+"/);
      assert.match(tag, /height="\d+"/);
    }
    for (const tag of showcaseImgs) {
      if (!tag.includes('/coast.webp') && !tag.includes('/dusk.webp')) assert.ok(tag.includes(`-${locale}.webp`), tag);
      assert.ok(tag.includes('loading="lazy"'));
    }
  }
  let total = 0;
  for (const file of showcaseFiles) {
    const data = await readFile(new URL('../public/showcase/' + file, import.meta.url));
    assert.equal(data.toString('ascii', 0, 4), 'RIFF', file);
    assert.equal(data.toString('ascii', 8, 12), 'WEBP', file);
    assert.equal(data.length, sources.assets.find(asset => asset.file === file).bytes, file);
    total += data.length;
  }
  assert.ok(total < 15_000_000, 'Keep all 19 editions below 15 MB');
  for (const locale of locales) {
    const files=showcaseFiles.filter(f => ['bar.webp','coast.webp','dusk.webp'].includes(f) || f.endsWith('-'+(locale.image ?? locale.id)+'.webp'));
    const sizes=await Promise.all(files.map(async f => (await readFile(new URL('../public/showcase/'+f,import.meta.url))).length));
    assert.ok(sizes.reduce((a,b)=>a+b,0)<1_500_000,locale.id+' per-page images must stay below 1.5 MB');
  }
});

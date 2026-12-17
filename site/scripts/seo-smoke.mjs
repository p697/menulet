import assert from 'node:assert/strict';
import { locales, localizedHref } from '../src/locales.mjs';
const origin = process.argv[2] ?? 'http://127.0.0.1:8788';
const checks = [];
for (const { id } of locales) {
  for (const path of ['/', '/r/margarita', '/support']) checks.push(async () => {
    const route = localizedHref(path, id);
    const response = await fetch(new URL(route, origin), { redirect: 'manual', signal: AbortSignal.timeout(20_000) });
    assert.equal(response.status, 200, route);
    assert.equal(response.headers.get('Content-Language'), id, route);
    const html = await response.text();
    assert.ok(html.includes(`rel="canonical" href="https://menulet.app${route}"`), route);
    assert.equal((html.match(/rel="alternate" hreflang=/g) ?? []).length, 20, route);
    assert.ok(!html.includes('undefined'), route);
    assert.match((html.match(/<script[^>]*>/g) ?? []).join(''), /^<script src="\/assets\/lang\.js\?v=[a-f0-9]{8}"><script defer src="\/assets\/motion\.js\?v=[a-f0-9]{8}"><script defer src="\/assets\/analytics\.js">$/, route);
  });
  checks.push(async () => {
    const response = await fetch(new URL(`/sitemaps/${id}.xml`, origin), { signal: AbortSignal.timeout(20_000) });
    assert.equal(response.status,200,id);
    const xml = await response.text();
    assert.ok(xml.includes(`<loc>https://menulet.app${localizedHref('/r/margarita',id)}</loc>`),id);
  });
}
for (let i=0;i<checks.length;i+=4) await Promise.all(checks.slice(i,i+4).map(check=>check()));
const index = await (await fetch(new URL('/sitemap.xml',origin))).text();
assert.equal((index.match(/<sitemap>/g) ?? []).length,19);
console.log(`SEO HTTP checks passed: ${locales.length} languages, home/recipe/support, canonical, hreflang and locale sitemaps.`);

import assert from 'node:assert/strict';
import { showcaseFiles } from '../src/showcase.mjs';
const origin = process.argv[2] ?? 'http://127.0.0.1:8788';
const paths = ['/', '/?lang=zh-Hans', '/privacy', '/privacy?lang=zh-Hans', '/terms', '/terms?lang=zh-Hans', '/support', '/r/negroni', '/r/pimms_cup_new_orleans', '/r/shirley_temple?lang=zh-Hans', '/.well-known/apple-app-site-association', '/.well-known/assetlinks.json', '/sitemap.xml', '/assets/style.css', '/assets/showcase.css', '/assets/grain.svg', '/assets/InstrumentSerif-Regular.ttf', ...showcaseFiles.map(file => '/assets/showcase/' + file)];
for (const path of paths) {
  const response = await fetch(new URL(path, origin), { redirect: 'manual', signal: AbortSignal.timeout(15_000) });
  assert.equal(response.status, 200, path);
  assert.equal(response.headers.get('X-Content-Type-Options'), 'nosniff', path);
  assert.ok((await response.arrayBuffer()).byteLength > 0, path);
  console.log(`OK ${path}`);
}
const association = await (await fetch(new URL('/.well-known/apple-app-site-association', origin))).json();
assert.deepEqual(association.applinks.details, [{ appID: 'C8TM82D73W.com.ziweiliu.xiaojiudan', paths: ['/r/*'] }]);
const links = await fetch(new URL('/.well-known/assetlinks.json', origin), { redirect: 'manual' });
assert.match(links.headers.get('Content-Type'), /^application\/json/);
assert.equal((await links.json())[0].target.package_name, 'com.ziweiliu.xiaojiudan');
for (const path of ['/assets/style.css', '/r/negroni']) {
  const response = await fetch(new URL(path, origin), { method: 'HEAD' });
  assert.equal(response.status, 200, path);
  assert.equal(await response.text(), '');
}
assert.equal((await fetch(new URL('/r/unknown', origin))).status, 404);
console.log('HTTP smoke passed, including HEAD, 404, AASA and Digital Asset Links.');

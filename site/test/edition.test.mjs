import test from 'node:test';
import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import worker from '../src/worker.mjs';
import { recipeByID, drinks } from '../src/pages.mjs';
import { locales, localizedHref } from '../src/locales.mjs';
import { catalogIndex, select } from '../public/selection.js';

const file = path => readFile(new URL('../dist' + path, import.meta.url));
const env = { ASSETS: { fetch: async input => new Response(await file(new URL(input.url).pathname)) } };
const request = path => worker.fetch(new Request('https://menulet.app' + path), env);
const edition = async id => JSON.parse(await file('/assets/edition/' + id + '.json'));

test('the complete edition works without an account or client script in every supported language', async () => {
  for (const { id } of locales) {
    const res = await request(localizedHref('/explore', id));
    assert.equal(res.status, 200);
    const html = await res.text();
    assert.match(html, /id="plain-index"/);
    assert.match(html, /href="\/r\/negroni/);
    assert.match(html, /class="lead-drink"/);
    const data = await edition(id);
    const rows = catalogIndex(data);
    assert.equal(rows.length, recipeByID.size);
    const { ready } = select(rows);
    assert.equal(ready.length, drinks.length);
    assert.deepEqual(ready.slice(0, 2).map(r => r.id), ['daiquiri', 'tequila_sunrise']);
    const ids = new Set(data.ingredients.map(([key]) => key));
    assert.ok(rows.every(r => r.required.every(key => ids.has(key))));
  }
});

test('combine facets, search translated ingredients and keep complete matches ahead of alternate versions', async () => {
  const rows = catalogIndex(await edition('zh-Hans'));
  const matches = select(rows, { picked:['gin','tonic_water'] });
  assert.deepEqual(matches.ready.map(r => r.id), ['gin_tonic']);
  assert.equal(matches.near.length, 9);
  assert.equal(matches.near[0].id, 'dry_martini');
  assert.ok(matches.near.every(r => r.missing && r.group !== 'gin_tonic'));
  const facets = { family:'gin', method:'build', flavor:'fizzy', skill:'beginner' };
  assert.ok(select(rows, { facets, query:'汤力水' }).ready.some(r => r.id === 'gin_tonic'));
  assert.equal(select(rows, { facets, favorites:new Set(['negroni']) }).ready.length, 0);
  const versions = [{ group:'x', id:'near', required:['a','b'] }, { group:'x', id:'ready', required:['a'] }];
  assert.deepEqual(select(versions, { picked:['a'] }), { ready:[versions[1]], near:[] });
});

test('public menu links contain only distinct, known recipes and preserve the selected order', async () => {
  const res = await request('/m/mojito,gin_tonic?lang=zh-Hans');
  const html = await res.text();
  assert.equal(res.status, 200);
  assert.match(html, /name="robots" content="noindex"/);
  assert.ok(html.includes('/r/mojito?lang=zh-Hans'));
  assert.ok(html.indexOf('/r/mojito') < html.indexOf('/r/gin_tonic'));
  assert.doesNotMatch(html, /src="\/assets\/edition\.js/);
  for (const ids of ['mojito,mojito','unlisted','negroni,', [...recipeByID.keys()].slice(0,13).join(',')]) {
    assert.equal((await request('/m/' + ids)).status, 404);
  }
});

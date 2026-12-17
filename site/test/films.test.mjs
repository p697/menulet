import test from 'node:test';
import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import worker from '../src/worker.mjs';
import { films } from '../src/films.mjs';
import { filmSizes } from '../.generated/assets.mjs';
import { recipeByID } from '../src/pages.mjs';
import { locales, localizedHref } from '../src/locales.mjs';

const fetchPage = (path, headers) => worker.fetch(new Request('https://menulet.app' + path, { headers }), {
  ASSETS: { fetch: async input => new Response(await readFile(new URL('../dist' + new URL(input.url).pathname, import.meta.url))) }
});

test('every edition starts with static artwork and the three localized, inline, on-demand pours', async () => {
  for (const { id } of locales) {
    const response = await fetchPage(localizedHref('/', id));
    assert.match(response.headers.get('Content-Security-Policy'), /media-src 'self'/);
    const html = await response.text();
    const section = html.match(/<section class="hero" id="mix".*?<\/section>/s)[0];
    assert.ok(html.indexOf(section) < html.indexOf('<section class="facts"'));
    assert.match(section, /<h1 class="hero-title"/);
    assert.doesNotMatch(section, /class="kicker"|stage-art|bar\.webp/);
    assert.equal((html.match(/class="tasting"/g) ?? []).length, 1);
    if (id === 'zh-Hans') {
      assert.match(section, /跟着动画，在家调一杯。/);
      assert.doesNotMatch(html, /一本给家里的小酒单|看看手边的材料/);
    }
    const videos = section.match(/<video [^>]+>/g);
    assert.equal(videos.length, 3);
    for (const video of videos) {
      assert.match(video, /preload="none" muted playsinline/);
      assert.doesNotMatch(video, / (?:src=|controls|autoplay)/);
    }
    for (const name of Object.keys(films)) {
      assert.ok(section.includes(`href="${localizedHref('/r/' + name, id)}"`));
      for (const suffix of ['.webp', '-start.webp', '.mp4']) {
        assert.ok(section.includes('/assets/films/' + name + suffix + '?v='));
      }
    }
    assert.doesNotMatch(section, /undefined/);
    if (!id.startsWith('zh') && id !== 'ja') assert.doesNotMatch(section, /看调酒|查看配方|冰镇杯子/);
  }
});

test('timeline cues match recipe ingredients and the MP4 index precedes media data', async () => {
  for (const [id, cues] of Object.entries(films)) {
    const recipe = recipeByID.get(id);
    assert.equal(cues[0].at, 0);
    assert.ok(cues.every(({ at }, i) => i === 0 || at > cues[i - 1].at));
    assert.deepEqual(cues.map(cue => cue.ingredient).filter(Boolean), recipe.items.map(item => item.ingredient));
    const file = 'films/' + id + '.mp4';
    const data = await readFile(new URL('../dist/assets/' + file, import.meta.url));
    assert.equal(data.length, filmSizes[file]);
    assert.ok(data.indexOf('moov') > 0 && data.indexOf('moov') < data.indexOf('mdat'));
    assert.ok(data.includes('avc1') && !data.includes('soun'));
  }
});

test('film requests support probes, open ranges, suffixes and invalid offsets even if the binding ignores Range', async () => {
  const file = 'films/tequila_sunrise.mp4';
  const data = await readFile(new URL('../dist/assets/' + file, import.meta.url));
  const get = range => fetchPage('/assets/' + file, { Range: 'bytes=' + range });
  for (const [range, start, end] of [['0-1',0,1],['800-999',800,999],['-20',data.length-20,data.length-1],['0-',0,data.length-1]]) {
    const result = await get(range);
    assert.equal(result.status, 206);
    assert.equal(result.headers.get('Content-Range'), `bytes ${start}-${end}/${data.length}`);
    assert.ok(data.subarray(start,end+1).equals(Buffer.from(await result.arrayBuffer())));
  }
  assert.equal((await get(data.length + '-')).status, 416);
  assert.equal((await fetchPage('/assets/films/other.mp4')).status, 404);
});

import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import test from 'node:test';
import { runInNewContext } from 'node:vm';

const source = await readFile(new URL('../public/lang.js', import.meta.url), 'utf8');

function run({ pathname = '/', search = '', hash = '', languages = ['en-US'], language = 'en-US', storage = new Map(), throwStorage = false } = {}) {
  const document = new EventTarget();
  const replaced = [];
  const localStorage = {
    getItem: key => { if (throwStorage) throw new Error('blocked'); return storage.get(key) ?? null; },
    setItem: (key, value) => { if (throwStorage) throw new Error('blocked'); storage.set(key, value); }
  };
  runInNewContext(source, {
    URLSearchParams,
    navigator: { languages, language },
    location: { pathname, search, hash, replace: url => replaced.push(url) },
    localStorage,
    document
  });
  return { replaced, document, storage };
}

test('redirects first visit on root URLs to matching browser locale across all regional rules', () => {
  const cases = [
    [['zh-CN', 'en-US'], '/?lang=zh-Hans'],
    [['zh-SG'], '/?lang=zh-Hans'],
    [['zh-TW'], '/?lang=zh-Hant'],
    [['zh-HK'], '/?lang=zh-Hant'],
    [['zh-Hant-TW'], '/?lang=zh-Hant'],
    [['ja-JP'], '/?lang=ja'],
    [['ko-KR'], '/?lang=ko'],
    [['de-DE'], '/?lang=de'],
    [['fr-CA'], '/?lang=fr'],
    [['pt-BR'], '/?lang=pt-BR'],
    [['pt'], '/?lang=pt-BR'],
    [['pt-PT'], '/?lang=pt-PT'],
    [['es-ES'], '/?lang=es'],
    [['es'], '/?lang=es'],
    [['es-MX'], '/?lang=es-MX'],
    [['es-AR'], '/?lang=es-MX'],
    [['es-419'], '/?lang=es-MX'],
    [['ar-SA'], '/?lang=ar'],
    [['uk-UA'], '/?lang=uk'],
    [['sv-SE', 'ja'], '/?lang=ja']
  ];
  for (const [languages, expected] of cases) {
    const { replaced } = run({ languages });
    assert.deepEqual(replaced, [expected], `languages=${languages.join(',')}`);
  }
});

test('stays on English URL when browser prefers English or an unsupported language', () => {
  for (const languages of [['en-US', 'zh-CN'], ['en'], ['sv-SE', 'fi-FI']]) {
    assert.deepEqual(run({ languages }).replaced, []);
  }
});

test('preserves path, non-lang query params and hash when redirecting', () => {
  const { replaced } = run({ pathname: '/r/negroni', search: '?ref=share', hash: '#tips', languages: ['zh-CN'] });
  assert.deepEqual(replaced, ['/r/negroni?ref=share&lang=zh-Hans#tips']);
});

test('never overrides an explicit ?lang= URL', () => {
  const { replaced } = run({ pathname: '/r/negroni', search: '?lang=ja', languages: ['zh-CN'] });
  assert.deepEqual(replaced, []);
});

test('legal pages only redirect Chinese variants to zh-Hans and never loop for other languages', () => {
  for (const pathname of ['/privacy', '/terms']) {
    assert.deepEqual(run({ pathname, languages: ['zh-TW'] }).replaced, [`${pathname}?lang=zh-Hans`]);
    assert.deepEqual(run({ pathname, languages: ['zh-CN'] }).replaced, [`${pathname}?lang=zh-Hans`]);
    assert.deepEqual(run({ pathname, languages: ['ja'] }).replaced, []);
    assert.deepEqual(run({ pathname, languages: ['de-DE'] }).replaced, []);
  }
});

test('manual language selection is saved and overrides browser language on future visits', () => {
  const storage = new Map();
  const { document } = run({ pathname: '/', search: '?lang=zh-Hans', languages: ['zh-CN'], storage });
  const fakeEvent = new Event('click');
  Object.defineProperty(fakeEvent, 'target', {
    value: { closest: selector => selector === '[data-lang]' ? { getAttribute: () => 'en' } : null }
  });
  document.dispatchEvent(fakeEvent);
  assert.equal(storage.get('menulet_lang'), 'en');
  // Revisit root with zh-CN browser: stays on English!
  assert.deepEqual(run({ pathname: '/', languages: ['zh-CN'], storage }).replaced, []);
  // If user picks ja, revisiting root redirects to ja even with en-US browser.
  storage.set('menulet_lang', 'ja');
  assert.deepEqual(run({ pathname: '/', languages: ['en-US'], storage }).replaced, ['/?lang=ja']);
});

test('still detects browser language gracefully when localStorage is blocked', () => {
  const { replaced } = run({ languages: ['ko-KR'], throwStorage: true });
  assert.deepEqual(replaced, ['/?lang=ko']);
});

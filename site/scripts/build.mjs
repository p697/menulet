import { filmFiles, filmWords } from '../src/films.mjs';
import { buildEdition } from './edition.mjs';
import { createHash } from 'node:crypto';
import { readFile, writeFile, readdir, mkdir, cp, rm } from 'node:fs/promises';
import { fileURLToPath } from 'node:url';
import { resolve, dirname } from 'node:path';
import { locales } from '../src/locales.mjs';
import { garnishes } from '../src/garnishes.mjs';
import { localized } from '../src/localized.mjs';
const site = resolve(dirname(fileURLToPath(import.meta.url)), '..');
// Release settings stay outside Git. A fresh checkout builds with analytics disabled.
const settingsURL = new URL('../../Config/Local.xcconfig', import.meta.url);
let settings = '';
try { settings = await readFile(settingsURL, 'utf8'); }
catch (error) { if (error.code !== 'ENOENT') throw error; }
function setting(name) {
  return settings.split(/\r?\n/).find(line => line.split('=')[0].trim() === name)?.split('=').slice(1).join('=').trim() ?? '';
}
const token = setting('MENULET_POSTHOG_TOKEN');
if (token && !/^phc_[A-Za-z0-9]+$/.test(token)) throw new Error('Invalid PostHog project token');
const resources = resolve(site, '../Kit/Sources/Catalog/Resources');
const json = async name => JSON.parse(await readFile(resolve(resources, name), 'utf8'));
const locale = await json('locale-en.json');
const recipes = (await Promise.all((await readdir(resources)).filter(x => /^recipes.*\.json$/.test(x)).sort().map(json))).flat();
const ingredients = await json('ingredients.json');
ingredients.push({ id: 'water', name: '水', nameEn: 'Water' }, { id: 'ice', name: '冰块', nameEn: 'Ice' });
const ingredientIDs = new Set(ingredients.map(i => i.id));
const seen = new Set();
const needed = new Set();
function translate(value) {
  if (!value) return;
  if (/[\u3400-\u9fff]/u.test(value) && !locale[value]) throw new Error(`Missing English translation: ${value}`);
  needed.add(value);
}
for (const recipe of recipes) {
  if (!/^[a-z0-9_-]+$/.test(recipe.id) || seen.has(recipe.id)) throw new Error(`Invalid or duplicate recipe ID: ${recipe.id}`);
  seen.add(recipe.id);
  for (const key of ['name', 'tagline', 'story', 'sourceNote', 'versionName']) translate(recipe[key]);
  for (const value of [...recipe.steps, ...(recipe.tips ?? [])]) translate(value);
  for (const item of recipe.items) {
    if (!ingredientIDs.has(item.ingredient)) throw new Error(`Unknown ingredient in ${recipe.id}: ${item.ingredient}`);
    translate(item.note);
  }
}
for (const key of filmWords) translate(key);
for (const ingredient of ingredients) translate(ingredient.name);
for (const [, chinese] of Object.values(garnishes)) translate(chinese);
for (const text of ['无酒精', '配方', '装饰', '酒谱', '酒单', '手边有什么？', '酒名、材料或口味']) translate(text);
await mkdir(resolve(site, '.generated'), { recursive: true });
await mkdir(resolve(site, 'dist/assets'), { recursive: true });
await mkdir(resolve(site, 'dist/assets/catalog'), { recursive: true });
for (const language of locales.filter(l => !['en', 'zh-Hans'].includes(l.id))) {
  const source = await json(`locale-${language.catalog}.json`);
  const dictionary = {};
  for (const key of needed) {
    if (/[\u3400-\u9fff]/u.test(key) && !source[key]) throw new Error(`Missing ${language.id} catalog translation: ${key}`);
    dictionary[key] = source[key] ?? key;
  }
  const page = localized[language.id];
  if (!page || page.units.length !== 13) throw new Error(`Missing site edition: ${language.id}`);
  const required = Object.keys(localized.ja.ui);
  for (const key of required) if (!page.ui[key]?.trim()) throw new Error(`Missing ${language.id} site text: ${key}`);
  for (const key of ['iosBeta', 'androidLive', 'scan', 'how']) if (!page.download?.[key]?.trim()) throw new Error(`Missing ${language.id} download text: ${key}`);
  if (!page.join?.title?.trim() || !page.join?.note?.trim() || page.join.get?.length !== 4 || page.join.open?.length !== 4 || page.join.install?.length !== 4) {
    throw new Error(`Missing ${language.id} TestFlight join text`);
  }
  await writeFile(resolve(site, `dist/assets/catalog/${language.id}.json`), JSON.stringify(dictionary));
}
const translations = Object.fromEntries([...needed].sort().map(key => [key, locale[key] ?? key]));
await writeFile(resolve(site, '.generated/catalog.mjs'), `// Generated from the app catalog; do not edit.\nexport const recipes = ${JSON.stringify(recipes)};\nexport const ingredients = ${JSON.stringify(ingredients.map(({ id, name, nameEn }) => ({ id, name, nameEn })))};\nexport const translations = ${JSON.stringify(translations)};\n`);
await cp(resolve(site, 'public'), resolve(site, 'dist/assets'), { recursive: true });
const assetHashes = {};
const filmSizes = {};
for (const file of [...filmFiles, 'style.css', 'showcase.css', 'lang.js', 'motion.js', 'edition.css', 'edition.js']) {
  const bytes = await readFile(resolve(site, 'public', file));
  if (file.endsWith('.mp4')) {
    if (bytes.length > 4 * 1024 * 1024) throw Error('Film exceeds 4 MiB: ' + file);
    filmSizes[file] = bytes.length;
  }
  assetHashes[file] = createHash('sha256').update(bytes).digest('hex').slice(0, 8);
}
await writeFile(resolve(site, '.generated/assets.mjs'), `// Generated at build time for cache busting.\nexport const assetHashes = ${JSON.stringify(assetHashes)};\nexport const filmSizes = ${JSON.stringify(filmSizes)};\n`);
const script = await readFile(resolve(site, 'public/analytics.js'), 'utf8');
await writeFile(resolve(site, 'dist/assets/analytics.js'), script.replace('__MENUlet_PROJECT_TOKEN__', token));
await writeFile(resolve(site, '.generated/operator.mjs'), 'export default ' + JSON.stringify(setting('MENULET_SITE_OPERATOR') || 'Menulet') + ';\n');
const fonts = resolve(site, '../Kit/Sources/Ink/Resources/Fonts');
for (const name of ['InstrumentSerif-Regular.ttf', 'InstrumentSerif-Italic.ttf', 'InstrumentSans-Regular.ttf', 'InstrumentSans-Bold.ttf', 'OFL.txt']) await cp(resolve(fonts, name), resolve(site, 'dist/assets', name));
await cp(resolve(site, '../App/Resources/BarAssistant-LICENSE.txt'), resolve(site, 'dist/assets/BarAssistant-LICENSE.txt'));
console.log(`Built ${recipes.length} recipe versions / ${new Set(recipes.map(r => r.cocktailID ?? r.id)).size} drinks in ${locales.length} site languages.`);

// The mainland introduction is deployed separately. Only render it for its configured operator.
const operator = setting('MENULET_MAINLAND_OPERATOR');
const icp = setting('MENULET_MAINLAND_ICP');
const mainland = resolve(site, '.generated/mainland.html');
if (operator && icp) {
  const html = await readFile(resolve(site, 'mainland/index.html.in'), 'utf8');
  const escape = value => value.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;');
  await writeFile(mainland, html.replace('{{operator}}', () => escape(operator)).replace('{{icp}}', () => escape(icp)));
} else {
  await rm(mainland, { force: true });
}

await buildEdition({ site, recipes, ingredients, json });

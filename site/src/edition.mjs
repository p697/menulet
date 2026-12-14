import { plates, quick, titles, light } from '../.generated/plates.mjs';
import { locales, localizedHref } from './locales.mjs';

export const menuLimit = 12;
export const editionAssets = new Set([
  'edition/WenKai.ttc', 'edition/find.svg', 'edition/tune.svg', 'edition/mint.webp', 'edition.css', 'edition.js', 'selection.js',
  ...Object.values(plates).map(name => 'edition/' + name),
  ...locales.map(l => 'edition/' + l.id + '.json'),
  ...Object.values(quick).map(name => 'edition/' + name)
]);

export function menuFromPath(path, index) {
  if (!path.startsWith('/m/') || path.length > 1024) return null;
  const ids = path.slice(3).split(',');
  if (ids.length > menuLimit || new Set(ids).size !== ids.length || !ids.every(id => index.has(id))) return null;
  return ids.map(id => index.get(id));
}

export function plate(recipe, priority = false) {
  if (!Object.hasOwn(plates, recipe.id)) return '';
  return `<img class="edition-image" src="/assets/edition/${plates[recipe.id]}" alt="" width="480" height="480" ${priority ? 'fetchpriority="high"' : 'loading="lazy"'} decoding="async">`;
}

export function editionBody({ list, lang, title, name, escape, menu, hashes, index }) {
  const path = id => localizedHref('/r/' + id, lang);
  if (menu) return `<article class="shared"><p class="eyebrow">Menulet · ${list.length}</p><h1>${escape(title)}</h1>
    <ol>${list.map((r,i) => `<li><a href="${path(r.id)}">${plate(r, i === 0)}<div><h2>${escape(name(r))}</h2>${r.nameEn !== name(r) ? `<i lang="en">${escape(r.nameEn)}</i>` : ''}</div><span aria-hidden="true">↗</span></a></li>`).join('')}</ol>
    <a class="text-link" href="${localizedHref('/explore',lang)}">Menulet ↗</a></article>`;
  const pick = index.get('negroni');
  const names = r => `<span>${escape(name(r))}</span>${r.nameEn === name(r) ? '' : `<i lang="en">${escape(r.nameEn)}</i>`}`;
  const caption = id => `<span class="taste">${escape(titles[lang].captions[id])}</span>`;
  const echo = text => lang.startsWith('zh') ? ` <i lang="en">${text}</i>` : '';
  return `<section class="edition" data-lang-id="${lang}" data-limit="${menuLimit}">
    <div id="cover">
      <a class="lead-drink" href="${path(pick.id)}"><div><small>✳ ${escape(titles[lang].today)}</small>${names(pick)}${caption(pick.id)}</div>${plate(pick,true)}</a>
      <h2>${escape(titles[lang].light)}${echo('Something light')}</h2>
      <div class="light-picks">${light.map(id => index.get(id)).map(r =>
        `<a href="${path(r.id)}">${plate(r)}${names(r)}${caption(r.id)}</a>`).join('')}</div>
    </div>
    <h1>${escape(title)}${echo('Cocktails')}</h1>
    <div id="reader"></div>
    <ul class="directory-list" id="plain-index">${list.map(r => `<li><a href="${path(r.id)}">${escape(name(r))}</a></li>`).join('')}</ul>
    </section><script type="module" src="/assets/edition.js?v=${hashes['edition.js']}"></script>`;
}

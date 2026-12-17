import { films } from './films.mjs';
import { titles } from '../.generated/plates.mjs';
import { editionBody, plate } from './edition.mjs';
import { recipes, ingredients, translations } from '../.generated/catalog.mjs';
import { assetHashes } from '../.generated/assets.mjs';
import { showcase } from './showcase.mjs';
import { garnishes } from './garnishes.mjs';
import { storeBadges } from './downloads.mjs';
import { siteCopy, localizedUnit } from './site-copy.mjs';
import { localeByID, localizedHref, languagesForPath, isLegalPath, legalLocale } from './locales.mjs';
export { recipes };
export const recipeByID = new Map(recipes.map(r => [r.id, r]));
const ingredientByID = new Map(ingredients.map(i => [i.id, i]));
export const drinks = recipes.filter(r => !r.cocktailID || r.cocktailID === r.id);
export function escape(value = '') { return String(value).replace(/[&<>"']/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' })[c]); }
const translated = (value, lang, dictionary = {}) => lang === 'zh-Hans' ? value ?? '' : (lang === 'en' ? translations : dictionary)[value] ?? value ?? '';
export function href(path, lang) { return localizedHref(path, isLegalPath(path) ? legalLocale(lang) : lang); }
const recipeName = (r, lang, dictionary = {}) => lang === 'en' ? r.nameEn : translated(r.name, lang, dictionary);
const link = (path, lang, text, cls = '') => `<a${cls ? ` class="${cls}"` : ''} href="${escape(href(path, lang))}">${escape(text)}</a>`;
const globeIcon = '<svg width="16" height="16" viewBox="0 0 24 24" aria-hidden="true"><circle cx="12" cy="12" r="9"/><path d="M3 12h18M12 3c3 3.2 3 14.8 0 18M12 3c-3 3.2-3 14.8 0 18"/></svg>';
const searchIcon = '<svg width="18" height="18" viewBox="0 0 24 24" aria-hidden="true"><circle cx="11" cy="11" r="7"/><path d="M20 20l-4-4"/></svg>';

function frame({ title, description, path, lang, body, status = 200, dictionary }) {
  const c = siteCopy(lang);
  const menu = path.startsWith('/m/');
  const isHome = path === '/' && status === 200;
  const canonical = `https://menulet.app${href(path, lang)}`;
  const alternatives = status === 200 ? languagesForPath(path).map(l => `<link rel="alternate" hreflang="${l.id}" href="https://menulet.app${href(path, l.id)}">`).join('') + `<link rel="alternate" hreflang="x-default" href="https://menulet.app${path}">` : '';
  const languageMenu = `<details class="language-menu"><summary aria-label="${escape(c.languages)}">${globeIcon}<span class="lang-label">${localeByID.get(lang).label}</span></summary><nav class="language-options" aria-label="${escape(c.languages)}">${languagesForPath(path).map(l => `<a href="${href(path, l.id)}" lang="${l.id}" hreflang="${l.id}" data-lang="${l.id}" dir="${l.dir ?? 'ltr'}"${l.id === lang ? ' aria-current="page"' : ''}>${l.label}</a>`).join('')}</nav></details>`;
  const legalNote = !['en', 'zh-Hans'].includes(lang) ? `<span class="legal-language" lang="${legalLocale(lang)}"> (${legalLocale(lang) === 'en' ? 'English' : '简体中文'})</span>` : '';
  const ctaLabel = {
    en: 'Download', 'zh-Hans': '下载', 'zh-Hant': '下載', ja: 'ダウンロード', ko: '다운로드',
    de: 'Download', es: 'Descargar', 'es-MX': 'Descargar', tr: 'İndir', fr: 'Télécharger',
    'pt-BR': 'Baixar', 'pt-PT': 'Transferir', ru: 'Скачать', uk: 'Завантажити', vi: 'Tải về',
    th: 'ดาวน์โหลด', hi: 'डाउनलोड', it: 'Scarica', ar: 'تنزيل'
  }[lang];
  return `<!doctype html><html lang="${lang}"${localeByID.get(lang).dir === 'rtl' ? ' dir="rtl"' : ''}><head>
<meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">${status === 200 ? `<script src="/assets/lang.js?v=${assetHashes['lang.js']}"></script>` : ''}
<title>${escape(title)} — Menulet</title><meta name="description" content="${escape(description)}"><meta name="theme-color" content="#fcf8ee">
${status !== 200 || menu ? '<meta name="robots" content="noindex">' : `<link rel="canonical" href="${escape(canonical)}">`}${alternatives}
<meta property="og:title" content="${escape(title)} — Menulet"><meta property="og:description" content="${escape(description)}"><meta property="og:url" content="${escape(canonical)}"><meta property="og:type" content="website"><meta property="og:site_name" content="Menulet"><meta property="og:locale" content="${localeByID.get(lang).og}">${languagesForPath(path).filter(l => l.id !== lang).map(l => `<meta property="og:locale:alternate" content="${l.og}">`).join('')}<meta property="og:image" content="https://menulet.app/assets/showcase/bar.webp"><meta name="twitter:card" content="summary_large_image"><link rel="icon" href="/assets/favicon.svg" type="image/svg+xml"><link rel="stylesheet" href="/assets/style.css?v=${assetHashes['style.css']}">${isHome ? `<link rel="stylesheet" href="/assets/showcase.css?v=${assetHashes['showcase.css']}">` : ''}${status === 200 ? `<script defer src="/assets/motion.js?v=${assetHashes['motion.js']}"></script><script defer src="/assets/analytics.js"></script>` : ''}${status === 200 && (menu || path === '/explore' || path.startsWith('/r/')) ? `<link rel="stylesheet" href="/assets/edition.css?v=${assetHashes['edition.css']}">` : ''}</head>
<body${isHome ? ' class="home-page"' : ''}><a class="skip" href="#main">${c.skip}</a><header class="nav" id="nav"><div class="nav-inner"><a class="brand" href="${href('/', lang)}" aria-label="${c.brand} ${c.home}"><img src="/assets/app-icon.webp" width="30" height="30" alt="" decoding="sync"><span class="logo-en"><bdi>Menulet</bdi></span>${lang.startsWith('zh') ? `<span class="brand-local" aria-hidden="true">${lang === 'zh-Hant' ? '小酒單' : '小酒单'}</span>` : ''}</a><nav class="primary-nav" aria-label="${escape(c.home)}"><a class="nav-link" href="${href('/', lang)}#your-bar">${c.explore}</a>${isHome ? `<a class="nav-link" href="#your-menu">${escape(translated('酒单', lang, dictionary))}</a><a class="nav-link" href="#menu">${escape(translated('配方', lang, dictionary))}</a>` : ''}${link('/explore', lang, titles[lang].title, 'nav-link')}${link('/support', lang, c.support, 'nav-link')}</nav><div class="nav-end">${languageMenu}<a class="nav-cta" href="${isHome ? '#download' : href('/', lang) + '#download'}">${escape(ctaLabel)}</a></div></div></header><div class="page"><main id="main">${body}</main></div><footer class="site-footer"><div class="foot-inner"><div class="foot-brand"><a class="footer-brand" href="${href('/', lang)}"><bdi>Menulet</bdi>${lang.startsWith('zh') ? `<span class="brand-local" aria-hidden="true">${lang === 'zh-Hant' ? '小酒單' : '小酒单'}</span>` : '<span aria-hidden="true"> · 小酒单</span>'}</a><p>${c.footer}</p></div><div class="footer-links"><span>${link('/privacy', lang, c.privacy)}${legalNote}</span><span>${link('/terms', lang, c.terms)}${legalNote}</span>${link('/support', lang, c.support)}<a href="mailto:hello@menulet.app" dir="ltr">hello@menulet.app</a></div><p class="age">${c.age}</p></div></footer></body></html>`;
}

function card(r, lang, index, dictionary = {}) {
  const c = siteCopy(lang, dictionary);
  const tr = value => translated(value, lang, dictionary);
  const title = recipeName(r, lang, dictionary);
  const img = plate(r);
  const showSub = lang !== 'en' && title !== r.nameEn;
  const goLabel = lang.startsWith('zh') ? '看配方' : c.recipeLabel;
  return `<a class="drink-card" href="${href('/r/' + r.id, lang)}" data-reveal data-d="${index}"><div class="card-art"><span class="number">${String(index + 1).padStart(2, '0')}</span>${img}</div><div class="card-heading"><h3>${escape(title)}</h3>${showSub ? `<em>${escape(r.nameEn)}</em>` : ''}</div><p>${escape(tr(r.tagline, lang))}</p><span class="drink-go">${escape(goLabel)} <i aria-hidden="true">↗</i></span>${r.nonAlcoholic ? `<span class="tag">${c.zero}</span>` : ''}</a>`;
}

function tasting(lang, dictionary) {
  const tr = key => escape(translated(key, lang, dictionary));
  const src = file => `/assets/${file}?v=${assetHashes[file]}`;
  const drinks = Object.entries(films).map(([id, cues]) => {
    const recipe = recipeByID.get(id);
    const title = escape(recipeName(recipe, lang, dictionary));
    const ingredient = key => {
      const item = ingredientByID.get(key);
      return lang === 'en' ? escape(item.nameEn) : tr(item.name);
    };
    const rows = recipe.items.map(({ ingredient: key, amount: measure, optional }) =>
      `<li data-pour="${key}"><span>${ingredient(key)}${optional ? ` <small>${escape(siteCopy(lang, dictionary).optional)}</small>` : ''}</span>
        <bdi>${measure.unit === 'ml' ? measure.value + ' ml' : escape(amount(measure, lang))}</bdi></li>`).join('');
    const steps = cues.map(({ at, ingredient: key, label }) =>
      `<span hidden data-at="${at}" data-key="${key ?? ''}">${key ? ingredient(key) : tr(label)}</span>`).join('');
    return { title, id, rows, steps, recipe, poster: src(`films/${id}.webp`), url: href('/r/' + id, lang) };
  });
  return `<section class="tasting" id="mix" aria-label="${tr('看调酒')}">
    <div class="tasting-inner">
      <div class="flight" role="group" aria-label="${tr('看调酒')}">
        ${drinks.map(({ title, poster, url }, i) => `<a href="${url}" aria-current="${i === 0}">
          <img width="720" height="960" loading="lazy" decoding="async" src="${poster}" alt="">${title}</a>`).join('')}
      </div>
      ${drinks.map(({ title, rows, recipe, url }, i) => `
        <div class="tasting-notes" aria-hidden="${i !== 0}">
          <div class="mix-index" aria-hidden="true"><span>✳</span> ${tr('看调酒')} <bdi>0${i + 1} / 03</bdi></div>
          <h2>${title}</h2>
          <p>${tr(recipe.tagline)}</p>
          <ul>${rows}</ul>
          <a class="ink-link" href="${url}">${tr('查看配方')} <span aria-hidden="true">↗</span></a>
        </div>`).join('')}
      <div class="pour-stage">
        ${drinks.map(({ id, poster, steps }, i) => `<div class="pour" aria-hidden="${i !== 0}">
          <img width="720" height="960" loading="lazy" decoding="async" src="${poster}" data-start="${src(`films/${id}-start.webp`)}" alt="">
          <video width="720" height="960" preload="none" muted playsinline disablepictureinpicture disableremoteplayback aria-hidden="true" data-src="${src(`films/${id}.mp4`)}"></video>
          ${steps}
        </div>`).join('')}
        <button hidden class="pour-switch" type="button" data-play="${tr('播放')}" data-pause="${tr('暂停')}" aria-label="${tr('播放')}">
          <svg viewBox="0 0 44 44" aria-hidden="true"><circle cx="22" cy="22" r="19" pathLength="1"/><path class="play" d="M18 14L30 22L18 30Z"/><path class="pause" d="M16 15h4v14h-4zM24 15h4v14h-4z"/></svg>
          <span>${tr('看调酒')}</span>
        </button>
      </div>
    </div>
  </section>`;
}

export function home(lang, dictionary = {}) {
  const c = siteCopy(lang, dictionary);
  const name = r => recipeName(r, lang, dictionary);
  const featured = ['garibaldi', 'mojito', 'margarita', 'boulevardier'].map(id => recipeByID.get(id)).filter(Boolean);
  const shelfIds = ['old_fashioned', 'negroni', 'gin_tonic', 'whiskey_sour', 'white_lady', 'aviation', 'manhattan', 'moscow_mule', 'tom_collins', 'bloody_mary'];
  const shelfDrinks = shelfIds.map(id => recipeByID.get(id)).filter(Boolean);
  const regular = drinks.filter(r => !r.nonAlcoholic).sort((a, b) => name(a, lang).localeCompare(name(b, lang), lang));
  const zero = drinks.filter(r => r.nonAlcoholic).sort((a, b) => name(a, lang).localeCompare(name(b, lang), lang));
  const rows = list => list.map(r => `<li data-q="${escape(name(r, lang) + ' ' + r.nameEn)}">${link('/r/' + r.id, lang, name(r, lang))}</li>`).join('');
  const story = showcase(lang, escape, href, drinks.length, tasting(lang, dictionary));

  const searchPlaceholder = lang === 'zh-Hans'
    ? `在 ${drinks.length} 款配方里找一杯…`
    : lang === 'en'
      ? `Search ${drinks.length} cocktail recipes…`
      : `${c.all} (${drinks.length})…`;
  const shelfLabel = lang === 'zh-Hans' ? '大家常翻' : lang === 'en' ? 'Popular' : c.recipes;

  const receipt = lang === 'zh-Hans'
    ? {
        eyebrow: '价格',
        sub: `今晚的账单 · No.0${drinks.length}`,
        lines: [
          ['下载与基础功能', '', '免费'],
          ['广告', '', '没有'],
          [`${drinks.length} 款配方 · 19 种语言`, '', '都在'],
          ['Menulet Plus', '一次买断', '↗', true]
        ],
        total: '合计 · 今晚的好心情',
        thanks: '谢谢光临，下次再来'
      }
    : lang === 'en' ? {
        eyebrow: 'PRICING',
        sub: `TONIGHT’S TAB · No.0${drinks.length}`,
        lines: [
          ['Download & core app', '', 'Free'],
          ['Ads', '', 'None'],
          [`${drinks.length} recipes · 19 languages`, '', 'Included'],
          ['Menulet Plus', 'One-time purchase', '↗', true]
        ],
        total: 'Total · Good evenings',
        thanks: 'Thank you, come again'
      } : {
        eyebrow: 'Menulet', sub: c.full,
        lines: [[c.all, '', regular.length], [c.zero, '', zero.length]],
        total: c.count, value: drinks.length, thanks: c.footer
      };

  return frame({
    title: story.title,
    description: story.description,
    path: '/',
    lang, dictionary,
    body: `${story.opening}
      <section id="menu" class="menu-section">
        <div class="section-title">
          <div><p class="kicker" data-reveal>${c.taste}</p><h2 data-reveal data-d="1">${c.recipes}</h2></div>
          <div class="recipes-aside" data-reveal data-d="2">
            <p>${c.recipeIntro}</p>
            <label class="search-box" for="recipe-search">${searchIcon}<input id="recipe-search" type="search" aria-label="${escape(searchPlaceholder)}" placeholder="${escape(searchPlaceholder)}" autocomplete="off" spellcheck="false"><kbd aria-hidden="true">/</kbd></label>
          </div>
        </div>
        <div class="cards">${featured.map((r, i) => card(r, lang, i, dictionary)).join('')}</div>
        <div class="shelf" data-reveal>
          <span class="shelf-label">${escape(shelfLabel)}</span>
          ${shelfDrinks.map(r => link('/r/' + r.id, lang, name(r, lang))).join('')}
          <a class="shelf-zero" href="#zero-proof">${escape(c.zero)} · ${zero.length}</a>
          <a class="shelf-all" href="${href('/explore', lang)}">${escape(c.all)} →</a>
        </div>
      </section>

      <section class="directory" id="all-drinks">
        <div class="section-title"><div><p class="kicker">${drinks.length} ${c.count}</p><h2>${c.full}</h2></div></div>
        <details><summary>${c.all} <span class="dir-count">${regular.length}</span></summary><ul class="directory-list">${rows(regular)}</ul></details>
        <details id="zero-proof"><summary>${c.zero} <span class="dir-count">${zero.length}</span></summary><ul class="directory-list">${rows(zero)}</ul></details>
      </section>

      <section class="promise">
        <div class="promise-inner">
          <div class="promise-copy">
            <p class="kicker red" data-reveal>${escape(receipt.eyebrow)}</p>
            <h2 data-reveal data-d="1">${c.promise}</h2>
            <p class="body" data-reveal data-d="2">${c.promiseText}</p>
            ${link('/terms', lang, c.plusLink + ' ↗', 'ink-link')}
          </div>
          <div class="receipt-wrap" data-reveal data-d="2">
            <div class="receipt" aria-hidden="true">
              <p class="r-head">MENULET · 小酒单</p>
              <p class="r-sub">${escape(receipt.sub)}</p>
              <ul class="r-lines">
                ${receipt.lines.map(([label, note, val, isPlus]) => `<li${isPlus ? ' class="r-plus"' : ''}><span>${escape(label)}${note ? `<small>${escape(note)}</small>` : ''}</span><i></i><b>${escape(val)}</b></li>`).join('')}
              </ul>
              <p class="r-total"><span>${escape(receipt.total)}</span><b>${receipt.value ?? '∞'}</b></p>
              <p class="r-thanks">${escape(receipt.thanks)}</p>
            </div>
          </div>
        </div>
      </section>
      ${story.closing}`
  });
}

export function garnishNames(recipe, lang, dictionary = {}) { return (recipe.garnish ?? []).map(key => { if (!garnishes[key]) throw new Error(`Unknown garnish: ${key}`); return lang === 'en' ? garnishes[key][0] : translated(garnishes[key][1], lang, dictionary); }).join(lang.startsWith('zh') || lang === 'ja' ? '、' : ', '); }
const unitNames = { drop: ['drop', '滴'], scoop: ['scoop', '勺'], cm: ['cm', '厘米'], dash: ['dash', '抖'], barspoon: ['barspoon', '吧勺'], tsp: ['tsp', '茶匙'], piece: ['piece', '个'], slice: ['slice', '片'], wedge: ['wedge', '角'], leaf: ['leaf', '片叶'], sprig: ['sprig', '枝'], pinch: ['pinch', '小撮'], cube: ['cube', '块'] };
const plurals = { dash: 'dashes', leaf: 'leaves', pinch: 'pinches' };
export function amount(value, lang) {
  const { value: number, unit } = value;
  if (unit === 'ml' || unit === 'topUp') {
    const ounce = Number((number / 29.5735295625).toFixed(2));
    return `${number} ml <span class="ounce">/ ${ounce} US fl oz</span>${unit === 'topUp' ? `<small>${siteCopy(lang).topUp}</small>` : ''}`;
  }
  const word = unitNames[unit];
  if (!word) throw new Error(`Unknown amount unit: ${unit}`);
  const label = !['en', 'zh-Hans'].includes(lang) ? localizedUnit(unit, lang) : lang !== 'en' ? word[1] : number === 1 || unit === 'tsp' || unit === 'cm' ? word[0] : plurals[unit] ?? word[0] + 's';
  return `${number} ${label}`;
}
export function recipePage(recipe, lang, dictionary = {}) {
  const c = siteCopy(lang, dictionary);
  const tr = value => translated(value, lang, dictionary);
  const name = r => recipeName(r, lang, dictionary);
  const variants = recipes.filter(r => (r.cocktailID ?? r.id) === (recipe.cocktailID ?? recipe.id) && r.id !== recipe.id);
  const sourceURL = recipe.sourceURL && URL.canParse(recipe.sourceURL) && new URL(recipe.sourceURL).protocol === 'https:' ? recipe.sourceURL : null;
  const stepList = recipe.steps.filter(Boolean);
  return frame({ title: name(recipe, lang) + ' · ' + c.recipeLabel, description: tr(recipe.tagline, lang), path: '/r/' + recipe.id, lang, body: `<article class="recipe"><a class="breadcrumb" href="${href('/explore', lang)}">← ${c.all}</a><div class="recipe-head"><div><p class="eyebrow">${c.fromMenu}${recipe.nonAlcoholic ? ' · ' + c.zero : ''}</p><h1>${escape(name(recipe, lang))}</h1><p class="intro">${escape(tr(recipe.tagline, lang))}</p><p class="version">${escape(tr(recipe.versionName, lang))}</p></div><div class="recipe-art">${plate(recipe, true)}</div></div><div class="recipe-body"><section class="ingredients"><p class="eyebrow">${c.serving}</p><h2>${c.ingredients}</h2><ul>${recipe.items.map(item => { const ingredient = ingredientByID.get(item.ingredient); return `<li><div><strong>${escape(lang === 'en' ? ingredient.nameEn : tr(ingredient.name))}</strong>${item.optional ? `<span class="optional">${c.optional}</span>` : ''}${item.note ? `<p>${escape(tr(item.note, lang))}</p>` : ''}</div><div class="amount">${amount(item.amount, lang)}</div></li>`; }).join('')}</ul><p class="small">${c.approx}</p>${recipe.garnish?.length ? `<p class="garnish"><strong>${c.garnish}</strong>${escape(garnishNames(recipe, lang, dictionary))}</p>` : ''}</section><section class="directions"><h2>${c.steps}</h2><ol>${stepList.map(step => `<li>${escape(tr(step, lang))}</li>`).join('')}</ol>${recipe.tips?.some(Boolean) ? `<aside class="note"><h3>${c.tips}</h3>${recipe.tips.filter(Boolean).map(tip => `<p>${escape(tr(tip, lang))}</p>`).join('')}</aside>` : ''}</section></div>${recipe.story ? `<section class="recipe-story"><h2>${c.story}</h2><p>${escape(tr(recipe.story, lang))}</p></section>` : ''}${sourceURL || recipe.sourceNote ? `<section class="source"><h2>${c.source}</h2><p>${escape(tr(recipe.sourceNote, lang))}</p>${sourceURL ? `<a href="${escape(sourceURL)}" rel="noreferrer">${escape(new URL(sourceURL).hostname)} ↗</a>` : ''}</section>` : ''}${variants.length ? `<section class="versions"><h2>${c.versions}</h2><ul>${variants.map(r => `<li>${link('/r/' + r.id, lang, tr(r.versionName, lang))}</li>`).join('')}</ul></section>` : ''}<aside class="app-note"><div>${['en', 'zh-Hans'].includes(lang) ? `<h2>${c.installed}</h2><p>${c.openHint}</p>` : `<h2>${link('/', lang, c.explore)}</h2><p>${escape(c.release)}</p>`}</div><div class="app-note-downloads">${storeBadges(c.download, escape, { compact: true })}<a class="app-note-guide" href="${escape(href('/', lang))}#join">${escape(c.download.how)} ↗</a></div></aside></article>` });
}
export function infoPage(kind, lang) {
  const c = siteCopy(lang);
  if (kind === 'support' && !['en', 'zh-Hans'].includes(lang)) return frame({ title: c.support, description: c.supportIntro, path: '/support', lang, body: `<article class="prose"><h1>${c.support}</h1><p class="intro">${c.supportIntro}</p><a class="button" href="mailto:hello@menulet.app">${c.email} ↗</a><p class="email-address" dir="ltr">hello@menulet.app</p><p>${c.feedback}</p><section><p>${c.policyNote}</p><p>${link('/privacy', lang, c.privacy)} · ${link('/terms', lang, c.terms)}</p></section></article>` });
  const privacy = kind === 'privacy';
  const legal = privacy || kind === 'terms';
  const intro = c[kind + 'Intro'];
  const sections = legal ? c[kind + 'Sections'].map(([heading, text]) => `<section><h2>${escape(heading)}</h2><p>${escape(text).replace('hello@menulet.app', '<a href="mailto:hello@menulet.app">hello@menulet.app</a>')}</p></section>`).join('') : `<a class="button" href="mailto:hello@menulet.app">${c.email}<span aria-hidden="true">↗</span></a><p class="email-address">hello@menulet.app</p><p>${c.feedback}</p><div class="faq">${c.faqs.map(([question, answer]) => `<details><summary>${question}</summary><p>${answer}</p></details>`).join('')}</div><section><h2>${c.notes}</h2><p>${c.credits}</p><a href="https://github.com/karlomikus/bar-assistant" rel="noreferrer">Bar Assistant</a> · <a href="/assets/BarAssistant-LICENSE.txt">MIT License</a> · <a href="/assets/OFL.txt">Font licenses</a></section>`;
  const providers = privacy ? `<section><h2>${lang === 'en' ? 'Provider policies' : '供应商政策'}</h2><ul><li><a href="https://www.apple.com/legal/privacy/" rel="noreferrer">Apple Privacy Policy</a></li><li><a href="https://www.cloudflare.com/privacypolicy/" rel="noreferrer">Cloudflare Privacy Policy</a></li><li><a href="https://posthog.com/privacy" rel="noreferrer">PostHog Privacy Policy</a></li><li><a href="https://policies.google.com/privacy" rel="noreferrer">Google Privacy Policy</a></li><li><a href="https://developers.google.com/ml-kit/android-data-disclosure" rel="noreferrer">Google ML Kit data disclosure</a></li></ul></section>` : kind === 'terms' ? `<section><h2>${lang === 'en' ? 'Useful links' : '相关链接'}</h2><ul><li><a href="https://www.apple.com/legal/internet-services/itunes/dev/stdeula/" rel="noreferrer">Apple Standard EULA</a></li><li><a href="https://reportaproblem.apple.com/" rel="noreferrer">${lang === 'en' ? 'Apple purchase support and refund requests' : 'Apple 购买支持与退款申请'}</a></li><li><a href="https://play.google.com/about/play-terms/" rel="noreferrer">Google Play Terms of Service</a></li><li><a href="https://support.google.com/googleplay/answer/2479637" rel="noreferrer">${lang === 'en' ? 'Google Play refund policies' : 'Google Play 退款政策'}</a></li><li>${link('/privacy', lang, c.privacy)}</li></ul></section>` : '';
  return frame({ title: c[kind], description: intro, path: '/' + kind, lang, body: `<article class="prose"><p class="eyebrow">MENULET · 小酒单</p><h1>${c[kind]}</h1><p class="intro">${intro}</p>${legal ? `<p class="updated">${privacy ? c.privacyUpdated : c.updated}</p>` : ''}${sections}${providers}</article>` });
}
export function notFound(lang) { const c = siteCopy(lang); return frame({ title: c.notFound, description: c.notFoundText, path: '/', lang, status: 404, body: `<section class="prose missing"><p class="eyebrow">404</p><h1>${c.notFound}</h1><p class="intro">${c.notFoundText}</p>${link('/', lang, c.home, 'button')}</section>` }); }

export function editionPage(path, lang, dictionary, menu) {
  const tr = key => translated(key, lang, dictionary);
  const title = menu ? tr('酒单') : titles[lang].title;
  const name = r => recipeName(r, lang, dictionary);
  const description = menu ? menu.map(name).join(' · ') : tr('手边有什么？') + ' ' + tr('酒名、材料或口味');
  const body = editionBody({ list:menu ?? drinks, lang, title, name, escape, menu, hashes:assetHashes, index:recipeByID });
  return frame({ title, description, path, lang, body });
}

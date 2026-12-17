import { filmSizes } from '../.generated/assets.mjs';
import { filmFiles } from './films.mjs';
import { editionAssets, menuFromPath } from './edition.mjs';
import { editionPage, home, infoPage, recipePage, recipeByID, recipes, notFound } from './pages.mjs';
import { showcaseFiles } from './showcase.mjs';
import { locales, localeByID, localizedHref, resolveLocale, isLegalPath, legalLocale } from './locales.mjs';
export const association = { applinks: { apps: [], details: [{ appID: 'C8TM82D73W.com.ziweiliu.xiaojiudan', paths: ['/r/*'] }] } };
// Google Play app signing certificate; the app's manifest limits verified links to https://menulet.app/r/.
export const assetLinks = [{ relation: ['delegate_permission/common.handle_all_urls'], target: { namespace: 'android_app', package_name: 'com.ziweiliu.xiaojiudan', sha256_cert_fingerprints: ['36:CD:FB:06:30:CD:F8:27:14:75:AA:96:DF:10:98:AD:7A:49:15:F4:5A:20:AD:FD:17:8F:62:C2:33:05:58:7F'] } }];
const security = {
  'Content-Security-Policy': "default-src 'none'; script-src 'self'; connect-src https://us.i.posthog.com; style-src 'self'; font-src 'self'; img-src 'self'; base-uri 'none'; form-action 'none'; frame-ancestors 'none'",
  'X-Content-Type-Options': 'nosniff',
  'X-Frame-Options': 'DENY',
  'Referrer-Policy': 'no-referrer',
  'Permissions-Policy': 'camera=(), microphone=(), geolocation=(), payment=()',
  'Strict-Transport-Security': 'max-age=31536000'
};
const catalogFiles = locales.filter(l => !['en', 'zh-Hans'].includes(l.id)).map(l => `catalog/${l.id}.json`);
const assets = new Set([...filmFiles, ...showcaseFiles.map(file => 'showcase/' + file), ...catalogFiles, 'analytics.js', 'lang.js', 'motion.js', 'showcase.css', 'style.css', 'favicon.svg', 'grain.svg', 'app-icon.webp', 'appstore.webp', 'googleplay.webp', 'qr-invite.svg', 'qr-testflight.svg', 'InstrumentSerif-Regular.ttf', 'InstrumentSerif-Italic.ttf', 'InstrumentSans-Regular.ttf', 'InstrumentSans-Bold.ttf', 'fonts/wenkai-400.woff2', 'fonts/wenkai-500.woff2', 'fonts/caveat.woff2', 'OFL.txt', 'BarAssistant-LICENSE.txt']);
// Keep dictionaries in the asset binding, outside the Worker bundle. This cache
// is bounded by the supported locales, and failed loads are never retained.
const dictionaries = new Map();
async function loadDictionary(lang, env) {
  if (['en', 'zh-Hans'].includes(lang)) return {};
  if (!dictionaries.has(lang)) {
    const pending = env.ASSETS.fetch(new Request(`https://menulet.app/assets/catalog/${lang}.json`))
      .then(async result => {
        if (!result.ok) throw new Error('Catalog unavailable');
        return result.json();
      }).catch(error => { dictionaries.delete(lang); throw error; });
    dictionaries.set(lang, pending);
  }
  return dictionaries.get(lang);
}
const xmlHeader = '<?xml version="1.0" encoding="UTF-8"?>';
export function sitemap(lang) {
  const paths = ['/', '/explore', '/support', ...(['en', 'zh-Hans'].includes(lang) ? ['/privacy', '/terms'] : []), ...recipes.map(r => '/r/' + r.id)];
  return xmlHeader + '<urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">' + paths.map(path => `<url><loc>https://menulet.app${localizedHref(path, lang)}</loc></url>`).join('') + '</urlset>';
}
function response(body, request, type, status = 200, extra = {}) {
  return new Response(request.method === 'HEAD' ? null : body, { status, headers: { ...security, 'Content-Type': type, 'Cache-Control': status === 200 ? 'public, max-age=300' : 'no-store', ...extra } });
}
// Some static bindings ignore Range, including local dev. Honor single byte
// ranges for the three short films, especially the two-byte Safari probe.
// Only partial slices need a buffer. Build checks cap each film at 4 MiB.
async function filmResponse(result, headers, range, size) {
  headers.set('Accept-Ranges', 'bytes');
  const match = range && /^bytes=(\d*)-(\d*)$/.exec(range);
  if (result.status !== 200 || !size || !match || !(match[1] || match[2])) {
    return new Response(result.body, { status: result.status, headers });
  }
  const start = match[1] ? Number(match[1]) : Math.max(0, size - Number(match[2]));
  const end = match[1] && match[2] ? Math.min(size - 1, Number(match[2])) : size - 1;
  if (start > end) {
    await result.body.cancel();
    headers.set('Content-Range', `bytes */${size}`);
    headers.delete('Content-Length');
    return new Response(null, { status: 416, headers });
  }
  headers.set('Content-Range', `bytes ${start}-${end}/${size}`);
  headers.set('Content-Length', end - start + 1);
  const body = start === 0 && end === size - 1 ? result.body : (await result.arrayBuffer()).slice(start, end + 1);
  return new Response(body, { status: 206, headers });
}
export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    if (!['GET', 'HEAD'].includes(request.method)) return response('Method not allowed', request, 'text/plain; charset=utf-8', 405, { Allow: 'GET, HEAD' });
    const path = url.pathname;
    if (['/.well-known/apple-app-site-association', '/apple-app-site-association'].includes(path)) return response(JSON.stringify(association), request, 'application/json; charset=utf-8');
    if (path === '/.well-known/assetlinks.json') return response(JSON.stringify(assetLinks), request, 'application/json; charset=utf-8');
    if (path.startsWith('/assets/') && (assets.has(path.slice(8)) || editionAssets.has(path.slice(8)))) {
      const film = path.endsWith('.mp4') && request.method === 'GET';
      const range = film && request.headers.get('Range');
      const result = await env.ASSETS.fetch(new Request('https://menulet.app' + path, {
        method: request.method, headers: range ? { Range: range } : {}
      }));
      const headers = new Headers(result.headers);
      for (const [key, value] of Object.entries(security)) headers.set(key, value);
      headers.set('Cache-Control', 'public, max-age=3600');
      if (film) return filmResponse(result, headers, range, filmSizes[path.slice(8)]);
      return new Response(result.body, { status: result.status, headers });
    }
    if (path === '/robots.txt') return response('User-agent: *\nAllow: /\nSitemap: https://menulet.app/sitemap.xml\n', request, 'text/plain; charset=utf-8');
    if (path === '/sitemap.xml') return response(xmlHeader + '<sitemapindex xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">' + locales.map(l => `<sitemap><loc>https://menulet.app/sitemaps/${l.id}.xml</loc></sitemap>`).join('') + '</sitemapindex>', request, 'application/xml; charset=utf-8');
    const sitemapMatch = /^\/sitemaps\/([^/]+)\.xml$/.exec(path);
    if (sitemapMatch && localeByID.has(sitemapMatch[1])) return response(sitemap(sitemapMatch[1]), request, 'application/xml; charset=utf-8');
    let lang = resolveLocale(url.searchParams.get('lang'));
    // Policy originals are explicitly English / Simplified Chinese, never
    // English bodies with misleading foreign-language canonical/hreflang tags.
    if (isLegalPath(path)) lang = legalLocale(lang);
    if (url.searchParams.has('lang') && url.searchParams.get('lang') !== (lang === 'en' ? null : lang)) {
      return response('', request, 'text/plain; charset=utf-8', 308, { Location: 'https://menulet.app' + localizedHref(path, lang), 'Cache-Control': 'public, max-age=3600' });
    }
    let html, status = 200;
    const match = /^\/r\/([a-z0-9_-]+)$/.exec(path);
    const recipe = match && recipeByID.get(match[1]);
    const menu = menuFromPath(path, recipeByID);
    const explore = path === '/explore';
    let dictionary = {};
    if (path === '/' || recipe || explore || menu) {
      try { dictionary = await loadDictionary(lang, env); }
      catch { return response('Temporarily unavailable', request, 'text/plain; charset=utf-8', 503, { 'Retry-After': '60' }); }
    }
    if (path === '/') html = home(lang, dictionary);
    else if (explore || menu) html = editionPage(path, lang, dictionary, menu);
    else if (['/privacy', '/terms', '/support'].includes(path)) html = infoPage(path.slice(1), lang);
    else {
      if (recipe) html = recipePage(recipe, lang, dictionary);
      else { html = notFound(lang); status = 404; }
    }
    return response(html, request, 'text/html; charset=utf-8', status, { 'Content-Language': lang,
      ...(path === '/' ? { 'Content-Security-Policy': security['Content-Security-Policy'] + "; media-src 'self'" } : {}),
      ...(explore ? { 'Content-Security-Policy': security['Content-Security-Policy'].replace('connect-src ', "connect-src 'self' ") } : {})
    });
  }
};

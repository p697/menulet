// Redirects root-language URLs (no ?lang= query) to the visitor's preferred supported language
// on first visit, while respecting any language manually picked from the switcher.
(() => {
  const KEY = 'menulet_lang';
  const SUPPORTED = new Set(['en', 'zh-Hans', 'zh-Hant', 'ja', 'ko', 'de', 'es', 'tr', 'fr', 'pt-BR', 'ru', 'uk', 'vi', 'th', 'hi', 'es-MX', 'it', 'pt-PT', 'ar']);
  const LATAM_ES = new Set(['419', 'mx', 'ar', 'bo', 'cl', 'co', 'cr', 'cu', 'do', 'ec', 'gt', 'hn', 'ni', 'pa', 'pe', 'pr', 'py', 'sv', 'us', 'uy', 've']);
  const LEGAL = new Set(['/privacy', '/terms']);

  function matchTag(raw) {
    const tag = String(raw || '').trim().toLowerCase().replace(/_/g, '-');
    if (!tag) return null;
    const parts = tag.split('-');
    const base = parts[0];
    if (base === 'zh') {
      return parts.includes('hant') || parts.includes('tw') || parts.includes('hk') || parts.includes('mo') ? 'zh-Hant' : 'zh-Hans';
    }
    if (base === 'pt') return parts.slice(1).includes('pt') ? 'pt-PT' : 'pt-BR';
    if (base === 'es') return parts.slice(1).some(p => LATAM_ES.has(p)) ? 'es-MX' : 'es';
    return SUPPORTED.has(base) ? base : null;
  }

  function detect() {
    const list = Array.isArray(navigator.languages) && navigator.languages.length
      ? navigator.languages
      : [navigator.language];
    for (const item of list) {
      const matched = matchTag(item);
      if (matched) return matched;
    }
    return 'en';
  }

  function targetFor(lang, pathname) {
    if (LEGAL.has(pathname)) return lang.startsWith('zh') ? 'zh-Hans' : 'en';
    return lang;
  }

  try {
    const params = new URLSearchParams(location.search);
    if (!params.has('lang')) {
      let saved = null;
      try { saved = localStorage.getItem(KEY); } catch { /* Private browsing may disable storage. */ }
      const preferred = saved && SUPPORTED.has(saved) ? saved : detect();
      const target = targetFor(preferred, location.pathname);
      if (target && target !== 'en') {
        params.set('lang', target);
        location.replace(location.pathname + '?' + params.toString() + location.hash);
        return;
      }
    }
  } catch { /* Never block page rendering. */ }

  document.addEventListener('click', event => {
    const link = event.target && event.target.closest ? event.target.closest('[data-lang]') : null;
    if (!link) return;
    const chosen = link.getAttribute('data-lang');
    if (chosen && SUPPORTED.has(chosen)) {
      try { localStorage.setItem(KEY, chosen); } catch { /* Ignore storage errors. */ }
    }
  });
})();

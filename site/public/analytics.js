// One anonymous view per visible document. Only public page categories leave the site.
(() => {
  const token = '__MENUlet_PROJECT_TOKEN__';
  if (!token.startsWith('phc_')) return;
  if (location.hostname !== 'menulet.app' || navigator.doNotTrack === '1' || navigator.globalPrivacyControl) return;
  const page = location.pathname.startsWith('/r/') ? 'recipe' : location.pathname.slice(1) || 'home';
  if (!['home', 'recipe', 'support', 'terms', 'privacy'].includes(page)) return;
  function record() {
    if (document.visibilityState !== 'visible') return;
    document.removeEventListener('visibilitychange', record);
    let id = crypto.randomUUID();
    try {
      id = sessionStorage.getItem('menulet_visit') || id;
      sessionStorage.setItem('menulet_visit', id);
    } catch { /* Storage can be disabled in private browsing. */ }
    const properties = {
      distinct_id: id, platform: 'web', page, language: document.documentElement.lang,
      $process_person_profile: false, $geoip_disable: true
    };
    fetch('https://us.i.posthog.com/i/v0/e/', {
      method: 'POST', credentials: 'omit', referrerPolicy: 'no-referrer', keepalive: true,
      body: JSON.stringify({ api_key: token, event: 'page_viewed', properties })
    }).catch(() => {});
  }
  document.addEventListener('visibilitychange', record);
  record();
})();

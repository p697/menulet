// Official download destinations for Menulet.
// Setting stores.appStore swaps the iOS badge from the public TestFlight beta to the App Store
// and hides the TestFlight QR code and 3-step onboarding guide.
export const stores = {
  appStore: null,
  googlePlay: 'https://play.google.com/store/apps/details?id=com.ziweiliu.xiaojiudan'
};

export const beta = {
  invite: 'https://testflight.apple.com/join/C57sk5zc',
  testFlight: 'https://apps.apple.com/app/testflight/id899247664'
};

export const icons = {
  apple: '<svg width="28" height="28" viewBox="-1 -0.5 26 26" aria-hidden="true"><path fill="currentColor" d="M12.152 6.896c-.948 0-2.415-1.078-3.96-1.04-2.04.027-3.91 1.183-4.961 3.014-2.117 3.675-.546 9.103 1.519 12.09 1.013 1.454 2.208 3.09 3.792 3.039 1.52-.065 2.09-.987 3.935-.987 1.831 0 2.35.987 3.96.948 1.637-.026 2.676-1.48 3.676-2.948 1.156-1.688 1.636-3.325 1.662-3.415-.039-.013-3.182-1.221-3.22-4.857-.026-3.04 2.48-4.494 2.597-4.559-1.429-2.09-3.623-2.324-4.39-2.376-2-.156-3.675 1.09-4.61 1.09zM15.53 3.83c.843-1.012 1.4-2.427 1.245-3.83-1.207.052-2.662.805-3.532 1.818-.78.896-1.454 2.338-1.273 3.714 1.338.104 2.715-.688 3.559-1.701"/></svg>',
  down: '<svg width="16" height="16" viewBox="0 0 24 24" aria-hidden="true"><path d="M12 4V19M6 13L12 19L18 13"/></svg>',
  arrow: '<svg width="16" height="16" viewBox="0 0 24 24" aria-hidden="true"><path d="M7 17L17 7M8 7H17V16"/></svg>',
  next: '<svg width="18" height="18" viewBox="0 0 24 24" aria-hidden="true"><path d="M4 12H19M13 6L19 12L13 18"/></svg>'
};

const imgIcon = (file, size, lazy = false) =>
  `<img src="/assets/${file}" width="${size}" height="${size}" alt="" decoding="${lazy ? 'async' : 'sync'}"${lazy ? ' loading="lazy"' : ''}>`;

export function storeBadges(download, escape, { compact = false, lazy = false } = {}) {
  const badge = (icon, note, name, href, kind) => {
    const inner = `<span class="store-icon">${icon}</span><span class="store-text">${note ? `<small>${escape(note)}</small>` : ''}<b>${escape(name)}</b></span>`;
    return href
      ? `<a class="store store-${kind}" href="${escape(href)}" rel="noreferrer">${inner}</a>`
      : `<span class="store store-${kind} store-soon">${inner}</span>`;
  };
  const ios = stores.appStore
    ? badge(imgIcon('appstore.webp', 28, lazy), download.iosLive || '', 'App Store', stores.appStore, 'ios')
    : badge(icons.apple, download.iosBeta, 'TestFlight', beta.invite, 'ios');
  const android = badge(imgIcon('googleplay.webp', 28, lazy), download.androidLive, 'Google Play', stores.googlePlay, 'android');
  return `<div class="stores${compact ? ' stores-compact' : ''}">${ios}${android}</div>`;
}

export function qrCode(name, iconFile, { lazy = false, framed = false } = {}) {
  return `<span class="qr on-desk" aria-hidden="true"><img src="/assets/qr-${name}.svg" width="148" height="148" alt="" decoding="${lazy ? 'async' : 'sync'}"${lazy ? ' loading="lazy"' : ''}><span class="qr-badge${framed ? ' qr-badge-app' : ''}">${imgIcon(iconFile, 40, lazy)}</span></span>`;
}

export function heroScan(download, escape) {
  if (stores.appStore) return '';
  return `<div class="scan">${qrCode('invite', 'app-icon.webp', { framed: true })}<div class="scan-copy"><b class="on-desk">${escape(download.scan)}</b><a class="scan-how" href="#join">${escape(download.how)}${icons.down}</a></div></div>`;
}

export function joinGuide(join, escape) {
  if (stores.appStore) return '';
  const { title, get, open, install, note } = join;
  const stepLink = (href, label) => `<a class="step-link" href="${escape(href)}" rel="noreferrer">${escape(label)}${icons.arrow}</a>`;
  return `<div class="join-wrap" id="join">
    <h3 class="join-title">${escape(title)}</h3>
    <ol class="join">
      <li class="step">
        <span class="step-n">1</span>
        <div class="step-body">
          <b>${escape(get[0])}</b>
          <span class="step-note on-desk">${escape(get[3])}</span>
          <span class="step-note on-phone">${escape(get[1])}</span>
        </div>
        <div class="step-action">
          ${qrCode('testflight', 'appstore.webp')}
          <span class="on-phone">${stepLink(beta.testFlight, get[2])}</span>
        </div>
      </li>
      <li class="step">
        <span class="step-n">2</span>
        <div class="step-body">
          <b>${escape(open[0])}</b>
          <span class="step-note on-desk">${escape(open[1])}</span>
          <span class="step-note on-phone">${escape(open[2])}</span>
        </div>
        <div class="step-action">
          ${qrCode('invite', 'app-icon.webp', { framed: true })}
          <span class="on-phone">${stepLink(beta.invite, open[3])}</span>
        </div>
      </li>
      <li class="step">
        <span class="step-n">3</span>
        <div class="step-body">
          <b>${escape(install[0])}</b>
          <span class="step-note">${escape(install[1])}</span>
        </div>
        <div class="step-action">
          <span class="taps" aria-hidden="true"><span>${escape(install[2])}</span>${icons.next}<span>${escape(install[3])}</span></span>
        </div>
      </li>
    </ol>
    <p class="join-note">${escape(note)}</p>
  </div>`;
}

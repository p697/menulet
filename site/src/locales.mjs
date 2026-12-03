export const locales = [
  { id: 'en', label: 'English', catalog: 'en', capture: 'en-US', image: 'en', og: 'en_US' },
  { id: 'zh-Hans', label: '简体中文', image: 'zh', capture: 'zh-Hans', og: 'zh_CN' },
  { id: 'zh-Hant', label: '繁體中文', catalog: 'zh-Hant', capture: 'zh-Hant', og: 'zh_TW' },
  { id: 'ja', label: '日本語', catalog: 'ja', capture: 'ja', og: 'ja_JP' },
  { id: 'ko', label: '한국어', catalog: 'ko', capture: 'ko', og: 'ko_KR' },
  { id: 'de', label: 'Deutsch', catalog: 'de', capture: 'de-DE', og: 'de_DE' },
  { id: 'es', label: 'Español (España)', catalog: 'es', capture: 'es-ES', og: 'es_ES' },
  { id: 'tr', label: 'Türkçe', catalog: 'tr', capture: 'tr', og: 'tr_TR' },
  { id: 'fr', label: 'Français', catalog: 'fr-FR', capture: 'fr-FR', og: 'fr_FR' },
  { id: 'pt-BR', label: 'Português (Brasil)', catalog: 'pt-BR', capture: 'pt-BR', og: 'pt_BR' },
  { id: 'ru', label: 'Русский', catalog: 'ru-RU', capture: 'ru', og: 'ru_RU' },
  { id: 'uk', label: 'Українська', catalog: 'uk-UA', capture: 'uk', og: 'uk_UA' },
  { id: 'vi', label: 'Tiếng Việt', catalog: 'vi-VN', capture: 'vi', og: 'vi_VN' },
  { id: 'th', label: 'ไทย', catalog: 'th-TH', capture: 'th', og: 'th_TH' },
  { id: 'hi', label: 'हिन्दी', catalog: 'hi-IN', capture: 'hi', og: 'hi_IN' },
  { id: 'es-MX', label: 'Español (México)', catalog: 'es-419', capture: 'es-MX', og: 'es_MX' },
  { id: 'it', label: 'Italiano', catalog: 'it-IT', capture: 'it', og: 'it_IT' },
  { id: 'pt-PT', label: 'Português (Portugal)', catalog: 'pt-PT', capture: 'pt-PT', og: 'pt_PT' },
  { id: 'ar', label: 'العربية', catalog: 'ar', capture: 'ar-SA', og: 'ar_SA', dir: 'rtl' }
];
export const localeByID = new Map(locales.map(locale => [locale.id, locale]));
const aliases = new Map(locales.flatMap(locale => [
  [locale.id.toLowerCase(), locale.id],
  [locale.capture.toLowerCase(), locale.id],
  ...(locale.catalog ? [[locale.catalog.toLowerCase(), locale.id]] : [])
]));
export const resolveLocale = value => aliases.get(String(value ?? '').toLowerCase()) ?? 'en';
// Keep the original /r/* universal-link paths, including their language query.
export const localizedHref = (path, lang) => path + (lang === 'en' ? '' : '?lang=' + lang);
export const legalLanguages = ['en', 'zh-Hans'];
export const isLegalPath = path => path === '/privacy' || path === '/terms';
export const languagesForPath = path => isLegalPath(path) ? locales.filter(l => legalLanguages.includes(l.id)) : locales;
export const legalLocale = lang => lang.startsWith('zh') ? 'zh-Hans' : 'en';

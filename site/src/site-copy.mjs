import { copy } from './content.mjs';
import { localized } from './localized.mjs';

export const coreDownloads = {
  en: {
    download: {
      iosBeta: 'iOS public beta',
      iosLive: 'Download on',
      androidLive: 'Get it on',
      scan: 'Scan with iPhone or iPad to join TestFlight',
      how: 'New to TestFlight? 3 steps'
    },
    join: {
      title: 'Join the iOS beta in 3 steps',
      get: ['Get TestFlight', 'Apple’s free app for betas', 'Open App Store', 'Apple’s free beta app. Scan to get it.'],
      open: ['Open the invite', 'Scan this with your iPhone or iPad camera', 'Right here on your iPhone or iPad', 'Open invite'],
      install: ['Accept, then Install', 'Two taps, and Menulet lands on your Home Screen.', 'Accept', 'Install'],
      note: 'Requires iOS / iPadOS 26 or later. On Android, install directly from Google Play.'
    }
  },
  'zh-Hans': {
    download: {
      iosBeta: 'iOS 公测中',
      iosLive: '下载',
      androidLive: '现已上架',
      scan: 'iPhone / iPad 相机扫一扫，直接加入',
      how: '第一次用 TestFlight？3 步加入'
    },
    join: {
      title: '3 步加入 iOS 公测',
      get: ['装上 TestFlight', 'Apple 官方的测试 App，免费', '去 App Store', 'Apple 官方测试 App，扫码下载'],
      open: ['打开邀请', '用 iPhone 或 iPad 相机扫这个码', '在这台 iPhone 或 iPad 上直接打开', '打开邀请'],
      install: ['接受，再安装', '点完这两下，小酒单就住进主屏幕', '接受', '安装'],
      note: '需要 iOS / iPadOS 26 或更高版本；Android 用户可直接在 Google Play 安装正式版。'
    }
  }
};

export function siteCopy(lang, dictionary = {}) {
  const extra = localized[lang];
  const c = extra ? {
    ...copy.en, ...extra.ui,
    lang, brand: 'Menulet',
    coming: extra.available,
    download: extra.download,
    join: extra.join,
    full: extra.ui.all,
    zero: dictionary['无酒精'],
    footer: extra.close[0].replace('\n', ' '),
    explore: extra.explore,
    brandNote: extra.title.join(' '),
    fromMenu: extra.ui.recipes,
    taste: extra.ui.recipes,
    plusLink: 'Menulet Plus',
    recipeLabel: dictionary['配方'],
    garnish: dictionary['装饰']
  } : { ...copy[lang], ...coreDownloads[lang], ...({
    en: { skip: 'Skip to content', languages: 'Languages', explore: 'Explore the app', brandNote: 'your little cocktail menu', fromMenu: 'FROM THE LITTLE MENU', taste: 'A TASTE OF WHAT’S INSIDE', plusLink: 'About Menulet Plus', recipeLabel: 'Recipe', garnish: 'To garnish' },
    'zh-Hans': { skip: '跳到正文', languages: '语言', explore: '认识小酒单', brandNote: '一本自己的小酒单', fromMenu: '从小酒单里翻到的一杯', taste: '先尝一口小酒单', plusLink: '了解 Menulet Plus', recipeLabel: '配方', garnish: '装饰' }
  }[lang]) };
  return c;
}

export function localizedStory(lang) {
  const c = localized[lang];
  if (!c) return null;
  return {
    ...c,
    label: c.strip[0],
    menuCaption: c.menu[1].replace('\n', ' '),
    mixingLink: c.browse,
    createCaption: c.create[1].replace('\n', ' '),
    journalCaption: c.journal[1].replace('\n', ' '),
    alt: {
      home: `Menulet · ${c.title.join(' ')} · ${c.cabinet[2]}`,
      cabinet: c.cabinet[2], menu: c.menu[2], mixing: c.mixing[2],
      create: c.create[2], journal: c.journal[2], ipad: c.ipad[2]
    }
  };
}

const units = ['drop', 'scoop', 'cm', 'dash', 'barspoon', 'tsp', 'piece', 'slice', 'wedge', 'leaf', 'sprig', 'pinch', 'cube'];
export const localizedUnit = (unit, lang) => localized[lang]?.units[units.indexOf(unit)];

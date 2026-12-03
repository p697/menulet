import { copy } from './content.mjs';
import { localized } from './localized.mjs';

export function siteCopy(lang, dictionary = {}) {
  const extra = localized[lang];
  const c = extra ? {
    ...copy.en, ...extra.ui,
    lang, brand: 'Menulet',
    coming: extra.available,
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
  } : { ...copy[lang], ...({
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

// Web-sized copies of approved store artwork and real native app captures.
import { locales, localeByID } from './locales.mjs';
import { coreDownloads, localizedStory } from './site-copy.mjs';
import { storeBadges, heroScan, joinGuide } from './downloads.mjs';
import sources from '../showcase-sources.json' with { type: 'json' };
const imageSizes = new Map(sources.assets.map(image => [image.file, image]));
export const showcaseFiles = [
  'bar.webp', 'garden.webp', 'mixing-art.webp',
  ...locales.flatMap(locale =>
    ['home', 'cabinet', 'menu', 'mixing', 'journal', 'create', 'ipad'].map(name => `${name}-${locale.image ?? locale.id}.webp`))
];

const editorial = {
  en: {
    label: 'A HOME BAR COMPANION · IPHONE, IPAD & ANDROID',
    title: ['A little bar.', 'A lot of you.'],
    intro: 'A few bottles. Your favorite people. Something good to make. Meet the little cocktail companion that brings it all together.',
    explore: 'Step inside', browse: 'Find a recipe', available: 'iOS Beta · Google Play',
    strip: ['For iPhone, iPad & Android', '19 app languages', 'Free to start. No ads.'],
    download: coreDownloads.en.download,
    join: coreDownloads.en.join,
    cabinet: ['01 / YOUR HOME BAR', 'Good evenings start\nwith what you have.', 'Keep your bottles and everyday ingredients in one place. Menulet finds the cocktails you can already make, so the next good idea might be sitting on your shelf.', ['A cabinet that feels like yours', 'Recipes matched to your ingredients', 'Optional photo recognition to add bottles']],
    menu: ['02 / THE LITTLE MENU', 'You’re the host.\nMake it your menu.', 'Choose the drinks, give the evening a name, and make a menu worth keeping. Watercolor illustrations turn your selection into something you’ll want to share.', ['Choose your cocktails', 'Make the design your own', 'Export it. Share it. Set the table.']],
    menuCaption: 'Five good drinks. One very good evening.',
    mixing: ['03 / LEARN THE POUR', 'A little guidance.\nA very good drink.', 'Watch each ingredient go in, with the measure right beside it. Follow the animation at your own pace, from the first pour to the finishing touch.', ['Clear quantities in ml and US fl oz', 'Step-by-step mixing animations', 'Classic recipes, ready when you are']],
    mixingLink: 'Read the Margarita recipe',
    create: ['04 / MAKE IT YOURS', 'A cocktail that\nlooks like you.', 'Choose a glass, mix a color, add a garnish. Write your own recipe and give it a name. There’s room here for a drink nobody’s made before.'],
    createCaption: 'Twilight Garden · a little lavender, a little imagination.',
    journal: ['05 / KEEP THE EVENING', 'Some drinks deserve\na second chapter.', 'A calendar of the cocktails you’ve made, with ratings and notes to remember what worked. Keep the small changes that make a recipe yours.'],
    journalCaption: 'A little diary, one glass at a time.',
    ipad: ['ROOM TO SPREAD OUT', 'At home on your iPad.', 'Your recipes and the details, side by side. A little more room to browse, plan the menu, and make something good.'],
    close: ['Your next good evening\nstarts with a little menu.', 'Download on Google Play, or join the public iOS beta on TestFlight.'],
    alt: {
      home: 'Menulet on iPhone, showing cocktails that match the ingredients in your cabinet',
      cabinet: 'Your bottles and ingredients organized in the Menulet cabinet',
      menu: 'A five-drink watercolor menu exported from Menulet',
      mixing: 'Margarita tutorial showing 20 ml of Triple Sec being poured',
      create: 'Twilight Garden in the recipe editor, with glass, color and texture controls',
      journal: 'Cocktail diary with a calendar, ratings and tasting notes',
      ipad: 'Menulet on iPad with the recipe list and Margarita details side by side'
    }
  },
  'zh-Hans': {
    label: '给家里的好时光 · IPHONE、IPAD 与 ANDROID',
    title: ['把日子，', '调成喜欢的味道。'],
    intro: '几瓶喜欢的酒，几个合拍的人。用一本小酒单，把家里的平常夜晚，过得有滋有味。',
    explore: '走进小酒馆', browse: '先挑一杯', available: 'iOS 公测中 · Google Play 已上架',
    strip: ['支持 iPhone、iPad 与 Android', 'App 支持 19 种语言', '免费开始，没有广告'],
    download: coreDownloads['zh-Hans'].download,
    join: coreDownloads['zh-Hans'].join,
    cabinet: ['01 / 私人酒柜', '下一杯的灵感，\n就在你的酒柜里。', '把家里的酒和日常材料放进酒柜，小酒单帮你找出现在就能调的配方。不必先添置一整间酒吧，也能从手边的几瓶开始。', ['把酒和原料，收拾得井井有条', '按已有材料，找到今晚能调的一杯', '也可以拍照识瓶，确认后轻松入柜']],
    menu: ['02 / 你的招牌酒单', '今晚你做东，\n酒单当然听你的。', '挑几款喜欢的酒，给今晚起个名字。用水彩插画和喜欢的版式，做一张属于自己的酒单。发给朋友，或摆上餐桌，都是一份小小的仪式感。', ['选进今晚想喝的几款酒', '自定义标题，搭配喜欢的风格', '导出、分享，把小酒馆开在家里']],
    menuCaption: '五杯喜欢的，留给今晚的好朋友。',
    mixing: ['03 / 跟着动画学调酒', '每一步看得见，\n每一杯有把握。', '哪一瓶、多少毫升、什么时候加入，都放在眼前。跟着动画慢慢调，从第一份材料到最后一片装饰，把喜欢的味道亲手做出来。', ['毫升与美制盎司，用量清清楚楚', '一步步看加料、调和与装饰', '从玛格丽特这样的经典开始']],
    mixingLink: '先看看玛格丽特的配方',
    create: ['04 / 捏一杯自己的', '这个颜色，\n很像今天的心情。', '挑一个杯子，捏出喜欢的颜色，放上花朵或迷迭香。写下配方，再起一个只属于它的名字。你的灵感，值得拥有自己的那一杯。'],
    createCaption: '暮色花园 · 把一点淡紫色，调进想象里。',
    journal: ['05 / 记下每一杯', '好喝的那次，\n下次还找得到。', '在日历里留下一杯酒，记下评分、口感和这次的小改动。那些“刚刚好”的比例，和一起喝酒的好时光，都有地方收藏。'],
    journalCaption: '一杯一页，慢慢写成自己的调酒日记。',
    ipad: ['给灵感，多一点空间', '在 iPad 上，慢慢展开。', '一边翻配方，一边看详情。更宽敞的画面，让挑酒、准备材料和安排今晚的酒单，都从容一点。'],
    close: ['下一段好时光，\n从一张小酒单开始。', 'Android 现已上架 Google Play，iPhone 与 iPad 可通过 TestFlight 免费加入公测。'],
    alt: {
      home: '小酒单 iPhone 首页，根据酒柜原料展示今晚能调的鸡尾酒',
      cabinet: '私人酒柜里按类别陈列的酒瓶和原料',
      menu: '小酒单原生导出的五款鸡尾酒水彩招牌酒单',
      mixing: '玛格丽特调酒动画，正在加入 20 毫升橙味利口酒',
      create: '暮色花园的配方编辑器，展示杯型、淡紫色酒液与质感选项',
      journal: '调酒日历、评分与口感记录',
      ipad: 'iPad 上并排展示的配方列表与玛格丽特详情'
    }
  }
};

export function showcase(lang, escape, href) {
  const c = editorial[lang] ?? localizedStory(lang);
  const locale = localeByID.get(lang).image ?? lang;
  const lines = value => value.split('\n').map(escape).join('<br>');
  const picture = (name, options = '') => {
    const { width, height } = imageSizes.get(`${name}-${locale}.webp`);
    const attrs = options || 'loading="lazy" decoding="async"';
    return `<img src="/assets/showcase/${name}-${locale}.webp" width="${width}" height="${height}" alt="${escape(c.alt[name])}" ${attrs}>`;
  };
  const phone = (name, eager = false) => `<div class="phone">${picture(name, eager ? 'fetchpriority="high" decoding="sync"' : '')}</div>`;
  const text = (key, extra = '') => `<div class="chapter-copy"><p class="eyebrow">${c[key][0]}</p><h2>${lines(c[key][1])}</h2><p class="chapter-description">${escape(c[key][2])}</p>${c[key][3] ? `<ul class="chapter-list">${c[key][3].map(item => `<li>${escape(item)}</li>`).join('')}</ul>` : ''}${extra}</div>`;
  return {
    title: lang === 'en' ? 'Cocktail recipes, your home bar & personal menus' : lang === 'zh-Hans' ? '鸡尾酒配方、私人酒柜与个性化酒单' : `${c.ui.all} · iPhone, iPad & Android`,
    description: c.intro,
    opening: `
      <section class="welcome" aria-labelledby="welcome-title">
        <div class="welcome-grid">
          <div class="welcome-copy">
            <p class="eyebrow">${escape(c.label)}</p>
            <h1 id="welcome-title">${escape(c.title[0])}<br><em>${escape(c.title[1])}</em></h1>
            <p class="intro">${escape(c.intro)}</p>
            <div class="welcome-download" id="download">
              ${storeBadges(c.download, escape)}
              ${heroScan(c.download, escape)}
            </div>
            <div class="welcome-secondary"><a class="quiet-link" href="#your-bar">${escape(c.explore)}<span aria-hidden="true"> ↓</span></a><span class="secondary-sep" aria-hidden="true">·</span><a class="quiet-link" href="#menu">${escape(c.browse)}<span aria-hidden="true"> ↗</span></a></div>
          </div>
          <div class="welcome-stage">
            <div class="hero-phone">${phone('home', true)}</div>
          </div>
        </div>
        <div class="welcome-backdrop" aria-hidden="true">
          <img class="bar-art" src="/assets/showcase/bar.webp" width="1920" height="823" alt="" fetchpriority="high" decoding="sync">
        </div>
      </section>
      <div class="colophon">${c.strip.map(t => `<span>${t}</span>`).join('')}</div>
      <section class="chapter cabinet-chapter" id="your-bar">
        ${text('cabinet')}
        <figure class="cabinet-stage">${phone('cabinet')}<figcaption>${c.strip[0]}</figcaption></figure>
      </section>
      <section class="chapter menu-chapter" id="your-menu">
        <figure class="menu-stage"><div class="menu-print">${picture('menu')}</div><figcaption>${c.menuCaption}</figcaption></figure>
        ${text('menu')}
      </section>
      <section class="chapter mixing-chapter" id="learn">
        ${text('mixing', `<a class="text-link" href="${href('/r/margarita', lang)}">${c.mixingLink} ↗</a>`)}
        <div class="mixing-stage"><img class="stage-art" src="/assets/showcase/mixing-art.webp" width="900" height="1956" alt="" loading="lazy" decoding="async">${phone('mixing')}</div>
      </section>
      <div class="personal-chapters">
        <section class="personal create-chapter" id="create">${text('create')}<figure class="create-stage"><img class="stage-art" src="/assets/showcase/garden.webp" width="900" height="1955" alt="" loading="lazy" decoding="async">${phone('create')}<figcaption>${c.createCaption}</figcaption></figure></section>
        <section class="personal journal-chapter">${text('journal')}<figure class="journal-stage">${phone('journal')}<figcaption>${c.journalCaption}</figcaption></figure></section>
      </div>
      <section class="ipad-chapter"><div class="chapter-copy"><p class="eyebrow">${c.ipad[0]}</p><h2>${c.ipad[1]}</h2><p class="chapter-description">${c.ipad[2]}</p></div><div class="tablet">${picture('ipad', 'class="tablet-screen" loading="lazy" decoding="async"')}</div></section>`,
    closing: `<section class="invitation"><p class="eyebrow">MENULET · ${escape(c.available)}</p><h2>${lines(c.close[0])}</h2><p class="invitation-lead">${escape(c.close[1])}</p><div class="invitation-stores">${storeBadges(c.download, escape)}</div>${joinGuide(c.join, escape)}<a class="quiet-link invitation-browse" href="#menu">${escape(c.browse)}<span aria-hidden="true"> ↑</span></a></section>`
  };
}

// Web-sized copies of approved store artwork and real native app captures.
import { locales, localeByID } from './locales.mjs';
import { coreDownloads, localizedStory } from './site-copy.mjs';
import { storeBadges, heroScan, heroMobileGuide, joinGuide } from './downloads.mjs';
import sources from '../showcase-sources.json' with { type: 'json' };
const imageSizes = new Map(sources.assets.map(image => [image.file, image]));
export const showcaseFiles = [
  'bar.webp', 'garden.webp', 'mixing-art.webp',
  ...locales.flatMap(locale =>
    ['home', 'cabinet', 'menu', 'mixing', 'journal', 'create', 'ipad'].map(name => `${name}-${locale.image ?? locale.id}.webp`))
];

const inkCircle = '<svg class="ink-circle" viewBox="0 0 220 80" preserveAspectRatio="none" aria-hidden="true"><path pathLength="1" d="M18 44 C 22 16, 120 6, 186 18 C 222 26, 214 60, 150 68 C 92 75, 18 70, 8 46 C 2 30, 40 14, 112 12"/></svg>';

const editorial = {
  en: {
    label: 'A HOME BAR COMPANION · IPHONE, IPAD & ANDROID',
    title: ['A little bar.', 'A lot of you.'],
    intro: 'A few bottles. Your favorite people. Something good to make. Meet the little cocktail companion that brings it all together.',
    explore: 'Step inside', browse: 'Find a recipe', available: 'iOS Beta · Google Play',
    qrLabel: 'Scan',
    scribble: ['Ready tonight:', '17', 'drinks'],
    strip: ['For iPhone, iPad & Android', '19 app languages', 'Free to start. No ads.'],
    facts: [
      [null, 'Classic & original recipes\nAvailable offline'],
      ['19', 'App languages\nRecipes translated too'],
      ['3', 'Platforms\niPhone · iPad · Android'],
      ['0', 'Ads or clutter\nFree to start']
    ],
    eveningHead: ['ONE EVENING, FOUR MOMENTS', 'From opening the cabinet,\nto remembering the pour.'],
    download: coreDownloads.en.download,
    join: coreDownloads.en.join,
    cabinet: ['01 / YOUR HOME BAR', 'Good evenings start\nwith what you have.', 'Keep your bottles and everyday ingredients in one place. Menulet finds the cocktails you can already make, so the next good idea might be sitting on your shelf.', ['A cabinet that feels like yours', 'Recipes matched to your ingredients', 'Optional photo recognition to add bottles']],
    menu: ['02 / THE LITTLE MENU', 'You’re the host.\nMake it your menu.', 'Choose the drinks, give the evening a name, and make a menu worth keeping. Watercolor illustrations turn your selection into something you’ll want to share.', ['Choose your cocktails', 'Make the design your own', 'Export it. Share it. Set the table.']],
    menuNotes: ['Name the evening', 'Watercolor art,\nset automatically', 'Pick tonight’s\nfavorites', 'Export · Share · Print'],
    menuCaption: 'Five good drinks. One very good evening.',
    mixing: ['03 / LEARN THE POUR', 'A little guidance.\nA very good drink.', 'Watch each ingredient go in, with the measure right beside it. Follow the animation at your own pace, from the first pour to the finishing touch.', ['Clear quantities in ml and US fl oz', 'Step-by-step mixing animations', 'Classic recipes, ready when you are']],
    mixingLink: 'Read the Margarita recipe',
    create: ['04 / MAKE IT YOURS', 'A cocktail that\nlooks like you.', 'Choose a glass, mix a color, add a garnish. Write your own recipe and give it a name. There’s room here for a drink nobody’s made before.', ['Mix glass, color, ice & texture', 'Write your own recipe & ratios', 'Keep it right beside the classics']],
    createCaption: 'Twilight Garden · a little lavender, a little imagination.',
    journal: ['05 / KEEP THE EVENING', 'Some drinks deserve\na second chapter.', 'A calendar of the cocktails you’ve made, with ratings and notes to remember what worked. Keep the small changes that make a recipe yours.', ['A calendar of every pour', 'Ratings, notes & small tweaks', 'A little diary, one glass at a time']],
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
    label: '一本给家里的小酒单 · IPHONE · IPAD · ANDROID',
    title: ['把日子，', '调成喜欢的味道。'],
    intro: '几瓶喜欢的酒，几个合拍的人。用一本小酒单，把家里的平常夜晚，过得有滋有味。',
    explore: '走进小酒馆', browse: '先挑一杯', available: 'iOS 公测中 · Google Play 已上架',
    qrLabel: '扫码',
    scribble: ['今晚能调', '17', '杯'],
    strip: ['支持 iPhone、iPad 与 Android', 'App 支持 19 种语言', '免费开始，没有广告'],
    facts: [
      [null, '款经典与原创配方\n离线也能翻'],
      ['19', '种界面语言\n配方一起翻译'],
      ['3', '个平台\niPhone · iPad · Android'],
      ['0', '条广告\n免费开始']
    ],
    eveningHead: ['一个晚上，四个时刻', '从打开酒柜，\n到记下这一杯。'],
    download: coreDownloads['zh-Hans'].download,
    join: coreDownloads['zh-Hans'].join,
    cabinet: ['01 · 私人酒柜', '下一杯的灵感，\n就在你的酒柜里。', '把家里的酒和日常材料放进酒柜，小酒单帮你找出现在就能调的配方。不必先添置一整间酒吧，也能从手边的几瓶开始。', ['把酒和原料，收拾得井井有条', '按已有材料，找到今晚能调的一杯', '也可以拍照识瓶，确认后轻松入柜']],
    menu: ['你的招牌酒单', '今晚你做东，\n酒单当然听你的。', '挑几款喜欢的酒，给今晚起个名字。用水彩插画和喜欢的版式，做一张属于自己的酒单。发给朋友，或摆上餐桌，都是一份小小的仪式感。', ['选进今晚想喝的几款酒', '自定义标题，搭配喜欢的风格', '导出、分享，把小酒馆开在家里']],
    menuNotes: ['给今晚起个名字', '水彩插画，\n自动排好版', '选进今晚\n想喝的几款', '导出 · 分享 · 打印'],
    menuCaption: '五杯喜欢的，留给今晚的好朋友。',
    mixing: ['02 · 跟着动画学调酒', '每一步看得见，\n每一杯有把握。', '哪一瓶、多少毫升、什么时候加入，都放在眼前。跟着动画慢慢调，从第一份材料到最后一片装饰，把喜欢的味道亲手做出来。', ['毫升与美制盎司，用量清清楚楚', '一步步看加料、调和与装饰', '从玛格丽特这样的经典开始']],
    mixingLink: '先看看玛格丽特的配方',
    create: ['03 · 捏一杯自己的', '这个颜色，\n很像今天的心情。', '挑一个杯子，捏出喜欢的颜色，放上花朵或迷迭香。写下配方，再起一个只属于它的名字。你的灵感，值得拥有自己的那一杯。', ['杯型、颜色、冰与质感随心搭', '写下自己的配方与比例', '收进酒单，和经典放在一起']],
    createCaption: '暮色花园 · 把一点淡紫色，调进想象里。',
    journal: ['04 · 记下每一杯', '好喝的那次，\n下次还找得到。', '在日历里留下一杯酒，记下评分、口感和这次的小改动。那些“刚刚好”的比例，和一起喝酒的好时光，都有地方收藏。', ['按日历回看每一杯', '评分、口感与小改动', '一杯一页，慢慢写成调酒日记']],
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

export function showcase(lang, escape, href, drinkCount) {
  const c = editorial[lang] ?? localizedStory(lang);
  const locale = localeByID.get(lang).image ?? lang;
  const lines = value => value.split('\n').map(escape).join('<br>');
  const picture = (name, options = '') => {
    const { width, height } = imageSizes.get(`${name}-${locale}.webp`);
    const attrs = options || 'loading="lazy" decoding="async"';
    return `<img src="/assets/showcase/${name}-${locale}.webp" width="${width}" height="${height}" alt="${escape(c.alt[name])}" ${attrs}>`;
  };
  const phone = (name, eager = false) => `<div class="phone">${picture(name, eager ? 'fetchpriority="high" decoding="sync"' : '')}</div>`;

  // Hero headline with signature hand-drawn red circle in zh-Hans and en.
  let heroLine2 = `<em>${escape(c.title[1])}</em>`;
  if (lang === 'zh-Hans') {
    heroLine2 = `调成<span class="circled">喜欢的${inkCircle}</span>味道。`;
  } else if (lang === 'en') {
    heroLine2 = `<span class="circled">A lot${inkCircle}</span> of you.`;
  }

  const facts = c.facts?.map(([num, text]) => [num ?? String(drinkCount), text]) ?? [
    [String(drinkCount), c.ui.all],
    ['19', c.strip[1]],
    ['3', c.strip[0]],
    ['0', c.strip[2]]
  ];

  const momentsData = [
    { key: 'cabinet', time: '18:30', step: 0, id: '' },
    { key: 'mixing', time: '19:15', step: 1, id: 'learn', extra: `<a class="ink-link" href="${href('/r/margarita', lang)}">${escape(c.mixingLink)}<span aria-hidden="true">↗</span></a>` },
    { key: 'create', time: '20:40', step: 2, id: 'create' },
    { key: 'journal', time: '23:10', step: 3, id: '' }
  ];

  const renderMoment = ({ key, time, step, id, extra = '' }) => {
    const item = c[key];
    return `<article class="moment" data-step="${step}"${id ? ` id="${id}"` : ''}>
      <span class="clock" aria-hidden="true">${time}</span>
      <p class="kicker red">${escape(item[0])}</p>
      <h3>${lines(item[1])}</h3>
      <p class="body">${escape(item[2])}</p>
      ${item[3] ? `<ul class="ticks">${item[3].map(li => `<li>${escape(li)}</li>`).join('')}</ul>` : ''}
      ${extra}
      <div class="moment-phone moment-phone-${step}">${phone(key)}</div>
    </article>`;
  };

  const menuNotesHtml = c.menuNotes ? `
    <p class="note note-1" data-reveal>${lines(c.menuNotes[0])}<svg viewBox="0 0 160 60" aria-hidden="true"><path pathLength="1" d="M6 34 C 50 8, 110 6, 150 26"/><path pathLength="1" d="M136 14 L151 27 L134 36"/></svg></p>
    <p class="note note-2" data-reveal>${lines(c.menuNotes[1])}<svg viewBox="0 0 160 60" aria-hidden="true"><path pathLength="1" d="M154 30 C 110 54, 50 54, 10 30"/><path pathLength="1" d="M26 22 L9 30 L24 42"/></svg></p>
    <p class="note note-3" data-reveal>${lines(c.menuNotes[2])}<svg viewBox="0 0 160 60" aria-hidden="true"><path pathLength="1" d="M6 18 C 46 50, 104 52, 150 30"/><path pathLength="1" d="M134 22 L151 30 L138 44"/></svg></p>
    <p class="note note-4" data-reveal>${lines(c.menuNotes[3])}<svg viewBox="0 0 160 60" aria-hidden="true"><path pathLength="1" d="M150 12 C 110 40, 60 48, 12 40"/><path pathLength="1" d="M28 30 L11 40 L27 52"/></svg></p>
  ` : '';

  const scribbleHtml = c.scribble ? `<p class="scribble" data-reveal data-d="6">${escape(c.scribble[0])} <b>${escape(c.scribble[1])}</b> ${escape(c.scribble[2])}<svg viewBox="0 0 130 70" aria-hidden="true"><path pathLength="1" d="M118 10 C 96 44, 56 58, 12 52"/><path pathLength="1" d="M26 42 L10 52 L25 62"/></svg></p>` : '';

  const ipadMeta = imageSizes.get(`ipad-${locale}.webp`);
  const screenImg = name => {
    const { width, height } = imageSizes.get(`${name}-${locale}.webp`);
    return `<img class="screen" src="/assets/showcase/${name}-${locale}.webp" width="${width}" height="${height}" alt="" loading="lazy" decoding="async">`;
  };

  return {
    title: lang === 'en' ? 'Cocktail recipes, your home bar & personal menus' : lang === 'zh-Hans' ? '鸡尾酒配方、私人酒柜与个性化酒单' : `${c.ui.all} · iPhone, iPad & Android`,
    description: c.intro,
    opening: `
      <section class="hero" aria-labelledby="welcome-title">
        <div class="hero-copy">
          <p class="kicker" data-reveal><span class="pulse" aria-hidden="true"></span>${escape(c.label)}</p>
          <h1 class="hero-title" id="welcome-title">
            <span class="line"><span data-d="1">${escape(c.title[0])}</span></span>
            <span class="line"><span data-d="2">${heroLine2}</span></span>
          </h1>
          <p class="lede" data-reveal data-d="3">${escape(c.intro)}</p>
          <div class="cta" data-reveal data-d="4">
            ${storeBadges(c.download, escape)}
            ${heroScan(c.download, escape, c.qrLabel ?? 'QR')}
          </div>
          ${heroMobileGuide(c.download, escape)}
        </div>
        <div class="stage" id="stage">
          <div class="stage-scene">
            <img class="stage-art" src="/assets/showcase/bar.webp" width="1920" height="823" alt="" fetchpriority="high" decoding="sync">
            <div class="stage-shade" aria-hidden="true"></div>
          </div>
          <div class="stage-phone">${phone('home', true)}</div>
          ${scribbleHtml}
        </div>
      </section>

      <section class="facts" aria-label="${escape(c.explore)}">
        ${facts.map(([num, desc], i) => `<div class="fact" data-reveal data-d="${i}"><b${Number(num) > 0 ? ` data-count="${escape(num)}"` : ''}>${escape(num)}</b><span>${lines(desc)}</span></div>`).join('')}
      </section>

      <section class="evening" id="your-bar" data-step="0">
        ${c.eveningHead ? `<div class="section-head center"><p class="kicker" data-reveal>${escape(c.eveningHead[0])}</p><h2 data-reveal data-d="1">${lines(c.eveningHead[1])}</h2></div>` : ''}
        <div class="evening-body">
          <div class="moments">
            ${momentsData.map(renderMoment).join('')}
          </div>
          <div class="evening-stage" aria-hidden="true">
            <div class="stage-sticky">
              <div class="wash wash-0"></div>
              <img class="wash wash-1" src="/assets/showcase/mixing-art.webp" width="900" height="1956" alt="" loading="lazy" decoding="async">
              <img class="wash wash-2" src="/assets/showcase/garden.webp" width="900" height="1955" alt="" loading="lazy" decoding="async">
              <div class="wash wash-3"></div>
              <div class="phone phone-lg">
                ${screenImg('cabinet')}
                ${screenImg('mixing')}
                ${screenImg('create')}
                ${screenImg('journal')}
              </div>
              <ol class="rail">
                <li><i></i>18:30</li><li><i></i>19:15</li><li><i></i>20:40</li><li><i></i>23:10</li>
              </ol>
            </div>
          </div>
        </div>
      </section>

      <section class="menu-feature" id="your-menu">
        <div class="section-head center">
          <p class="kicker red" data-reveal>${escape(c.menu[0])}</p>
          <h2 data-reveal data-d="1">${lines(c.menu[1])}</h2>
          <p class="body" data-reveal data-d="2">${escape(c.menu[2])}</p>
        </div>
        <div class="menu-table" id="menu-table">
          <figure class="menu-card" id="menu-card">
            ${picture('menu')}
          </figure>
          ${menuNotesHtml}
        </div>
        <p class="menu-cap" data-reveal>${escape(c.menuCaption)}</p>
      </section>

      <section class="ipad" id="ipad">
        <div class="section-head center">
          <p class="kicker" data-reveal>${escape(c.ipad[0])}</p>
          <h2 data-reveal data-d="1">${lines(c.ipad[1])}</h2>
          <p class="body" data-reveal data-d="2">${escape(c.ipad[2])}</p>
        </div>
        <div class="tablet-wrap" id="tablet">
          <div class="tablet">
            <img class="tablet-screen" src="/assets/showcase/ipad-${locale}.webp" width="${ipadMeta.width}" height="${ipadMeta.height}" alt="${escape(c.alt.ipad)}" loading="lazy" decoding="async">
          </div>
        </div>
      </section>`,
    closing: `
      <div class="dusk" aria-hidden="true"></div>
      <section class="night" id="download">
        <div class="glow" aria-hidden="true"></div>
        <div class="bubbles" aria-hidden="true"><i></i><i></i><i></i><i></i><i></i><i></i><i></i><i></i></div>
        <img class="night-icon" src="/assets/app-icon.webp" width="96" height="96" alt="" loading="lazy" decoding="async" data-reveal>
        <p class="kicker night-kicker" data-reveal>MENULET · ${escape(c.available)}</p>
        <h2 data-reveal data-d="1">${lines(c.close[0])}</h2>
        <p class="body" data-reveal data-d="2">${escape(c.close[1])}</p>
        <div class="cta center" data-reveal data-d="3">
          ${storeBadges(c.download, escape, { lazy: true, light: true })}
        </div>
        ${joinGuide(c.join, escape)}
        <a class="quiet-link invitation-browse" href="#menu">${escape(c.browse)}<span aria-hidden="true"> ↑</span></a>
      </section>`
  };
}

// Web-sized copies of the coastal illustration, in-app backdrops and native captures.
import { locales, localeByID } from './locales.mjs';
import { coreDownloads, localizedStory } from './site-copy.mjs';
import { storeBadges, heroScan, heroMobileGuide, joinGuide } from './downloads.mjs';
import sources from '../showcase-sources.json' with { type: 'json' };
const imageSizes = new Map(sources.assets.map(image => [image.file, image]));
export const showcaseFiles = [
  'bar.webp', 'coast.webp', 'dusk.webp',
  ...locales.flatMap(locale =>
    ['home', 'cabinet', 'menu', 'mixing', 'journal', 'create', 'ipad'].map(name => `${name}-${locale.image ?? locale.id}.webp`))
];

// Coordinates follow the 1774 × 887 cover. Keep the light and fizz registered
// to the painted glass even when the phone crops out most of the coast.
const reflections = [[880,472],[948,488],[1020,453],[825,517],[985,529],[933,394]];
const highlights = [[1084,253],[1284,449],[1120,676],[1529,327],[1404,645],[1005,731]];
const sunlight = `<svg class="sunlight" viewBox="0 0 1774 887" fill="white" aria-hidden="true">
  ${reflections.map(([x,y]) => `<g transform="translate(${x} ${y})"><path class="ripple" d="M-30 0Q-3 -4 28 0Q-4 3 -30 0M-9 7L13 6L3 9Z"/></g>`).join('')}
  ${highlights.map(([x,y]) => `<g transform="translate(${x} ${y})"><path class="glint" d="M0 -24Q2 -2 17 0Q2 2 0 24Q-2 2 -17 0Q-2 -2 0 -24"/></g>`).join('')}
  ${[1111,1174,1220,1260,1383,1435,1486,1512].map((x,i) =>
    `<g transform="translate(${x} ${i < 4 ? 610 : 592})"><circle class="fizz" r="4"/><circle class="fizz" cx="10" cy="-38" r="2.6"/></g>`).join('')}
</svg>`;

const editorial = {
  en: {
    label: 'MENULET · IPHONE, IPAD & ANDROID',
    title: ['A little bar.', 'A lot of you.'],
    intro: 'Find a cocktail with the bottles you have. Watch the pour in 3D, then share a menu with friends.',
    explore: 'Step inside', browse: 'Find a recipe', available: 'iOS Beta · Google Play',
    qrLabel: 'Scan',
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
    cabinet: ['YOUR HOME BAR', 'Good evenings start\nwith what you have.', 'Keep your bottles and everyday ingredients in one place. Menulet finds the cocktails you can already make, so the next good idea might be sitting on your shelf.', ['A cabinet that feels like yours', 'Recipes matched to your ingredients', 'Optional photo recognition to add bottles']],
    menu: ['THE LITTLE MENU', 'You’re the host.\nMake it your menu.', 'Choose the drinks, give the evening a name, and make a menu worth keeping. Watercolor illustrations turn your selection into something you’ll want to share.'],
    mixing: ['LEARN THE POUR', 'A little guidance.\nA very good drink.', 'Watch each ingredient go in, with the measure right beside it. Follow the animation at your own pace, from the first pour to the finishing touch.', ['Clear quantities in ml and US fl oz', 'Step-by-step mixing animations', 'Classic recipes, ready when you are']],
    mixingLink: 'Read the Margarita recipe',
    create: ['MAKE IT YOURS', 'A cocktail that\nlooks like you.', 'Choose a glass, mix a color, add a garnish. Write your own recipe and give it a name. There’s room here for a drink nobody’s made before.', ['Mix glass, color, ice & texture', 'Write your own recipe & ratios', 'Keep it right beside the classics']],
    journal: ['KEEP THE EVENING', 'Some drinks deserve\na second chapter.', 'A journal of the cocktails you’ve made, with ratings and notes to remember what worked. Keep the small changes that make a recipe yours.', ['A history of every pour', 'Ratings, notes & small tweaks', 'A little diary, one glass at a time']],
    ipad: ['ROOM TO SPREAD OUT', 'At home on your iPad.', 'Your recipes and the details, side by side. A little more room to browse, plan the menu, and make something good.'],
    close: ['Your next good evening\nstarts with a little menu.', 'Download on Google Play, or join the public iOS beta on TestFlight.'],
    alt: {
      home: 'The Menulet recipe collection on iPhone',
      cabinet: 'Your bottles and ingredients organized in the Menulet cabinet',
      menu: 'An illustrated seaside menu in Menulet',
      mixing: 'Straining a Margarita into the serving glass',
      create: 'A Garibaldi with ice and orange on the mixing counter',
      journal: 'Cocktail diary with ratings and tasting notes',
      ipad: 'Menulet on iPad with the recipe list and Margarita details side by side'
    }
  },
  'zh-Hans': {
    label: '一本给家里的小酒单 · IPHONE · IPAD · ANDROID',
    title: ['把日子，', '调成喜欢的味道。'],
    intro: '看看手边的材料能调什么，跟着 3D 手绘动画调一杯，再给朋友做张今晚的酒单。',
    explore: '走进小酒馆', browse: '先挑一杯', available: 'iOS 公测中 · Google Play 已上架',
    qrLabel: '扫码',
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
    cabinet: ['私人酒柜', '下一杯的灵感，\n就在你的酒柜里。', '把家里的酒和日常材料放进酒柜，小酒单帮你找出现在就能调的配方。不必先添置一整间酒吧，也能从手边的几瓶开始。', ['把酒和原料，收拾得井井有条', '按已有材料，找到今晚能调的一杯', '也可以拍照识瓶，确认后轻松入柜']],
    menu: ['你的招牌酒单', '今晚你做东，\n酒单当然听你的。', '挑几款喜欢的酒，给今晚起个名字。用水彩插画和喜欢的版式，做一张属于自己的酒单。发给朋友，或摆上餐桌，都是一份小小的仪式感。'],
    mixing: ['跟着动画学调酒', '每一步看得见，\n每一杯有把握。', '哪一瓶、多少毫升、什么时候加入，都放在眼前。跟着动画慢慢调，从第一份材料到最后一片装饰，把喜欢的味道亲手做出来。', ['毫升与美制盎司，用量清清楚楚', '一步步看加料、调和与装饰', '从玛格丽特这样的经典开始']],
    mixingLink: '先看看玛格丽特的配方',
    create: ['在调酒台试一试', '这个颜色，\n很像今天的心情。', '挑一个杯子，调出喜欢的颜色，放上花朵或迷迭香。写下配方，再起一个只属于它的名字。你的灵感，值得拥有自己的那一杯。', ['杯型、颜色、冰与质感随心搭', '写下自己的配方与比例', '收进酒单，和经典放在一起']],
    journal: ['记下每一杯', '好喝的那次，\n下次还找得到。', '在酒记里留下一杯酒，记下评分、口感和这次的小改动。那些“刚刚好”的比例，和一起喝酒的好时光，都有地方收藏。', ['按日期回看每一杯', '评分、口感与小改动', '一杯一页，慢慢写成调酒日记']],
    ipad: ['给灵感，多一点空间', '在 iPad 上，慢慢展开。', '一边翻配方，一边看详情。更宽敞的画面，让挑酒、准备材料和安排今晚的酒单，都从容一点。'],
    close: ['下一段好时光，\n从一张小酒单开始。', 'Android 现已上架 Google Play，iPhone 与 iPad 可通过 TestFlight 免费加入公测。'],
    alt: {
      home: 'iPhone 酒谱首页与今日特选',
      cabinet: '私人酒柜里按类别陈列的酒瓶和原料',
      menu: '小酒单里的海边主题酒单',
      mixing: '玛格丽特调酒动画，正在过筛装杯',
      create: '调酒台上的加里波第，杯中有冰块和橙片',
      journal: '酒记、评分与口感记录',
      ipad: 'iPad 上并排展示的配方列表与玛格丽特详情'
    }
  }
};

export function showcase(lang, escape, href, drinkCount, tasting) {
  const c = editorial[lang] ?? localizedStory(lang);
  const locale = localeByID.get(lang).image ?? lang;
  const lines = value => value.split('\n').map(escape).join('<br>');
  const picture = (name, css = '', eager = false) => {
    const file = name in c.alt ? `${name}-${locale}.webp` : `${name}.webp`;
    const { width, height, bytes } = imageSizes.get(file);
    const attrs = eager ? 'fetchpriority="high"' : 'loading="lazy" decoding="async"';
    return `<img class="${css}" src="/assets/showcase/${file}?v=${bytes}" width="${width}" height="${height}" alt="${escape(c.alt[name] ?? '')}" ${attrs}>`;
  };
  const phone = name => `<div class="phone">${picture(name)}</div>`;

  const facts = c.facts?.map(([num, text]) => [num ?? String(drinkCount), text]) ?? [
    [String(drinkCount), c.ui.all],
    ['19', c.strip[1]],
    ['3', c.strip[0]],
    ['0', c.strip[2]]
  ];

  const momentsData = [
    { key: 'cabinet', time: '18:30', id: '' },
    { key: 'mixing', time: '19:15', id: 'learn', extra: `<a class="ink-link" href="${href('/r/margarita', lang)}">${escape(c.mixingLink)}<span aria-hidden="true">↗</span></a>` },
    { key: 'create', time: '20:40', id: 'create' },
    { key: 'journal', time: '23:10', id: '' }
  ];

  const renderMoment = ({ key, time, id, extra = '' }) => {
    const item = c[key];
    return `<article class="moment"${id ? ` id="${id}"` : ''}>
      <span class="clock" aria-hidden="true">${time}</span>
      <p class="kicker red">${escape(item[0])}</p>
      <h3>${lines(item[1])}</h3>
      <p class="body">${escape(item[2])}</p>
      ${item[3] ? `<ul class="ticks">${item[3].map(li => `<li>${escape(li)}</li>`).join('')}</ul>` : ''}
      ${extra}
      <div class="moment-phone" data-reveal>${phone(key)}</div>
    </article>`;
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
            <span class="line"><span data-d="2"><em>${escape(c.title[1])}<svg class="flourish" aria-hidden="true" viewBox="0 0 400 18" preserveAspectRatio="none"><path d="M2 14Q142 -7 396 9Q402 10 394 12Q178 1 6 17Z"/></svg></em></span></span>
          </h1>
          <p class="lede" data-reveal data-d="3">${escape(c.intro)}</p>
          <div class="cta" data-reveal data-d="4">
            ${storeBadges(c.download, escape)}
            ${heroScan(c.download, escape, c.qrLabel ?? 'QR')}
          </div>
          <a class="ink-link" href="${href('/explore', lang)}">${escape(c.browse)} <span aria-hidden="true">↗</span></a>
          ${heroMobileGuide(c.download, escape)}
        </div>
        <div class="coast" aria-hidden="true">
          <div class="coast-scene">${picture('bar', 'stage-art', true)}${sunlight}</div>
        </div>
      </section>

      ${tasting}

      <section class="facts" aria-label="${escape(c.explore)}">
        ${facts.map(([num, desc], i) => `<div class="fact" data-reveal data-d="${i}"><b${Number(num) > 0 ? ` data-count="${escape(num)}"` : ''}>${escape(num)}</b><span>${lines(desc)}</span></div>`).join('')}
      </section>

      <section class="evening" id="your-bar">
        ${c.eveningHead ? `<div class="section-head center"><p class="kicker" data-reveal>${escape(c.eveningHead[0])}</p><h2 data-reveal data-d="1">${lines(c.eveningHead[1])}</h2></div>` : ''}
        <div class="moments">${momentsData.map(renderMoment).join('')}</div>
      </section>

      <section class="menu-feature" id="your-menu">
        <div class="section-head">
          <p class="kicker red">${escape(c.menu[0])}</p>
          <h2>${lines(c.menu[1])}</h2>
          <p class="body">${escape(c.menu[2])}</p>
        </div>
        <div class="menu-table" id="menu-table">
          ${picture('coast','backdrop')}
          <div class="menu-card" id="menu-card">${phone('menu')}</div>
        </div>
      </section>

      <section class="ipad" id="ipad">
        <div class="section-head center">
          <p class="kicker">${escape(c.ipad[0])}</p>
          <h2>${lines(c.ipad[1])}</h2>
          <p class="body">${escape(c.ipad[2])}</p>
        </div>
        <div class="tablet-wrap" id="tablet">
          ${phone('home')}
          <div class="tablet">${picture('ipad')}</div>
        </div>
      </section>`,
    closing: `
      <section class="night" id="download">
        ${picture('dusk', 'backdrop')}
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

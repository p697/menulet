import { access, copyFile, mkdir, readFile, writeFile } from 'node:fs/promises';
import { resolve } from 'node:path';
import { locales } from '../src/locales.mjs';

const family = { gin:'金酒', rum:'朗姆', whiskey:'威士忌', vodka:'伏特加', agave:'龙舌兰', brandy:'白兰地', aperitif:'起泡与开胃', liqueur:'利口酒', other:'其他' };
const flavors = { refreshing:'清爽', fizzy:'气泡', fruity:'果香', bitter:'微苦', sweet:'甜', sour:'酸', herbal:'草本', creamy:'奶香', citrus:'柑橘', tropical:'热带', floral:'花香', coffee:'咖啡', chocolate:'巧克力', nutty:'坚果', smoky:'烟熏', spicy:'辛香', tea:'茶感', strong:'浓烈', light:'低度' };
const methods = { build:'直调', shake:'摇和', stir:'搅拌', muddle:'捣压', layer:'分层', blend:'搅打', whipShake:'无冰摇' };
const labels = {
  cancel:'取消', search:'酒名、材料或口味', all:'全部', hand:'手边有什么？', ingredient:'搜索材料', basket:'选择材料',
  hint:'只看必需材料，不计冰块、装饰和用量。', empty:'没有符合条件的酒谱', clear:'清空', done:'完成',
  filters:'筛选酒谱', reset:'重置', flavor:'口味', family:'按基酒筛选', band:'度数', method:'做法',
  skill:'难度', beginner:'新手友好', advanced:'进阶', zero:'无酒精', ready:'材料齐了', near:'只差一样',
  missing:'还差{0}', more:'更多', share:'分享', copied:'链接已复制', pick:'挑几款酒，分享酒单', add:'加入酒单',
  remove:'删除', menu:'酒单', favorite:'收藏', unfavorite:'取消收藏', favorites:'喜欢的酒', light:'清爽一点',
  recipe:'查看配方', title:'酒谱', copy:'复制地址', find:'找酒', show:'查看 {0} 款', guide:'选几样原料，看看能调什么'
};

export async function buildEdition({ site, recipes, ingredients, json }) {
  const edition = JSON.parse(await readFile(resolve(site, '../shared/edition.json')));
  const art = resolve(site, '../Kit/Sources/Ink/Resources/Coast');
  const root = resolve(site, 'dist/assets/edition');
  await mkdir(root, { recursive:true });
  if (Object.keys(edition.recipes).length !== recipes.length) throw Error('Refresh shared/edition.json');
  await copyFile(resolve(art, '../Fonts/LXGWWenKaiGB-Regular.ttc'), resolve(root, 'WenKai.ttc'));
  for (const [key,file] of [['Find','find.svg'],['Tune','tune.svg']]) {
    await copyFile(resolve(site, '../App/Resources/Assets.xcassets/Studio' + key + '.imageset', file), resolve(root,file));
  }
  await copyFile(resolve(art, 'tool-mintLeaves.webp'), resolve(root, 'mint.webp'));
  const plates = {};
  for (const {id} of recipes) {
    if (!Object.hasOwn(edition.recipes, id)) throw Error('Missing edition row ' + id);
    const jpg = await access(resolve(art, id + '.jpg')).then(() => true, () => false);
    plates[id] = id + (jpg ? '.jpg' : '.webp');
    await copyFile(resolve(art, jpg ? '' : 'plates', plates[id]), resolve(root, plates[id]));
  }
  const pictures = { gin:'i0', tonic_water:'i8', lime_juice:'i12', white_rum:'i3', soda_water:'i8',
    mint:'i15', orange_juice:'i28', lemon_juice:'i13', simple_syrup:'i9', campari:'i6' };
  const quick = Object.fromEntries(edition.quick.map(id => [id, pictures[id] + '.webp']));
  const titles = {};
  const index = new Map(recipes.map(r => [r.id, r]));
  const ordered = [...edition.prelude.map(id => index.get(id)), ...recipes.filter(r => !edition.prelude.includes(r.id))];
  const { captions } = edition;
  for (const file of Object.values(quick)) await copyFile(resolve(art, file), resolve(root, file));
  const required = recipe => [...new Set(recipe.items.filter(i => !i.optional && i.ingredient !== 'ice').map(i => i.ingredient))];
  const used = new Set(recipes.flatMap(required));
  for (const { id: lang, catalog } of locales) {
    const source = lang === 'zh-Hans' ? null : await json('locale-' + catalog + '.json');
    function tr(name) {
      if (!source || !/[一-鿿]/u.test(name)) return name;
      if (!source[name]) throw Error('Missing ' + lang + ' edition label ' + name);
      return source[name];
    }
    const words = entries => Object.fromEntries(Object.entries(entries).map(([key, value]) => [key, tr(value)]));
    const name = item => lang === 'en' ? item.nameEn : tr(item.name);
    const caption = id => captions[id]?.map(tr).join(' · ');
    titles[lang] = { title:tr('酒谱'), today:tr('今日特选'), light:tr('清爽一点'),
      captions:Object.fromEntries(['negroni', ...edition.light].map(id => [id, caption(id)])) };
    const data = {
      labels:words(labels), family:words(family), flavors:words(flavors), methods:words(methods), quick,
      ingredients:ingredients.filter(i => used.has(i.id)).map(i => [i.id, name(i), i.nameEn, ...(i.aliases ?? [])]),
      recipes:ordered.map(r => {
        const [base, band] = edition.recipes[r.id];
        return { id:r.id, group:r.cocktailID ?? r.id, name:name(r), english:r.nameEn, image:plates[r.id],
          base, band, caption:caption(r.id), method:r.method, flavors:r.flavors, beginner:(r.difficulty ?? 1) === 1,
          required:required(r), aliases:r.aliases ?? [] };
      })
    };
    await writeFile(resolve(root, lang + '.json'), JSON.stringify(data));
  }
  const manifest = { plates, quick, titles, light:edition.light };
  await writeFile(resolve(site, '.generated/plates.mjs'), 'export const { plates, quick, titles, light } = ' + JSON.stringify(manifest) + ';\n');
}

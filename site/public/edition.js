import { catalogIndex, searchKey, select } from './selection.js';

const root = document.querySelector('.edition');
const lang = root.dataset.langId;
const limit = Number(root.dataset.limit);
const suffix = lang === 'en' ? '' : '?lang=' + lang;
const node = (tag, attrs = {}, ...children) => {
  const el = document.createElement(tag);
  for (const [name, value] of Object.entries(attrs)) el.setAttribute(name, value);
  el.append(...children);
  return el;
};
const button = (name, action, attrs = {}) => {
  const el = node('button', { type:'button', ...attrs }, name);
  el.addEventListener('click', action);
  return el;
};
const pressed = (el, on) => el.setAttribute('aria-pressed', String(on));
const storage = 'menulet.favorites.v1';

function mount(data) {
  const { labels:t, family, flavors, methods } = data;
  const rows = catalogIndex(data);
  const byID = new Set(rows.map(r => r.id));
  const ingredients = new Map(data.ingredients.map(([id, name, ...aliases]) =>
    [id, { name, text:searchKey([name, ...aliases].join(' ')) }]));
  let favorites = new Set();
  try {
    const saved = JSON.parse(localStorage.getItem(storage));
    if (Array.isArray(saved)) favorites = new Set(saved.slice(0, rows.length).filter(id => byID.has(id)));
  } catch { /* Private mode still supports this visit. */ }

  const menu = new Set();
  const sessionKey = 'menulet.menu.v1';
  try {
    const draft = JSON.parse(sessionStorage.getItem(sessionKey));
    if (Array.isArray(draft)) for (const id of draft.slice(0,limit)) if (byID.has(id)) menu.add(id);
  } catch { /* Keep the ticket in memory when storage is unavailable. */ }
  const state = { query:'', facets:{}, picked:[], favorites:null };
  let near = false, current = [], shown = 0;
  const query = node('input', { type:'search', placeholder:t.search, 'aria-label':t.search, maxlength:80 });
  const tools = node('div', { class:'shelf-tools' });
  const choices = node('div', { class:'families', 'aria-label':t.family });
  const result = node('div', { class:'plates' });
  const subtitle = node('div', { class:'summary', role:'status' });
  const basket = node('div', { class:'basket' });
  const ticket = node('div', { class:'ticket', hidden:'' });
  const more = button(t.more + ' ↓', () => drawBatch(true), { class:'more' });
  const dialog = node('dialog', { 'aria-labelledby':'sheet-title' });
  const reset = button(t.reset, () => {
    query.value = state.query = '';
    state.facets = {};
    state.picked = [];
    state.favorites = null;
    near = false;
    render();
  });
  const hand = button('', choose, { class:'hand-link' });
  const sprig = node('span', { class:'still', 'aria-hidden':true });
  for (const id of ['gin','tonic_water','lime_juice']) {
    sprig.append(node('img',{ src:'/assets/edition/' + data.quick[id], alt:'', width:40, height:60 }));
  }
  hand.append(sprig, node('span', {}, t.hand, node('small', {}, t.guide)), '→');
  const filter = button('', refine, { class:'tune', 'aria-label':t.filters, title:t.filters });
  const likes = button('♡ ' + t.favorites, () => {
    state.favorites = state.favorites ? null : favorites;
    render();
  });
  const panel = node('div', { class:'finder', hidden:'', id:'finder' });
  function toggleFind() {
    panel.hidden = !panel.hidden;
    for (const el of [find, findTop]) el.setAttribute('aria-expanded', String(!panel.hidden));
    if (!panel.hidden) {
      panel.scrollIntoView({block:'start'});
      query.focus({preventScroll:true});
    }
  }
  const find = button('', toggleFind, { class:'find', 'aria-label':t.find, 'aria-controls':'finder', 'aria-expanded':false });
  const findTop = button(t.find, toggleFind, { class:'find', 'aria-controls':'finder', 'aria-expanded':false });
  const closeFind = button(t.cancel, toggleFind);
  panel.append(node('div', { class:'search-bar' }, query, closeFind), hand);
  likes.setAttribute('aria-label', t.favorites);
  tools.append(find, choices, filter, likes);
  for (const [key, title] of Object.entries({ '':t.all, ...family })) {
    choices.append(button(title, () => { state.facets.family = key; render(); }, { 'data-family':key }));
  }

  function sheet(title, content, footer) {
    const close = button('×', () => dialog.close(), { 'aria-label':t.cancel, class:'close' });
    dialog.replaceChildren(node('div', { class:'sheet-top' }, node('h2', { id:'sheet-title' }, title), close),
      content, node('div', { class:'sheet-end' }, ...footer));
    dialog.showModal();
  }

  function refine() {
    const draft = { ...state.facets };
    const content = node('div', { class:'options' });
    const apply = button(t.done, () => {
      state.facets = draft;
      dialog.close();
      render();
      tools.scrollIntoView({ block:'start' });
    }, { class:'primary' });
    const groups = {
      flavor:Object.fromEntries(Object.entries(flavors).slice(0,8)), band:{ zero:t.zero, light:'< 10%', medium:'10–20%', strong:'> 20%' },
      method:Object.fromEntries(Object.entries(methods).slice(0,5)), skill:{ beginner:t.beginner, advanced:t.advanced }
    };
    function update() {
      const found = select(rows, { ...state, facets:draft });
      apply.textContent = t.show.replace('{0}', found.ready.length + found.near.length);
      apply.disabled = !found.ready.length && !found.near.length;
      for (const el of content.querySelectorAll('button')) pressed(el, draft[el.dataset.group] === el.value);
    }
    for (const [group, values] of Object.entries(groups)) {
      const block = node('fieldset', {}, node('legend', {}, t[group]));
      for (const [id, label] of Object.entries(values)) {
        block.append(button(label, () => {
          draft[group] = draft[group] === id ? '' : id;
          update();
        }, { 'data-group':group, value:id }));
      }
      content.append(block);
    }
    update();
    sheet(t.filters, content, [button(t.reset, () => {
      for (const group in groups) delete draft[group];
      update();
    }), apply]);
  }

  function choose() {
    const draft = new Set(state.picked);
    const search = node('input', { type:'search', placeholder:t.ingredient, 'aria-label':t.ingredient, maxlength:80 });
    const rail = node('div', { class:'quick' });
    const list = node('div', { class:'ingredients-list' });
    const apply = button(t.done, () => {
      state.picked = [...draft];
      if (!panel.hidden) toggleFind();
      near = false;
      dialog.close();
      render();
      tools.scrollIntoView({ block:'start' });
    }, { class:'primary' });
    const update = () => {
      apply.textContent = t.done + ' · ' + draft.size;
      for (const el of dialog.querySelectorAll('[data-ingredient]')) pressed(el, draft.has(el.dataset.ingredient));
    };
    function option(id, art) {
      const el = button(ingredients.get(id).name, () => {
        if (!draft.delete(id)) draft.add(id);
        update();
      }, { 'data-ingredient':id });
      if (art) el.prepend(node('img', { src:'/assets/edition/' + art, alt:'', width:64, height:64 }));
      pressed(el, draft.has(id));
      return el;
    }
    const fill = () => {
      const key = searchKey(search.value);
      rail.hidden = !!key;
      list.replaceChildren();
      for (const [id, item] of ingredients) {
        if (item.text.includes(key) && (key || !Object.hasOwn(data.quick, id))) list.append(option(id));
      }
      if (!list.childElementCount) list.append(t.empty);
    };
    for (const [id, art] of Object.entries(data.quick)) rail.append(option(id, art));
    search.oninput = fill;
    fill();
    sheet(t.hand, node('div', { class:'options' }, search, rail, node('p', {}, t.hint), list),
      [button(t.clear, () => { draft.clear(); update(); }), apply]);
    update();
  }

  function updateMenu() {
    try { sessionStorage.setItem(sessionKey, JSON.stringify([...menu])); } catch { /* Session only. */ }
    ticket.hidden = !menu.size;
    for (const el of result.querySelectorAll('[data-add]')) el.disabled = menu.size === limit && !menu.has(el.dataset.add);
    if (!menu.size) return;
    const url = new URL('/m/' + [...menu].join(',') + suffix, location.origin).href;
    const preview = node('a', { href:url }, t.menu + ' · ' + menu.size + '/' + limit + ' ↗');
    const copy = button(t.copy, async () => {
      try {
        await navigator.clipboard.writeText(url);
        copy.textContent = t.copied;
      } catch {
        const field = node('input', { value:url, readonly:'', 'aria-label':t.copy });
        ticket.replaceChildren(preview, field);
        field.select();
      }
    });
    ticket.replaceChildren(preview, copy, button(t.clear, () => { menu.clear(); updateMenu(); render(); }));
    if (navigator.share) ticket.append(button(t.share, async () => {
      try { await navigator.share({ title:t.menu, url }); }
      catch (error) { if (error.name !== 'AbortError') copy.focus(); }
    }));
  }

  function tile(r) {
    const extra = r.missing ? t.missing.replace('{0}', ingredients.get(r.missing).name) :
      r.caption ?? r.flavors.slice(0, 2).map(f => flavors[f]).join(' · ');
    const link = node('a', { href:'/r/' + r.id + suffix },
      node('img', { class:'edition-image', src:'/assets/edition/' + r.image, width:480, height:480, loading:'lazy', alt:'' }),
      node('h3', {}, r.name));
    if (r.english && r.english !== r.name) link.append(node('i', { lang:'en' }, r.english));
    link.append(node('small', { class:r.missing ? 'missing' : '' }, extra));
    const like = button('', () => {
      if (!favorites.delete(r.id)) favorites.add(r.id);
      try { localStorage.setItem(storage, JSON.stringify([...favorites])); } catch { /* Session only. */ }
      if (state.favorites) render();
      else paint();
    });
    const add = button('', () => {
      if (!menu.delete(r.id) && menu.size < limit) menu.add(r.id);
      paint();
      updateMenu();
    }, { 'data-add':r.id });
    function paint() {
      const saved = favorites.has(r.id), added = menu.has(r.id);
      pressed(like, saved);
      like.textContent = saved ? '♥' : '♡';
      like.setAttribute('aria-label', (saved ? t.unfavorite : t.favorite) + ' · ' + r.name);
      pressed(add, added);
      add.disabled = menu.size >= limit && !added;
      add.textContent = added ? '✓' : '+';
      add.setAttribute('aria-label', (added ? t.remove : t.add) + ' · ' + r.name);
    }
    paint();
    return node('article', {}, link, node('div', { class:'plate-tools' }, like, add));
  }

  function drawBatch(focus = false) {
    const start = shown;
    for (const row of current.slice(start, start + 24)) { result.append(tile(row)); shown++; }
    more.hidden = shown === current.length;
    if (focus) result.children[start]?.querySelector('a').focus();
  }

  function render() {
    const matches = select(rows, state);
    if (!matches.ready.length && matches.near.length) near = true;
    if (!matches.near.length) near = false;
    current = near ? matches.near : matches.ready;
    for (const el of choices.children) pressed(el, el.dataset.family === (state.facets.family || ''));
    pressed(hand, state.picked.length > 0);
    pressed(filter, Object.entries(state.facets).some(([k,v]) => k !== 'family' && v));
    pressed(likes, !!state.favorites);
    basket.replaceChildren();
    if (state.picked.length) {
      for (const id of state.picked) basket.append(button(ingredients.get(id).name + ' ×', () => {
        state.picked = state.picked.filter(value => value !== id); render();
      }));
      const tabs = node('div', { class:'match-tabs' });
      for (const mode of ['ready','near']) {
        const tab = button(t[mode] + ' · ' + matches[mode].length, () => { near = mode === 'near'; render(); });
        pressed(tab, near === (mode === 'near'));
        tab.disabled = !matches[mode].length;
        tabs.append(tab);
      }
      basket.append(tabs);
    }
    const active = [flavors[state.facets.flavor], methods[state.facets.method],
      ({ zero:t.zero, light:'< 10%', medium:'10–20%', strong:'> 20%' })[state.facets.band], t[state.facets.skill]].filter(Boolean);
    subtitle.replaceChildren(node('span', {}, [String(current.length), ...active].join(' · ')));
    subtitle.hidden = !(state.query || state.picked.length || state.favorites || active.length);
    if (state.query) subtitle.prepend(node('span', {}, state.query));
    if (!subtitle.hidden) subtitle.append(reset);
    total.textContent = current.length + (lang.startsWith('zh') ? ' 款' : '');
    result.classList.toggle('single', current.length === 1);
    result.replaceChildren();
    if (!current.length) result.append(node('p', { class:'no-results' }, t.empty));
    shown = 0;
    drawBatch();
  }

  query.oninput = () => { state.query = query.value; render(); };
  const reader = root.querySelector('#reader');
  const total = node('small');
  root.querySelector('h1').append(total);
  const header = document.querySelector('.page > header');
  header.insertBefore(findTop, header.querySelector('nav'));
  reader.append(panel, tools, basket, subtitle, result, more, ticket, dialog);
  if ('IntersectionObserver' in window) {
    const observer = new IntersectionObserver(([entry]) => {
      if (entry.isIntersecting && !more.hidden) drawBatch();
    }, { rootMargin:'400px' });
    observer.observe(more);
  }
  render();
  updateMenu();
  root.querySelector('#plain-index').hidden = true;
}

fetch('/assets/edition/' + lang + '.json').then(response => {
  if (!response.ok) throw Error('Unavailable');
  return response.json();
}).then(mount).catch(() => {
  document.querySelector('header > .find')?.remove();
  root.querySelector('#reader').replaceChildren();
  root.querySelector('#plain-index').hidden = false;
});

export function searchKey(value) {
  return value.normalize('NFKD').replace(/[\u0300-\u036f]/g, '').toLowerCase().trim();
}

export function catalogIndex(data) {
  const ingredients = new Map(data.ingredients.map(([id, ...names]) => [id, searchKey(names.join(' '))]));
  return data.recipes.map(r => ({
    ...r, search:searchKey([r.name, r.english, ...r.aliases, ...r.flavors.map(f => data.flavors[f]),
      ...r.required.map(id => ingredients.get(id))].join(' '))
  }));
}

// Match individual versions first. A complete match always wins over a near miss.
export function select(rows, { query='', picked=[], facets={}, favorites=null } = {}) {
  const words = searchKey(query).split(/\s+/).filter(Boolean);
  const basket = new Set(picked);
  const ready = new Map(), near = new Map();
  for (const r of rows) {
    if (favorites && !favorites.has(r.id)) continue;
    if (facets.family && r.base !== facets.family || facets.method && r.method !== facets.method && !(facets.method === 'shake' && r.method === 'whipShake') ||
        facets.flavor && !r.flavors.includes(facets.flavor) || facets.band && r.band !== facets.band ||
        facets.skill && r.beginner !== (facets.skill === 'beginner') ||
        !words.every(w => r.search.includes(w))) continue;
    const key = favorites ? r.id : r.group;
    if (ready.has(key)) continue;
    if (basket.size) {
      const missing = r.required.filter(id => !basket.has(id));
      if (!r.required.length || missing.length > 1 || missing.length === r.required.length) continue;
      if (missing.length) {
        if (!near.has(key)) near.set(key, { ...r, missing:missing[0] });
        continue;
      }
    }
    ready.set(key, r);
    near.delete(key);
  }
  const drinks = [...ready.values()];
  if (drinks.length >= 12 && !favorites && !basket.size && !words.length && !Object.values(facets).some(Boolean)) {
    drinks.splice(8, 0, ...drinks.splice(0, 4));
  }
  return { ready:drinks, near:[...near.values()] };
}

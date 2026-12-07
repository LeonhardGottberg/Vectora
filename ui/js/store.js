'use strict';

(function () {
  const FAV_TYPES = ['objects', 'customObjects', 'propsets', 'plantYFTs'];

  const s = {
    version: '',
    permissions: null,
    favourites: {},
    settings: {},
    preview: { enabled: false, debounceMs: 150 },
    hud: null,
  };

  function can(path) {
    let node = s.permissions;
    if (!node) return false;
    for (const part of path.split('.')) {
      if (node == null || typeof node !== 'object') return false;
      node = node[part];
    }
    return node === true;
  }
  function canAny(paths) { return paths.some(can); }
  function maxEntities() { return s.permissions ? s.permissions.maxEntities : 0; }

  function normalizeFavourites(f) {
    const out = {};
    for (const t of FAV_TYPES) {
      const v = f && f[t];
      out[t] = v && typeof v === 'object' && !Array.isArray(v) ? v : {};
    }
    return out;
  }
  function isFav(type, name) { return !!(s.favourites[type] && s.favourites[type][name]); }
  async function toggleFav(type, name) {
    const set = s.favourites[type] || (s.favourites[type] = {});
    if (set[name]) delete set[name]; else set[name] = true;
    const res = await V.nui.call('saveFavourites', { favourites: s.favourites });
    if (!res.ok) V.ui.toast('error', V.i18n.t('toast.favNotSaved'), V.ui.explain(res.error));
    return !!set[name];
  }

  function applySettings() {
    const scale = Number(s.settings.uiScale);
    document.documentElement.style.setProperty('--ui-scale', scale >= 0.7 && scale <= 1.6 ? String(scale) : '1');
  }
  async function saveSettings(patch) {
    Object.assign(s.settings, patch);
    applySettings();
    const res = await V.nui.call('saveSettings', { settings: s.settings });
    if (!res.ok) V.ui.toast('error', V.i18n.t('toast.settingsNotSaved'), V.ui.explain(res.error));
    return res.ok;
  }

  const catalogs = Object.create(null);

  function catalog(name) {
    if (!catalogs[name]) {
      catalogs[name] = fetch('../data/' + name + '.json')
        .then((r) => { if (!r.ok) throw new Error('HTTP ' + r.status); return r.json(); })
        .catch((e) => { delete catalogs[name]; throw new Error(V.i18n.t('err.catalog', { name, err: e.message })); });
    }
    return catalogs[name];
  }

  const indexed = Object.create(null);
  async function list(name) {
    if (!indexed[name]) {
      const items = await catalog(name);
      const arr = Array.isArray(items) ? items : [];
      indexed[name] = { items: arr, lower: arr.map((x) => String(x).toLowerCase()) };
    }
    return indexed[name];
  }

  function filter(idx, query, favType) {
    const terms = query.toLowerCase().split(/\s+/).filter(Boolean);
    const favs = favType ? s.favourites[favType] || {} : null;
    const out = [];
    for (let i = 0; i < idx.items.length; i++) {
      if (favs && !favs[idx.items[i]]) continue;
      const l = idx.lower[i];
      let hit = true;
      for (const t of terms) { if (l.indexOf(t) < 0) { hit = false; break; } }
      if (hit) out.push(idx.items[i]);
    }
    return out;
  }

  function init(data) {
    data = data || {};
    s.version = data.version || '';
    s.permissions = data.permissions || null;
    s.favourites = normalizeFavourites(data.favourites);
    s.settings = data.settings && typeof data.settings === 'object' && !Array.isArray(data.settings) ? data.settings : {};
    s.preview = Object.assign({ enabled: false, debounceMs: 150 }, data.preview || {});
    applySettings();
  }

  V.store = { state: s, init, can, canAny, maxEntities, isFav, toggleFav, saveSettings, catalog, list, filter };
})();

'use strict';

(function () {
  const ui = V.ui, nui = V.nui, S = V.store;
  const t = (k, p) => V.i18n.t(k, p);

  let readyResolve;
  const ready = new Promise((r) => { readyResolve = r; });

  async function init() {
    for (let attempt = 0; attempt < 6; attempt++) {
      const res = await nui.call('init', {});
      if (res.ok) { S.init(res.data); V.i18n.set(res.data && res.data.locale); readyResolve(); return; }
      await new Promise((r) => setTimeout(r, 250 * (attempt + 1)));
    }
    readyResolve();
    ui.toast('error', t('toast.initFailed'), t('toast.initFailedText'));
  }

  function afterInit(fn) {
    return (payload) => {
      ready.then(async () => {
        if (S.state.permissions == null) {
          const res = await nui.call('loadPermissions', {});
          if (res.ok && res.data && typeof res.data === 'object' && Object.keys(res.data).length) S.state.permissions = res.data;
        }
        fn(payload);
      });
    };
  }

  let vpTimer = 0, lastVp = '';
  function sendViewport() {
    const dpr = window.devicePixelRatio || 1;
    const width = Math.round(window.innerWidth * dpr), height = Math.round(window.innerHeight * dpr);
    const key = width + 'x' + height;
    if (key === lastVp || !width || !height) return;
    lastVp = key;
    nui.call('viewport', { width, height });
  }
  window.addEventListener('resize', () => {
    clearTimeout(vpTimer);
    vpTimer = setTimeout(() => { sendViewport(); document.dispatchEvent(new Event('vx:rescale')); }, 150);
  });

  nui.on('showHud', () => V.hud.setVisible(true));
  nui.on('hideHud', () => { V.hud.setVisible(false); V.overlay.update(null); ui.closeAll(false); });
  nui.on('hud', (p) => V.hud.update(p));
  nui.on('overlay', (p) => V.overlay.update(p));
  nui.on('showControls', () => V.hud.setLegend(true));
  nui.on('hideControls', () => V.hud.setLegend(false));

  let last = null;
  function track(view, payload) { last = { view, payload }; }
  function opener(view) {
    return afterInit((p) => { track(view, p); V.views[view].open(p); });
  }
  V.app = { track };
  nui.on('openSpawnMenu', opener('spawn'));
  nui.on('openHelpMenu', opener('help'));
  nui.on('openDatabase', opener('database'));
  nui.on('openStorage', opener('storage'));
  nui.on('openPropertiesMenu', opener('properties'));
  nui.on('requestYmap', afterInit((p) => V.views.database.requestYmap(p)));
  nui.on('confirmDeleteGroup', afterInit(async (p) => {
    const n = (p && p.n) || 0;
    const yes = await ui.confirm({ title: t('sel.confirmDelete', { n }), text: t('sel.confirmDeleteText'), ok: t('db.delete'), danger: true });
    const res = await nui.call('deleteGroup', { confirm: yes });
    if (yes && res.ok) {
      const d = res.data || {};
      ui.toast(d.errors && d.errors.length ? 'warn' : 'ok', t('sel.deleted', { n: d.deleted || 0 }), d.errors && d.errors.length ? d.errors.join(' ') : null);
    }
  }));

  nui.on('historyApplied', async (p) => {
    p = p || {};
    if (p.db) V.views.database.update(p.db);
    V.views.properties.refreshYmapSide(p.map);
    if (last && last.view === 'properties' && ui.current() === 'properties' && last.payload) {
      const old = last.payload.handle;
      const m = (p.map || []).find((x) => x.from === old);
      const res = await nui.call('getEntity', { handle: m ? m.to : old });
      if (res.ok && res.data) { last = { view: 'properties', payload: res.data }; V.views.properties.open(res.data); }
      else ui.closeTop();
    }
  });

  const badge = document.getElementById('lang');
  function paintBadge() {
    const st = V.i18n.state;
    badge.textContent = st.code || '';
    badge.title = t('lang.badgeTitle', { name: st.name || st.code || '' });
    badge.setAttribute('aria-label', badge.title);
  }
  badge.addEventListener('click', async () => {
    const res = await nui.call('setLanguage', {});
    if (!res.ok) ui.toast('error', t('toast.notDone'), ui.explain(res.error));
    else if (!nui.inGame) V.i18n.set(res.data);
  });
  let lastLocale = null;
  V.i18n.onChange((st) => {
    paintBadge();
    V.hud.relocalize();
    if (lastLocale && lastLocale !== st.id && ui.current() && last && last.view === ui.current()) {
      if (last.view === 'properties' && last.payload && last.payload.handle != null) {
        nui.call('getEntity', { handle: last.payload.handle }).then((res) => {
          if (res.ok && res.data && ui.current() === 'properties') {
            last = { view: 'properties', payload: res.data };
            V.views.properties.open(res.data);
          }
        });
      } else {
        const sideH = last.view === 'database' ? V.views.properties.openYmapHandle() : null;
        V.views[last.view].open(last.payload);
        if (sideH != null) V.views.properties.openYmapSide(sideH);
      }
    }
    lastLocale = st.id;
  });
  nui.on('setLocale', (p) => V.i18n.set(p));

  nui.on('updatePermissions', (p) => {
    const had = S.state.permissions != null;
    S.state.permissions = p.permissions || null;
    if (had && ui.isOpen()) ui.toast('info', t('toast.permsUpdated'), t('toast.permsUpdatedText'));
  });

  nui.on('notify', (p) => {
    const level = p.level === 'error' || p.level === 'warn' ? p.level : 'info';
    ui.toast(level, t(level === 'error' ? 'toast.error' : level === 'warn' ? 'toast.warn' : 'toast.info'), p.text || '');
  });

  sendViewport();
  init();
})();

'use strict';
V.views = V.views || {};

(function () {
  const { h, ui } = { h: V.ui.h, ui: V.ui };
  const t = (k, p) => V.i18n.t(k, p);
  const num = (n) => n.toLocaleString(V.i18n.state.id || 'en');
  const KINDS = [
    { id: 'object', label: 'spawn.tab.object', list: 'objects', perm: 'spawn.object', spawnKind: 'object' },
    { id: 'plantYFT', label: 'spawn.tab.plant', list: 'plantYFTs', perm: 'spawn.plantYFT', spawnKind: 'plantYFT' },
    { id: 'propset', label: 'spawn.tab.propset', list: 'propsets', perm: 'spawn.propset', spawnKind: 'propset' },
    { id: 'customObject', label: 'spawn.tab.customObject', list: 'customObjects', perm: 'spawn.object', spawnKind: 'object' },
  ];
  const mem = { kind: null, query: '', favOnly: false };
  const NO_PREVIEW = { propset: true };

  async function choose(kind, model) {
    const res = await ui.run(null, 'selectSpawn', { kind, model });
    if (!res.ok) return;
    ui.closeAll(false);
    if (model) ui.toast('ok', t('spawn.selected', { model }), t('spawn.selectedHint'));
  }

  function open() {
    const S = V.store;
    const allowed = KINDS.filter((k) => S.can(k.perm));
    if (!allowed.length) { ui.toast('warn', t('spawn.noPerm'), t('spawn.noPermText')); ui.release(); return; }
    if (!allowed.some((k) => k.id === mem.kind)) mem.kind = allowed[0].id;
    let kindDef = KINDS.find((k) => k.id === mem.kind);
    let idx = null;

    const pv = S.state.preview || {};
    const pvHint = h('p', { class: 'hint' });
    let pvTimer = 0, pvSent = '';
    function preview(model) {
      if (!pv.enabled) return;
      const kind = kindDef.spawnKind;
      const key = model && !NO_PREVIEW[kind] ? kind + '|' + model : '';
      clearTimeout(pvTimer);
      pvTimer = setTimeout(() => {
        if (key === pvSent) return;
        pvSent = key;
        V.nui.call('previewModel', { kind, model: key ? model : '' });
      }, Number(pv.debounceMs) || 150);
    }
    function updatePvHint() {
      pvHint.hidden = !pv.enabled;
      pvHint.textContent = NO_PREVIEW[kindDef.id] ? t('spawn.noPreview') : t('spawn.previewHint');
    }

    const search = ui.input({ placeholder: t('spawn.search'), value: mem.query, 'aria-label': t('spawn.searchAria'), dataset: { autofocus: '' }, spellcheck: 'false' });
    const favOnly = ui.check(t('spawn.favOnly'), mem.favOnly, (on) => { mem.favOnly = on; refilter(); });
    const byName = h('div', { class: 'row', hidden: true });
    const countEl = h('span', { class: 'hint' });
    const current = V.store.state.hud && V.store.state.hud.currentSpawn;

    const list = ui.vlist({
      empty: t('spawn.loading'),
      render(name, row) {
        const favType = kindDef.list;
        const st = ui.star(S.isFav(favType, name));
        st.addEventListener('click', async () => {
          const on = await S.toggleFav(favType, name);
          st.classList.toggle('is-on', on);
          st.setAttribute('aria-pressed', String(on));
          if (mem.favOnly && !on) refilter(true);
        });
        row.classList.toggle('is-selected', name === current);
        row.replaceChildren(h('span', { class: 'name', text: name }), st);
      },
      pick(name) { clearTimeout(pvTimer); choose(kindDef.spawnKind, name); },
      hover(name) { preview(name); },
      onCursor(name) { preview(name); },
    });

    function refilter(keepScroll) {
      if (!idx) return;
      const q = search.value.trim();
      const items = S.filter(idx, q, mem.favOnly ? kindDef.list : null);
      list.setItems(items, keepScroll);
      list.el.querySelector('.list__empty').textContent = mem.favOnly && !q
        ? t('spawn.noFavs')
        : !q && idx.items.length === 0 && kindDef.id === 'customObject'
          ? t('spawn.emptyCustom')
          : t('spawn.noMatch', { q });
      countEl.textContent = t('spawn.count', { n: num(items.length), total: num(idx.items.length) });
      const exact = q && idx.lower.indexOf(q.toLowerCase()) >= 0;
      byName.hidden = !(q && !exact && S.can('spawn.byName'));
      if (!byName.hidden) {
        byName.replaceChildren(ui.btn(t('spawn.byName', { q }), () => choose(kindDef.spawnKind, q), 'grow'));
      }
    }

    let timer = 0;
    search.addEventListener('input', () => {
      mem.query = search.value;
      clearTimeout(timer);
      timer = setTimeout(() => refilter(), 60);
    });
    search.addEventListener('keydown', (e) => list.keys(e));
    search.addEventListener('focus', () => search.select(), { once: true });

    async function load(kind) {
      mem.kind = kind;
      kindDef = KINDS.find((k) => k.id === kind);
      idx = null;
      preview(null);
      updatePvHint();
      list.setItems([]);
      list.el.querySelector('.list__empty').textContent = t('spawn.loading');
      try { idx = await S.list(kindDef.list); }
      catch (e) { list.el.querySelector('.list__empty').textContent = e.message; return; }
      if (mem.kind === kind) refilter();
    }

    const tabs = ui.tabs(KINDS.map((k) => ({ id: k.id, label: t(k.label), hidden: !S.can(k.perm) })), mem.kind, (id) => { load(id); search.focus(); });

    const sh = ui.sheet({
      name: 'spawn',
      title: t('spawn.title'),
      sub: current ? t('spawn.current', { model: current }) : t('spawn.none'),
      tabs,
      flush: true,
      body: [
        h('div', { class: 'row', style: 'margin-bottom:.6rem' }, h('div', { class: 'search grow' }, search), favOnly),
        byName,
        list.el,
        h('p', { class: 'hint' }, t('spawn.keysHint') + ' ', countEl),
        pvHint,
      ],
      foot: [
        h('span', { class: 'hint', style: 'margin:0', text: t('spawn.closesHint') }),
        h('span', { class: 'spacer' }),
        ui.btn(t('spawn.deselect'), () => choose(kindDef.spawnKind, ''), null, current ? null : { disabled: true }),
      ],
    });
    byName.style.marginBottom = '.6rem';
    sh.open(() => { clearTimeout(pvTimer); clearTimeout(timer); pvSent = ''; });
    load(mem.kind);
  }

  V.views.spawn = { open };
})();

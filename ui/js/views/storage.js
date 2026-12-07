'use strict';
V.views = V.views || {};

(function () {
  const ui = V.ui, h = ui.h;
  const t = (k, p) => V.i18n.t(k, p);
  const opts = (list) => list.map((o) => ({ value: o.value, label: t(o.label) }));

  const EXPORTS = [
    { value: 'ymap', label: 'fmt.ymap' },
    { value: 'vectora-json', label: 'fmt.vectoraJson' },
    { value: 'backup', label: 'fmt.backup' },
  ];
  const IMPORTS = [
    { value: 'ymap', label: 'fmt.ymap' },
    { value: 'vectora-json', label: 'fmt.vectoraJson' },
    { value: 'backup', label: 'fmt.backup' },
  ];

  const EX_HINT = { ymap: 'st.exportHint', 'vectora-json': 'st.exportHintJson', backup: 'st.exportHintBackup' };
  const IM_HINT = { ymap: 'st.importHintYmap', 'vectora-json': 'st.importHintJson', backup: 'st.importHintBackup' };

  const mem = { tab: 'maps', selected: null, relative: false, exportFormat: 'ymap', importFormat: 'ymap' };

  function count(v) { return Array.isArray(v) ? v.length : typeof v === 'number' ? v : v && typeof v === 'object' ? Object.keys(v).length : 0; }
  function lines(arr) { return Array.isArray(arr) && arr.length ? h('ul', { class: 'log' }, arr.map((w) => h('li', { text: String(w) }))) : null; }

  function copy(area) {
    area.focus();
    area.select();
    let ok = false;
    try { ok = document.execCommand('copy'); } catch (e) { ok = false; }
    area.setSelectionRange(0, 0);
    ui.toast(ok ? 'ok' : 'warn', t(ok ? 'st.copied' : 'st.copyFailed'), ok ? null : t('st.copyFailedText'));
  }

  function open(data) {
    let names = (data && data.names) || [];
    let openNames = (data && data.open) || [];
    const isOpen = (n) => openNames.indexOf(n) >= 0;
    function takeInfo(d) { if (d) { names = d.names || names; openNames = d.open || openNames; } }

    const pick = h('ul', { class: 'picklist', role: 'listbox', 'aria-label': t('st.savedMaps') });
    const loadBtn = ui.btn(t('st.load'), doLoad, 'btn--solid');
    const delBtn = ui.btn(t('db.delete'), doDelete, 'btn--danger');
    const rel = ui.check(t('st.relative'), mem.relative, (on) => { mem.relative = on; renderState(); });
    const loadInfo = h('p', { class: 'hint' });

    function renderNames() {
      const loc = V.i18n.state.id || 'en';
      names = names.slice().sort((a, b) => a.localeCompare(b, loc));
      if (mem.selected && names.indexOf(mem.selected) < 0) mem.selected = null;
      const top = pick.scrollTop;
      pick.replaceChildren(...(names.length ? names.map((n) => {
        const b = h('button', { type: 'button', 'aria-pressed': String(n === mem.selected), title: isOpen(n) ? t('st.openTitle', { name: n }) : '', dataset: { name: n } },
          h('span', { text: n }), isOpen(n) ? h('span', { class: 'tag-open', text: t('st.isOpen') }) : null);
        b.addEventListener('click', () => select(n));
        b.addEventListener('dblclick', () => { if (!isOpen(n) || mem.relative) doLoad(loadBtn); });
        return h('li', null, b);
      }) : [h('li', { class: 'empty', text: t('st.noMaps') })]));
      pick.scrollTop = top;
      renderState();
    }

    function select(n) {
      mem.selected = n;
      for (const b of pick.querySelectorAll('button')) b.setAttribute('aria-pressed', String(b.dataset.name === n));
      renderState();
    }

    function renderState() {
      const isOpened = mem.selected && isOpen(mem.selected);
      loadBtn.disabled = !mem.selected || (isOpened && !mem.relative);
      delBtn.disabled = !mem.selected || isOpened;
      loadInfo.textContent = mem.relative ? t('st.copyHint') : isOpened ? t('st.alreadyOpen', { name: mem.selected }) : t('st.loadHint');
      loadInfo.classList.toggle('warn', !!isOpened && !mem.relative);
    }

    async function refreshInfo() {
      const res = await V.nui.call('listDbs', {});
      if (res.ok) { takeInfo(res.data); renderNames(); }
    }

    async function doLoad(b) {
      if (!mem.selected) return;
      const name = mem.selected;
      if (isOpen(name) && !mem.relative) { ui.toast('warn', t('st.alreadyOpenTitle'), t('st.alreadyOpen', { name })); return; }
      const res = await ui.run(b, 'loadDb', { name, relative: mem.relative });
      if (!res.ok) { refreshInfo(); return; }
      const r = res.data || {};
      const failed = count(r.failed);
      ui.toast(failed ? 'warn' : 'ok', r.copyOf ? t('st.loadedCopy', { name: r.name, from: r.copyOf }) : t('st.loaded', { name }),
        t(failed ? 'st.loadedFailed' : 'st.loadedText', { n: count(r.spawned), failed }));
      if (Array.isArray(r.warnings) && r.warnings.length) ui.info(t('st.loadNotes'), lines(r.warnings), true);
      refreshInfo();
    }
    async function doDelete(b) {
      const n = mem.selected;
      if (!n || isOpen(n)) return;
      const yes = await ui.confirm({ title: t('st.confirmDelete', { name: n }), text: t('st.confirmDeleteText'), ok: t('st.deleteMap'), danger: true });
      if (!yes) return;
      const res = await ui.run(b, 'deleteDb', { name: n }, t('st.deleted', { name: n }));
      if (res.ok) { takeInfo(res.data); mem.selected = null; renderNames(); }
    }

    const mapsPane = h('div', { class: 'pane--fill' },
      h('section', { class: 'section section--fill' }, h('h3', null, t('st.savedMaps')), pick,
        h('div', { class: 'row', style: 'margin-top:.6rem' }, rel),
        h('div', { class: 'row' }, loadBtn, h('span', { class: 'grow' }), delBtn),
        loadInfo),
      h('p', { class: 'hint', text: t('st.autosaveHint') }));

    const exFormat = ui.select(opts(EXPORTS), mem.exportFormat, { 'aria-label': t('st.format') });
    const plantOpts = h('p', { class: 'hint', text: t('st.plantsHint') });
    const exOut = h('div', { class: 'export-list' });
    const exHint = h('p', { class: 'hint' });

    function exVisibility() {
      const f = exFormat.value;
      mem.exportFormat = f;
      plantOpts.hidden = f !== 'ymap';
      exHint.textContent = t(EX_HINT[f] || 'st.exportHint');
    }
    exFormat.addEventListener('change', () => { exVisibility(); exOut.replaceChildren(); });

    function exportBox(it) {
      const area = h('textarea', { class: 'textarea', readOnly: true, 'aria-label': t('st.exportedFor', { name: it.name }), spellcheck: false });
      area.value = it.content || '';
      const copyBtn = ui.btn(t('st.copy'), () => copy(area), it.content ? 'btn--solid' : null, { disabled: !it.content });
      return h('section', { class: 'export-item', dataset: { ymap: it.id } },
        h('div', { class: 'export-item__head' },
          h('h4', { text: it.name }),
          h('span', { class: 'meta', text: it.plants
            ? t('st.exportedMixed', { n: it.entities || 0, p: it.plants, g: it.groups || 0 })
            : t('st.exportedCount', { n: it.count || 0 }) }),
          h('span', { class: 'spacer' }),
          copyBtn),
        it.error ? h('p', { class: 'hint error', text: it.error }) : area,
        lines(it.warnings));
    }

    async function doExport(b) {
      const res = await ui.run(b, 'exportAll', { format: exFormat.value });
      if (!res.ok) { exOut.replaceChildren(); return; }
      const items = (res.data && res.data.items) || [];
      exOut.replaceChildren(...items.map(exportBox));
    }

    const exportPane = h('div', null,
      ui.section(t('st.exportTitle'),
        h('div', { class: 'grid2' }, ui.field(t('st.format'), exFormat), h('span')),
        h('div', { style: 'margin-top:.5rem' }, plantOpts),
        exHint,
        h('div', { class: 'row', style: 'margin-top:.6rem' }, ui.btn(t('st.export'), doExport, 'btn--solid'))),
      exOut);

    const imFormat = ui.select(opts(IMPORTS), mem.importFormat, { 'aria-label': t('st.format') });
    const imName = ui.input({ placeholder: t('st.newMapName'), maxlength: 64, spellcheck: 'false' });
    const imText = h('textarea', { class: 'textarea', placeholder: t('st.pastePlaceholder'), 'aria-label': t('st.content'), spellcheck: false });
    const imSpawn = ui.check(t('st.spawnNow'), false);
    const imRel = ui.check(t('st.relativeShort'), false);
    const imInfo = h('div');
    const imFormatHint = h('p', { class: 'hint' });

    function imVisibility() {
      mem.importFormat = imFormat.value;
      imFormatHint.textContent = t(IM_HINT[imFormat.value] || 'st.importHintYmap');
      imName.disabled = imFormat.value === 'backup';
      imName.placeholder = t(imName.disabled ? 'st.backupNames' : 'st.newMapName');
      const sp = imSpawn.box.checked;
      imRel.box.disabled = !sp;
      imRel.classList.toggle('is-disabled', !sp);
    }
    imFormat.addEventListener('change', imVisibility);
    imSpawn.box.addEventListener('change', imVisibility);

    async function doImport(b) {
      const f = imFormat.value;
      const content = imText.value;
      if (!content.trim()) { ui.toast('warn', t('st.noContent'), t('st.noContentText')); imText.focus(); return; }
      const name = imName.value.trim();
      if (f !== 'backup' && !name) { ui.toast('warn', t('st.nameMissing'), t('st.importNameMissing')); imName.focus(); return; }
      const spawn = imSpawn.box.checked;
      const res = await ui.run(b, 'importDb', {
        format: f, content, name, spawn, relative: spawn && imRel.box.checked,
      });
      const r = res.data || {};
      const summary = [];
      const COUNT = { entities: 'st.count.entities', instances: 'st.count.instances', skipped: 'st.count.skipped' };
      if (r.counts && typeof r.counts === 'object') for (const k in r.counts) summary.push((COUNT[k] ? t(COUNT[k]) : k) + ': ' + r.counts[k]);
      imInfo.replaceChildren(
        summary.length ? h('p', { class: 'hint', text: summary.join(', ') }) : null,
        Array.isArray(r.errors) && r.errors.length ? h('p', { class: 'hint error', text: r.errors.join(' ') }) : null,
        lines(r.warnings));
      if (!res.ok) return;
      ui.toast('ok', t('st.importDone'), r.saved && [].concat(r.saved).length
        ? t(spawn ? 'st.importOpened' : 'st.importSaved', { names: [].concat(r.saved).join(', ') }) : t('st.importNotSaved'));
      refreshInfo();
    }

    const importPane = h('div', null,
      ui.section(t('st.importTitle'),
        h('div', { class: 'grid2' }, ui.field(t('st.format'), imFormat), ui.field(t('st.name'), imName)),
        imFormatHint,
        h('div', { style: 'margin-top:.6rem' }, imText),
        h('div', { class: 'row' }, imSpawn, imRel),
        h('p', { class: 'hint', text: t('st.importHint') }),
        h('div', { class: 'row', style: 'margin-top:.6rem' }, ui.btn(t('st.import'), doImport, 'btn--solid'))),
      imInfo);

    const panes = { maps: mapsPane, export: exportPane, import: importPane };
    if (!panes[mem.tab]) mem.tab = 'maps';
    const body = h('div');
    let sh = null;
    function show(id) {
      mem.tab = id;
      body.replaceChildren(panes[id]);
      if (sh) sh.el.querySelector('.sheet__body').classList.toggle('sheet__body--fill', id === 'maps');
      sh && sh.el.querySelector('.sheet__body').scrollTo(0, 0);
    }
    const tabs = ui.tabs([
      { id: 'maps', label: t('st.tab.maps') }, { id: 'export', label: t('st.tab.export') },
      { id: 'import', label: t('st.tab.import') },
    ], mem.tab, show);

    sh = ui.sheet({ name: 'storage', title: t('st.title'), sub: t('st.sub'), wide: true, tabs, body });
    show(mem.tab);
    exVisibility();
    imVisibility();
    renderNames();
    sh.open();
  }

  V.views.storage = { open };
})();

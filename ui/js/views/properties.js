'use strict';
V.views = V.views || {};

(function () {
  const ui = V.ui, h = ui.h, fmt = ui.fmt;
  const tr = (k, p) => V.i18n.t(k, p);
  const KIND = (k) => tr('kind.' + k);
  const PHYS = [
    { id: 'static', label: 'phys.static', perm: 'properties.freeze', text: 'phys.static.text' },
    { id: 'floating', label: 'phys.floating', perm: 'properties.gravity', text: 'phys.floating.text' },
    { id: 'dynamic', label: 'phys.dynamic', perm: 'properties.freeze', text: 'phys.dynamic.text' },
  ];
  const mem = { tab: 'place' };

  function parseFinite(inp) {
    if (inp.value.trim() === '') return null;
    const v = Number(inp.value);
    return Number.isFinite(v) ? v : null;
  }

  function buildYmapEditor(initialDesc, opts) {
    const handle = opts.handle;
    const mod = opts.mod !== false;
    const wrap = h('div');
    let desc = initialDesc;
    let inputs = {};
    let flagsOut = null;
    const fmtVal = (f, v) => (f.kind === 'bool' ? tr(v ? 'yp.yes' : 'yp.no') : String(v));
    const sameVal = (f, a, b) => (f.kind === 'bool' ? Boolean(a) === Boolean(b) : String(a) === String(b));

    const applyBtn = ui.btn(tr('yp.apply'), async (b) => {
      const { out, bad } = readChanges();
      if (bad.length) { ui.toast('error', tr('yp.title'), tr('yp.invalid', { field: bad.map((k) => tr('yp.f.' + k)).join(', ') })); return; }
      if (!Object.keys(out).length) return;
      const res = await ui.run(b, 'setYmapProps', { handle, values: out }, tr('yp.applied', { id: desc.id }));
      if (res.ok && res.data) {
        desc = res.data.props;
        if (opts.onSaved) opts.onSaved(desc);
        renderYmap();
        if (res.data.db) V.views.database.update(res.data.db);
      }
    }, 'btn--solid', { disabled: true });

    const resetBtn = ui.btn(tr('yp.resetAll'), async (b) => {
      const res = await ui.run(b, 'setYmapProps', { handle, reset: true }, tr('yp.resetDone', { id: desc.id }));
      if (res.ok && res.data) {
        desc = res.data.props;
        if (opts.onSaved) opts.onSaved(desc);
        renderYmap();
        if (res.data.db) V.views.database.update(res.data.db);
      }
    }, null, !mod ? { disabled: true, title: tr('p.noModify') } : null);

    function readChanges() {
      const out = {}, bad = [];
      for (const key in inputs) {
        const it = inputs[key];
        const v = it.get();
        if (v === undefined) { bad.push(key); continue; }
        if (!sameVal(it.f, v, it.f.value)) out[key] = v;
      }
      return { out, bad };
    }

    function markYmap() {
      const { out, bad } = readChanges();
      for (const key in inputs) {
        const it = inputs[key];
        const v = it.get();
        const own = v !== undefined && !sameVal(it.f, v, it.f.default);
        it.row.classList.toggle('is-custom', own);
        it.row.classList.toggle('is-changed', key in out);
        it.row.classList.toggle('is-invalid', bad.indexOf(key) >= 0);
        it.reset.hidden = !own;
      }
      applyBtn.disabled = !mod || !Object.keys(out).length || bad.length > 0;
      if (flagsOut && desc.auto) {
        const fv = inputs.flags && inputs.flags.get();
        if (fv === undefined) flagsOut.textContent = '';
        else {
          let n = fv;
          if (desc.auto.static && Math.floor(n / 32) % 2 === 0) n += 32;
          if (desc.auto.fullRotation && n % 2 === 0) n += 1;
          const add = [desc.auto.static ? tr('yp.auto.static') : null, desc.auto.fullRotation ? tr('yp.auto.tilt') : null].filter(Boolean);
          flagsOut.textContent = tr('yp.flagsExport', { n }) + (add.length ? ' (' + add.join(', ') + ')' : '');
        }
      }
    }

    function fieldControl(f) {
      if (f.kind === 'enum') {
        const sel = ui.select(f.options || [], f.value, { 'aria-label': tr('yp.f.' + f.key), disabled: !mod });
        sel.addEventListener('change', markYmap);
        return { el: sel, get: () => sel.value, set: (v) => { sel.value = String(v); } };
      }
      if (f.kind === 'bool') {
        const chk = ui.check(tr(f.value ? 'yp.yes' : 'yp.no'), !!f.value, (on) => {
          chk.lastChild.textContent = tr(on ? 'yp.yes' : 'yp.no');
          markYmap();
        }, { disabled: !mod });
        return {
          el: chk,
          get: () => chk.box.checked,
          set: (v) => { chk.box.checked = !!v; chk.lastChild.textContent = tr(v ? 'yp.yes' : 'yp.no'); },
        };
      }
      const props = { 'aria-label': tr('yp.f.' + f.key), step: f.kind === 'int' ? '1' : 'any', disabled: !mod };
      if (f.min != null) props.min = String(f.min);
      if (f.max != null) props.max = String(f.max);
      const inp = ui.num(f.value, props);
      inp.addEventListener('input', markYmap);
      inp.addEventListener('keydown', (e) => { if (e.key === 'Enter') { e.preventDefault(); applyBtn.click(); } });
      return {
        el: inp,
        get: () => {
          const v = parseFinite(inp);
          if (v === null) return undefined;
          if (f.kind === 'int' && !Number.isInteger(v)) return undefined;
          if ((f.min != null && v < f.min) || (f.max != null && v > f.max)) return undefined;
          return v;
        },
        set: (v) => { inp.value = String(v); },
      };
    }

    function renderYmap() {
      inputs = {};
      const groups = new Map();
      for (const f of desc.fields) {
        const g = f.group || 'misc';
        if (!groups.has(g)) groups.set(g, []);
        const ctrl = fieldControl(f);
        const defText = fmtVal(f, f.default);
        const reset = h('button', { class: 'ibtn yp-reset', type: 'button', text: '↺', disabled: !mod,
          title: tr('yp.resetField', { v: defText }), 'aria-label': tr('yp.resetField', { v: defText }) });
        reset.addEventListener('click', () => { ctrl.set(f.default); markYmap(); });
        const row = h('div', { class: 'yp-row', dataset: { key: f.key } },
          h('span', { class: 'yp-label', text: tr('yp.f.' + f.key) }),
          h('div', { class: 'yp-input' }, ctrl.el, reset),
          h('span', { class: 'yp-default', text: tr('yp.default', { v: defText }) }));
        inputs[f.key] = { f, row, reset, get: ctrl.get };
        groups.get(g).push(row);
      }
      flagsOut = desc.auto ? h('p', { class: 'hint yp-flags-out' }) : null;
      const headText = (opts.showId && desc.id ? desc.id + ' · ' : '') + tr('yp.type.' + desc.type) + ' · ' + tr('yp.hint.' + desc.type);
      const sections = [
        h('p', { class: 'hint yp-head', text: headText }),
        !mod && opts.showBanner !== false ? h('div', { class: 'banner', text: tr('p.readOnly') }) : null,
      ].filter(Boolean);
      for (const [g, rows] of groups.entries()) {
        sections.push(ui.section(tr('yp.sec.' + g), ...rows, g === 'flags' ? flagsOut : null));
      }
      if (opts.inlineFoot) sections.push(h('div', { class: 'row', style: 'margin-top:.85rem' }, resetBtn, h('span', { class: 'grow' }), applyBtn));
      wrap.replaceChildren(...sections);
      markYmap();
    }
    renderYmap();
    return { wrap, applyBtn, resetBtn };
  }

  let sideState = null;

  function closeYmapSide() {
    if (sideState && sideState.sh && sideState.sh.entry) ui.close(sideState.sh.entry);
  }

  async function openYmapSide(handle, btn, onClose) {
    const res = await ui.run(btn, 'getYmapProps', { handle });
    if (!res.ok || !res.data) return false;
    const desc = res.data;
    const ed = buildYmapEditor(desc, { handle, mod: desc.canModify !== false, showId: true, inlineFoot: false });
    const sh = ui.sheet({
      name: 'ymap-props',
      title: tr('yp.title'),
      sub: desc.model || '',
      cls: 'sheet--side',
      body: ed.wrap,
      foot: [ed.resetBtn, h('span', { class: 'spacer' }), ed.applyBtn],
    });
    const st = { handle, sh, onClose };
    sideState = st;
    sh.openSide(() => {
      if (sideState === st) sideState = null;
      if (onClose) onClose();
    });
    return true;
  }

  async function refreshYmapSide(handleMap) {
    if (!sideState) return;
    let hdl = sideState.handle;
    if (Array.isArray(handleMap)) {
      const m = handleMap.find((x) => x.from === hdl);
      if (m) hdl = m.to;
    }
    const cb = sideState.onClose;
    const ok = await openYmapSide(hdl, null, cb);
    if (!ok) closeYmapSide();
  }

  function open(info) {
    if (!info || info.handle == null) {
      ui.toast('error', tr('p.unavailable'), tr('p.goneText'));
      if (!ui.isOpen()) ui.release();
      return;
    }
    if (V.app) V.app.track('properties', info);
    const S = V.store;
    const def = info.def || {};
    const live = info.live || {};
    const handle = info.handle;
    const kind = def.kind || 'object';
    const mod = info.canModify !== false;

    function act(label, perm, name, data, opts) {
      opts = opts || {};
      const b = ui.permBtn(label, perm, async (btn) => {
        if (opts.confirm) { const yes = await ui.confirm(opts.confirm); if (!yes) return; }
        const extra = typeof data === 'function' ? data() : data;
        if (typeof data === 'function' && extra === null) return;
        const payload = Object.assign({ handle }, extra);
        const res = await ui.run(btn, name, payload, opts.okText);
        if (res.ok && opts.after) opts.after(res.data, res);
      }, opts.cls);
      if (opts.needsMod !== false && !mod && !b.disabled) { b.disabled = true; b.title = tr('p.noModify'); }
      return b;
    }
    function lacks(perm) { return !(Array.isArray(perm) ? S.canAny(perm) : S.can(perm)) || !mod; }

    const pos = fmt.xyz(def.pos) || [0, 0, 0];
    const rot = fmt.xyz(def.rot) || [0, 0, 0];
    const px = ui.num(pos[0].toFixed(3)), py = ui.num(pos[1].toFixed(3)), pz = ui.num(pos[2].toFixed(3));
    const rp = ui.num(rot[0].toFixed(2)), rr = ui.num(rot[1].toFixed(2)), ry = ui.num(rot[2].toFixed(2));
    function setFields(p, r) {
      const a = fmt.xyz(p), b = fmt.xyz(r);
      if (a) { px.value = a[0].toFixed(3); py.value = a[1].toFixed(3); pz.value = a[2].toFixed(3); }
      if (b) { rp.value = b[0].toFixed(2); rr.value = b[1].toFixed(2); ry.value = b[2].toFixed(2); }
    }
    const afterPlace = (d) => { if (d) setFields(d.pos, d.rot); };
    const setPosBtn = act(tr('p.setPos'), 'properties.position', 'setPosition', () => {
      const x = parseFinite(px), y = parseFinite(py), z = parseFinite(pz);
      if (x === null || y === null || z === null) { ui.toast('warn', tr('p.position'), tr('err.invalidNumber')); return null; }
      return { x, y, z };
    }, { okText: tr('p.posSet') });
    const setRotBtn = act(tr('p.setRot'), 'properties.rotation', 'setRotation', () => {
      const pitch = parseFinite(rp), roll = parseFinite(rr), yaw = parseFinite(ry);
      if (pitch === null || roll === null || yaw === null) { ui.toast('warn', tr('p.rotation'), tr('err.invalidNumber')); return null; }
      return { pitch, roll, yaw };
    }, { okText: tr('p.rotSet') });
    [px, py, pz].forEach((i) => i.addEventListener('keydown', (e) => { if (e.key === 'Enter') setPosBtn.click(); }));
    [rp, rr, ry].forEach((i) => i.addEventListener('keydown', (e) => { if (e.key === 'Enter') setRotBtn.click(); }));

    const placePane = h('div', null,
      ui.section(tr('p.position'), h('div', { class: 'grid3' },
        ui.field('X', px, 'f-ax f-ax-x'), ui.field('Y', py, 'f-ax f-ax-y'), ui.field('Z', pz, 'f-ax f-ax-z')),
        h('div', { class: 'row' }, setPosBtn,
          act(tr('p.placeGround'), 'properties.position', 'placeOnGround', null, { after: afterPlace }))),
      ui.section(tr('p.rotation'), h('div', { class: 'grid3' },
        ui.field(tr('axis.pitch'), rp, 'f-ax f-ax-x'), ui.field(tr('axis.roll'), rr, 'f-ax f-ax-y'), ui.field(tr('axis.yaw'), ry, 'f-ax f-ax-z')),
        h('div', { class: 'row' }, setRotBtn,
          act(tr('p.reset'), 'properties.rotation', 'resetRotation', null, { after: () => setFields(null, [0, 0, 0]) })),
        h('p', { class: 'hint', text: tr('p.rotHint') })),
      ui.section(tr('hud.k.gizmo'), h('p', { class: 'hint', style: 'margin:0 0 .6rem', text: tr('p.gizmoHint') }),
        act(tr('p.openGizmo'), null, 'openGizmo', null, { cls: 'btn--solid', after: () => ui.closeAll(false) })));

    let mode = (def.state && def.state.physics) || (live.frozen ? 'static' : 'dynamic');
    const seg = h('div', { class: 'seg', role: 'group', 'aria-label': tr('p.physMode') });
    const physText = h('p', { class: 'hint' });
    const colCheck = ui.check(tr('p.collision'), !live.collisionDisabled, async (on, box) => {
      const res = await ui.run(null, 'setCollision', { handle, enabled: on });
      if (!res.ok) box.checked = !on;
    }, { disabled: lacks('properties.collision') });
    const colHint = h('p', { class: 'hint', text: tr('p.collisionHint') });
    const noPhysHint = h('p', { class: 'hint', text: tr('p.noPhysicsHint') });
    let hasPhysics = live.hasPhysics !== false;

    function paintPhys() {
      for (const b of seg.children) b.setAttribute('aria-pressed', String(b.dataset.mode === mode));
      physText.textContent = tr((PHYS.find((p) => p.id === mode) || {}).text || '');
      const dyn = mode === 'dynamic';
      colCheck.box.disabled = dyn || lacks('properties.collision');
      colCheck.classList.toggle('is-disabled', colCheck.box.disabled);
      if (dyn) colCheck.box.checked = true;
      colHint.hidden = !dyn;
      noPhysHint.hidden = !dyn;
      noPhysHint.classList.toggle('warn', !hasPhysics);
    }
    for (const p of PHYS) {
      const b = h('button', { type: 'button', text: tr(p.label), dataset: { mode: p.id } });
      if (lacks(p.perm)) { b.disabled = true; b.title = mod ? tr('ui.missingPermTitle', { perm: 'vectora.' + p.perm }) : tr('p.noModify'); }
      else if (info.isMapObject && p.id !== 'static') { b.disabled = true; b.title = tr('p.mapObjectTitle'); }
      b.addEventListener('click', async () => {
        if (mode === p.id) return;
        const res = await ui.run(b, 'setPhysics', { handle, mode: p.id });
        if (!res.ok) return;
        mode = p.id;
        if (res.data && typeof res.data === 'object' && 'collisionDisabled' in res.data) colCheck.box.checked = !res.data.collisionDisabled;
        if (res.data && typeof res.data === 'object' && 'hasPhysics' in res.data) hasPhysics = res.data.hasPhysics !== false;
        paintPhys();
      });
      seg.appendChild(b);
    }

    const visCheck = ui.check(tr('p.visible'), live.visible !== false, async (on, box) => {
      const res = await ui.run(null, 'setVisible', { handle, visible: on });
      if (!res.ok) box.checked = !on;
    }, { disabled: lacks('properties.visible') });
    const invCheck = ui.check(tr('p.invincible'), !!(def.state && def.state.invincible), async (on, box) => {
      const res = await ui.run(null, 'setInvincible', { handle, invincible: on });
      if (!res.ok) box.checked = !on;
    }, { disabled: lacks('properties.invincible') });
    const health = ui.num(live.health != null ? live.health : '', { min: 0, step: 1 });

    const physPane = h('div', null,
      ui.section(tr('p.physics'), seg, physText, noPhysHint,
        info.isMapObject ? h('p', { class: 'hint warn', text: tr('p.mapObjectHint') }) : null),
      ui.section(tr('p.state'),
        h('div', { class: 'row' }, colCheck, visCheck, invCheck), colHint,
        h('div', { class: 'row' }, h('div', { style: 'width:9rem' }, ui.field(tr('p.health'), health)),
          act(tr('p.set'), 'properties.health', 'setHealth', () => {
            const v = parseFinite(health);
            if (v === null || v < 0) { ui.toast('warn', tr('p.health'), tr('err.invalidNumber')); return null; }
            return { health: Math.floor(v) };
          }, { okText: tr('p.healthSet') }))));

    function ymapPane() {
      return buildYmapEditor(info.ymapProps, {
        handle, mod, showId: false, inlineFoot: true, showBanner: false,
        onSaved: (d) => { info.ymapProps = d; },
      }).wrap;
    }

    async function reopenFresh() {
      const res = await V.nui.call('getEntity', { handle });
      if (res.ok && res.data) open(res.data);
    }

    const adopt = S.maxEntities() == null && S.canAny(['modify.other.networked', 'modify.other.nonNetworked']);
    const dbBtn = info.inDb
      ? act(tr('p.removeFromDb'), adopt ? null : ['__noEntityLimit'], 'removeFromDatabase', null, {
        needsMod: false, okText: tr('p.removedFromDb'), after: (d) => { V.views.database.update(d); reopenFresh(); } })
      : act(tr('p.addToDb'), adopt ? null : ['__noEntityLimit'], 'addToDatabase', null, {
        needsMod: false, okText: tr('p.addedToDb'), after: (d) => { V.views.database.update(d); reopenFresh(); } });
    if (!adopt) dbBtn.title = tr('p.adoptTitle');

    const actPane = h('div', null,
      ui.section(tr('hud.k.camera'), h('div', { class: 'row' },
        act(tr('p.travel'), 'properties.goTo', 'goTo', null, { needsMod: false, after: () => ui.closeAll(false) })),
        h('p', { class: 'hint', text: tr('p.travelHint') })),
      ui.section(tr('p.network'), h('div', { class: 'row' },
        act(tr('p.requestControl'), null, 'requestControl', null, { after: (d) => { info.hasControl = !!(d && d.hasControl); paintFacts(); ui.toast(info.hasControl ? 'ok' : 'warn', tr(info.hasControl ? 'p.gotControl' : 'p.noControl')); } }),
        act(tr('p.registerNet'), 'properties.registerAsNetworked', 'registerAsNetworked', null, { okText: tr('p.registered'), after: refresh }))),
      ui.section(tr('db.title'), h('div', { class: 'row' }, dbBtn)),
      ui.section(tr('p.copyDelete'), h('div', { class: 'row' },
        h('span', { class: 'grow' }),
        ui.btn(tr('db.delete'), async (b) => {
          const yes = await ui.confirm({ title: tr('db.confirmDelete', { id: info.id || def.model || tr('p.entity') }), text: tr(info.inDb ? 'p.confirmDeleteDb' : 'p.confirmDelete'), ok: tr('db.delete'), danger: true });
          if (!yes) return;
          const res = await ui.run(b, 'delete', { handle }, tr('p.deletedShort'));
          if (res.ok) V.views.database.open(res.data);
        }, 'btn--danger', info.canDelete === false ? { disabled: true, title: tr('p.noDelete') } : null))));

    const facts = h('dl', { class: 'facts' });
    function paintFacts() {
      const cell = (k, v) => h('div', null, h('dt', { text: k }), h('dd', { text: v }));
      facts.replaceChildren(
        cell(tr('hud.k.id'), info.id || tr('hud.notInDb')),
        cell(tr('hud.k.handle'), String(handle)),
        cell(tr('p.netId'), info.netId != null ? String(info.netId) : tr('hud.local')),
        cell(tr('p.control'), tr(info.hasControl ? 'p.yes' : 'p.no')));
    }
    async function refresh() {
      const res = await V.nui.call('getEntity', { handle });
      if (res.ok && res.data) { Object.assign(info, res.data); paintFacts(); }
    }
    paintFacts();

    const panes = {
      place: () => placePane,
      physics: () => physPane,
      ymap: (() => { let p; return () => p || (p = ymapPane()); })(),
      actions: () => actPane,
    };
    const tabItems = [
      { id: 'place', label: tr('p.tab.place') },
      { id: 'physics', label: tr('p.physics') },
      { id: 'ymap', label: tr('hud.k.ymap'), hidden: !info.ymapProps },
      { id: 'actions', label: tr('p.tab.actions') },
    ];
    if (info.tab && panes[info.tab] && !tabItems.find((t) => t.id === info.tab && t.hidden)) mem.tab = info.tab;
    if (!panes[mem.tab] || tabItems.find((t) => t.id === mem.tab && t.hidden)) mem.tab = 'place';
    const body = h('div');
    function show(id) {
      mem.tab = id;
      const kids = [facts, panes[id]()];
      if (!mod) kids.splice(1, 0, h('div', { class: 'banner', text: tr('p.readOnly') }));
      body.replaceChildren(...kids);
      if (sh) sh.el.querySelector('.sheet__body').scrollTo(0, 0);
    }
    const tabs = ui.tabs(tabItems, mem.tab, show);
    const sh = ui.sheet({ name: 'properties', title: def.model || tr('p.handleN', { n: handle }), sub: KIND(kind), tabs, body });
    show(mem.tab);
    paintPhys();
    sh.open();
  }

  function openYmapHandle() { return sideState ? sideState.handle : null; }

  V.views.properties = { open, openYmapSide, refreshYmapSide, closeYmapSide, openYmapHandle };
})();

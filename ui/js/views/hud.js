'use strict';

(function () {
  const { h, key, fmt } = V.ui;
  const t = (k, p) => V.i18n.t(k, p);
  const root = document.getElementById('hud');
  const N = {};
  root.querySelectorAll('[data-h]').forEach((n) => { N[n.dataset.h] = n; });

  function set(k, v) { const n = N[k]; if (n._v !== v) { n._v = v; n.textContent = v; } }
  function cls(k, c, on) { const n = N[k]; const m = '_c' + c; if (n[m] !== on) { n[m] = on; n.classList.toggle(c, on); } }
  function show(k, on) { const n = N[k]; if (n._s !== on) { n._s = on; n.hidden = !on; } }

  const KIND = { 3: 'kind.object' };

  const KEYS = {
    editor: [
      [['W', 'A', 'S', 'D'], 'keys.editor.move'],
      [['Leertaste', 'Shift'], 'keys.editor.updown'],
      [['Rad'], 'keys.editor.wheel'],
      [['E'], 'keys.editor.place'],
      [['LMB'], 'keys.editor.openGizmo'],
      [['LMB'], 'keys.editor.box'],
      [['Strg', 'LMB'], 'keys.editor.addSel'],
      [['RMB'], 'keys.editor.look'],
      [['RMB'], 'keys.editor.delete'],
      [['Q'], 'keys.editor.brush'],
    ],
    brush: [
      [['LMB'], 'keys.brush.paint'],
      [['Rad'], 'keys.brush.radius'],
      [['Strg', 'Rad'], 'keys.brush.density'],
      [['RMB'], 'keys.editor.look'],
      [['RMB'], 'keys.brush.erase'],
      [['Q'], 'keys.brush.toggle'],
    ],
    gizmo: [
      [['LMB'], 'keys.gizmo.drag'],
      [['LMB'], 'keys.gizmo.emptyClick'],
      [['Strg', 'LMB'], 'keys.editor.addSel'],
      [['RMB'], 'keys.gizmo.look'],
      [['RMB'], 'keys.editor.delete'],
      [['R'], 'keys.gizmo.mode'],
      [['B'], 'keys.gizmo.space'],
      [['G'], 'keys.gizmo.snap'],
      [['I'], 'keys.gizmo.snapStep'],
      [['Shift'], 'keys.gizmo.snapFine'],
      [['Strg'], 'keys.gizmo.snapCoarse'],
      [['Strg', 'Shift'], 'keys.gizmo.snapCoarsest'],
      [['U'], 'keys.gizmo.ground'],
      [['C'], 'keys.gizmo.clone'],
    ],
    menus: [
      [['F'], 'keys.menu.spawn'],
      [['Tab'], 'keys.menu.properties'],
      [['X'], 'keys.menu.database'],
      [['J'], 'keys.menu.storage'],
      [['H'], 'keys.menu.help'],
      [['M'], 'keys.menu.handles'],
      [['1'], 'keys.menu.legend'],
      [['2'], 'keys.menu.language'],
      [['Entf'], 'keys.menu.editor'],
      [['Esc'], 'keys.menu.close'],
    ],
  };

  function keyList(rows) {
    return h('dl', null, rows.map(([keys, text]) => [h('dt', null, key(...keys)), h('dd', { text: t(text) })]));
  }

  let legendContext = null;
  function legend(ctx) {
    if (legendContext === ctx) return;
    legendContext = ctx;
    const title = { gizmo: 'hud.legend.gizmo', brush: 'hud.legend.brush' }[ctx] || 'hud.legend.editor';
    N.legend.replaceChildren(
      h('h2', { text: t(title) }),
      keyList(ctx === 'gizmo' ? KEYS.gizmo : ctx === 'brush' ? KEYS.brush : KEYS.editor));
  }

  function bearing(heading) {
    const c = ((360 - heading) % 360 + 360) % 360;
    let txt;
    const N_ = t('compass.n'), S_ = t('compass.s'), E_ = t('compass.e'), W_ = t('compass.w');
    if (c <= 90) txt = N_ + ' ' + Math.round(c) + '° ' + E_;
    else if (c <= 180) txt = S_ + ' ' + Math.round(180 - c) + '° ' + E_;
    else if (c <= 270) txt = S_ + ' ' + Math.round(c - 180) + '° ' + W_;
    else txt = N_ + ' ' + Math.round(360 - c) + '° ' + W_;
    return [Math.round(c) % 360 + '°', txt];
  }

  let hist = {};
  let localHover = null;

  function renderHistory(hs) {
    hist = hs || {};
    const canUndo = (hist.undo || 0) > 0 && !hist.busy;
    const canRedo = (hist.redo || 0) > 0 && !hist.busy;
    if (N.histUndo.disabled !== !canUndo) N.histUndo.disabled = !canUndo;
    if (N.histRedo.disabled !== !canRedo) N.histRedo.disabled = !canRedo;
    cls('hist', 'is-busy', !!hist.busy);
    cls('histUndo', 'is-hover', hist.hover === 'undo');
    cls('histRedo', 'is-hover', hist.hover === 'redo');
    cls('histUndo', 'is-down', hist.down === 'undo');
    cls('histRedo', 'is-down', hist.down === 'redo');
    const titleU = canUndo ? t('hist.undoTitle', { action: hist.undoText || '' }) : t('hist.noUndo');
    const titleR = canRedo ? t('hist.redoTitle', { action: hist.redoText || '' }) : t('hist.noRedo');
    if (N.histUndo.title !== titleU) { N.histUndo.title = titleU; N.histUndo.setAttribute('aria-label', titleU); }
    if (N.histRedo.title !== titleR) { N.histRedo.title = titleR; N.histRedo.setAttribute('aria-label', titleR); }
    const over = localHover || hist.hover;
    const tip = over === 'undo' ? titleU : over === 'redo' ? titleR : '';
    set('histTip', tip);
    show('histTip', !!tip);
  }

  N.histUndo.addEventListener('click', () => V.nui.call('historyUndo', {}));
  N.histRedo.addEventListener('click', () => V.nui.call('historyRedo', {}));
  for (const [name, el] of [['undo', N.histUndo], ['redo', N.histRedo]]) {
    el.addEventListener('mouseenter', () => { localHover = name; renderHistory(hist); });
    el.addEventListener('mouseleave', () => { if (localHover === name) localHover = null; renderHistory(hist); });
  }

  let lastRects = '';
  function reportRects() {
    const rects = [];
    if (visible) {
      const W = window.innerWidth || 1, H = window.innerHeight || 1;
      const r4 = (x) => Math.round(x * 10000) / 10000;
      for (const [name, el] of [['undo', N.histUndo], ['redo', N.histRedo]]) {
        const r = el.getBoundingClientRect();
        if (r.width && r.height) rects.push({ name, x1: r4(r.left / W), y1: r4(r.top / H), x2: r4(r.right / W), y2: r4(r.bottom / H) });
      }
    }
    const key = JSON.stringify(rects);
    if (key === lastRects) return;
    lastRects = key;
    V.nui.call('hudButtons', { rects });
  }
  const laterRects = () => requestAnimationFrame(reportRects);
  if (window.ResizeObserver) new ResizeObserver(laterRects).observe(N.hist);
  document.addEventListener('vx:rescale', laterRects);
  window.addEventListener('resize', laterRects);

  let latest = null, raf = 0, visible = false;

  function render(p) {
    const tg = p.target;
    const g = p.gizmo;
    const gizmoOpen = !!g;

    if (g && g.count > 1 && !tg) {
      set('model', t('hud.selected', { n: g.count })); set('kind', ''); set('id', '–'); set('handle', '–'); set('net', '–');
    } else if (tg) {
      set('model', String(tg.model == null ? tg.handle : tg.model));
      set('kind', KIND[tg.kind] ? t(KIND[tg.kind]) : '');
      set('id', tg.id || t('hud.notInDb'));
      set('handle', String(tg.handle));
      set('net', tg.netId != null ? String(tg.netId) : t('hud.local'));
    } else {
      set('model', t('hud.noTarget')); set('kind', ''); set('id', '–'); set('handle', '–'); set('net', '–');
    }
    cls('model', 'is-empty', !tg && !(g && g.count > 1));

    const xyz = fmt.xyz(gizmoOpen && g.pos ? g.pos : p.cursor);
    set('x', xyz ? xyz[0].toFixed(2) : '–');
    set('y', xyz ? xyz[1].toFixed(2) : '–');
    set('z', xyz ? xyz[2].toFixed(2) : '–');
    set('xyzLabel', t(gizmoOpen && g.pos ? 'hud.xyz.gizmo' : xyz ? 'hud.xyz.pointer' : 'hud.xyz.none'));

    show('speedsRow', !gizmoOpen);
    show('gizmoRow', gizmoOpen);
    show('gizmoRow2', gizmoOpen);
    if (!gizmoOpen) {
      set('speed', fmt.num(p.speed, 2));
      show('notice', false);
    } else {
      const rot = g.mode === 'rotate';
      set('gMode', t(rot ? 'gizmo.mode.rotate' : 'gizmo.mode.translate'));
      set('gSpace', t(g.space === 'local' ? 'gizmo.space.local' : 'gizmo.space.world'));
      set('gSnap', g.snapActive ? (g.snapLabel || t('hud.on')) : t('hud.off'));
      cls('gSnap', 'is-on', !!g.snapActive);
      const dragging = g.phase === 'DRAG';
      const valText = Array.isArray(g.value)
        ? fmt.num(g.value[0], 3) + ' / ' + fmt.num(g.value[1], 3) + ' m'
        : (rot ? fmt.num(g.value, 1) + '°' : fmt.num(g.value, 3) + ' m');
      set('gValue', dragging && g.value != null ? valText
        : g.phase === 'HOVER' ? t('gizmo.phase.hover', { handle: g.hover || '' }) : t(g.phase === 'LOOK' ? 'gizmo.phase.look' : 'gizmo.phase.ready'));
      set('notice', g.notice || '');
      show('notice', !!g.notice);
    }
    const br = p.brush || {};
    show('brushRow', !!(br.available || br.active));
    if (br.active) {
      const base = t('brush.state.on', { size: fmt.num((br.radius || 0) * 2, 1), density: fmt.num(br.density || 0, 2) });
      set('brush', br.painting ? base + ' · ' + t('brush.state.painting', { n: br.placed || 0 }) : base);
    } else set('brush', t('brush.state.off'));
    cls('brushCell', 'is-active', !!br.active);
    cls('brush', 'is-on', !!br.active);
    legend(gizmoOpen ? 'gizmo' : br.active ? 'brush' : 'editor');

    set('spawn', p.currentSpawn || t('hud.noSpawn'));
    const db = p.db || {};
    set('db', (db.count == null ? '–' : db.count) + ' / ' + (db.max == null ? t('hud.unlimited') : db.max));
    cls('db', 'is-on', db.max != null && db.count >= db.max);
    const ym = p.ymap || {};
    set('ymap', ym.name ? (ym.open > 1 ? t('hud.ymapOf', { name: ym.name, n: ym.open }) : ym.name) : t('hud.noYmap'));
    cls('ymap', 'is-on', !!ym.name);
    cls('ymapCell', 'is-active', !!ym.name);

    renderHistory(p.history);

    if (p.cam && p.cam.heading != null) {
      const [deg, txt] = bearing(Number(p.cam.heading));
      set('heading', deg);
      set('bearing', txt);
    }
  }

  function flush() {
    raf = 0;
    if (!visible || !latest) return;
    const p = latest;
    latest = null;
    render(p);
  }

  function update(p) {
    V.store.state.hud = p;
    latest = p;
    if (visible && !raf) raf = requestAnimationFrame(flush);
  }

  function setVisible(on) {
    visible = on;
    root.hidden = !on;
    document.body.classList.toggle('hud-on', on);
    if (!on) localHover = null;
    laterRects();
    if (on && V.store.state.hud) { latest = V.store.state.hud; if (!raf) raf = requestAnimationFrame(flush); }
  }

  function setLegend(on) {
    legend(legendContext || 'editor');
    N.legend.hidden = !on;
  }

  function relocalize() {
    const ctx = legendContext || 'editor';
    legendContext = null;
    legend(ctx);
    for (const k in N) N[k]._v = undefined;
    laterRects();
    if (V.store.state.hud) { latest = V.store.state.hud; if (visible && !raf) raf = requestAnimationFrame(flush); }
  }

  V.hud = { update, setVisible, setLegend, relocalize, KEYS };
})();

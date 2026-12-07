'use strict';
V.views = V.views || {};

(function () {
  const ui = V.ui, h = ui.h;
  const t = (k, p) => V.i18n.t(k, p);
  const KIND = (k) => t('kind.' + k);
  const PHYS = (p) => t('phys.short.' + p);
  const DRAG_PX = 6;
  const REQUEST_TEXT = { spawn: 'db.ymap.request.spawn', clone: 'db.ymap.request.clone' };
  const STATE_TEXT = { saved: 'db.ymap.state.saved', pending: 'db.ymap.state.pending', error: 'db.ymap.state.error' };

  const ICONS = {
    rename: 'M3 13l1-4 7-7 3 3-7 7zM9.5 3.5l3 3',
    save: 'M3 2h8l3 3v9H3zM5 2v4h6V2M5 14v-5h7v5',
    close: 'M4 4l8 8M12 4l-8 8',
  };
  function iconBtn(kind, title, onClick, cls) {
    const b = h('button', { class: 'ibtn' + (cls ? ' ' + cls : ''), type: 'button', title, 'aria-label': title },
      ui.svg('0 0 16 16', [['path', { d: ICONS[kind] }]]));
    b.addEventListener('click', () => onClick(b));
    return b;
  }
  const plural = (n, one, many, p) => t(n === 1 ? one : many, Object.assign({ n }, p));

  let view = null;

  function createYmap(onDone, opts) {
    opts = opts || {};
    return ui.prompt({
      title: t(opts.reason ? 'db.ymap.requestTitle' : 'db.ymap.newTitle'),
      text: opts.reason ? t(REQUEST_TEXT[opts.reason] || REQUEST_TEXT.spawn) : t('db.ymap.newText'),
      label: t('db.ymap.name'), placeholder: t('db.ymap.namePlaceholder'), ok: t('db.ymap.create'),
      releaseOnCancel: !!opts.reason,
      async submit(name) {
        if (!name) return t('db.ymap.nameMissing');
        const res = await V.nui.call('ymapCreate', { name, resume: !!opts.reason });
        if (!res.ok) return ui.explain(res.error);
        ui.toast('ok', t('db.ymap.created', { name }), opts.reason ? null : t('db.ymap.createdText'));
        if (onDone) onDone(res.data);
        return null;
      },
    });
  }

  function open(data) {
    if (V.app) V.app.track('database', data);
    let ymaps = [], ents = [], activeId = null, openYpHandle = null;
    const selected = new Set();
    let anchor = null;
    const drag = { start: null, active: false, ids: [], target: null, ghost: null, suppressClick: false, scrollTimer: 0 };

    const search = ui.input({ placeholder: t('db.filter'), 'aria-label': t('db.filterAria'), dataset: { autofocus: '' }, spellcheck: 'false' });
    const countEl = h('span', { class: 'sheet__sub' });

    function terms() { return search.value.toLowerCase().split(/\s+/).filter(Boolean); }
    function matches(e, tt) {
      if (!tt.length) return true;
      const s = (e.id + ' ' + e.model + ' ' + KIND(e.kind)).toLowerCase();
      return tt.every((x) => s.indexOf(x) >= 0);
    }

    function buildRows() {
      const tt = terms();
      const rows = [];
      const byY = new Map();
      for (const y of ymaps) byY.set(y.id, []);
      const orphans = [];
      for (const e of ents) (byY.get(e.ymapId) || orphans).push(e);
      for (const y of ymaps) {
        const kids = byY.get(y.id).filter((e) => matches(e, tt));
        const nameHit = tt.length && tt.every((x) => y.name.toLowerCase().indexOf(x) >= 0);
        if (tt.length && !kids.length && !nameHit) continue;
        rows.push({ t: 'y', y, shown: kids.length });
        const expanded = y.expanded || tt.length > 0;
        if (expanded) for (const e of kids) rows.push({ t: 'p', e, y });
      }
      if (orphans.length) {
        const pseudo = { id: '', name: t('db.unassigned'), expanded: true, count: orphans.length, pseudo: true };
        rows.push({ t: 'y', y: pseudo, shown: orphans.length });
        for (const e of orphans.filter((x) => matches(x, tt))) rows.push({ t: 'p', e, y: pseudo });
      }
      return rows;
    }

    function stateMark(y) {
      const st = y.state || 'saved';
      const txt = st === 'error' ? '!' : st === 'pending' ? '…' : '✓';
      return h('span', { class: 'ystate ' + st, text: txt, title: t(STATE_TEXT[st] || STATE_TEXT.saved, { err: y.error || '' }) });
    }

    function renderYmap(r, row) {
      const y = r.y;
      const arrow = h('button', { class: 'tree-arrow', type: 'button', 'aria-expanded': String(!!y.expanded),
        title: t(y.expanded ? 'db.ymap.collapse' : 'db.ymap.expand'), text: y.expanded ? '▾' : '▸' });
      if (!y.pseudo) arrow.addEventListener('click', () => toggle(y));
      const kids = [
        arrow,
        h('span', { class: 'name yname', text: y.name }),
        y.active ? h('span', { class: 'tag is-active', text: t('db.ymap.active') }) : null,
        h('span', { class: 'meta', text: plural(y.count == null ? r.shown : y.count, 'db.ymap.countOne', 'db.ymap.count') }),
      ];
      if (!y.pseudo) {
        if (y.carried) kids.push(h('span', { class: 'tag', title: t('db.ymap.carriedTitle', { n: y.carried }), text: t('db.ymap.carried', { n: y.carried }) }));
        kids.push(stateMark(y));
        kids.push(iconBtn('rename', t('db.ymap.renameTitle', { name: y.name }), () => rename(y)));
        kids.push(iconBtn('save', t('db.ymap.saveTitle'), (b) => saveNow(b, y)));
        kids.push(iconBtn('close', t('db.ymap.closeTitle', { name: y.name }), (b) => closeY(b, y), 'ibtn--danger'));
      }
      row.classList.add('is-ymap');
      row.classList.toggle('is-active', !!y.active);
      row.classList.toggle('is-droptarget', drag.active && drag.target === y.id);
      row.classList.remove('is-missing', 'is-child', 'is-picked');
      row.title = y.pseudo ? '' : (y.active ? t('db.ymap.isActive', { name: y.name }) : t('db.ymap.makeActive', { name: y.name }));
      row.setAttribute('aria-selected', String(!!y.active));
      row.replaceChildren(...kids.filter(Boolean));
    }

    function renderProp(r, row) {
      const e = r.e;
      const kids = [
        h('span', { class: 'meta', style: 'width:3.6rem', text: e.id }),
        h('span', { class: 'name', text: e.model }),
        h('span', { class: 'meta', text: KIND(e.kind) }),
        e.physics ? h('span', { class: 'tag ' + e.physics, text: PHYS(e.physics) }) : null,
      ];
      if (e.carried) {
        kids.push(h('span', { class: 'tag', text: t('db.notLoaded') }));
      } else if (e.exists) {
        if (e.ymapType) {
          kids.push(ui.btn(t('yp.button'), async (b) => {
            const ok = await V.views.properties.openYmapSide(e.handle, b, () => {
              if (openYpHandle === e.handle) { openYpHandle = null; list.refresh(); }
            });
            if (ok) { openYpHandle = e.handle; list.refresh(); }
          }, 'act btn--quiet yp-btn' + (e.ymapCustom ? ' is-custom' : '') + (openYpHandle === e.handle ? ' is-on' : ''),
          { title: t(e.ymapCustom ? 'yp.buttonTitleCustom' : 'yp.buttonTitle', { id: e.id }) }));
        }
        kids.push(ui.btn(t('db.gizmo'), (b) => gizmo(b, e), 'act btn--quiet', { title: t('db.gizmoTitle', { id: e.id }) }));
        kids.push(ui.btn(t('db.delete'), (b) => remove(b, e), 'act btn--quiet', { title: t('db.deleteTitle', { id: e.id }) }));
      } else {
        kids.push(h('span', { class: 'tag', text: t('db.notSpawned') }));
        kids.push(ui.btn(t('db.delete'), (b) => remove(b, e), 'act btn--quiet', { title: t('db.deleteTitle', { id: e.id }) }));
      }
      row.classList.remove('is-ymap', 'is-active', 'is-droptarget');
      row.classList.add('is-child');
      row.classList.toggle('is-missing', !e.exists);
      row.classList.toggle('is-picked', selected.has(e.id));
      row.removeAttribute('aria-selected');
      row.title = e.carried ? t('db.notLoadedTitle', { id: e.id }) : e.exists ? t('db.openTitle', { id: e.id }) : t('db.missingTitle', { id: e.id });
      row.replaceChildren(...kids.filter(Boolean));
    }

    const list = ui.vlist({
      empty: t('db.noYmaps'),
      rowRem: 2.25,
      render(r, row) { if (r.t === 'y') renderYmap(r, row); else renderProp(r, row); },
      pick(r, i, ev) {
        if (drag.suppressClick) { drag.suppressClick = false; return; }
        if (r.t === 'y') { if (!r.y.pseudo && !r.y.active) setActive(r.y); return; }
        const e = r.e;
        if (ev && (ev.ctrlKey || ev.metaKey)) { toggleSel(e); return; }
        if (ev && ev.shiftKey) { rangeSel(e); return; }
        if (e.exists && !e.carried) ui.run(null, 'openProperties', { handle: e.handle });
      },
    });
    list.el.classList.add('tree');

    function refilter(keep) { list.setItems(buildRows(), keep); }

    function selectable(e) { return e && e.exists && !e.carried; }
    function toggleSel(e) {
      if (!selectable(e)) return;
      if (selected.has(e.id)) selected.delete(e.id); else selected.add(e.id);
      anchor = e.id;
      list.refresh();
    }
    function rangeSel(e) {
      if (!selectable(e)) return;
      const props = list.items.filter((r) => r.t === 'p' && selectable(r.e)).map((r) => r.e.id);
      const a = props.indexOf(anchor), b = props.indexOf(e.id);
      if (a < 0) { toggleSel(e); return; }
      const [lo, hi] = a < b ? [a, b] : [b, a];
      for (let k = lo; k <= hi; k++) selected.add(props[k]);
      list.refresh();
    }

    function rowAt(x, y) {
      const el = document.elementFromPoint(x, y);
      const row = el && el.closest && el.closest('.vrow');
      if (!row || !list.el.contains(row)) return null;
      return list.items[Number(row.dataset.i)] || null;
    }
    function targetOf(r) {
      if (!r || r.y.pseudo) return null;
      const yid = r.y.id;
      const changes = drag.ids.some((id) => { const e = ents.find((x) => x.id === id); return e && e.ymapId !== yid; });
      return changes ? yid : null;
    }
    function beginDrag(r) {
      drag.active = true;
      drag.ids = selected.has(r.e.id) ? [...selected] : [r.e.id];
      drag.ghost = h('div', { class: 'drag-ghost', text: plural(drag.ids.length, 'db.dragCountOne', 'db.dragCount') });
      document.body.appendChild(drag.ghost);
      document.body.classList.add('is-dragging');
      list.refresh();
    }
    function autoScroll(y) {
      const box = list.el.getBoundingClientRect();
      const edge = 32;
      clearInterval(drag.scrollTimer);
      let dy = 0;
      if (y < box.top + edge) dy = -12; else if (y > box.bottom - edge) dy = 12;
      if (dy) drag.scrollTimer = setInterval(() => { list.el.scrollTop += dy; }, 30);
    }
    function onMove(ev) {
      if (!drag.start) return;
      if (!drag.active) {
        if (Math.abs(ev.clientX - drag.start.x) + Math.abs(ev.clientY - drag.start.y) < DRAG_PX) return;
        beginDrag(drag.start.r);
      }
      drag.ghost.style.transform = 'translate(' + (ev.clientX + 14) + 'px,' + (ev.clientY + 10) + 'px)';
      const tgt = targetOf(rowAt(ev.clientX, ev.clientY));
      if (tgt !== drag.target) { drag.target = tgt; list.refresh(); }
      drag.ghost.classList.toggle('is-ok', !!tgt);
      autoScroll(ev.clientY);
    }
    function endDrag() {
      window.removeEventListener('pointermove', onMove, true);
      window.removeEventListener('pointerup', onUp, true);
      window.removeEventListener('pointercancel', endDrag, true);
      clearInterval(drag.scrollTimer);
      if (drag.ghost) drag.ghost.remove();
      document.body.classList.remove('is-dragging');
      const was = drag.active;
      drag.start = null; drag.active = false; drag.ghost = null;
      const target = drag.target; drag.target = null;
      if (was) list.refresh();
      return was ? target : undefined;
    }
    async function onUp() {
      const ids = drag.ids.slice();
      const target = endDrag();
      if (target === undefined) return;
      drag.suppressClick = true;
      setTimeout(() => { drag.suppressClick = false; }, 0);
      if (!target) return;
      const y = ymaps.find((x) => x.id === target);
      const res = await ui.run(null, 'ymapMoveProps', { ids, target });
      if (!res.ok) return;
      selected.clear();
      const d = res.data || {};
      ui.toast('ok', plural(d.moved || ids.length, 'db.movedOne', 'db.moved', { name: y ? y.name : '' }));
      setData(d);
    }
    list.el.addEventListener('pointerdown', (ev) => {
      if (ev.button !== 0 || ev.target.closest('button')) return;
      const row = ev.target.closest('.vrow');
      if (!row) return;
      const r = list.items[Number(row.dataset.i)];
      if (!r || r.t !== 'p' || !selectable(r.e)) return;
      drag.start = { x: ev.clientX, y: ev.clientY, r };
      window.addEventListener('pointermove', onMove, true);
      window.addEventListener('pointerup', onUp, true);
      window.addEventListener('pointercancel', endDrag, true);
    });
    const offEsc = ui.onEscape(() => { if (!drag.active) return false; drag.ids = []; endDrag(); return true; });

    const closeAllBtn = ui.btn(t('db.ymap.closeAll'), closeAll, 'btn--danger');

    function setData(d) {
      d = d || {};
      if (V.app && ui.current() === 'database') V.app.track('database', d);
      ymaps = Array.isArray(d.ymaps) ? d.ymaps : [];
      ents = Array.isArray(d.entities) ? d.entities : [];
      activeId = d.activeYmapId || null;
      if (openYpHandle != null && !ents.some((e) => e.handle === openYpHandle && e.exists && !e.carried)) {
        openYpHandle = null;
        V.views.properties.closeYmapSide();
      }
      for (const id of [...selected]) if (!ents.some((e) => e.id === id && selectable(e))) selected.delete(id);
      countEl.textContent = t('db.ymap.sub', { y: ymaps.length, n: d.count == null ? ents.length : d.count, max: d.max == null ? t('hud.unlimited') : d.max });
      closeAllBtn.disabled = ymaps.length === 0;
      refilter(true);
    }

    async function reload(b) {
      const res = await ui.run(b, 'getDatabase', {});
      if (res.ok) setData(res.data);
    }
    function toggle(y) {
      y.expanded = !y.expanded;
      refilter(true);
      V.nui.call('ymapToggle', { id: y.id, expanded: y.expanded });
    }
    async function setActive(y) {
      const res = await ui.run(null, 'ymapSetActive', { id: y.id });
      if (res.ok) setData(res.data);
    }
    function rename(y) {
      return ui.prompt({
        title: t('db.ymap.renameTitle', { name: y.name }), label: t('db.ymap.name'), value: y.name, ok: t('db.ymap.rename'),
        async submit(name) {
          if (!name) return t('db.ymap.nameMissing');
          const res = await V.nui.call('ymapRename', { id: y.id, name });
          if (!res.ok) return ui.explain(res.error);
          setData(res.data);
          return null;
        },
      });
    }
    async function saveNow(b, y) {
      const res = await ui.run(b, 'ymapSave', { id: y.id }, t('db.ymap.savedNow', { name: y.name }));
      if (res.ok) setData(res.data);
    }
    async function closeY(b, y) {
      const yes = await ui.confirm({ title: t('db.ymap.confirmClose', { name: y.name }), text: t('db.ymap.confirmCloseText', { n: y.count || 0 }), ok: t('db.ymap.close') });
      if (!yes) return;
      const res = await ui.run(b, 'ymapClose', { id: y.id }, t('db.ymap.closed', { name: y.name }));
      if (res.ok) setData(res.data);
    }
    async function closeAll(b) {
      if (!ymaps.length) return;
      const yes = await ui.confirm({ title: t('db.ymap.confirmCloseAll'), text: t('db.ymap.confirmCloseAllText', { y: ymaps.length }), ok: t('db.ymap.closeAll'), danger: true });
      if (!yes) return;
      const res = await ui.run(b, 'ymapCloseAll', {}, t('db.ymap.closedAll'));
      if (res.data) setData(res.data);
    }
    async function gizmo(b, e) {
      const res = await ui.run(b, 'openGizmo', { handle: e.handle });
      if (res.ok) ui.closeAll(false);
    }
    async function remove(b, e) {
      const yes = await ui.confirm({ title: t('db.confirmDelete', { id: e.id }), text: t('db.confirmDeleteText', { model: e.model }), ok: t('db.delete'), danger: true });
      if (!yes) return;
      const res = await ui.run(b, 'delete', e.exists ? { handle: e.handle } : { id: e.id }, t('db.deleted', { id: e.id }));
      if (res.ok) setData(res.data);
    }

    search.addEventListener('input', () => refilter());
    search.addEventListener('keydown', (e) => list.keys(e));

    const sh = ui.sheet({
      name: 'database',
      title: t('db.title'),
      wide: true,
      flush: true,
      body: [
        h('div', { class: 'row', style: 'margin-bottom:.6rem' },
          h('div', { class: 'search grow' }, search),
          ui.btn(t('db.ymap.new'), () => createYmap(setData), 'btn--solid'),
          ui.btn(t('db.reload'), reload)),
        list.el,
        h('p', { class: 'hint' }, t('db.treeHint')),
      ],
      foot: [h('span', { class: 'spacer' }), closeAllBtn],
    });
    sh.subEl.replaceWith(countEl);
    sh.open(() => { view = null; offEsc(); endDrag(); });
    view = { setData };
    setData(data);
  }

  function update(data) { if (view) view.setData(data); }

  function requestYmap(p) {
    const reason = (p && p.reason) || 'spawn';
    createYmap((d) => { if (view) view.setData(d); }, { reason: reason === 'clone' ? 'clone' : 'spawn' })
      .then((ok) => { if (!ok) V.nui.call('ymapCancelPending', {}); });
  }

  V.views.database = { open, update, requestYmap };
})();

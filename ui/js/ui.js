'use strict';

(function () {
  const t = (k, p) => V.i18n.t(k, p);

  function h(tag, props, ...kids) {
    const el = document.createElement(tag);
    if (props) {
      for (const k in props) {
        const v = props[k];
        if (k === 'spellcheck') { el.setAttribute('spellcheck', String(v)); continue; }
        if (v == null || v === false) continue;
        if (k === 'class') el.className = v;
        else if (k === 'text') el.textContent = v;
        else if (k === 'on') for (const ev in v) el.addEventListener(ev, v[ev]);
        else if (k === 'dataset') Object.assign(el.dataset, v);
        else if (k === 'style') el.style.cssText = v;
        else if (k in el && typeof v !== 'string') el[k] = v;
        else el.setAttribute(k, v === true ? '' : v);
      }
    }
    append(el, kids);
    return el;
  }
  function append(el, kids) {
    for (const k of kids) {
      if (k == null || k === false) continue;
      if (Array.isArray(k)) append(el, k);
      else el.appendChild(typeof k === 'object' ? k : document.createTextNode(String(k)));
    }
  }

  const fmt = {
    num(v, d) { return v == null || isNaN(v) ? '–' : Number(v).toFixed(d == null ? 2 : d); },
    xyz(v) {
      if (!v) return null;
      if (Array.isArray(v)) return [Number(v[0]), Number(v[1]), Number(v[2])];
      if (typeof v === 'object' && 'x' in v) return [Number(v.x), Number(v.y), Number(v.z)];
      return null;
    },
  };

  function explain(err) {
    const m = /^forbidden: (.+)$/.exec(err || '');
    if (m) return t('err.missingPerm', { perm: 'vectora.' + m[1] });
    return err || t('err.unknown');
  }

  const toastBox = document.getElementById('toasts');
  function toast(level, title, text) {
    const el = h('div', { class: 'toast ' + level }, h('b', { text: title }), text ? h('span', { text }) : null);
    toastBox.appendChild(el);
    while (toastBox.children.length > 4) toastBox.firstChild.remove();
    const ms = level === 'error' ? 7000 : 4500;
    setTimeout(() => { el.classList.add('is-leaving'); setTimeout(() => el.remove(), 260); }, ms);
  }

  async function run(btn, name, data, okText) {
    if (btn) { if (btn.disabled) return { ok: false, error: 'busy' }; btn.disabled = true; btn.classList.add('is-busy'); }
    const res = await V.nui.call(name, data);
    if (btn) { btn.disabled = false; btn.classList.remove('is-busy'); }
    if (!res.ok) toast('error', t('toast.notDone'), explain(res.error));
    else if (okText) toast('ok', okText);
    return res;
  }

  const root = document.getElementById('layers');
  const stack = [];
  let releasing = false;

  function release() {
    if (releasing) return;
    releasing = true;
    const attempt = (n) => V.nui.call('closeMenu', {}).then((res) => {
      if (res.ok || n >= 2) {
        releasing = false;
        if (!res.ok) toast('error', t('toast.focusStuck'), t('toast.pressEscAgain') + ' ' + explain(res.error));
        return;
      }
      setTimeout(() => attempt(n + 1), 300);
    });
    attempt(1);
  }

  function removeEntry(entry) {
    const i = stack.indexOf(entry);
    if (i < 0) return;
    for (const e of stack.splice(i)) {
      e.el.remove();
      if (e.onClose) { try { e.onClose(); } catch (err) { console.error(err); } }
    }
    if (document.activeElement && document.activeElement !== document.body) document.activeElement.blur();
    if (stack.length) focusInside(stack[stack.length - 1].el);
    syncBody();
  }

  function close(entry) {
    removeEntry(entry);
    if (!stack.length) release();
  }

  function closeTop() {
    if (stack.length) close(stack[stack.length - 1]);
    else release();
  }

  function closeAll(doRelease) {
    if (stack.length) removeEntry(stack[0]);
    if (doRelease) release();
  }

  function focusInside(el) {
    const t = el.querySelector('[data-autofocus]') || el.querySelector('.sheet, .dialog') || el;
    if (!t.hasAttribute('tabindex') && !/^(INPUT|SELECT|TEXTAREA|BUTTON)$/.test(t.tagName)) t.setAttribute('tabindex', '-1');
    t.focus({ preventScroll: true });
  }
  function syncBody() { document.body.classList.toggle('has-layers', stack.length > 0); }

  function openSheet(name, el, onClose) {
    if (stack.length) removeEntry(stack[0]);
    const entry = { kind: 'sheet', name, el, onClose };
    stack.push(entry);
    root.appendChild(el);
    syncBody();
    requestAnimationFrame(() => focusInside(el));
    return entry;
  }

  function openSide(name, el, onClose) {
    const i = stack.findIndex((e) => e.kind === 'side');
    if (i >= 0) removeEntry(stack[i]);
    const entry = { kind: 'side', name, el, onClose };
    stack.push(entry);
    root.appendChild(el);
    syncBody();
    requestAnimationFrame(() => focusInside(el));
    return entry;
  }

  function openDialog(el, onClose) {
    const scrim = h('div', { class: 'scrim' }, el);
    const entry = { kind: 'dialog', el: scrim, onClose };
    stack.push(entry);
    root.appendChild(scrim);
    syncBody();
    requestAnimationFrame(() => focusInside(el));
    return entry;
  }

  function current() { const s = stack.find((e) => e.kind === 'sheet'); return s ? s.name : null; }
  function isOpen() { return stack.length > 0; }

  const escHooks = [];
  function onEscape(fn) { escHooks.push(fn); return () => { const i = escHooks.indexOf(fn); if (i >= 0) escHooks.splice(i, 1); }; }

  window.addEventListener('keydown', (e) => {
    if (e.key !== 'Escape' && e.key !== 'Esc') return;
    e.preventDefault();
    e.stopPropagation();
    if (e.repeat) return;
    for (let i = escHooks.length - 1; i >= 0; i--) { if (escHooks[i]()) return; }
    closeTop();
  }, true);

  function sheet({ name, title, sub, wide, cls, tabs, body, foot, flush }) {
    const closeBtn = h('button', { class: 'btn btn--quiet btn--icon sheet__close', type: 'button', title: t('ui.closeEsc'), 'aria-label': t('ui.close') }, h('span', { class: 'x' }));
    const subEl = h('span', { class: 'sheet__sub', text: sub || '' });
    const titleEl = h('h2', { class: 'sheet__title', text: title });
    const el = h('aside', { class: 'sheet' + (wide ? ' sheet--wide' : '') + (cls ? ' ' + cls : ''), role: 'dialog', 'aria-label': title, dataset: { sheet: name } },
      h('header', { class: 'sheet__head' }, titleEl, subEl, closeBtn),
      tabs || null,
      h('div', { class: 'sheet__body' + (flush ? ' sheet__body--flush' : '') }, body),
      foot ? h('footer', { class: 'sheet__foot' }, foot) : null);
    const api = { el, titleEl, subEl, entry: null };
    closeBtn.addEventListener('click', () => api.entry && close(api.entry));
    api.open = (onClose) => { api.entry = openSheet(name, el, onClose); return api; };
    api.openSide = (onClose) => { api.entry = openSide(name, el, onClose); return api; };
    return api;
  }

  function tabs(items, selected, onSelect) {
    const bar = h('div', { class: 'tabs', role: 'tablist' });
    const btns = {};
    for (const it of items) {
      if (it.hidden) continue;
      const b = h('button', { class: 'tab', type: 'button', role: 'tab', text: it.label, 'aria-selected': String(it.id === selected) });
      b.addEventListener('click', () => select(it.id));
      btns[it.id] = b;
      bar.appendChild(b);
    }
    function select(id) {
      for (const k in btns) btns[k].setAttribute('aria-selected', String(k === id));
      onSelect(id);
    }
    bar.select = select;
    return bar;
  }

  function confirm({ title, text, ok, danger }) {
    return new Promise((resolve) => {
      let result = false;
      const cancelBtn = h('button', { class: 'btn', type: 'button', text: t('ui.cancel') });
      const okBtn = h('button', { class: 'btn btn--solid' + (danger ? ' btn--danger' : ''), type: 'button', text: ok || t('ui.ok') });
      if (danger) cancelBtn.dataset.autofocus = ''; else okBtn.dataset.autofocus = '';
      const head = h('h2', { text: title });
      const d = h('div', { class: 'dialog', role: 'alertdialog', 'aria-label': title },
        head, h('p', { text }), h('div', { class: 'row' }, cancelBtn, okBtn));
      const entry = openDialog(d, () => resolve(result));
      cancelBtn.addEventListener('click', () => removeEntry(entry));
      okBtn.addEventListener('click', () => { result = true; removeEntry(entry); });
    });
  }

  function prompt({ title, text, label, value, placeholder, ok, submit, releaseOnCancel }) {
    return new Promise((resolve) => {
      let result = false;
      const inp = input({ value: value || '', placeholder: placeholder || '', maxlength: 64, spellcheck: 'false', dataset: { autofocus: '' }, 'aria-label': label || title });
      const err = h('p', { class: 'hint error', role: 'alert', hidden: true });
      const cancelBtn = h('button', { class: 'btn', type: 'button', text: t('ui.cancel') });
      const okBtn = h('button', { class: 'btn btn--solid', type: 'button', text: ok || t('ui.ok') });
      const head = h('h2', { text: title });
      const d = h('div', { class: 'dialog', role: 'dialog', 'aria-label': title },
        head, text ? h('p', { text }) : null,
        label ? field(label, inp) : inp, err,
        h('div', { class: 'row' }, cancelBtn, okBtn));
      const entry = openDialog(d, () => resolve(result));
      requestAnimationFrame(() => { inp.select(); });
      async function go() {
        if (okBtn.disabled) return;
        okBtn.disabled = true; okBtn.classList.add('is-busy');
        let msg = null;
        try { msg = submit ? await submit(inp.value.trim()) : null; } catch (e) { msg = String(e && e.message || e); }
        okBtn.disabled = false; okBtn.classList.remove('is-busy');
        if (msg) { err.textContent = msg; err.hidden = false; inp.focus(); inp.select(); return; }
        result = true;
        removeEntry(entry);
      }
      okBtn.addEventListener('click', go);
      inp.addEventListener('keydown', (e) => { if (e.key === 'Enter') { e.preventDefault(); go(); } });
      inp.addEventListener('input', () => { err.hidden = true; });
      cancelBtn.addEventListener('click', () => { if (releaseOnCancel) close(entry); else removeEntry(entry); });
    });
  }

  function info(title, content, wide) {
    const okBtn = h('button', { class: 'btn btn--solid', type: 'button', text: t('ui.close'), dataset: { autofocus: '' } });
    const d = h('div', { class: 'dialog' + (wide ? ' dialog--wide' : '') }, h('h2', { text: title }), content, h('div', { class: 'row' }, okBtn));
    const entry = openDialog(d);
    okBtn.addEventListener('click', () => { removeEntry(entry); if (!stack.length) release(); });
    return entry;
  }

  function rootPx() { return parseFloat(getComputedStyle(document.documentElement).fontSize) || 16; }

  const liveLists = new Set();
  function relayoutLists() {
    for (const l of liveLists) {
      if (l.el.isConnected) { l.seen = true; l.relayout(); }
      else if (l.seen) liveLists.delete(l);
    }
  }
  window.addEventListener('resize', relayoutLists);
  document.addEventListener('vx:rescale', relayoutLists);

  function vlist(opts) {
    const el = h('div', { class: 'list', role: 'listbox', tabindex: '-1' });
    const spacer = h('div', { class: 'list__spacer' });
    const emptyEl = h('div', { class: 'list__empty', text: opts.empty || t('ui.noEntries') });
    el.append(spacer, emptyEl);
    const pool = [];
    let items = [], cursor = -1, rowH = 32, raf = 0;

    function measure() { rowH = (opts.rowRem || 2) * rootPx(); }

    function paint() {
      raf = 0;
      spacer.style.height = items.length * rowH + 'px';
      emptyEl.hidden = items.length > 0;
      const first = Math.max(0, Math.floor(el.scrollTop / rowH) - 2);
      const count = Math.min(items.length - first, Math.ceil((el.clientHeight || 400) / rowH) + 5);
      while (pool.length < count) {
        const row = h('div', { class: 'vrow', role: 'option' });
        row.addEventListener('click', (e) => {
          if (e.target.closest('button')) return;
          const i = Number(row.dataset.i);
          setCursor(i, false);
          if (opts.pick) opts.pick(items[i], i, e);
        });
        if (opts.hover) row.addEventListener('mouseenter', () => { const i = Number(row.dataset.i); opts.hover(items[i], i); });
        pool.push(row);
        el.appendChild(row);
      }
      for (let k = 0; k < pool.length; k++) {
        const row = pool[k];
        if (k >= count) { row.hidden = true; continue; }
        const i = first + k;
        row.hidden = false;
        row.dataset.i = i;
        row.style.top = i * rowH + 'px';
        row.classList.toggle('is-cursor', i === cursor);
        opts.render(items[i], row, i);
      }
    }
    function schedule() { if (!raf) raf = requestAnimationFrame(paint); }

    function setItems(arr, keepScroll) {
      items = arr || [];
      cursor = items.length ? Math.min(Math.max(cursor, 0), items.length - 1) : -1;
      if (!keepScroll) { el.scrollTop = 0; cursor = items.length ? 0 : -1; }
      measure();
      schedule();
    }
    function setCursor(i, scroll) {
      if (!items.length) return;
      cursor = Math.max(0, Math.min(items.length - 1, i));
      if (scroll !== false) {
        const top = cursor * rowH;
        if (top < el.scrollTop) el.scrollTop = top;
        else if (top + rowH > el.scrollTop + el.clientHeight) el.scrollTop = top + rowH - el.clientHeight;
      }
      schedule();
    }
    function keys(e) {
      const page = Math.max(1, Math.floor(el.clientHeight / rowH) - 1);
      const before = cursor;
      if (e.key === 'ArrowDown') setCursor(cursor + 1);
      else if (e.key === 'ArrowUp') setCursor(cursor - 1);
      else if (e.key === 'PageDown') setCursor(cursor + page);
      else if (e.key === 'PageUp') setCursor(cursor - page);
      else if (e.key === 'Enter') { if (cursor >= 0 && opts.pick) opts.pick(items[cursor], cursor); }
      else return false;
      e.preventDefault();
      if (cursor !== before && cursor >= 0 && opts.onCursor) opts.onCursor(items[cursor], cursor);
      return true;
    }

    if (opts.hover) el.addEventListener('mouseleave', () => opts.hover(null, -1));
    el.addEventListener('scroll', schedule, { passive: true });
    liveLists.add({ el, seen: false, relayout() { measure(); schedule(); } });

    return { el, setItems, setCursor, keys, refresh: schedule, get items() { return items; }, get cursor() { return cursor; } };
  }

  function field(label, input, cls) { return h('label', { class: 'field' + (cls ? ' ' + cls : '') }, h('span', { text: label }), input); }
  function input(props) { return h('input', Object.assign({ class: 'input', type: 'text', spellcheck: false, autocomplete: 'off' }, props)); }
  function num(value, props) {
    return h('input', Object.assign({ class: 'input', type: 'number', step: 'any', value: value == null || isNaN(value) ? '' : String(value) }, props));
  }
  function select(options, value, props) {
    const s = h('select', Object.assign({ class: 'select' }, props));
    for (const o of options) {
      const opt = typeof o === 'object' ? o : { value: o, label: o };
      s.appendChild(h('option', { value: String(opt.value), text: opt.label }));
    }
    if (value != null) s.value = String(value);
    return s;
  }
  function check(label, checked, onChange, props) {
    const box = h('input', Object.assign({ type: 'checkbox', checked: !!checked }, props));
    if (onChange) box.addEventListener('change', () => onChange(box.checked, box));
    const l = h('label', { class: 'check' + (box.disabled ? ' is-disabled' : '') }, box, h('span', { text: label }));
    l.box = box;
    return l;
  }
  function btn(label, onClick, cls, props) {
    const b = h('button', Object.assign({ class: 'btn' + (cls ? ' ' + cls : ''), type: 'button', text: label }, props));
    if (onClick) b.addEventListener('click', () => onClick(b));
    return b;
  }
  function permBtn(label, perm, onClick, cls) {
    const ok = !perm || (Array.isArray(perm) ? V.store.canAny(perm) : V.store.can(perm));
    return btn(label, onClick, cls, ok ? null : { disabled: true, title: t('ui.missingPermTitle', { perm: 'vectora.' + (Array.isArray(perm) ? perm.join(' / vectora.') : perm) }) });
  }
  function section(title, ...kids) {
    return h('section', { class: 'section' }, title ? h('h3', null, title) : null, kids);
  }

  const SVG_NS = 'http://www.w3.org/2000/svg';
  function svg(viewBox, shapes, attrs) {
    const el = document.createElementNS(SVG_NS, 'svg');
    el.setAttribute('viewBox', viewBox);
    if (attrs) for (const k in attrs) el.setAttribute(k, attrs[k]);
    for (const [tag, props] of shapes) {
      const n = document.createElementNS(SVG_NS, tag);
      for (const k in props) n.setAttribute(k, props[k]);
      el.appendChild(n);
    }
    return el;
  }

  const STAR = 'M8 1.5l1.9 4.1 4.5.5-3.4 3 1 4.4L8 11.3 4 13.5l1-4.4-3.4-3 4.5-.5z';
  function star(on) {
    return h('button', { class: 'star' + (on ? ' is-on' : ''), type: 'button', title: on ? t('ui.favRemove') : t('ui.favAdd'), 'aria-pressed': String(!!on) },
      svg('0 0 16 15', [['path', { d: STAR }]]));
  }

  function mouse(part) {
    const shapes = [['rect', { x: 1, y: 1, width: 10, height: 15, rx: 5 }], ['path', { d: 'M6 1v5.5M1 6.5h10' }]];
    if (part === 'left' || part === 'right') {
      shapes.push(['path', { d: part === 'left' ? 'M6 1.6v4.9H1.6V5.5A4 4 0 0 1 6 1.6z' : 'M6 1.6v4.9h4.4V5.5A4 4 0 0 0 6 1.6z', class: 'on' }]);
    } else if (part === 'wheel') {
      shapes.push(['rect', { x: 4.8, y: 2.5, width: 2.4, height: 3.2, rx: 1.2, class: 'on' }]);
    }
    return svg('0 0 12 17', shapes, { class: 'mouse', 'aria-label': t({ left: 'key.lmb', right: 'key.rmb', wheel: 'key.wheel' }[part]) });
  }

  const SPECIAL = new Set(['Strg', 'Tab', 'Shift', 'Entf', 'Esc', 'Leertaste']);
  function key(...names) {
    const out = [];
    names.forEach((n, i) => {
      if (i) out.push(' ');
      if (n === 'LMB' || n === 'RMB' || n === 'Rad') {
        out.push(mouse(n === 'LMB' ? 'left' : n === 'RMB' ? 'right' : 'wheel'));
        out.push(h('span', { class: 'mouse-cap', text: t(n === 'LMB' ? 'key.capLeft' : n === 'RMB' ? 'key.capRight' : 'key.capWheel') }));
      }
      else if (SPECIAL.has(n)) {
        const cap = t('keycap.' + n);
        const cls = 'key' + ([...cap].length === 1 ? ' key--sym' : ' key--wide') + (n === 'Leertaste' ? ' key--space' : '');
        out.push(h('kbd', { class: cls, 'aria-label': t('key.' + n), title: t('key.' + n), text: cap }));
      }
      else out.push(h('kbd', { class: 'key', 'aria-label': n, text: n.toUpperCase() }));
    });
    return out;
  }

  V.ui = {
    h, fmt, explain, toast, run,
    sheet, tabs, confirm, prompt, info, close, closeTop, closeAll, release, current, isOpen, onEscape,
    vlist, field, input, num, select, check, btn, permBtn, section, svg, star, key,
  };
})();

'use strict';
window.V = window.V || {};

(function () {
  const state = { id: null, code: '', name: '', strings: {}, languages: [] };
  const listeners = [];

  function t(key, params) {
    let s = Object.prototype.hasOwnProperty.call(state.strings, key) ? state.strings[key] : key;
    if (params) s = s.replace(/\{(\w+)\}/g, (m, n) => (params[n] == null ? m : String(params[n])));
    return s;
  }

  function apply(root) {
    (root || document).querySelectorAll('[data-i18n]').forEach((el) => { el.textContent = t(el.dataset.i18n); });
    (root || document).querySelectorAll('[data-i18n-title]').forEach((el) => { el.title = t(el.dataset.i18nTitle); });
    (root || document).querySelectorAll('[data-i18n-aria]').forEach((el) => { el.setAttribute('aria-label', t(el.dataset.i18nAria)); });
    document.documentElement.lang = (state.id || 'en').slice(0, 2);
  }

  function set(p) {
    if (!p || typeof p !== 'object') return;
    state.id = p.id || state.id;
    state.code = p.code || state.code;
    state.name = p.name || state.name;
    state.strings = p.strings && typeof p.strings === 'object' ? p.strings : state.strings;
    state.languages = Array.isArray(p.languages) ? p.languages : state.languages;
    apply();
    for (const fn of listeners) { try { fn(state); } catch (e) { console.error(e); } }
  }

  function onChange(fn) { listeners.push(fn); }

  V.i18n = { t, set, apply, onChange, state };
})();

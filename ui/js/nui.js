'use strict';
window.V = window.V || {};

(function () {
  const inGame = typeof window.GetParentResourceName === 'function';
  const resource = inGame ? window.GetParentResourceName() : 'vectora';
  const handlers = Object.create(null);
  const t = (k, p) => (V.i18n ? V.i18n.t(k, p) : k);

  function normalize(name, res) {
    if (res && typeof res === 'object' && typeof res.ok === 'boolean') return res;
    return { ok: false, error: t('err.emptyAnswer', { name }) };
  }

  async function call(name, data) {
    const body = JSON.stringify(data == null ? {} : data);
    if (!inGame) {
      if (!V.mock) return { ok: false, error: t('err.noGame', { name }) };
      try { return normalize(name, await V.mock.handle(name, JSON.parse(body))); }
      catch (e) { return { ok: false, error: name + ': ' + e.message }; }
    }
    let text;
    try {
      const r = await fetch('https://' + resource + '/' + name, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json; charset=UTF-8' },
        body,
      });
      text = await r.text();
    } catch (e) {
      return { ok: false, error: t('err.noConnection', { name }) };
    }
    if (!text) return { ok: false, error: t('err.emptyAnswer', { name }) };
    try { return normalize(name, JSON.parse(text)); }
    catch (e) { return { ok: false, error: t('err.notJson', { name }) }; }
  }

  function on(type, fn) { handlers[type] = fn; }

  function dispatch(msg) {
    if (!msg || typeof msg.type !== 'string') return;
    const fn = handlers[msg.type];
    if (!fn) return;
    try { fn(msg.payload == null ? {} : msg.payload); }
    catch (e) { console.error('[vectora] Nachricht ' + msg.type + ':', e); }
  }

  window.addEventListener('message', (e) => dispatch(e.data));

  V.nui = { call, on, inGame };
})();

'use strict';
V.views = V.views || {};

(function () {
  const ui = V.ui, h = ui.h;
  const t = (k, p) => V.i18n.t(k, p);

  function keyTable(rows) {
    return h('dl', { class: 'keys' }, rows.map(([keys, text]) => [h('dt', null, ui.key(...keys)), h('dd', { text: t(text) })]));
  }

  function open() {
    const S = V.store;
    const K = V.hud.KEYS;
    const L = V.i18n.state;

    const langSel = ui.select(L.languages.map((l) => ({ value: l.id, label: l.code + '  ' + l.name })), L.id, { 'aria-label': t('help.language') });
    langSel.addEventListener('change', async () => {
      const res = await ui.run(null, 'setLanguage', { id: langSel.value });
      if (res.ok) { if (!V.nui.inGame) V.i18n.set(res.data); }
      else langSel.value = L.id;
    });

    const scale = Number(S.state.settings.uiScale) || 1;
    const scaleOut = h('span', { text: Math.round(scale * 100) + ' %' });
    const scaleIn = h('input', { type: 'range', min: '0.8', max: '1.4', step: '0.05', value: String(scale), 'aria-label': t('help.fontSize'), style: 'width:100%; accent-color:var(--signal)' });
    scaleIn.addEventListener('input', () => {
      scaleOut.textContent = Math.round(+scaleIn.value * 100) + ' %';
      document.documentElement.style.setProperty('--ui-scale', scaleIn.value);
      document.dispatchEvent(new Event('vx:rescale'));
    });
    scaleIn.addEventListener('change', () => S.saveSettings({ uiScale: +scaleIn.value }));

    const body = h('div', null,
      h('div', { class: 'help-keys' },
        ui.section(t('hud.legend.editor'), keyTable(K.editor)),
        ui.section(t('hud.legend.gizmo'), keyTable(K.gizmo)),
        ui.section(t('hud.legend.brush'), keyTable(K.brush)),
        ui.section(t('help.menus'), keyTable(K.menus))),
      ui.section(t('help.settings'),
        h('div', { class: 'row' },
          h('div', { style: 'width:16rem' }, ui.field(t('help.language'), langSel)),
          h('p', { class: 'hint', style: 'margin:0 0 .5rem', text: t('help.languageHint') })),
        h('div', { class: 'row', style: 'align-items:center' },
          h('div', { class: 'grow' }, ui.field(t('help.fontSize'), scaleIn)), h('span', { style: 'width:4rem; text-align:right' }, scaleOut))));

    const sh = ui.sheet({ name: 'help', title: t('help.title'), sub: S.state.version ? 'Vectora ' + S.state.version : '', cls: 'sheet--help', body });
    sh.open();
  }

  V.views.help = { open };
})();

'use strict';
(async () => {
  const di = window.di;
  const t = (k) => DI.t(k);
  let S; let ENV; let page = 'appearance'; try { page = localStorage.getItem('page') || 'appearance'; } catch (_) {} let pvState = 'expanded';
  const st = await di.getState();
  S = st.settings; ENV = st.env; DI.lang = ENV.lang;

  const preview = new DI.Island(document.getElementById('pv'), { live: false });
  const PAGES = [['general','gear','var(--sys-gray)'],['appearance','palette','var(--sys-blue)'],['animation','wave','var(--sys-purple)'],['widgets','grid','var(--sys-orange)'],['about','info','var(--sys-green)']];
  const $ = (h) => { const d = document.createElement('div'); d.innerHTML = h.trim(); return d.firstChild; };
  const set = (patch) => { Object.assign(S, patch); di.set(patch); applyPreview(); };

  function applyPreview() {
    preview.setConfig(S, ENV);
    const mb = document.querySelector('.menubar'); mb.style.height = ENV.notch.h + 'px';
    preview.setForced(pvState);
    document.querySelector('.screen').style.height = Math.max(240, ENV.notch.h + S.expandedHeight + 44) + 'px';
  }

  // ── controls ──
  const row = (label, ctl, opts = {}) => { const r = $(`<div class="row"><span class="lbl">${label}</span><span class="ctl"></span></div>`); r.querySelector('.ctl').append(...[].concat(ctl)); if (opts.off) r.classList.add('off'); return r; };
  const toggle = (key, sub) => { const get = () => (sub ? S[key][sub] : S[key]); const e = $('<div class="tg"></div>'); const sync = () => e.classList.toggle('on', !!get()); sync();
    e.onclick = () => { const v = !get(); set(sub ? { [key]: { ...S[key], [sub]: v } } : { [key]: v }); sync(); rerenderLater(); }; return e; };
  const seg = (key, opts) => { const e = $('<div class="segc"></div>'); opts.forEach(([v, l]) => { const b = $(`<button>${l}</button>`); if (S[key] === v) b.classList.add('on'); b.onclick = () => { set({ [key]: v }); e.querySelectorAll('button').forEach((x) => x.classList.remove('on')); b.classList.add('on'); }; e.append(b); }); return e; };
  const select = (key, opts) => { const w = $('<span class="popup"></span>'); const e = $('<select></select>'); opts.forEach(([v, l]) => e.append(new Option(l, v, false, S[key] === v))); e.onchange = () => set({ [key]: e.value }); w.append(e); return w; };
  const slider = (key, min, max, step, unit = '', dec = 0) => { const i = $(`<input type="range" min="${min}" max="${max}" step="${step}">`); i.value = S[key]; const v = $('<span class="val"></span>');
    const show = () => { v.textContent = (+i.value).toFixed(dec) + unit; i.style.setProperty('--p', (((+i.value - min) / (max - min)) * 100).toFixed(1) + '%'); }; show(); i.oninput = () => { show(); set({ [key]: +i.value }); }; return [i, v]; };
  const text = (key) => { const i = $('<input type="text" maxlength="60">'); i.value = S[key]; i.oninput = () => set({ [key]: i.value }); return i; };
  const area = (key) => { const i = $('<textarea maxlength="600" rows="4"></textarea>'); i.value = S[key]; i.oninput = () => set({ [key]: i.value }); return i; };
  const num = (key, min, max) => { const i = $(`<input type="number" min="${min}" max="${max}">`); i.value = S[key]; i.onchange = () => { const n = Math.min(max, Math.max(min, Math.round(+i.value || min))); i.value = n; set({ [key]: n }); }; return i; };
  const swatches = () => { const w = $('<span class="swatches"></span>'); const cur = DI.palette.snap(S.accent);
    DI.palette.accents.forEach(([name, hex]) => { const v = name === 'graphite' ? 'gray' : name;
      const sw = $(`<span class="sw" role="radio" title="${t('c_' + name)}" style="background:var(--sys-${v})">${DI.icons.check}</span>`); if (hex === cur) sw.classList.add('on');
      sw.onclick = () => { set({ accent: hex }); w.querySelectorAll('.sw').forEach((x) => x.classList.remove('on')); sw.classList.add('on'); }; w.append(sw); });
    return w; };
  const card = (...rows) => { const c = $('<div class="card"></div>'); c.append(...rows); return c; };
  const head = (k) => $(`<h3>${t(k)}</h3>`);
  const hint = (k) => $(`<div class="hint">${t(k)}</div>`);

  const builders = {
    general: () => [head('g_behavior'), card(
      row(t('expandBy'), seg('expandMode', [['hover', t('hover')], ['click', t('click')]])),
      row(t('hoverDelay'), slider('hoverDelay', 0, 0.6, 0.01, ' s', 2)),
      row(t('collapseDelay'), slider('collapseDelay', 0, 1, 0.01, ' s', 2)),
      row(t('peekDuration'), slider('peekDuration', 1, 10, 1, ' s'))),
      head('g_system'), card(
      row(t('islandEnabled'), toggle('islandEnabled')),
      row(t('display'), select('display', [['auto', t('displayAuto')], ...ENV.displays.map((d) => [d.id, d.label])])),
      row(t('launchAtLogin'), toggle('launchAtLogin')),
      row(t('showInDock'), toggle('showInDock')),
      row(t('language'), select('language', [['auto', t('langAuto')], ['ru', 'Русский'], ['en', 'English']]))),
      head('g_advanced'), card(
      row(t('autoRotate'), toggle('autoRotate')),
      row(t('autoRotateSeconds'), slider('autoRotateSeconds', 3, 30, 1, ' s'), { off: !S.autoRotate }),
      row(t('showDots'), toggle('showDots')),
      row(t('systemPollSeconds'), slider('systemPollSeconds', 1, 10, 1, ' s')),
      row(t('lowBattery'), slider('lowBattery', 5, 50, 1, ' %')))],
    appearance: () => [head('a_style'), card(
      row(t('background'), seg('background', ['black', 'graphite', 'tinted'].map((b) => [b, t('bg_' + b)]))),
      row(t('accent'), swatches()),
      row(t('shadow'), toggle('shadow')),
      row(t('shadowStrength'), slider('shadowStrength', 0.1, 1, 0.05, '', 2), { off: !S.shadow })),
      head('a_size'), card(
      row(t('width'), slider('expandedWidth', 360, 560, 1, ' pt')),
      row(t('height'), slider('expandedHeight', 150, 230, 1, ' pt')),
      row(t('cornerRadius'), slider('cornerRadius', 14, 48, 1, ' pt')),
      row(t('compactExtra'), slider('compactExtra', 80, 240, 1, ' pt'))),
      head('a_elements'), card(row(t('showArtwork'), toggle('showArtwork')), row(t('showWaveform'), toggle('showWaveform'))),
      head('a_notch'), card(
      row(t('notchAuto'), toggle('notchAuto')),
      row(t('notchWidth'), slider('notchWidth', 100, 300, 1, ' pt'), { off: S.notchAuto }),
      row(t('notchHeight'), slider('notchHeight', 20, 48, 1, ' pt'), { off: S.notchAuto }),
      row(t('calibrate'), toggle('calibrate')),
      ...(ENV.notch.detected ? [] : [hint('noNotch')]))],
    animation: () => { const P = { snappy: [0.32, 0.85], smooth: [0.55, 0.9], bouncy: [0.45, 0.62], apple: [0.45, 0.72] };
      const btns = Object.keys(P).map((k) => { const b = $(`<button class="btn2">${t(k)}</button>`); b.onclick = () => { set({ springResponse: P[k][0], springDamping: P[k][1] }); render(); }; return b; });
      return [head('an_presets'), card(row('', btns)), head('an_spring'), card(row(t('response'), slider('springResponse', 0.2, 0.9, 0.01, ' s', 2)), row(t('damping'), slider('springDamping', 0.35, 1, 0.01, '', 2)))]; },
    widgets: () => { const list = S.widgetOrder.map((id, i) => { const up = $(`<span class="ic ${i === 0 ? 'dis' : ''}">${DI.icons.up}</span>`); const dn = $(`<span class="ic ${i === S.widgetOrder.length - 1 ? 'dis' : ''}">${DI.icons.down}</span>`);
        const mv = (d) => { const o = [...S.widgetOrder]; [o[i], o[i + d]] = [o[i + d], o[i]]; set({ widgetOrder: o }); render(); }; up.onclick = () => mv(-1); dn.onclick = () => mv(1);
        const r = row(t('w_' + id), [up, dn, toggle('widgetEnabled', id)]); r.onclick = (e) => { if (!e.target.closest('.ctl')) { preview.setPage(id); } }; return r; });
      return [head('w_list'), card(...list),
        card(row(t('compactWidget'), select('compactWidget', [['auto', t('cw_auto')], ['none', t('cw_none')], ...['music', 'timer', 'clock', 'system', 'notes', 'calendar', 'reminders'].map((w) => [w, t('w_' + w)])]))),
        head('w_musicTitle'), card(row(t('musicSource'), document.createTextNode('Apple Music')),
          row(t('peekOnTrack'), toggle('peekOnTrack'))),
        head('w_widgetsTitle'), card(row(t('widgetsSync'), toggle('widgetsSync')), hint('widgetsHint')),
        head('w_timerTitle'), card(row(t('timerMinutes'), num('timerMinutes', 1, 180)), row(t('timerLabel'), text('timerLabel')), row(t('timerSound'), toggle('timerSound')), row(t('peekOnTimer'), toggle('peekOnTimer'))),
        head('w_clockTitle'), card(row(t('clock24h'), toggle('clock24h')), row(t('clockSeconds'), toggle('clockSeconds')), row(t('clockDate'), toggle('clockDate')), row(t('worldClocks'), text('worldClocks')), hint('worldClocksHint')),
        head('w_systemTitle'), card(row(t('systemBattery'), toggle('systemBattery')), row(t('systemCpu'), toggle('systemCpu'))),
        head('w_notesTitle'), card(hint('notesHint')),
        head('w_calendarTitle'), card(row(t('calendarDays'), slider('calendarDays', 1, 14, 1)), hint('calendarHint')),
        head('w_remindersTitle'), card(row(t('appleRefreshSeconds'), slider('appleRefreshSeconds', 30, 600, 30, ' s')), hint('remindersHint')),
        head('w_podsTitle'), card(row(t('podsEnabled'), toggle('podsEnabled')),
          row(t('podsDuration'), slider('podsDuration', 2, 10, 1, ' s'), { off: !S.podsEnabled }),
          row(t('podsSound'), toggle('podsSound'), { off: !S.podsEnabled }),
          row(t('podsShowCase'), toggle('podsShowCase'), { off: !S.podsEnabled }),
          row(t('podsPollSeconds'), slider('podsPollSeconds', 3, 30, 1, ' s'), { off: !S.podsEnabled }),
          row('', (() => { const b = $(`<button class="btn2">${t('podsTest')}</button>`); b.onclick = () => { pvState = 'expanded'; preview.setForced('expanded'); renderSide(); preview.showPods({ connected: true, name: 'AirPods Pro', left: 82, right: 79, case: 64 }); }; return b; })()),
          hint('podsHint'))]; },
    about: () => { const b = $(`<button class="btn2 danger">${t('reset')}</button>`); b.onclick = () => { di.reset(); };
      return [$(`<div class="about"><div class="glyph"><i></i></div><h2>Dynamic Island</h2><div style="color:var(--label-2)">${t('version')} ${ENV.version}</div><p>${t('about_text')}</p></div>`), $('<div style="text-align:center"></div>')].map((e, i) => { if (i) e.append(b); return e; }); },
  };

  const content = document.getElementById('content');
  let rerender = null;
  function rerenderLater() { clearTimeout(rerender); rerender = setTimeout(render, 30); }
  function render() {
    const y = content.scrollTop; content.innerHTML = ''; document.getElementById('ptitle').textContent = t('p_' + page);
    builders[page]().forEach((e) => content.append(e)); content.scrollTop = y;
    document.getElementById('preview').parentElement.style.display = page === 'about' ? 'none' : '';
  }
  function renderSide() {
    const side = document.getElementById('side'); side.querySelectorAll('.nav').forEach((n) => n.remove()); document.getElementById('ver').textContent = t('version') + ' ' + ENV.version;
    PAGES.forEach(([id, ic, col]) => { const n = $(`<div class="nav ${id === page ? 'on' : ''}" data-id="${id}"><i style="background:${col}">${DI.icons[ic]}</i>${t('p_' + id)}</div>`);
      n.onclick = () => { page = id; try { localStorage.setItem('page', id); } catch (_) {} renderSide(); render(); if (id === 'widgets') { /* keep */ } }; side.append(n); });
    const sg = document.getElementById('seg'); sg.innerHTML = '';
    ['idle', 'compact', 'expanded'].forEach((s) => { const b = $(`<button class="${s === pvState ? 'on' : ''}">${t('st_' + s)}</button>`); b.onclick = () => { pvState = s; preview.setForced(s); renderSide(); }; sg.append(b); });
  }

  di.onState(({ settings, env }) => { const langChanged = env.lang !== DI.lang; S = settings; ENV = env; DI.lang = env.lang; applyPreview(); if (langChanged || !content.contains(document.activeElement)) { renderSide(); render(); } });
  renderSide(); applyPreview(); render();
})();

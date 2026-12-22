'use strict';
window.DI = window.DI || {};

/**
 * The island itself: shape, spring animation, widgets.
 * Used twice: live (overlay window at the notch) and as a preview inside the settings window.
 */
DI.Island = class Island {
  constructor(root, opts = {}) {
    this.root = root;
    this.live = !!opts.live;
    this.s = null;
    this.env = null;

    this.forced = null;        // preview: force a state
    this.pointerInside = false;
    this.open = false;         // expanded by hover/click
    this.peekUntil = 0;
    this.pageId = null;
    this.pages = [];

    this.music = { status: 'none' };
    this.musicSeenAt = 0;
    this.lastTrackKey = null;
    this.demo = { playing: true, pos: 68, dur: 214 };
    this.sys = { cpu: 23, battery: { pct: 82, charging: false, plugged: false } };
    this.pods = null;
    this.apple = {};
    this.podsActive = false;
    this.podsUntil = 0;
    this._rot = Date.now();

    this.timer = { running: !this.live, elapsed: this.live ? 0 : 7 * 60 * 1000, last: Date.now(), doneUntil: 0 };
    this.lastTick = Date.now();
    this.currentState = null;
    this._lw = 0;
    this._pageDir = 0;

    this.build();
    this.tickHandle = setInterval(() => this.tick(), 250);
  }

  // ───────────── DOM ─────────────

  build() {
    const I = DI.icons;
    const wave = (c = '') => `<div class="wave ${c}"><i></i><i></i><i></i><i></i><i></i></div>`;
    const hdr = (ico, label, left = `<span data-i18n="${label}"></span>`, right = '') =>
      `<div class="hdr"><div class="hl"><span class="ico">${I[ico]}</span>${left}</div><div class="hr">${right}</div></div>`;
    this.root.classList.add('di-stage');
    this.root.innerHTML = `
      <div class="di-calib"></div>
      <div class="di-island">
        <div class="di-ear l"></div><div class="di-ear r"></div>
        <div class="di-body">
          <div class="di-bg"></div>
          <div class="di-layer compact">
            <div class="cw cw-music">
              <div class="slot left"><div class="art sm"><img alt=""><span>${I.note}</span></div></div>
              <div class="mid"></div>
              <div class="slot right">${wave()}</div>
            </div>
            <div class="cw cw-timer">
              <div class="slot left"><span class="ico">${I.timer}</span></div>
              <div class="mid"></div>
              <div class="slot right"><span class="txt num c-time"></span></div>
            </div>
            <div class="cw cw-clock">
              <div class="slot left"><span class="ico">${I.clock}</span></div>
              <div class="mid"></div>
              <div class="slot right"><span class="txt num c-clock"></span></div>
            </div>
            <div class="cw cw-notes">
              <div class="slot left"><span class="ico">${I.notes}</span></div>
              <div class="mid"></div>
              <div class="slot right"><span class="txt c-notes"></span></div>
            </div>
            <div class="cw cw-calendar">
              <div class="slot left"><span class="ico">${I.calendar}</span></div>
              <div class="mid"></div>
              <div class="slot right"><span class="txt num c-cal"></span></div>
            </div>
            <div class="cw cw-reminders">
              <div class="slot left"><span class="ico">${I.reminders}</span></div>
              <div class="mid"></div>
              <div class="slot right"><span class="txt num c-rem"></span></div>
            </div>
            <div class="cw cw-system">
              <div class="slot left"><span class="ico c-sysico">${I.battery}</span></div>
              <div class="mid"></div>
              <div class="slot right"><span class="txt num c-sys"></span></div>
            </div>
          </div>
          <div class="di-layer expanded">
            <div class="pages">
              <section class="page" data-page="music">
                <div class="m-top">
                  <div class="art"><img alt=""><span>${I.note}</span></div>
                  <div class="meta"><div class="title"></div><div class="artist"></div></div>
                  ${wave('lg')}
                </div>
                <div class="prog">
                  <div class="seek"><div class="bar"><div class="fill"></div></div></div>
                  <div class="times"><span class="cur"></span><span class="rem"></span></div>
                </div>
                <div class="controls">
                  <button class="btn" data-act="prev">${I.prev}</button>
                  <button class="btn big" data-act="play">${I.pause}</button>
                  <button class="btn" data-act="next">${I.next}</button>
                </div>
              </section>
              <section class="page" data-page="timer">
                ${hdr('timer', '', '<span class="t-label"></span>')}
                <div class="t-row">
                  <div class="t-big"></div>
                  <div class="t-btns">
                    <button class="btn rnd acc" data-act="tplay">${I.play}</button>
                    <button class="btn rnd" data-act="treset">${I.reset}</button>
                  </div>
                </div>
                <div class="t-prog"><i></i></div>
              </section>
              <section class="page" data-page="clock" data-open="Clock">
                ${hdr('clock', 'w_clock')}
                <div class="k-wrap"><div class="k-time"></div><div class="k-date"></div><div class="k-world"></div></div>
              </section>
              <section class="page" data-page="system">
                ${hdr('cpu', 'w_system')}
                <div class="s-row">
                  <div class="gauge g-bat"><div class="ring"><svg viewBox="0 0 80 80"><circle class="bgc" cx="40" cy="40" r="34"/><circle class="fg" cx="40" cy="40" r="34"/></svg><span class="g-val"></span></div><div class="g-lbl"></div></div>
                  <div class="gauge g-cpu"><div class="ring"><svg viewBox="0 0 80 80"><circle class="bgc" cx="40" cy="40" r="34"/><circle class="fg" cx="40" cy="40" r="34"/></svg><span class="g-val"></span></div><div class="g-lbl"></div></div>
                </div>
              </section>
              <section class="page" data-page="notes" data-open="Notes">
                ${hdr('notes', '', '<span class="n-title"></span>')}
                <div class="n-body"></div>
              </section>
              <section class="page" data-page="calendar" data-open="Calendar">
                ${hdr('calendar', 'w_calendar', undefined, '<span class="cal-month"></span>')}
                <div class="cal-wrap">
                  <div class="cal-date"><div class="cal-wd"></div><div class="cal-day"></div></div>
                  <div class="cal-ev"></div>
                </div>
              </section>
              <section class="page" data-page="reminders" data-open="Reminders">
                ${hdr('reminders', 'w_reminders', undefined, '<span class="r-count"></span>')}
                <div class="rem-list"></div>
              </section>
              <section class="page" data-page="airpods">
                <div class="p-wrap">
                  <div class="p-ico"><i class="p-ripple"></i><i class="p-ripple r2"></i><span>${I.pods}</span></div>
                  <div class="p-info"><div class="p-name"></div><div class="p-bats"></div></div>
                </div>
              </section>
              <div class="empty"></div>
            </div>
            <div class="dots"></div>
            <button class="desk-launch" data-act="desk" title="Apple Apps" aria-label="Apple Apps">▦</button>
          </div>
        </div>
      </div>`;

    const q = (sel) => this.root.querySelector(sel);
    this.el = q('.di-island');
    this.earL = q('.di-ear.l');
    this.earR = q('.di-ear.r');
    this.body = q('.di-body');
    this.bg = q('.di-bg');
    this.calib = q('.di-calib');
    this.layerC = q('.di-layer.compact');
    this.layerE = q('.di-layer.expanded');
    this.pagesEl = q('.pages');
    this.dotsEl = q('.dots');
    this.pageEls = {};
    this.root.querySelectorAll('.page').forEach((p) => { this.pageEls[p.dataset.page] = p; });
    this.emptyEl = q('.empty');

    q('.desk-launch').style.display = this.live ? '' : 'none';
    this.ui = {
      artC: q('.cw-music .art img'), artCBox: q('.cw-music .art'),
      waveC: q('.cw-music .wave'),
      art: q('.page[data-page=music] .art img'), artBox: q('.page[data-page=music] .art'),
      wave: q('.page[data-page=music] .wave'),
      title: q('.page[data-page=music] .title'), artist: q('.page[data-page=music] .artist'),
      seek: q('.seek'), fill: q('.fill'), cur: q('.cur'), rem: q('.rem'),
      play: q('[data-act=play]'), prev: q('[data-act=prev]'), next: q('[data-act=next]'),
      tProg: q('.t-prog i'), tBig: q('.t-big'), tLabel: q('.t-label'), tPlay: q('[data-act=tplay]'), tReset: q('[data-act=treset]'),
      tPage: q('.page[data-page=timer]'),
      cTime: q('.c-time'), cClock: q('.c-clock'), cSys: q('.c-sys'), cSysIco: q('.c-sysico'),
      kTime: q('.k-time'), kDate: q('.k-date'),
      gBat: q('.g-bat'), gCpu: q('.g-cpu'),
      nTitle: q('.n-title'), nBody: q('.n-body'), cNotes: q('.c-notes'),
      calDay: q('.cal-day'), calWd: q('.cal-wd'), calEv: q('.cal-ev'), cCal: q('.c-cal'),
      rCount: q('.r-count'), rList: q('.rem-list'), cRem: q('.c-rem'), kWorld: q('.k-world'), calMonth: q('.cal-month'),
      pName: q('.p-name'), pBats: q('.p-bats'), pIco: q('.p-ico'),
    };
    this.cw = {
      music: q('.cw-music'), timer: q('.cw-timer'), clock: q('.cw-clock'), system: q('.cw-system'),
      notes: q('.cw-notes'), calendar: q('.cw-calendar'), reminders: q('.cw-reminders'),
    };

    // images that fail to load fall back to the placeholder
    for (const img of [this.ui.artC, this.ui.art]) {
      img.addEventListener('error', () => { img.removeAttribute('src'); img.style.display = 'none'; });
      img.addEventListener('load', () => { img.style.display = 'block'; });
    }

    this.bindControls();
  }

  bindControls() {
    const u = this.ui;
    const stop = (e) => e.stopPropagation();
    this.layerE.addEventListener('click', (e) => {
      const b = e.target.closest('[data-act]');
      if (!b) {
        const pg = e.target.closest('.page[data-open]');
        if (pg && this.live && window.di && window.di.openApp) { e.stopPropagation(); window.di.openApp(pg.dataset.open); }
        return;
      }
      stop(e);
      const act = b.dataset.act;
      if (act === 'desk' && this.live && window.di) window.di.openDesk();
      else if (act === 'play') this.musicPlayPause();
      else if (act === 'next') this.musicSkip('next');
      else if (act === 'prev') this.musicSkip('prev');
      else if (act === 'tplay') this.timerToggle();
      else if (act === 'treset') this.timerReset();
    });
    u.seek.addEventListener('click', (e) => {
      e.stopPropagation();
      const m = this.musicView();
      if (!m.dur) return;
      const r = u.seek.getBoundingClientRect();
      const frac = Math.min(1, Math.max(0, (e.clientX - r.left) / r.width));
      const sec = frac * m.dur;
      if (m.demo) this.demo.pos = sec;
      else if (this.live && window.di) {
        window.di.musicCmd('seek', sec);
        this.music.position = sec; this.music.ts = Date.now();
      }
      this.render();
    });
    this.dotsEl.addEventListener('click', (e) => {
      const d = e.target.closest('[data-id]');
      if (d) { e.stopPropagation(); this.setPage(d.dataset.id); }
    });
    this.layerE.addEventListener('wheel', (e) => {
      const now = Date.now();
      const d = Math.abs(e.deltaX) > Math.abs(e.deltaY) ? e.deltaX : e.deltaY;
      const fresh = now - this._lw > 160;
      this._lw = now;
      if (!fresh || Math.abs(d) < 2 || this.pages.length < 2) return;
      this.stepPage(d > 0 ? 1 : -1);
    }, { passive: true });
  }

  // ───────────── configuration ─────────────

  t(k) { return DI.t(k); }

  setConfig(settings, env) {
    const prev = this.s;
    this.s = settings;
    this.env = env;
    this.root.style.setProperty('--accent', DI.palette.snap(settings.accent));
    this.root.style.setProperty('--sh', String(settings.shadowStrength != null ? settings.shadowStrength : 0.5));

    if (!prev || prev.springResponse !== settings.springResponse || prev.springDamping !== settings.springDamping) {
      const sp = DI.spring(settings.springResponse, settings.springDamping);
      this.root.style.setProperty('--dur', sp.duration + 's');
      this.root.style.setProperty('--ease', sp.easing);
    }

    this.calib.style.display = this.live && settings.calibrate ? 'block' : 'none';
    this.calib.style.width = env.notch.w + 'px';
    this.calib.style.height = env.notch.h + 'px';

    // fixed-size layers (so content never reflows while the shape animates)
    const n = env.notch;
    const cw = n.w + settings.compactExtra - 14;
    this.layerC.style.width = cw + 'px';
    this.layerC.style.height = n.h + 'px';
    this.root.querySelectorAll('.cw .mid').forEach((m) => { m.style.width = n.w + 'px'; });
    const ew = settings.expandedWidth - 39;
    this.layerE.style.width = ew + 'px';
    this.layerE.style.height = n.h + settings.expandedHeight + 'px';
    this.root.style.setProperty('--nh', n.h + 'px');
    this.root.style.setProperty('--notch-w', n.w + 'px');

    this.rebuildPages();
    this.applyBackground();
    this.ui.artBox.style.display = this.ui.artCBox.style.display = settings.showArtwork ? '' : 'none';
    this.ui.wave.style.display = this.ui.waveC.style.display = settings.showWaveform ? '' : 'none';
    this.layerE.classList.toggle('no-art', !settings.showArtwork);
    this.render();
    this.applyState(!prev);
  }

  rebuildPages() {
    const s = this.s;
    this.pages = s.widgetOrder.filter((w) => s.widgetEnabled[w]);
    if (!this.pages.includes(this.pageId)) this.pageId = this.pages[0] || null;
    this.dotsEl.innerHTML = this.pages.length > 1
      ? this.pages.map((id) => `<button class="dot" data-id="${id}"></button>`).join('')
      : '';
    this.emptyEl.textContent = this.t('noWidgets');
    this.root.querySelectorAll('[data-i18n]').forEach((e) => { const v = e.dataset.i18n ? this.t(e.dataset.i18n) : ''; if (e.textContent !== v) e.textContent = v; });
    this.emptyEl.style.display = this.pages.length ? 'none' : 'flex';
    this.layoutPages();
  }

  layoutPages() {
    const pods = this.podsActive;
    const idx = this.pages.indexOf(this.pageId);
    for (const id of Object.keys(this.pageEls)) {
      const el = this.pageEls[id];
      const i = this.pages.indexOf(id);
      let active; let hidden;
      if (id === 'airpods') { active = pods; hidden = !pods; }
      else { active = !pods && i === idx && i >= 0; hidden = i < 0; }
      el.classList.toggle('active', active);
      el.style.display = hidden ? 'none' : '';
      el.style.transform = active ? 'none' : `translateX(${(i < idx ? -1 : 1) * 28}px) scale(.96)`;
    }
    this.dotsEl.querySelectorAll('.dot').forEach((d) => d.classList.toggle('on', d.dataset.id === this.pageId));
    this.dotsEl.style.display = (pods || (this.s && this.s.showDots === false)) ? 'none' : '';
    this.emptyEl.style.display = (this.pages.length || pods) ? 'none' : 'flex';
  }

  setPage(id) {
    if (!this.pages.includes(id) || id === this.pageId) return;
    this.pageId = id;
    this._rot = Date.now();
    this.layoutPages();
    this.render();
  }

  stepPage(dir) {
    if (this.pages.length < 2) return;
    const i = this.pages.indexOf(this.pageId);
    this.setPage(this.pages[(i + dir + this.pages.length) % this.pages.length]);
  }

  applyBackground() {
    const s = this.s;
    let bg = '#000';
    if (s.background === 'graphite') bg = 'linear-gradient(180deg,#000 0%,var(--sys-gray6) 100%)';
    else if (s.background === 'tinted') bg = 'linear-gradient(180deg,transparent 0%,color-mix(in srgb,var(--accent) 38%,transparent) 100%),#000';
    this.bg.style.background = bg;
    this.root.style.setProperty('--ear-open', '#000');
  }

  // ───────────── state machine ─────────────

  compactWidget() {
    const s = this.s;
    const cw = s.compactWidget;
    if (cw === 'none') return null;
    if (cw !== 'auto') return s.widgetEnabled[cw] ? cw : null;
    if (s.widgetEnabled.music && this.musicView().playing) return 'music';
    if (s.widgetEnabled.timer && this.timer.running) return 'timer';
    return null;
  }

  computeState() {
    if (this.forced) return this.forced;
    if (this.open || this.podsActive || Date.now() < this.peekUntil) return 'expanded';
    return this.compactWidget() ? 'compact' : 'idle';
  }

  dims(state) {
    const n = this.env.notch;
    const s = this.s;
    if (state === 'idle') return { w: n.w, h: n.h, t: 7, b: 14 };
    if (state === 'compact') return { w: n.w + s.compactExtra, h: n.h, t: 7, b: 14 };
    return { w: s.expandedWidth, h: n.h + s.expandedHeight, t: 20, b: s.cornerRadius };
  }

  applyState(force) {
    if (!this.s || !this.env) return;
    const state = this.computeState();
    const cw = state === 'compact' ? this.compactWidget() : null;
    if (!force && state === this.currentState && cw === this.currentCompact) return;
    this.currentState = state;
    this.currentCompact = cw;

    const d = this.dims(state);
    this.el.style.width = d.w + 'px';
    this.el.style.height = d.h + 'px';
    for (const e of [this.earL, this.earR]) { e.style.width = d.t + 'px'; e.style.height = d.t + 'px'; }
    this.body.style.left = this.body.style.right = (d.t - 0.5) + 'px';
    this.body.style.borderBottomLeftRadius = this.body.style.borderBottomRightRadius = d.b + 'px';

    this.root.dataset.state = state;
    const exp = state === 'expanded';
    this.el.classList.toggle('shadowed', exp && this.s.shadow);
    this.root.style.setProperty('--ear', exp ? 'var(--ear-open)' : '#000');
    for (const id of Object.keys(this.cw)) this.cw[id].style.display = id === cw ? '' : 'none';
    this.layerE.style.pointerEvents = exp ? 'auto' : 'none';
  }

  // ───────────── pointer (live) ─────────────

  rect() { return this.el.getBoundingClientRect(); }

  pointer(inside) {
    if (this.pointerInside === inside) return;
    this.pointerInside = inside;
    clearTimeout(this._hover);
    if (inside) {
      if (this.s.expandMode === 'hover') {
        this._hover = setTimeout(() => this.setOpen(true), this.s.hoverDelay * 1000);
      }
    } else {
      this._hover = setTimeout(() => this.setOpen(false), this.s.collapseDelay * 1000);
    }
  }

  click() {
    if (this.s.expandMode === 'click') this.setOpen(!this.open);
  }

  setOpen(v) {
    if (this.open === v) return;
    this.open = v;
    if (v) this.render();
    this.applyState();
  }

  peek(seconds = this.s.peekDuration) {
    if (this.forced) return;
    this.peekUntil = Date.now() + seconds * 1000;
    this.applyState();
    clearTimeout(this._peek);
    this._peek = setTimeout(() => this.applyState(), seconds * 1000 + 50);
  }

  // ───────────── data in ─────────────

  setMusic(m) {
    if (!m) return;
    const prev = this.music;
    this.music = m;
    this.musicSeenAt = Date.now();
    if (m.status === 'ok') {
      const key = m.id || `${m.title}|${m.artist}`;
      if (this.lastTrackKey !== null && key !== this.lastTrackKey && m.state === 'playing' && this.s && this.s.peekOnTrack) {
        this.peek();
      }
      this.lastTrackKey = key;
    } else if (prev && prev.status === 'ok') {
      this.lastTrackKey = null;
    }
    this.render();
    this.applyState();
  }

  setSystem(sys) { if (sys) { this.sys = sys; this.render(); } }

  // ───────────── Apple apps ─────────────

  setApple(a) { if (a) { this.apple = a; this.render(); } }

  appleView(kind) {
    if (!this.live) {   // превью в настройках: демо-данные
      const now = Date.now() / 1000;
      if (kind === 'notes') return { status: 'ok', items: [{ title: 'Покупки', body: 'Молоко, хлеб, кофе' }] };
      if (kind === 'events') return { status: 'ok', items: [{ title: 'Созвон с командой', start: now + 3600, allDay: false }, { title: 'Ужин', start: now + 18000, allDay: false }] };
      return { status: 'ok', count: 2, items: [{ title: 'Позвонить маме' }, { title: 'Оплатить интернет' }] };
    }
    return this.apple[kind] || { status: 'wait', items: [] };
  }

  // ───────────── AirPods ─────────────

  setPods(p) {
    if (!p) return;
    this.pods = p;
    if (!this.s || !this.s.podsEnabled || !p.connected) return;
    if (p.event === 'connect') this.showPods(p);
    else if (this.podsActive) this.renderPods(false);
  }

  showPods(p) {
    if (p) this.pods = p;
    if (!this.s || !this.pods) return;
    this.podsActive = true;
    this.podsUntil = Date.now() + this.s.podsDuration * 1000;
    const el = this.pageEls.airpods;
    el.classList.remove('pop'); void el.offsetWidth; el.classList.add('pop');
    this.renderPods(true);
    this.layoutPages();
    this.applyState();
    if (this.live && this.s.podsSound && window.di) window.di.playSound('ping');
  }

  renderPods(animate) {
    const p = this.pods; const u = this.ui; const s = this.s;
    if (!p) return;
    const C = 2 * Math.PI * 34;
    const items = [];
    const has = (v) => typeof v === 'number';
    if (has(p.left) || has(p.right)) {
      if (has(p.left)) items.push([this.t('podsL'), p.left]);
      if (has(p.right)) items.push([this.t('podsR'), p.right]);
      if (s.podsShowCase && has(p.case)) items.push([this.t('podsCase'), p.case]);
    } else if (has(p.main)) items.push([this.t('podsBattery'), p.main]);
    u.pName.textContent = p.name || 'AirPods';
    u.pBats.innerHTML = items.map(([l, v]) => `<div class="pb"><div class="ring xs"><svg viewBox="0 0 80 80"><circle class="bgc" cx="40" cy="40" r="34"/><circle class="fg" cx="40" cy="40" r="34" data-v="${v}"/></svg><span class="g-val">${v}</span></div><div class="g-lbl">${l}</div></div>`).join('');
    const fgs = u.pBats.querySelectorAll('.fg');
    const paint = () => fgs.forEach((c) => {
      const v = +c.dataset.v;
      c.style.strokeDasharray = `${(v / 100 * C).toFixed(2)} ${C.toFixed(2)}`;
      c.style.stroke = v <= (s.lowBattery || 20) ? 'var(--sys-red)' : 'var(--accent)';
    });
    if (animate) {
      fgs.forEach((c) => { c.style.transition = 'none'; c.style.strokeDasharray = `0 ${C.toFixed(2)}`; });
      void u.pBats.offsetWidth;
      requestAnimationFrame(() => { fgs.forEach((c) => { c.style.transition = 'stroke-dasharray .9s cubic-bezier(.2,.8,.2,1) .25s'; }); paint(); });
    } else paint();
  }

  // ───────────── music ─────────────

  musicView() {
    const s = this.s || {};
    const demoMode = !this.live || s.musicSource === 'demo';
    if (demoMode) {
      return { demo: true, status: 'ok', playing: this.demo.playing, title: s.demoTitle || '—', artist: s.demoArtist || '',
        pos: this.demo.pos, dur: this.demo.dur, art: '' };
    }
    const m = this.music;
    if (m.status === 'ok') {
      const age = m.state === 'playing' ? (Date.now() - m.ts) / 1000 : 0;
      let pos = m.position + age;
      if (m.duration) pos = Math.min(pos, m.duration);
      return { demo: false, status: 'ok', playing: m.state === 'playing', title: m.title, artist: m.artist,
        pos, dur: m.duration, art: m.art || '' };
    }
    return { demo: false, status: m.status || 'none', playing: false, title: '', artist: '', pos: 0, dur: 0, art: '' };
  }

  musicPlayPause() {
    const m = this.musicView();
    if (m.demo) { this.demo.playing = !this.demo.playing; }
    else if (this.live && window.di && m.status === 'ok') {
      window.di.musicCmd('playpause');
      this.music.state = m.playing ? 'paused' : 'playing';
      this.music.position = m.pos; this.music.ts = Date.now();
    }
    this.render(); this.applyState();
  }

  musicSkip(dir) {
    const m = this.musicView();
    if (m.demo) this.demo.pos = 0;
    else if (this.live && window.di && m.status === 'ok') window.di.musicCmd(dir);
    this.render();
  }

  // ───────────── timer ─────────────

  timerTotal() { return (this.s ? this.s.timerMinutes : 25) * 60 * 1000; }
  timerRemaining() { return Math.max(0, this.timerTotal() - this.timer.elapsed); }

  timerToggle() {
    const tm = this.timer;
    tm.running = !tm.running;
    tm.last = Date.now();
    tm.doneUntil = 0;
    this.render(); this.applyState();
  }

  timerReset() {
    this.timer.running = false;
    this.timer.elapsed = 0;
    this.timer.doneUntil = 0;
    this.render(); this.applyState();
  }

  advanceTimer(now) {
    const tm = this.timer;
    if (!tm.running) { tm.last = now; return; }
    tm.elapsed += now - tm.last;
    tm.last = now;
    if (tm.elapsed >= this.timerTotal()) {
      tm.running = false;
      tm.elapsed = 0;
      if (this.live) {
        tm.doneUntil = now + 6000;
        if (this.s.timerSound && window.di) window.di.playSound('glass');
        if (this.s.peekOnTimer && this.s.widgetEnabled.timer) {
          this.setPage('timer');
          this.peek(Math.max(this.s.peekDuration, 4));
        }
      } else {
        tm.running = true; // keep the preview alive
      }
    }
  }

  pushTimer() {
    if (!this.live || !window.di || !window.di.timerState) return;
    const total = this.timerTotal() / 1000;
    const rem = this.timerRemaining() / 1000;
    const key = `${this.timer.running}|${Math.round(total)}|${Math.round(rem / 5)}`;
    if (key === this._tkey) return;
    this._tkey = key;
    window.di.timerState({ running: !!this.timer.running, remaining: Math.round(rem), total: Math.round(total), label: (this.s && this.s.timerLabel) || '' });
  }

  // ───────────── tick / render ─────────────

  tick() {
    if (!this.s) return;
    const now = Date.now();
    const dt = (now - this.lastTick) / 1000;
    this.lastTick = now;
    if (this.demo.playing) {
      this.demo.pos += dt;
      if (this.demo.pos >= this.demo.dur) this.demo.pos = 0;
    }
    if (this.podsActive && now >= this.podsUntil) { this.podsActive = false; this.layoutPages(); }
    if (this.s.autoRotate && !this.forced && !this.podsActive && this.currentState === 'expanded' && this.pages.length > 1
        && now - this._rot > this.s.autoRotateSeconds * 1000) { this._rot = now; this.stepPage(1); }
    this.advanceTimer(now);
    this.pushTimer();
    this.render();
    this.applyState();
  }

  static fmt(sec) {
    const t = Math.max(0, Math.floor(sec));
    const h = Math.floor(t / 3600);
    const m = Math.floor((t % 3600) / 60);
    const s = t % 60;
    return h ? `${h}:${String(m).padStart(2, '0')}:${String(s).padStart(2, '0')}` : `${m}:${String(s).padStart(2, '0')}`;
  }

  clockParts() {
    const s = this.s;
    const d = new Date();
    let h = d.getHours();
    const mm = String(d.getMinutes()).padStart(2, '0');
    const ss = String(d.getSeconds()).padStart(2, '0');
    let suffix = '';
    if (!s.clock24h) { suffix = h >= 12 ? 'PM' : 'AM'; h = h % 12 || 12; } else h = String(h).padStart(2, '0');
    return { main: `${h}:${mm}`, sec: ss, suffix, date: d };
  }

  render() {
    if (!this.s) return;
    const s = this.s; const u = this.ui; const I = DI.icons;
    const setHTML = (el, html) => { if (el._h !== html) { el.innerHTML = html; el._h = html; } };
    const setText = (el, text) => { if (el.textContent !== text) el.textContent = text; };
    const setImg = (img, src) => {
      if ((img._src || '') === src) return;
      img._src = src;
      if (src) img.src = src; else { img.removeAttribute('src'); img.style.display = 'none'; }
    };

    // music
    if (s.widgetEnabled.music || this.forced) {
      const m = this.musicView();
      let title = m.title; let artist = m.artist;
      if (m.status === 'none') { title = this.t('nothingPlaying'); artist = this.t('openPlayer'); }
      if (m.status === 'denied') { title = this.t('noAccess'); artist = this.t('noAccessHint'); }
      if (m.status === 'jsoff') { title = this.t('ytJsOff'); artist = this.t('ytJsOffHint'); }
      setText(u.title, title);
      setText(u.artist, artist);
      setImg(u.art, m.art); setImg(u.artC, m.art);
      u.wave.classList.toggle('off', !m.playing);
      u.waveC.classList.toggle('off', !m.playing);
      const frac = m.dur ? Math.min(1, m.pos / m.dur) : 0;
      u.fill.style.width = (frac * 100).toFixed(2) + '%';
      setText(u.cur, m.dur ? Island.fmt(m.pos) : '');
      setText(u.rem, m.dur ? '-' + Island.fmt(m.dur - m.pos) : '');
      setHTML(u.play, m.playing ? I.pause : I.play);
      const dead = m.status !== 'ok';
      const mp = this.layerE.querySelector('.page[data-page=music]');
      mp.classList.toggle('dead', dead);
      mp.classList.toggle('paused', !m.playing);
    }

    // timer
    if (s.widgetEnabled.timer || this.forced) {
      const rem = this.timerRemaining() / 1000;
      const total = this.timerTotal() / 1000;
      const done = Date.now() < this.timer.doneUntil;
      const frac = total ? rem / total : 1;
      u.tProg.style.width = (frac * 100).toFixed(2) + '%';
      setText(u.tBig, done ? '0:00' : Island.fmt(Math.ceil(rem)));
      setText(u.tLabel, done ? this.t('timeUp') : (s.timerLabel || this.t('focus')));
      setHTML(u.tPlay, this.timer.running ? I.pause : I.play);
      u.tPage.classList.toggle('done', done);
      setText(u.cTime, Island.fmt(Math.ceil(rem)));
    }

    // clock
    if (s.widgetEnabled.clock || this.forced || s.compactWidget === 'clock') {
      const c = this.clockParts();
      const big = `${c.main}${s.clockSeconds ? `<small class="sec">:${c.sec}</small>` : ''}${c.suffix ? `<small class="ampm">${c.suffix}</small>` : ''}`;
      setHTML(u.kTime, big);
      const loc = this.env.lang === 'ru' ? 'ru-RU' : 'en-US';
      setText(u.kDate, s.clockDate ? c.date.toLocaleDateString(loc, { weekday: 'long', day: 'numeric', month: 'long' }) : '');
      u.kDate.style.display = s.clockDate ? '' : 'none';
      const zones = (s.worldClocks || '').split(',').map((z) => z.trim()).filter(Boolean).slice(0, 3);
      const lc = this.env.lang === 'ru' ? 'ru-RU' : 'en-US';
      setHTML(u.kWorld, zones.map((z) => { try {
        const tm = new Date().toLocaleTimeString(lc, { timeZone: z, hour: '2-digit', minute: '2-digit', hour12: !s.clock24h });
        return `<span><small>${z.split('/').pop().replace(/_/g, ' ').replace(/[<>&]/g, '')}</small>${tm}</span>`; } catch (e) { return ''; } }).join(''));
      setText(u.cClock, `${c.main}${c.suffix ? ' ' + c.suffix : ''}`);
    }

    const esc = (x) => String(x).replace(/[&<>"]/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c]));
    const loc = this.env.lang === 'ru' ? 'ru-RU' : 'en-US';
    const msg = (v, none) => (v.status === 'denied' ? this.t('appleDenied') : v.status === 'error' ? this.t('appleError') : v.status === 'wait' ? '…' : none);

    // notes (приложение «Заметки»)
    if (s.widgetEnabled.notes || this.forced || s.compactWidget === 'notes') {
      const v = this.appleView('notes');
      const n = v.items && v.items[0];
      setText(u.nTitle, n ? (n.title || this.t('w_notes')) : this.t('w_notes'));
      setText(u.nBody, n ? (n.body || '') : msg(v, this.t('notesEmpty')));
      u.nBody.classList.toggle('dim', !n);
      const t0 = n ? (n.title || '') : '';
      setText(u.cNotes, t0.length > 9 ? t0.slice(0, 8) + '…' : (t0 || '—'));
    }

    // calendar (приложение «Календарь»)
    if (s.widgetEnabled.calendar || this.forced || s.compactWidget === 'calendar') {
      const d = new Date();
      const v = this.appleView('events');
      setText(u.calDay, String(d.getDate()));
      setText(u.calWd, d.toLocaleDateString(loc, { weekday: 'short' }).replace('.', ''));
      setText(u.calMonth, d.toLocaleDateString(loc, { month: 'long' }));
      const tm = (ts) => new Date(ts * 1000).toLocaleTimeString(loc, { hour: '2-digit', minute: '2-digit', hour12: !s.clock24h });
      const when = (it) => {
        if (it.allDay) return this.t('allDay');
        const dd = new Date(it.start * 1000);
        const same = dd.toDateString() === d.toDateString();
        return (same ? '' : dd.toLocaleDateString(loc, { weekday: 'short' }) + ' ') + tm(it.start);
      };
      const items = (v.items || []).slice(0, 3);
      setHTML(u.calEv, items.length ? items.map((it) => `<div class="ev"><b>${esc(when(it))}</b><span>${esc(it.title)}</span></div>`).join('') : `<div class="ev dim"><span>${esc(msg(v, this.t('noEvents')))}</span></div>`);
      setText(u.cCal, items.length ? (items[0].allDay ? this.t('allDay') : tm(items[0].start)) : d.toLocaleDateString(loc, { day: 'numeric', month: 'short' }).replace('.', ''));
    }

    // reminders (приложение «Напоминания»)
    if (s.widgetEnabled.reminders || this.forced || s.compactWidget === 'reminders') {
      const v = this.appleView('reminders');
      const items = (v.items || []).slice(0, 3);
      setText(u.rCount, items.length ? String(v.count || items.length) : '');
      setHTML(u.rList, items.length ? items.map((it) => `<div class="rm"><i></i><span>${esc(it.title)}</span></div>`).join('') : `<div class="rm dim">${esc(msg(v, this.t('noReminders')))}</div>`);
      setText(u.cRem, items.length ? String(v.count || items.length) : '0');
    }

    // system
    if (s.widgetEnabled.system || this.forced || s.compactWidget === 'system') {
      const C = 2 * Math.PI * 34;
      const bat = this.sys.battery;
      const showBat = s.systemBattery && bat;
      const showCpu = s.systemCpu;
      u.gBat.style.display = showBat ? '' : 'none';
      u.gCpu.style.display = showCpu ? '' : 'none';
      if (showBat) {
        u.gBat.querySelector('.fg').style.strokeDasharray = `${(bat.pct / 100 * C).toFixed(2)} ${C.toFixed(2)}`;
        u.gBat.querySelector('.fg').style.stroke = bat.charging ? 'var(--sys-green)' : (bat.pct <= (s.lowBattery || 20) ? 'var(--sys-red)' : 'var(--accent)');
        setText(u.gBat.querySelector('.g-val'), bat.pct + '%');
        setText(u.gBat.querySelector('.g-lbl'), bat.charging ? this.t('charging') : this.t('battery'));
      }
      if (showCpu) {
        u.gCpu.querySelector('.fg').style.strokeDasharray = `${(this.sys.cpu / 100 * C).toFixed(2)} ${C.toFixed(2)}`;
        setText(u.gCpu.querySelector('.g-val'), this.sys.cpu + '%');
        setText(u.gCpu.querySelector('.g-lbl'), this.t('cpu'));
      }
      this.pageEls.system.classList.toggle('none', !showBat && !showCpu);
      // compact
      if (bat && showBat) {
        setHTML(u.cSysIco, bat.charging ? I.bolt : I.battery);
        setText(u.cSys, bat.pct + '%');
      } else {
        setHTML(u.cSysIco, I.cpu);
        setText(u.cSys, this.sys.cpu + '%');
      }
    }
  }

  setForced(state) { this.forced = state; this.applyState(true); this.render(); }

  destroy() { clearInterval(this.tickHandle); }
};

/** Официальные системные цвета Apple (dark appearance) — единственные допустимые акценты. */
DI.palette = {
  accents: [
    ['blue', '#0A84FF'], ['purple', '#BF5AF2'], ['pink', '#FF375F'], ['red', '#FF453A'],
    ['orange', '#FF9F0A'], ['yellow', '#FFD60A'], ['green', '#30D158'], ['graphite', '#8E8E93'],
  ],
  snap(hex) {
    const h = String(hex || '').toLowerCase();
    const list = this.accents.map((a) => a[1]);
    if (list.some((c) => c.toLowerCase() === h)) return list.find((c) => c.toLowerCase() === h);
    const n = parseInt(h.slice(1), 16);
    if (!/^#[0-9a-f]{6}$/.test(h)) return list[0];
    const rgb = [(n >> 16) & 255, (n >> 8) & 255, n & 255];
    let best = list[0]; let bd = 1e9;
    for (const c of list) {
      const m = parseInt(c.slice(1), 16);
      const d = ((m >> 16) & 255) - rgb[0]; const e = ((m >> 8) & 255) - rgb[1]; const f = (m & 255) - rgb[2];
      const dist = d * d + e * e + f * f;
      if (dist < bd) { bd = dist; best = c; }
    }
    return best;
  },
};

DI.rgba = function rgba(hex, a) {
  const n = parseInt(hex.slice(1), 16);
  return `rgba(${(n >> 16) & 255}, ${(n >> 8) & 255}, ${n & 255}, ${a})`;
};

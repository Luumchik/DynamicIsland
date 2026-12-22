'use strict';
(async () => {
  const di = window.di;
  const st = await di.getState();
  DI.lang = st.env.lang;
  const island = new DI.Island(document.getElementById('root'), { live: true });
  window.island = island;
  island.setConfig(st.settings, st.env);
  island.setMusic(st.music);
  island.setSystem(st.system);
  if (st.pods) island.setPods(st.pods);
  if (st.apple) island.setApple(st.apple);
  di.onState(({ settings, env }) => { DI.lang = env.lang; island.setConfig(settings, env); });
  di.onMusic((m) => island.setMusic(m));
  di.onSystem((s) => island.setSystem(s));
  di.onPods((p) => island.setPods(p));
  di.onApple((a) => island.setApple(a));

  let ignoring = true;
  const setInside = (inside) => {
    if (ignoring === !inside) return;
    ignoring = !inside;
    di.ignoreMouse(!inside);
    island.pointer(inside);
  };
  const hit = (x, y) => {
    const r = island.rect(); const slop = 4;
    setInside(x >= r.left - slop && x <= r.right + slop && y >= -1 && y <= r.bottom + slop);
  };
  window.addEventListener('mousemove', (e) => hit(e.clientX, e.clientY));
  // Swift шлёт координаты курсора относительно окна (в т.ч. когда окно игнорирует мышь)
  window.__diMouse = (x, y) => hit(x, y);
  document.documentElement.addEventListener('mouseleave', () => setInside(false));
  window.addEventListener('click', () => island.click());
  window.addEventListener('contextmenu', (e) => { e.preventDefault(); if (!ignoring) di.contextMenu(); });
})();

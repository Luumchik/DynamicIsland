'use strict';
// Мост window.di -> нативный Swift (WKScriptMessageHandlerWithReply).
(function () {
  const handler = window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.di;
  const send = (type, payload) => (handler ? handler.postMessage({ type, payload: payload === undefined ? null : payload }) : Promise.resolve(null));
  const listeners = { state: [], music: [], system: [], pods: [], apple: [] };
  const on = (ch) => (cb) => { listeners[ch].push(cb); return () => { listeners[ch] = listeners[ch].filter((f) => f !== cb); }; };
  window.__diEmit = (ch, payload) => { for (const cb of (listeners[ch] || []).slice()) { try { cb(payload); } catch (e) { console.error(e); } } };
  window.di = {
    openDesk: () => { send('desk:open'); },
    getState: () => send('state:get'),
    onState: on('state'), onMusic: on('music'), onSystem: on('system'), onPods: on('pods'), onApple: on('apple'), openApp: (n) => { send('app:open', n); },
    set: (patch) => { send('settings:set', patch); },
    reset: () => { send('settings:reset'); },
    ignoreMouse: (v) => { send('island:ignore-mouse', !!v); },
    contextMenu: () => { send('island:context-menu'); },
    openSettings: () => { send('app:open-settings'); },
    musicCmd: (cmd, value) => { send('music:cmd', { cmd, value }); },
    playSound: (name) => { send('sound:play', name); },
    timerState: (s) => { send('timer:state', s); },
  };
})();

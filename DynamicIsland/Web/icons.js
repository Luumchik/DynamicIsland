'use strict';
window.DI = window.DI || {};

/**
 * Глифы в духе SF Symbols: единая сетка 24×24, одинаковая толщина линии (1.8),
 * скруглённые окончания, заливка у «fill»-символов. Цвет берётся из currentColor.
 */
(function () {
  const s = (body) => `<svg viewBox="0 0 24 24" aria-hidden="true">${body}</svg>`;
  const line = 'fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"';
  const fill = 'fill="currentColor"';

  DI.icons = {
    // транспорт — fill, как play.fill / pause.fill / backward.fill / forward.fill
    play: s(`<path ${fill} d="M8 5.7c0-1 1.1-1.6 1.9-1l9.6 6.3c.7.5.7 1.5 0 2l-9.6 6.3c-.8.6-1.9 0-1.9-1z"/>`),
    pause: s(`<rect ${fill} x="5.8" y="4.6" width="4.4" height="14.8" rx="1.4"/><rect ${fill} x="13.8" y="4.6" width="4.4" height="14.8" rx="1.4"/>`),
    next: s(`<path ${fill} d="M2.8 6.9c0-.9 1-1.4 1.7-.9l7 5.1c.6.4.6 1.3 0 1.8l-7 5.1c-.7.5-1.7 0-1.7-.9z"/><path ${fill} d="M12.3 6.9c0-.9 1-1.4 1.7-.9l7 5.1c.6.4.6 1.3 0 1.8l-7 5.1c-.7.5-1.7 0-1.7-.9z"/>`),
    prev: s(`<path ${fill} d="M21.2 6.9c0-.9-1-1.4-1.7-.9l-7 5.1c-.6.4-.6 1.3 0 1.8l7 5.1c.7.5 1.7 0 1.7-.9z"/><path ${fill} d="M11.7 6.9c0-.9-1-1.4-1.7-.9l-7 5.1c-.6.4-.6 1.3 0 1.8l7 5.1c.7.5 1.7 0 1.7-.9z"/>`),
    reset: s(`<path ${line} d="M4.6 12.2a7.4 7.4 0 1 0 2.3-5.4"/><path ${line} d="M4.4 3.9v3.9h3.9"/>`),

    // виджеты
    note: s(`<path ${line} d="M9.2 17.2V6.4c0-.5.4-.9.9-1l7.9-1.6c.6-.1 1.1.3 1.1.9v10.6"/><circle ${fill} cx="6.9" cy="17.4" r="2.6"/><circle ${fill} cx="16.9" cy="15.4" r="2.6"/>`),
    timer: s(`<circle ${line} cx="12" cy="13.4" r="7.1"/><path ${line} d="M12 13.4V9.6M9.6 3.4h4.8"/>`),
    clock: s(`<circle ${line} cx="12" cy="12" r="8.4"/><path ${line} d="M12 7.2V12l3.3 2"/>`),
    cpu: s(`<rect ${line} x="6.6" y="6.6" width="10.8" height="10.8" rx="2.4"/><path ${line} d="M9.6 3.6v3M14.4 3.6v3M9.6 17.4v3M14.4 17.4v3M3.6 9.6h3M3.6 14.4h3M17.4 9.6h3M17.4 14.4h3"/>`),
    battery: s(`<rect ${line} x="2.8" y="7.2" width="16" height="9.6" rx="2.7"/><path ${line} d="M21.3 10.4v3.2"/><rect ${fill} x="5" y="9.4" width="9.2" height="5.2" rx="1.2"/>`),
    bolt: s(`<path ${fill} d="M13.3 2.7 5.5 13.1c-.4.5 0 1.2.6 1.2h4.4l-.9 6c-.1.7.8 1 1.2.4l7.6-10.4c.4-.5 0-1.2-.6-1.2h-4.3l.9-6c.1-.7-.8-1-1.1-.4z"/>`),
    notes: s(`<rect ${line} x="4.9" y="3.5" width="14.2" height="17" rx="2.8"/><path ${line} d="M8.5 8.6h7M8.5 12h7M8.5 15.4h4.2"/>`),
    calendar: s(`<rect ${line} x="3.8" y="5" width="16.4" height="15.2" rx="3.2"/><path ${line} d="M3.8 9.9h16.4M8.2 3.3v3.4M15.8 3.3v3.4"/>`),
    pods: s(`<path ${fill} d="M8.3 3.6a4.3 4.3 0 0 0-1.5 8.3v6.5c0 1 .7 1.7 1.5 1.7s1.5-.7 1.5-1.7V8.1c0-2.3-.5-4.5-1.5-4.5z"/><path ${fill} d="M15.7 3.6a4.3 4.3 0 0 1 1.5 8.3v6.5c0 1-.7 1.7-1.5 1.7s-1.5-.7-1.5-1.7V8.1c0-2.3.5-4.5 1.5-4.5z"/>`),
    reminders: s(`<circle ${fill} cx="6.4" cy="7" r="1.7"/><circle ${fill} cx="6.4" cy="12" r="1.7"/><circle ${fill} cx="6.4" cy="17" r="1.7"/><path ${line} d="M11 7h8.4M11 12h8.4M11 17h8.4"/>`),

    // боковая панель настроек — fill-глифы на цветных плитках
    gear: s(`<path ${fill} fill-rule="evenodd" d="M10.3 2.6h3.4l.5 2.3c.5.2.9.4 1.4.7l2.2-.8 1.7 3-1.8 1.6c.1.5.1 1 0 1.5l1.8 1.6-1.7 3-2.2-.8c-.4.3-.9.5-1.4.7l-.5 2.3h-3.4l-.5-2.3c-.5-.2-.9-.4-1.4-.7l-2.2.8-1.7-3 1.8-1.6a5 5 0 0 1 0-1.5L4.5 8.8l1.7-3 2.2.8c.4-.3.9-.5 1.4-.7zM12 9a3 3 0 1 0 0 6 3 3 0 0 0 0-6z" transform="translate(0 1.5) scale(1)"/>`),
    palette: s(`<path ${fill} d="M12 2.8a9.2 9.2 0 1 0 0 18.4c1.5 0 2.2-1 1.8-2.2-.4-1.1.3-2.3 1.5-2.3h2c2.1 0 3.6-1.6 3.6-3.7C20.9 6.6 17 2.8 12 2.8zM7.5 12.4a1.3 1.3 0 1 1 0-2.6 1.3 1.3 0 0 1 0 2.6zm3-4.2a1.3 1.3 0 1 1 0-2.6 1.3 1.3 0 0 1 0 2.6zm4.6.1a1.3 1.3 0 1 1 0-2.6 1.3 1.3 0 0 1 0 2.6z" fill-rule="evenodd"/>`),
    wave: s(`<path ${line} stroke-width="2.2" d="M3.6 12h2.4l2.1-5.4 3.1 10.8 2.9-8.4 1.6 3H20.4"/>`),
    grid: s(`<rect ${fill} x="3.8" y="3.8" width="7.4" height="7.4" rx="2.2"/><rect ${fill} x="12.8" y="3.8" width="7.4" height="7.4" rx="2.2"/><rect ${fill} x="3.8" y="12.8" width="7.4" height="7.4" rx="2.2"/><rect ${fill} x="12.8" y="12.8" width="7.4" height="7.4" rx="2.2"/>`),
    info: s(`<path ${fill} fill-rule="evenodd" d="M12 2.9a9.1 9.1 0 1 0 0 18.2 9.1 9.1 0 0 0 0-18.2zm0 4.1a1.2 1.2 0 1 1 0 2.4 1.2 1.2 0 0 1 0-2.4zm-1.1 3.9h1.6c.5 0 .9.4.9.9v4.4h.4a.8.8 0 0 1 0 1.6h-2.9a.8.8 0 0 1 0-1.6h.4v-3.5h-.4a.8.8 0 0 1 0-1.6z"/>`),
    up: s(`<path ${line} stroke-width="2.2" d="M6.2 14.4 12 8.6l5.8 5.8"/>`),
    down: s(`<path ${line} stroke-width="2.2" d="M6.2 9.6l5.8 5.8 5.8-5.8"/>`),
    check: s(`<path ${line} stroke-width="2.6" d="M5.8 12.6l4 4 8.4-9.2"/>`),
  };
})();

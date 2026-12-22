'use strict';
window.DI = window.DI || {};

/**
 * Turns SwiftUI-style spring parameters (response = period in seconds, damping = damping ratio)
 * into a CSS `linear()` easing + duration, so width/height/radius animate with a real spring.
 */
DI.spring = function spring(response, damping) {
  const w0 = (2 * Math.PI) / Math.max(0.05, response);
  const z = Math.max(0.05, damping);
  const f = z < 1
    ? (t) => {
      const wd = w0 * Math.sqrt(1 - z * z);
      return 1 - Math.exp(-z * w0 * t) * (Math.cos(wd * t) + ((z * w0) / wd) * Math.sin(wd * t));
    }
    : (t) => 1 - Math.exp(-w0 * t) * (1 + w0 * t);

  let T = 0.1;
  for (let t = 0; t < 3; t += 0.01) if (Math.abs(f(t) - 1) > 0.002) T = t + 0.01;
  T = Math.min(T, 2.5);

  const N = Math.max(14, Math.min(72, Math.round(T * 60)));
  const pts = [];
  for (let i = 0; i <= N; i++) pts.push(+f((T * i) / N).toFixed(4));
  pts[0] = 0;
  pts[N] = 1;
  return { duration: +T.toFixed(3), easing: `linear(${pts.join(', ')})` };
};

/* blaze_banking | CC BY-NC-SA 4.0 (see LICENSE) | the bank's look. Name and colours come from Config.bank / Config.banks (config.lua);
   every other shade in the app and on the ATM is mixed from them here. The marks are simple drawings of our own. */
'use strict';
window.Brand = (() => {
  const MARKS = {
    fleeca: '<path fill="currentColor" stroke="none" d="M8.300 3H22l-1.200 4.200h-9.200l-.9 3h8.200L17.700 14.400H9.500L7.900 21H3z"/>',
    maze: '<path d="M4 21V3.500h16V21M8 21V7.500h8V21M12 11.500V21"/>',
    lombank: '<path d="M3 3h18v18H3zM9 7v10h7"/>',
    pacific: '<path d="M12 3.500V20M7 20.500h10M5 7h14M5 7l-3 7h6zM19 7l-3 7h6z"/>',
    blaine: '<path d="M20 9C18.500 3 9.500 2 5.500 7.500S4 20.500 11 21.500c5.500.5 9-3.500 9-7.500s-3.500-6.500-7-6-5 3.500-4.500 6 2.500 3.500 4.500 3"/>',
    liberty: '<path fill="currentColor" stroke="none" fill-rule="evenodd" d="M12 2c4.200 0 5.500 3.200 5.800 7 .3 3.800 1.500 6 3.700 8v1.500h-19V17c2.200-2 3.400-4.200 3.700-8C6.500 5.200 7.800 2 12 2zm0 5-1.200 2.900-3.100.2 2.400 2-.8 3L12 13.500l2.700 1.600-.8-3 2.400-2-3.100-.2zM9.500 19.700h5a2.500 2.500 0 0 1-5 0z"/>',
    bank: '<path d="M3 9.500 12 4l9 5.500zM5.500 12.500v5M10 12.500v5M14 12.500v5M18.500 12.500v5M3.500 20.500h17"/>',
  };
  const hex = (h) => [1, 3, 5].map((i) => parseInt(h.slice(i, i + 2), 16));
  const mix = (a, b, k) => '#' + hex(a).map((v, i) => Math.round(v + (hex(b)[i] - v) * k).toString(16).padStart(2, '0')).join('');
  const good = (c, or) => (/^#[0-9a-f]{6}$/i.test(c || '') ? c : or);
  const api = { id: 'fleeca', name: 'Fleeca', accent: '#4CC96A' };
  api.set = (b) => {
    if (!b) return;
    const main = good(b.color, '#1E8A3C'), a = good(b.accent, mix(main, '#ffffff', 0.35)), r = document.documentElement.style;
    api.id = b.id; api.name = b.name || api.name; api.accent = a;
    const v = {
      ember: a, ember2: mix(a, '#ffffff', 0.18), emberInk: mix(a, '#000000', 0.88), emberSoft: mix(a, '#ffffff', 0.42), emberBg: mix(a, '#10141a', 0.88), emberLine: mix(a, '#10141a', 0.74),
      tint: mix(a, '#d3dae3', 0.72), heroBg: mix(a, '#12161c', 0.94), dim: mix(main, '#10141a', 0.55),
      sign: main, signHi: mix(main, '#ffffff', 0.2), signLo: mix(main, '#000000', 0.32), stripe: good(b.stripe, main),
      glow: mix(main, '#0b0e13', 0.35), glow2: mix(main, '#0b0e13', 0.72), artBg: mix(main, '#0a0c10', 0.8),
    };
    for (const k in v) r.setProperty('--' + k, v[k]);
  };
  api.mark = (size) => `<svg viewBox="0 0 24 24"${size ? ` width="${size}" height="${size}"` : ''} fill="none" stroke="currentColor" stroke-width="2.200" stroke-linejoin="round" aria-hidden="true">${MARKS[api.id] || MARKS.bank}</svg>`;
  api.set({ id: 'fleeca', name: 'Fleeca', color: '#1E8A3C', accent: '#4CC96A', stripe: '#0C0F0D' });
  return api;
})();

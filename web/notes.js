/* blaze_banking | CC BY-NC-SA 4.0 (see LICENSE) | the bank's own notifications, and moving and resizing them */
'use strict';
/* Our own notifications, for while the bank is open. With it closed the same messages go through ox_lib (client/notify.lua). */
const NOTE_ICON = { success: '<path d="m5 12.5 4.5 4.5L19 7.5"/>', error: '<path d="M7 7l10 10M17 7 7 17"/>', warning: '<path d="M12 7v6.5M12 17v.1"/>', inform: '<path d="M12 11v6M12 7v.1"/>' };
function note(n) {
  const text = String(n.description || n.text || ''), title = n.title || Brand.name;
  if (!text && !n.title) return;
  const type = NOTE_ICON[n.type] ? n.type : 'inform', time = Math.min(20000, Math.max(2000, +n.duration || 5000));
  const same = [...toastEl.children].find((x) => !x.classList.contains('bye') && x.dataset.k === title + text); // the same line twice: start its time again
  if (same) same.remove();
  const el = document.createElement('div');
  el.className = `note ${type}`;
  el.dataset.k = title + text;
  el.innerHTML = `<span class="n-i"><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">${NOTE_ICON[type]}</svg></span><div><b>${esc(title)}</b><span>${esc(text)}</span></div><i style="animation-duration:${time}ms"></i>`;
  toastEl.appendChild(el);
  while (toastEl.children.length > 4) toastEl.firstChild.remove();
  if (n.keep) return; // samples while moving them
  setTimeout(() => { el.classList.add('bye'); setTimeout(() => el.remove(), 260); }, time);
}

/* Where they show: each player drags them where they like and sets the size. Kept by client/notify.lua. */
const toastEl = document.getElementById('toast');
window.Notes = (() => {
  const START = { x: 1, y: 1, s: 1 }; // x, y: 0 = left / top, 1 = right / bottom. s = size
  const clamp = (n, a, b, d) => (Number.isFinite(+n) ? Math.min(b, Math.max(a, +n)) : d);
  let at = { ...START }, was = null, ed = null, only = false;
  const M = 20; // px kept free at the edges
  function place() {
    const right = at.x > 0.5, low = at.y > 0.5, st = toastEl.style, W = innerWidth, H = innerHeight, w = 340 * at.s;
    const x = M + at.x * Math.max(0, W - w - 2 * M), h = (ed ? toastEl.offsetHeight : 90) * at.s, y = M + at.y * Math.max(0, H - h - 2 * M);
    st.left = right ? 'auto' : x + 'px'; st.right = right ? W - x - w + 'px' : 'auto'; // grows away from the nearest edge
    st.top = low ? 'auto' : y + 'px'; st.bottom = low ? H - y - h + 'px' : 'auto';
    st.transformOrigin = `${low ? 'bottom' : 'top'} ${right ? 'right' : 'left'}`;
    st.transform = `scale(${at.s})`;
    toastEl.classList.toggle('from-left', !right);
    if (ed) ed.classList.toggle('low', !low); // the bar stays out of the way
  }
  const load = (d) => { d = d || START; at = { x: clamp(d.x, 0, 1, 1), y: clamp(d.y, 0, 1, 1), s: clamp(d.s, 0.6, 1.8, 1) }; place(); };
  function resize(s) { at.s = clamp(Math.round(s * 20) / 20, 0.6, 1.8, 1); ed.querySelector('input').value = at.s; ed.querySelector('output').textContent = Math.round(at.s * 100) + '%'; place(); }
  function end(save) {
    if (!ed) return;
    ed.remove(); ed = null; toastEl.innerHTML = ''; toastEl.classList.remove('edit');
    document.getElementById('root').inert = false;
    if (save) post('notePlace', { place: at.x === 1 && at.y === 1 && at.s === 1 ? false : at }); else at = was;
    place();
    if (only || !S.view) close(); // opened with the command: the bank was only there to look at
    else if (save) toast('Saved. Your notifications show here now.');
  }
  function edit(just) {
    if (ed) return;
    only = just === true;
    document.getElementById('root').inert = true; // nothing behind it can be clicked or typed in
    was = { ...at };
    toastEl.innerHTML = '';
    note({ title: 'Paycheck', description: '$1,056 was deposited into your account.', type: 'success', keep: true });
    note({ title: 'Bill reminder', description: '$350 is still unpaid (due tomorrow).', type: 'warning', keep: true });
    toastEl.classList.add('edit');
    ed = document.createElement('div');
    ed.id = 'ne';
    ed.innerHTML = `<div class="ne-b" role="dialog" aria-label="Move notifications"><div><b>Drag the notifications where you want them</b><span class="muted">Scroll on them to change the size.</span></div>
      <label>Size <input type="range" min="0.6" max="1.8" step="0.05" aria-label="Size"><output></output></label><div class="gap8"><button class="btn sm" data-n="reset">Reset</button><button class="btn sm" data-n="no">Cancel</button><button class="btn pri sm" data-n="ok">Save</button></div></div>`;
    document.body.appendChild(ed);
    ed.oninput = (e) => resize(+e.target.value);
    ed.onclick = (e) => { const b = e.target.closest('[data-n]'); if (!b) return; if (b.dataset.n === 'reset') { at = { ...START }; resize(1); } else end(b.dataset.n === 'ok'); };
    resize(at.s);
  }
  let drag = null;
  toastEl.addEventListener('pointerdown', (e) => { if (!ed) return; const r = toastEl.getBoundingClientRect(); drag = { dx: e.clientX - r.left, dy: e.clientY - r.top, w: r.width, h: r.height }; toastEl.setPointerCapture(e.pointerId); e.preventDefault(); });
  toastEl.addEventListener('pointermove', (e) => { if (!drag) return; at.x = clamp((e.clientX - drag.dx - M) / Math.max(1, innerWidth - drag.w - 2 * M), 0, 1, 1); at.y = clamp((e.clientY - drag.dy - M) / Math.max(1, innerHeight - drag.h - 2 * M), 0, 1, 1); place(); });
  ['pointerup', 'pointercancel'].forEach((n) => toastEl.addEventListener(n, () => { drag = null; }));
  toastEl.addEventListener('wheel', (e) => { if (ed) { e.preventDefault(); resize(at.s + (e.deltaY < 0 ? 0.05 : -0.05)); } }, { passive: false });
  addEventListener('resize', place);
  H.noteEdit = edit;
  place();
  return {
    escape(e) { if (!ed) return false; if (e.key === 'Escape') end(false); return true; },
    message(m) {
      if (m.action === 'notify') { if (!ed) note(m.data || {}); return true; }
      if (m.action === 'notePlace') { load(m.data); return true; }
      if (m.action === 'noteEdit') { edit(m.only === true); return true; }
      return false;
    },
  };
})();
if (!IN_GAME && new URLSearchParams(location.search).get('view') === 'notify') setTimeout(() => H.noteEdit(), 300);

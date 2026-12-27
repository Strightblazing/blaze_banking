/* blaze_banking | CC BY-NC-SA 4.0 (see LICENSE) | the ATM: a machine with a screen, side buttons, keypad, card slot, cash and receipt
   Loaded after cards.js. The machine is built once; only its screen changes, so nothing flashes while you type.
   It is drawn at 980 x 672 and scaled to the player's screen. */
'use strict';
(() => {
const W = 980, HGT = 672;
const calm = () => matchMedia('(prefers-reduced-motion:reduce)').matches;
const wait = (ms) => new Promise((r) => setTimeout(r, ms));
let A = null; // { el, mode, typed, msg, busy, last }

const $a = (sel) => A.el.querySelector(sel);
const acc = () => accounts()[0] || {};
const cash = () => (D().player && D().player.cash) || 0;
const fee = () => (D().economy && D().economy.atmFee) || 0;
/* the most this card and account allow right now */
const most = () => Math.max(0, Math.min(acc().card ? acc().card.left : Infinity, (acc().balance || 0) - fee()));
const shown = (el) => A && A.el === el && el.isConnected && S.view;

/* ---------- sound: short tones, no files ---------- */
let audio;
function tone(freq, ms, vol = 0.04, type = 'square', delay = 0) {
  if ((S.atm && S.atm.sounds === false) || ((D().features || {}).atmSounds === false)) return;
  try {
    audio = audio || new AudioContext();
    const o = audio.createOscillator(), g = audio.createGain(), t = audio.currentTime + delay / 1000;
    o.type = type; o.frequency.value = freq;
    g.gain.setValueAtTime(vol, t); g.gain.exponentialRampToValueAtTime(0.0001, t + ms / 1000);
    o.connect(g).connect(audio.destination);
    o.start(t); o.stop(t + ms / 1000);
  } catch { /* no sound available */ }
}
const beep = () => tone(1180, 70);
const nope = () => { tone(240, 160); tone(200, 220, 0.04, 'square', 170); };
const whirr = (ms) => { for (let i = 0; i < ms / 55; i++) tone(90 + (i % 2) * 34, 50, 0.05, 'sawtooth', i * 55); };

/* ---------- the machine ---------- */
const KEYS = [['1'], ['2'], ['3'], ['cancel', 'Cancel'], ['4'], ['5'], ['6'], ['clear', 'Clear'], ['7'], ['8'], ['9'], ['enter', 'Enter'], [''], ['0'], ['']];
function build() {
  const el = document.createElement('div');
  const side = (s) => `<div class="am-soft am-${s}">${[0, 1, 2, 3].map((i) => `<button type="button" tabindex="-1" aria-hidden="true" data-soft="${s}${i}"></button>`).join('')}</div>`;
  el.className = 'am';
  el.innerHTML = `<div class="am-body">${['l:12px;top:66px', 'r:12px;top:66px', 'l:12px;bottom:12px', 'r:12px;bottom:12px'].map((p, i) => `<i class="am-screw" style="${p.replace('l:', 'left:').replace('r:', 'right:')};--t:${[24, -38, 71, 8][i]}deg"></i>`).join('')}<div class="am-top"><span class="am-brand">${Brand.mark(26)}<b class="num">${esc(D().bankName || Brand.name)}</b></span><span class="am-tag">ATM</span><i class="am-cam"></i><button type="button" class="am-x" data-k="close" aria-label="Leave the ATM">${ico('close', 18, 2)}</button></div>
    ${side('l')}<div class="am-bezel"><div class="am-scr" aria-live="polite"></div></div>${side('r')}
    <div class="am-reader"><span class="am-lab">Card</span><i class="am-mouth"></i><i class="am-slot"></i><i class="am-led"></i></div>
    <div class="am-keys">${KEYS.map(([k, l]) => (k ? `<button type="button" class="am-key num${l ? ' am-' + k : ''}" data-k="${k}">${l || k}</button>` : '<i class="am-blank"></i>')).join('')}<i class="am-blank"></i></div>
    <div class="am-rec"><span class="am-lab">Receipt</span><i class="am-slot"></i></div>
    <div class="am-cash"><span class="am-lab">Cash</span><i class="am-shut"><i></i></i></div><div class="am-speak"></div><div class="am-note">Check for anything fixed over the card slot. Cover your PIN.</div></div>
    <div class="am-wal"></div><div class="am-tray" title="Take your cash"></div><div class="am-gate"><div class="am-fly"></div></div>`;
  el.addEventListener('mousedown', (e) => { if (e.target.closest('button')) e.preventDefault(); }); // keep Enter for the machine
  el.addEventListener('click', (e) => {
    if (e.target.closest('.am-tray') && A.take) return A.take();
    const b = e.target.closest('button');
    if (!b || b.disabled) return;
    if (b.dataset.k) return press(b.dataset.k);
    if (b.dataset.card) return insert(b);
    if (b.dataset.soft) { const o = A.el.querySelector(`[data-opt="${b.dataset.soft}"]`); if (o && !o.disabled) run(o.dataset.do); return; }
    if (b.dataset.do) run(b.dataset.do);
    if (b.classList.contains('am-paper')) b.remove();
  });
  root.innerHTML = '';
  root.appendChild(el);
  A = { el, mode: S.view === 'atm' ? 'menu' : 'cards', typed: '', msg: '', busy: false, last: null };
  fit();
}
function fit() { if (A) A.el.style.setProperty('--k', Math.min(1.6, (innerWidth * 0.96) / W, (innerHeight * 0.96) / HGT)); }
addEventListener('resize', fit);

/* ---------- screen ---------- */
/* opts: { l0..l3, r0..r3: [label, action, disabled] } sit next to the machine's buttons */
function screen(top, opts = {}) {
  const row = (s, i) => { const o = opts[s + i]; return o ? `<button type="button" class="am-opt am-o${s}" data-opt="${s + i}" data-do="${esc(o[1])}"${o[2] ? ' disabled' : ''}>${esc(o[0])}</button>` : '<span></span>'; };
  $a('.am-scr').innerHTML = `<div class="am-bar"><span>${esc(D().bankName || Brand.name)}</span><span class="num">${new Date().toTimeString().slice(0, 5)}</span></div><div class="am-head">${top}</div><div class="am-opts">${[0, 1, 2, 3].map((i) => row('l', i) + row('r', i)).join('')}</div>`;
  A.el.querySelectorAll('[data-soft]').forEach((b) => b.classList.toggle('on', !!opts[b.dataset.soft] && !opts[b.dataset.soft][2]));
}
const big = (t, sub, bad) => `<h1>${esc(t)}</h1>${sub ? `<p class="${bad ? 'am-bad' : ''}">${esc(sub)}</p>` : ''}`;
const outWord = () => (acc().card ? 'Take card' : 'Finish');

function draw() {
  if (!A || !A.el.isConnected) build();
  const el = A.el, m = A.mode;
  el.dataset.mode = m;
  el.classList.toggle('am-in', !!S.atmCard || !!acc().card && S.view === 'atm');
  wallet();
  clearTimeout(A.back);
  if (m === 'cards') {
    if (!A.msg) return idle();
    A.back = setTimeout(() => { if (shown(el) && !A.busy && A.mode === 'cards') { A.msg = ''; draw(); } }, 4500);
    return screen(big(A.msg, 'Choose another card or leave.'));
  }
  if (m === 'wait') return screen(big('One moment', 'Do not leave the machine.'));
  if (m === 'pin') return screen(`<h1>Enter your PIN</h1><div class="am-pin" aria-label="${S.pin.length} of 4 digits">${[0, 1, 2, 3].map((i) => `<i class="${i < S.pin.length ? 'on' : ''}"></i>`).join('')}</div><p class="${A.msg ? 'am-bad' : ''}">${esc(A.msg || 'Cover the keypad.')}</p>`, { r3: ['Take card', 'eject'] });
  if (m === 'out' || m === 'in') {
    const out = m === 'out', n = +A.typed || 0, top = out ? most() : cash(), over = n > top;
    return screen(`<h1>${out ? 'How much cash?' : 'How much to put in?'}</h1><div class="am-amt num">${A.typed ? fmt(n) : '$0'}</div><p class="${A.msg || over ? 'am-bad' : ''}">${esc(A.msg || (over ? (out ? `The most you can take is ${fmt(top)}.` : `You have ${fmt(top)} in cash.`) : `Up to ${fmt(top)}. Type it on the keypad.`))}</p>`,
      { l3: [out ? `Most: ${fmt(top)}` : `All: ${fmt(top)}`, 'max', top < 1], r2: ['Confirm', 'confirm', !n || over], r3: ['Back', 'menu'] });
  }
  if (m === 'done') return screen(big(!A.last.took ? 'Take your cash' : A.last.out ? 'Anything else?' : 'Cash received', `${fmt(A.last.n)} ${A.last.out ? 'out' : 'in'}. Your balance is ${fmt(acc().balance)}.`), { r2: ['Something else', 'menu'], r3: [outWord(), 'eject'] });
  const a = acc(), c = a.card, can = most();
  screen(`<small>${esc(acctLabel(a))}${c ? ` · card ending ${esc(c.last4)}` : ''}</small><div class="am-bal num">${fmt(a.balance)}</div><p class="${A.msg ? 'am-bad' : ''}">${esc(A.msg || [c ? `${fmt(c.left)} left of today’s ${fmt(c.limit)} limit` : '', fee() ? `${fmt(fee())} fee per withdrawal` : ''].filter(Boolean).join(' · ') || 'What would you like to do?')}</p>`,
    { ...Object.fromEntries([100, 250, 500, 1000].map((n, i) => ['l' + i, [fmt(n), 'cash:' + n, n > can]])), r0: ['Other amount', 'out', can < 1], r1: ['Deposit cash', 'in', cash() < 1], r3: [outWord(), 'eject'] });
}

/* the waiting screen: plays until a card goes in. The bank is the main thing on it; the maker's mark sits small in the corner */
const TIPS = ['Cover the keypad when you type your PIN.', 'Deposit cash here, day or night.', 'Lost your card? Report it at any branch.', 'No card yet? Order one at any branch.'];
const HAS = [['Withdraw', 'M4 7h16v10H4zM12 10v4M12 21v-3M9.500 19.500 12 22l2.500-2.500'], ['Deposit', 'M4 8h16v10H4zM12 11v4M12 6V2M9.500 4.500 12 2l2.500 2.500'], ['Balance', 'M4 20h16M6.500 16v-5M12 16V6M17.500 16V9'], ['Receipt', 'M6 3h12v18l-3-2-3 2-3-2-3 2zM9 8h6M9 12h6']];
let rose;
function idle() {
  if ($a('.am-idle')) return;
  screen('');
  // engraved rosette behind everything, in the bank's colour
  rose = rose || [0, 1, 2, 3].map((q) => { let d = ''; for (let k = 0; k <= 420; k++) { const a = (k / 420) * Math.PI * 2, r = 190 + 52 * Math.cos(9 * a + q * 1.57) + 16 * Math.cos(27 * a); d += (k ? 'L' : 'M') + (r * Math.cos(a)).toFixed(1) + ' ' + (r * Math.sin(a)).toFixed(1); } return `<path d="${d}Z"/><path d="${d}Z" transform="scale(.66) rotate(10)"/><path d="${d}Z" transform="scale(.36)"/>`; }).join('');
  const now = () => { const t = new Date(); return [t.toTimeString().slice(0, 5), t.toLocaleDateString('en-US', { weekday: 'long', month: 'long', day: 'numeric' })]; };
  $a('.am-scr').innerHTML = `<div class="am-idle"><svg class="am-rose" viewBox="-260 -260 520 520" aria-hidden="true">${rose}</svg>
    <div class="am-itop"><span class="am-ibank">${Brand.mark(24)}<b class="num">${esc(D().bankName || Brand.name)}</b></span><span class="am-when"><b class="num">${now()[0]}</b>${now()[1]}</span></div>
    <div class="am-imid"><span class="am-demo" aria-hidden="true"><i class="am-dcard"><i></i></i><i class="am-dslot"></i></span><span><b class="am-begin">Insert card to begin</b><span class="am-tips">${TIPS.map((t, n) => `<span style="animation-delay:${n * 4.5}s">${t}</span>`).join('')}</span></span></div>
    <div class="am-has">${HAS.map(([t, d]) => `<span><svg width="17" height="17" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.800" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="${d}"/></svg>${t}</span>`).join('')}<img class="am-maker" src="mark.png" alt=""></div></div>`;
  const el = $a('.am-idle'), clock = setInterval(() => { if (!el.isConnected) return clearInterval(clock); el.querySelector('.am-when b').textContent = now()[0]; }, 5000);
}

/* cards sticking out of the wallet, below the machine */
function wallet() {
  const w = $a('.am-wal'), list = ((S.atm || {}).cards || []);
  const sig = A.mode === 'cards' ? list.map((c) => c.id).join() : '';
  w.classList.toggle('am-away', A.mode !== 'cards');
  if (!sig || w.dataset.sig === sig) return;
  w.dataset.sig = sig;
  const step = Math.min(150, 560 / Math.max(1, list.length - 1)), left = (760 - 180 - step * (list.length - 1)) / 2;
  w.innerHTML = list.map((c, i) => `<button type="button" class="am-card" data-card="${esc(c.id)}" style="left:${left + i * step}px" aria-label="Insert ${esc(c.name)}">${Cards.face(c)}</button>`).join('') + '<div class="bc-lea"><span>Your cards</span></div>';
}

/* ---------- card in and out ----------
   The card moves inside .am-gate: its top edge is the slot, its bottom edge is the top of the wallet, so the card disappears
   into both by itself. pose() places the card's middle; tilt leans it away from you, turn 90 puts the chip end first. */
const GATE = 103, SLOT_X = 829, CW = 180, CH = 113.5;
const pose = (x, y, tilt = 0, turn = 0, size = 1) => ({ transform: `translate(${x - CW / 2}px,${y - CH / 2}px) rotateX(${tilt}deg) rotateZ(${turn}deg) scale(${size})` });
const LINED = pose(SLOT_X, 88, 50, 90), PUSHED = pose(SLOT_X, 34, 56, 90), GONE = pose(SLOT_X, -72, 60, 90);
const button = (id) => [...A.el.querySelectorAll('.am-card')].find((x) => x.dataset.card === id);
/* where a card sits in the wallet */
const seat = (b) => ({ x: 110 + (b ? parseFloat(b.style.left) : 290) + CW / 2, y: 572 - GATE + CH / 2 });
/* out of the wallet, over to the slot (o: offsets) */
const flight = (p, o) => [{ ...pose(p.x, p.y), offset: o[0], easing: 'cubic-bezier(.3,0,.3,1)' }, { ...pose(p.x, p.y - 86, 0, 0, 1.03), offset: o[1], easing: 'ease-in' },
  { ...pose((p.x + SLOT_X) / 2, 250, 26, 52, 1.1), offset: o[2], easing: 'ease-out' }, { ...LINED, offset: o[3] }];
async function slide(card, frames, ms, cues = []) {
  const el = A.el, f = $a('.am-fly');
  if (calm()) { cues.forEach((c) => c[1]()); return; }
  f.innerHTML = Cards.face(card);
  f.style.display = 'block';
  const timers = cues.map(([at, fn]) => setTimeout(() => { if (shown(el)) fn(); }, at * ms));
  await f.animate(frames, { duration: ms, fill: 'forwards' }).finished.catch(() => {});
  timers.forEach(clearTimeout);
  f.getAnimations().forEach((x) => x.cancel());
  f.style.display = 'none';
}
const click = () => { tone(150, 45, 0.06, 'triangle'); tone(420, 25, 0.03, 'square', 20); };
const grab = (on) => A.el.classList.toggle('am-grab', on);
async function insert(b) {
  if (A.busy) return;
  const el = A.el, c = S.atm.cards.find((x) => x.id === b.dataset.card);
  if (!c) return;
  A.busy = true; A.msg = '';
  const p = seat(b);
  b.style.visibility = 'hidden';
  if (c.blocked) {
    post('atmTried', { id: c.id });
    const back = flight(p, [0, 0.12, 0.24, 0.4]).reverse().map((k, n) => ({ transform: k.transform, offset: [0.68, 0.8, 0.9, 1][n], easing: 'ease-in-out' }));
    await slide(c, [...flight(p, [0, 0.1, 0.22, 0.36]), { ...LINED, offset: 0.4, easing: 'ease-out' }, { ...PUSHED, offset: 0.48 }, { ...PUSHED, offset: 0.6, easing: 'ease-out' }, ...back], 2600,
      [[0.48, () => { click(); grab(true); }], [0.6, () => { nope(); grab(false); }]]);
    if (!shown(el)) return;
    b.style.visibility = ''; A.busy = false; A.msg = c.blocked;
    return draw();
  }
  await slide(c, [...flight(p, [0, 0.14, 0.32, 0.52]), { ...LINED, offset: 0.57, easing: 'ease-out' }, { ...PUSHED, offset: 0.67 }, { ...PUSHED, offset: 0.74, easing: 'linear' }, GONE], 1900,
    [[0.66, click], [0.74, () => { grab(true); whirr(480); screen(big('Reading your card')); }]]);
  if (!shown(el)) return;
  grab(false); tone(620, 90, 0.03, 'sine'); A.busy = false;
  S.atmCard = c; S.pin = ''; A.mode = 'pin'; // the card's place in the wallet stays empty until it comes back
  draw();
}
const inside = () => S.atmCard || (acc().card && { id: acc().card.id, kind: 'personal', design: acc().card.design, last4: acc().card.last4, holder: acc().card.holder });
/* out of the slot, held there a moment, then back into the wallet */
async function eject(then) {
  const el = A.el, c = inside();
  A.busy = true;
  if (c) {
    const b = button(c.id), p = seat(b);
    if (b) b.style.visibility = 'hidden';
    screen(big('Take your card'));
    grab(true); whirr(420);
    await slide(c, [{ ...GONE, offset: 0, easing: 'ease-out' }, { ...PUSHED, offset: 0.26 }, { ...PUSHED, offset: 0.46, easing: 'ease-in' }, { ...LINED, offset: 0.56, easing: 'ease-in' },
      { ...pose((p.x + SLOT_X) / 2, 250, 26, 52, 1.1), offset: 0.72, easing: 'ease-out' }, { ...pose(p.x, p.y - 86, 0, 0, 1.03), offset: 0.88, easing: 'ease-in' }, { ...pose(p.x, p.y), offset: 1 }], 1900,
      [[0.28, () => { tone(880, 90, 0.03, 'sine'); tone(880, 90, 0.03, 'sine', 170); }], [0.46, () => { grab(false); el.classList.remove('am-in'); $a('.am-wal').classList.remove('am-away'); }]]);
    if (!shown(el)) return;
    if (b) b.style.visibility = '';
  }
  S.atmCard = null; grab(false);
  el.classList.remove('am-in');
  A.busy = false;
  then();
}

/* ---------- keys and choices ---------- */
function press(k) {
  if (k === 'close') return close();
  if (!A || A.busy) return;
  beep();
  if (k === 'cancel') return A.mode === 'out' || A.mode === 'in' ? run('menu') : run('eject');
  if (A.mode === 'pin') {
    if (k === 'clear') { S.pin = ''; A.msg = ''; return draw(); }
    if (/^\d$/.test(k) && S.pin.length < 4) { S.pin += k; A.msg = ''; draw(); if (S.pin.length === 4) checkPin(); }
    return;
  }
  if (A.mode === 'out' || A.mode === 'in') {
    A.msg = '';
    if (k === 'enter') return run('confirm');
    if (k === 'clear') A.typed = '';
    else if (k === 'back') A.typed = A.typed.slice(0, -1);
    else if (A.typed.length < 7) A.typed = String(+(A.typed + k) || '');
    draw();
  }
}
function run(what) {
  if (A.busy) return;
  if (A.take) A.take(); // moving on takes the cash too
  if (what === 'eject') return A.mode === 'pin' ? eject(() => { S.pin = ''; A.msg = ''; A.mode = 'cards'; draw(); }) : eject(close);
  if (what === 'menu' || what === 'out' || what === 'in') { A.mode = what; A.typed = ''; A.msg = ''; return draw(); }
  if (what === 'max') { A.typed = String(A.mode === 'out' ? most() : cash()); return draw(); }
  if (what === 'confirm') { const n = +A.typed; if (n > 0 && n <= (A.mode === 'out' ? most() : cash())) move(A.mode === 'out', n); return; }
  if (what.startsWith('cash:')) move(true, +what.slice(5));
}
async function checkPin() {
  const el = A.el, pin = S.pin, card = S.atmCard;
  A.busy = true;
  const res = await post('atmPin', { id: card.id, pin });
  if (!shown(el)) return;
  A.busy = false; S.pin = '';
  if (res && res.ok) {
    S.data = res.data; S.view = 'atm'; A.mode = 'menu'; A.msg = '';
    if (acc().card) acc().card.design = card.design;
    tone(880, 90, 0.03, 'sine'); tone(1320, 140, 0.03, 'sine', 100);
    return draw();
  }
  nope();
  A.msg = (res && res.msg) || 'No answer from the bank. Try again.';
  if (!res || !res.locked) return draw();
  const why = A.msg;
  eject(async () => { S.atm = (await post('atmCards')) || S.atm; if (!shown(el)) return; A.mode = 'cards'; A.msg = why; draw(); });
}

/* ---------- money ---------- */
async function move(out, n) {
  const el = A.el, back = A.mode, old = acc().card || {};
  A.busy = true; A.mode = 'wait'; draw();
  const res = await post('action', { name: out ? 'withdraw' : 'deposit', data: { account: acc().id, amount: n } });
  if (!shown(el)) return;
  if (!res || !res.ok) { nope(); A.busy = false; A.mode = back; A.msg = (res && res.msg) || 'No answer from the bank. Try again.'; return draw(); }
  if (res.data) S.data = res.data;
  if (acc().card) acc().card.design = old.design;
  A.last = { out, n, took: !out };
  await (out ? pay(n) : feed(n));
  if (!shown(el)) return;
  A.busy = false; A.mode = 'done'; draw();
  receipt(out, n);
}
/* A banknote, drawn once per value and reused as a picture (380 x 162, the shape of a real bill). San Andreas money, not a copy of
   any real note. Each value: [words, tint of the paper's middle, colour of the big number] */
const BILLS = { 100: ['ONE HUNDRED', '#A9C3CF', '#8A6A2C'], 50: ['FIFTY', '#D3AFA6', '#7C3A3A'], 20: ['TWENTY', '#D9C79A', '#2F6B45'], 10: ['TEN', '#E0B98C', '#A0561F'], 5: ['FIVE', '#C2B1CF', '#5E4380'], 1: ['ONE', '#C3CDB4', '#2E4A36'] };
const bills = {};
function bill(v) {
  if (bills[v]) return bills[v];
  const [words, tint, big] = BILLS[v], ink = '#26382C', green = '#2C6A48', T = Math.PI * 2;
  let seed = v * 7919 + 13;
  const rnd = () => (seed = (seed * 16807) % 2147483647) / 2147483647;
  const path = (n, f) => { let d = ''; for (let k = 0; k <= n; k++) { const [x, y] = f(k / n); d += (k ? 'L' : 'M') + x.toFixed(1) + ' ' + y.toFixed(1); } return d; };
  // engraved lace, the kind printed behind the numbers
  const lace = (cx, cy, rx, ry, petals, w = 0.55) => [0, 1, 2].map((q) => `<path d="${path(300, (t) => { const a = t * T, r = 0.72 + 0.28 * Math.cos(petals * a + q * 2.1); return [cx + rx * r * Math.cos(a), cy + ry * r * Math.sin(a)]; })}" fill="none" stroke="${ink}" stroke-width="${w}"/>`).join('');
  const waves = Array.from({ length: 30 }, (_, l) => `<path d="${path(60, (t) => [22 + t * 336, 24 + l * 4 + 5 * Math.sin(t * T * 2 + l * 0.32)])}"/>`).join('');
  const edge = (y) => Array.from({ length: 3 }, (_, q) => `<path d="${path(260, (t) => [14 + t * 352, y + 3.6 * Math.sin(t * T * 22 + q * 2.1)])}"/>`).join('');
  const side = (x) => Array.from({ length: 3 }, (_, q) => `<path d="${path(110, (t) => [x + 3.6 * Math.sin(t * T * 9 + q * 2.1), 14 + t * 134])}"/>`).join('');
  const txt = (x, y, size, t, more = '') => `<text x="${x}" y="${y}" font-size="${size}" text-anchor="middle" ${more}>${t}</text>`;
  const corner = (x, y, size) => `${lace(x, y, size * 1.12, size * 0.72, 11)}${txt(x, y + size * 0.3, size * 0.88, v, `fill="#EEF0DF" stroke="${ink}" stroke-width="3" paint-order="stroke" font-weight="700"`)}`;
  const teeth = (cx, cy, r, n) => { let d = ''; for (let k = 0; k < n * 2; k++) { const a = (k / n) * Math.PI, q = k % 2 ? r : r * 0.88; d += (k ? 'L' : 'M') + (cx + q * Math.cos(a)).toFixed(1) + ' ' + (cy + q * Math.sin(a)).toFixed(1); } return d + 'Z'; };
  const seal = (cx, cy, c, inside) => `<path d="${teeth(cx, cy, 17, 30)}" fill="none" stroke="${c}" stroke-width="2.4"/><circle cx="${cx}" cy="${cy}" r="11.500" fill="none" stroke="${c}"/>${inside}`;
  const serial = 'LS ' + String(Math.floor(rnd() * 9e7) + 1e7) + ' ' + 'ABCDEFGH'[Math.floor(rnd() * 8)];
  const hatch = (id, gap, w, turn) => `<pattern id="${id}" width="${gap}" height="${gap}" patternUnits="userSpaceOnUse" patternTransform="rotate(${turn})"><path d="M0 0H${gap}" stroke="${ink}" stroke-width="${w}"/></pattern>`;
  // the portrait: flat tones, each one built from engraving lines
  const face = `<g clip-path="url(#ov)"><rect x="140" y="20" width="100" height="120" fill="#D3D8C2"/><rect x="140" y="20" width="100" height="120" fill="url(#h1)"/>
    <path d="M142 140c2-24 16-31 35-35h26c19 4 33 11 35 35z" fill="#5E6E60"/><path d="M142 140c2-24 16-31 35-35h26c19 4 33 11 35 35z" fill="url(#h3)"/>
    <path d="M177 98h26v11l-13 15-13-15z" fill="#D9DCC9"/><path d="M177 98h26v9c-8 5-18 5-26 0z" fill="url(#h2)"/><path d="M177 106l13 16-9 10-10-22zM203 106l-13 16 9 10 10-22z" fill="#F0F1E4" stroke="${ink}" stroke-width=".9"/><path d="M186 119h8l3 21h-14z" fill="${ink}"/>
    <path d="M169 66c0-20 9-29 21-29s21 9 21 29c0 8-1 15-4 22-4 9-10 15-17 15s-13-6-17-15c-3-7-4-14-4-22z" fill="#E6E8D8" stroke="${ink}" stroke-width=".9"/>
    <path d="M197 40c9 4 14 12 14 26 0 8-1 15-4 22-4 9-10 15-17 15 9-9 12-20 12-32 0-13-2-23-5-31z" fill="url(#h2)"/><path d="M169 66c0 8 1 15 4 22l4 6c-2-10-4-18-4-28zM180 95q10 5 20 0l-4 6q-6 3-12 0z" fill="url(#h2)"/>
    <path d="M165 72c-5-26 6-43 26-43 19 0 29 15 24 43l-4-1c1-12-3-20-10-25-9 4-20 4-26 1-4 6-6 13-6 24z" fill="#3B4A3F"/><path d="M168 60c0-17 9-27 23-27M173 52c2-9 9-15 19-15M212 62c1-13-5-23-14-27" fill="none" stroke="#C9CFBA" stroke-width=".9"/>
    <path d="M174 66q6-4 12-1M194 65q6-3 12 1" fill="none" stroke="${ink}" stroke-width="2.2"/><path d="M175 71q5-4 10 0q-5 3-10 0zM195 71q5-4 10 0q-5 3-10 0z" fill="#F3F4EA" stroke="${ink}" stroke-width=".9"/><circle cx="180" cy="71" r="1.900" fill="${ink}"/><circle cx="200" cy="71" r="1.900" fill="${ink}"/>
    <path d="M190 69c0 6-3 10-4 13q4 3 8 0" fill="none" stroke="${ink}" stroke-width="1"/><path d="M182 90q8-3 16 0q-8 4-16 0z" fill="${ink}"/><path d="M185 95h10" stroke="${ink}" stroke-width=".7"/></g>`;
  const words2 = `${words} DOLLAR${v > 1 ? 'S' : ''}`;
  const plate = Math.max(66, words2.length * 5.1);
  const svg = `<svg xmlns="http://www.w3.org/2000/svg" width="760" height="324" viewBox="0 0 380 162"><defs>
    <linearGradient id="pp" x2="1"><stop stop-color="#D5DAC4"/><stop offset=".3" stop-color="#E4E5D2"/><stop offset=".52" stop-color="${tint}"/><stop offset=".75" stop-color="#E2E4D1"/><stop offset="1" stop-color="#CED5BD"/></linearGradient>
    <linearGradient id="fold" x2="1"><stop stop-color="#000" stop-opacity=".16"/><stop offset=".05" stop-opacity="0"/><stop offset=".485" stop-opacity="0"/><stop offset=".5" stop-opacity=".09"/><stop offset=".506" stop-color="#fff" stop-opacity=".17"/><stop offset=".53" stop-color="#fff" stop-opacity="0"/><stop offset=".95" stop-opacity="0"/><stop offset="1" stop-opacity=".18"/></linearGradient>
    <filter id="wear" x="0" y="0" width="1" height="1"><feTurbulence type="fractalNoise" baseFrequency=".035 .05" numOctaves="4" seed="${v}"/><feColorMatrix values="0 0 0 0 .22 0 0 0 0 .2 0 0 0 0 .12 .9 0 0 0 -.38"/></filter>
    <filter id="fib" x="0" y="0" width="1" height="1"><feTurbulence type="fractalNoise" baseFrequency=".5 .9" numOctaves="2" seed="3"/><feColorMatrix values="0 0 0 0 .2 0 0 0 0 .22 0 0 0 0 .15 .8 0 0 0 -.33"/></filter>
    <clipPath id="ov"><ellipse cx="190" cy="80" rx="41" ry="53"/></clipPath>${hatch('h1', 2.6, 0.55, 0)}${hatch('h2', 2.1, 0.8, 38)}${hatch('h3', 2.4, 1.2, -42)}</defs>
    <rect width="380" height="162" fill="url(#pp)"/><g fill="none" stroke="${green}" stroke-width=".45" opacity=".5">${waves}</g>
    ${v === 100 ? '<rect x="246" width="9" height="162" fill="#3C6FA6" opacity=".75"/><path d="M250.500 4V160" stroke="#BFD9F2" stroke-width="3" stroke-dasharray="4 7" opacity=".8"/>' : v > 1 ? '<rect x="126" width="2.500" height="162" fill="#3B5446" opacity=".28"/>' : ''}
    <g fill="none" stroke="${ink}" stroke-width=".8">${edge(13)}${edge(149)}${side(13)}${side(367)}</g><rect x="7.500" y="7.500" width="365" height="147" fill="none" stroke="${ink}" stroke-width="1.300"/><rect x="19" y="19" width="342" height="124" fill="none" stroke="${ink}" stroke-width=".9"/>
    <ellipse cx="190" cy="80" rx="46" ry="58" fill="#DDE0CD" stroke="${ink}" stroke-width="1.100"/><ellipse cx="190" cy="80" rx="43.500" ry="55.500" fill="none" stroke="${ink}" stroke-width="2.200" stroke-dasharray="1 1.300"/>${face}<ellipse cx="190" cy="80" rx="41" ry="53" fill="none" stroke="${ink}" stroke-width="1.200"/>
    <g font-family="Georgia,'Times New Roman',serif" fill="${ink}"><rect x="96" y="8" width="188" height="13" fill="#DDE0CC" stroke="${ink}" stroke-width=".8"/>${txt(190, 18, 9.5, 'SAN ANDREAS RESERVE NOTE', 'font-weight="700" letter-spacing="1"')}
      <path d="M${190 - plate} 129h${plate * 2}l7 9-7 9h-${plate * 2}l-7-9z" fill="#DDE0CC" stroke="${ink}"/>${txt(190, 142.5, 11.5, words2, 'font-weight="700" letter-spacing="1.200"')}
      ${seal(94, 94, ink, `<path transform="translate(12 10)" d="M82 75l2.600 6 6.400.5-4.900 4.200 1.500 6.300-5.600-3.400-5.600 3.400 1.500-6.300-4.900-4.200 6.400-.5z" stroke="none"/>`)}
      <g fill="${green}">${txt(271, 103, 38, v, `font-weight="700" fill="${big}" opacity=".42"`)}${seal(324, 87, green, '<path transform="translate(26 3)" d="M298 75v17M291 79h14M291 79l-3 7h6zM305 79l-3 7h6zM293 93h10" fill="none" stroke="' + green + '" stroke-width="1.300"/>')}</g>
      <g fill="${green}" font-family="'Courier New',monospace" font-weight="700">${txt(295, 65, 9.5, serial)}${txt(105, 122, 9.5, serial)}</g>
      ${txt(94, 65, 5.4, 'LEGAL TENDER FOR ALL DEBTS')}${txt(94, 71.5, 5.4, 'PUBLIC, PRIVATE AND SHADY')}
      <g fill="none" stroke="${ink}" stroke-width=".9"><path d="M246 114c4-10 8-8 5-1s5-7 8-4 2 4 9-1 3 3 9 0"/></g>${txt(262, 122.5, 4.8, 'Mayor of Los Santos')}
      ${corner(44, 36, 27)}${corner(336, 36, 27)}${corner(40, 128, 21)}${corner(338, 127, 25)}</g>
    <rect width="380" height="162" filter="url(#fib)" opacity=".5"/><rect width="380" height="162" filter="url(#wear)" opacity=".55"/><rect width="380" height="162" fill="url(#fold)"/></svg>`;
  return (bills[v] = 'data:image/svg+xml,' + encodeURIComponent(svg));
}
const note = (v) => `<img src="${bill(v)}" alt="" draggable="false">`;
/* the notes for an amount, biggest first; at most 10 are drawn, and the smallest one always is */
function notesFor(n) {
  const list = [];
  for (const v of [100, 50, 20, 10, 5, 1]) while (n >= v && list.length < 400) { list.push(v); n -= v; }
  const small = list.filter((v) => v < 100).slice(-6);
  return list.length > 10 ? Array(10 - small.length).fill(100).concat(small) : list;
}
/* inside .am-tray, whose top edge is the shutter: x, y = the note's middle */
const lay = (x, y, tilt, turn, size = 1) => ({ transform: `translate(${x - 97}px,${y - 41}px) rotateX(${tilt}deg) rotateZ(${turn}deg) scale(${size})` });
const fan = (k, n, w = 1) => (k - (n - 1) / 2 + ((k * 37) % 5 - 2) * 0.16) * w; // a little uneven, like real notes
const flick = () => { tone(1900, 16, 0.025, 'square'); tone(260, 34, 0.04, 'triangle', 8); };
function lays(list) {
  const t = $a('.am-tray');
  t.innerHTML = list.map((v) => `<i>${note(v)}</i>`).join('');
  return [...t.children];
}
const door = (open) => { $a('.am-cash').classList.toggle('open', open); tone(open ? 170 : 130, 70, 0.05, 'triangle'); };
const counted = (title, n) => screen(`<h1>${title}</h1><div class="am-amt num">${fmt(n)}</div><p>Please wait.</p>`);

/* cash out: the machine counts, the shutter opens, the notes come one by one and wait to be taken */
async function pay(n) {
  if (calm()) { A.last.took = true; return; }
  const el = A.el, list = notesFor(n), all = list.length;
  counted('Counting your cash', 0); whirr(650);
  await wait(650);
  if (!shown(el)) return;
  door(true);
  await wait(220);
  if (!shown(el)) return;
  const el2 = lays(list), gap = Math.max(85, 150 - all * 6);
  const last = el2.map((x, k) => {
    setTimeout(() => { if (shown(el)) { flick(); const a = $a('.am-amt'); if (a) a.textContent = fmt(Math.round((n * (k + 1)) / all)); } }, k * gap);
    return x.animate([lay(270, -62, 50, 0), { ...lay(270 + fan(k, all, 5), 62 + k * 2, 30, fan(k, all, 1.2)), offset: 0.72 }, lay(270 + fan(k, all, 5), 50 + k * 2, 34, fan(k, all, 1.5))],
      { duration: 330, delay: k * gap, easing: 'cubic-bezier(.2,.8,.3,1)', fill: 'both' });
  }).pop();
  await last.finished.catch(() => {});
  if (!shown(el)) return;
  A.take = () => take(el2, n);
  A.wait = setTimeout(() => { if (shown(el)) take(el2, n); }, 6000);
}
/* the player takes the notes: they fan out, lift, and go down to the pocket */
function take(el2, n) {
  if (!A || !A.take) return;
  const el = A.el, all = el2.length;
  A.take = null; clearTimeout(A.wait); A.last.took = true;
  if (A.mode === 'done') draw();
  flick();
  const ends = el2.map((x, k) => x.animate([lay(270 + fan(k, all, 5), 50 + k * 2, 34, fan(k, all, 1.5)), { ...lay(270 + fan(k, all, 15), 92 + Math.abs(fan(k, all, 3)), 8, fan(k, all, 6), 1.1), offset: 0.42, easing: 'ease-in' }, lay(270 + fan(k, all, 4), 300, 0, fan(k, all, 2), 1.15)],
    { duration: 780, easing: 'cubic-bezier(.2,.8,.3,1)', fill: 'both' }));
  setTimeout(() => { if (shown(el)) door(false); }, 420);
  ends[all - 1].finished.then(() => el2.forEach((x) => x.remove())).catch(() => {});
}
/* cash in: the notes come up fanned, are squared up, and the machine swallows and counts them */
async function feed(n) {
  if (calm()) return;
  const el = A.el, list = notesFor(n), all = list.length;
  screen(big('Put your cash in', 'Hold the notes flat.'));
  door(true);
  const el2 = lays(list);
  const last = el2.map((x, k) => x.animate([{ ...lay(270 + fan(k, all, 15), 300, 0, fan(k, all, 6), 1.15), easing: 'ease-out' }, { ...lay(270 + fan(k, all, 15), 104 + Math.abs(fan(k, all, 3)), 8, fan(k, all, 6), 1.1), offset: 0.34, easing: 'ease-in-out' },
    { ...lay(270 + fan(k, all, 1), 88 + k, 34, 0), offset: 0.58, easing: 'ease-in-out' }, { ...lay(270 + fan(k, all, 1), 46 + k, 42, 0), offset: 0.74 }, { ...lay(270 + fan(k, all, 1), 46 + k, 42, 0), offset: 0.8, easing: 'linear' }, lay(270 + fan(k, all, 1), -70, 52, 0)], { duration: 1700, fill: 'both' })).pop();
  setTimeout(() => { if (shown(el)) whirr(400); }, 1330);
  await last.finished.catch(() => {});
  if (!shown(el)) return;
  el2.forEach((x) => x.remove()); door(false);
  for (let k = 1; k <= 8; k++) { counted('Counting', Math.round((n * k) / 8)); flick(); await wait(75); if (!shown(el)) return; }
}
function receipt(out, n) {
  const old = A.el.querySelector('.am-paper');
  if (old) old.remove();
  const p = document.createElement('button'), d = new Date(), line = (a, b) => `<span><i>${a}</i><b>${b}</b></span>`;
  p.type = 'button'; p.className = 'am-paper num';
  p.setAttribute('aria-label', 'Receipt. Click to throw it away');
  p.innerHTML = `<strong>${esc(D().bankName || Brand.name)}</strong>${line(out ? 'Cash out' : 'Cash in', fmt(n))}${out && fee() ? line('Fee', fmt(fee())) : ''}${line('Balance', fmt(acc().balance))}${line('Time', d.toTimeString().slice(0, 5))}`;
  $a('.am-rec').appendChild(p);
  if (!calm()) p.animate([{ transform: 'translateY(-100%)', clipPath: 'inset(100% 0 0 0)' }, { transform: 'none', clipPath: 'inset(0 0 0 0)' }], { duration: 900, easing: 'steps(9)' });
}

window.Atm = {
  draw,
  key: (e) => {
    if (e.key === 'Enter' && A && A.el.contains(document.activeElement)) return; // a button reached with Tab
    if (/^\d$/.test(e.key)) press(e.key);
    else if (e.key === 'Enter') { e.preventDefault(); press('enter'); }
    else if (e.key === 'Backspace') press(A && A.mode === 'pin' ? 'clear' : 'back');
  },
  reset: () => { if (A) { A.el.remove(); A = null; } S.atmCard = null; S.pin = ''; },
};
})();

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

/* the waiting screen: plays until a card goes in */
function idle() {
  if ($a('.am-idle')) return;
  screen('');
  $a('.am-scr').innerHTML = `<div class="am-idle">${Array.from({ length: 16 }, (_, i) => `<i class="am-spark" style="left:${(i * 61) % 97 + 1}%;--s:${2 + (i % 3)}px;--d:${5 + (i * 7) % 5}s;animation-delay:-${(i * 1.7).toFixed(1)}s;--x:${(i % 2 ? 1 : -1) * (12 + (i * 5) % 26)}px"></i>`).join('')}<div class="am-logo"><img src="mark.png" alt=""></div><div class="am-begin"><span class="am-hint"><i></i></span>Insert card to begin</div></div>`;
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
/* a banknote: border, fine lines, seal. Each value has its own colour: [paper, ink] */
const INK = { 100: ['#CFD8C4', '#36573D'], 50: ['#E3CFC9', '#7A3B33'], 20: ['#D5DCBC', '#55652A'], 10: ['#EADBB6', '#80591A'], 5: ['#D8D0E0', '#574070'], 1: ['#DADAD2', '#4A4F4C'] };
const note = (v) => {
  const [p, k] = INK[v], num = (x, y, a) => `<text x="${x}" y="${y}" text-anchor="${a}">${v}</text>`;
  return `<svg viewBox="0 0 160 88" aria-hidden="true"><rect width="160" height="88" fill="${p}"/><g fill="none" stroke="${k}" stroke-opacity=".45" stroke-width=".6">${Array.from({ length: 15 }, (_, l) => `<path d="M8 ${10 + l * 4.8}Q44 ${2 + l * 4.8} 80 ${10 + l * 4.8}T152 ${10 + l * 4.8}"/>`).join('')}</g><rect x="5" y="5" width="150" height="78" fill="none" stroke="${k}" stroke-width="3"/><rect x="9.500" y="9.500" width="141" height="69" fill="none" stroke="${k}"/><ellipse cx="80" cy="44" rx="24" ry="29" fill="${p}" stroke="${k}" stroke-width="2"/><text x="80" y="58" text-anchor="middle" font-family="Georgia,serif" font-weight="700" font-size="40" fill="${k}">$</text><circle cx="127" cy="44" r="10" fill="${k}" opacity=".6"/><g fill="${k}" font-family="Georgia,serif" font-weight="700" font-size="15">${num(13, 25, 'start')}${num(147, 25, 'end')}${num(13, 74, 'start')}${num(147, 74, 'end')}</g></svg>`;
};
/* the notes for an amount, biggest first; at most 10 are drawn, and the smallest one always is */
function notesFor(n) {
  const list = [];
  for (const v of [100, 50, 20, 10, 5, 1]) while (n >= v && list.length < 400) { list.push(v); n -= v; }
  const small = list.filter((v) => v < 100).slice(-6);
  return list.length > 10 ? Array(10 - small.length).fill(100).concat(small) : list;
}
/* inside .am-tray, whose top edge is the shutter: x, y = the note's middle */
const lay = (x, y, tilt, turn, size = 1) => ({ transform: `translate(${x - 75}px,${y - 41}px) rotateX(${tilt}deg) rotateZ(${turn}deg) scale(${size})` });
const fan = (k, n, w = 1) => (k - (n - 1) / 2) * w;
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

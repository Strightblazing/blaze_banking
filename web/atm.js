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
    <div class="am-cash"><span class="am-lab">Cash</span><i class="am-shut"><i></i></i></div><div class="am-cin"><span class="am-lab">Insert cash</span><i class="am-arr"></i><i class="am-gob"><i></i></i><i class="am-arr"></i></div><div class="am-speak"></div><div class="am-note">Check for anything fixed over the card slot. Cover your PIN.</div></div>
    <div class="am-wal"></div><div class="am-pile" role="group" aria-label="Your cash"></div><div class="am-feed"></div><div class="am-tray" title="Take your cash"></div><div class="am-gate"><div class="am-fly"></div></div>`;
  el.addEventListener('mousedown', (e) => { if (e.target.closest('button')) e.preventDefault(); }); // keep Enter for the machine
  el.addEventListener('click', (e) => {
    if (e.target.closest('.am-tray') && A.take) return A.take();
    const b = e.target.closest('button');
    if (!b || b.disabled) return;
    if (b.dataset.k) return press(b.dataset.k);
    if (b.dataset.card) return insert(b);
    if (b.dataset.note) return feedOne(b);
    if (b.dataset.soft) { const o = A.el.querySelector(`[data-opt="${b.dataset.soft}"]`); if (o && !o.disabled) run(o.dataset.do); return; }
    if (b.dataset.do) run(b.dataset.do);
    if (b.classList.contains('am-paper')) b.remove();
  });
  root.innerHTML = '';
  root.appendChild(el);
  A = { el, mode: S.view === 'atm' ? 'menu' : 'cards', typed: '', msg: '', busy: false, last: null, fed: 0, seen: 0, going: 0 }; // fed: notes put in by hand, seen: counted, going: on their way in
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
  wallet(); pile();
  clearTimeout(A.back);
  if (m === 'cards') {
    if (!A.msg) return idle();
    A.back = setTimeout(() => { if (shown(el) && !A.busy && A.mode === 'cards') { A.msg = ''; draw(); } }, 4500);
    return screen(big(A.msg, 'Choose another card or leave.'));
  }
  if (m === 'wait') return screen(big('One moment', 'Do not leave the machine.'));
  if (m === 'pin') return screen(`<h1>Enter your PIN</h1><div class="am-pin" aria-label="${S.pin.length} of 4 digits">${[0, 1, 2, 3].map((i) => `<i class="${i < S.pin.length ? 'on' : ''}"></i>`).join('')}</div><p class="${A.msg ? 'am-bad' : ''}">${esc(A.msg || 'Cover the keypad.')}</p>`, { r3: ['Take card', 'eject'] });
  if (m === 'out' || m === 'in') {
    if (m === 'in' && A.fed) {
      const busy = A.going > 0;
      return screen(`<h1>Put in your cash</h1><div class="am-amt num">${fmt(A.seen)}</div><p class="${A.msg ? 'am-bad' : ''}">${esc(A.msg || (busy ? 'Counting…' : cash() > A.fed ? 'Add more, or press Deposit.' : 'That is all your cash.'))}</p>`,
        { r2: [`Deposit ${fmt(A.seen)}`, 'confirm', busy], r3: ['Give it back', 'give', busy] });
    }
    const out = m === 'out', n = +A.typed || 0, top = out ? most() : cash(), over = n > top;
    return screen(`<h1>${out ? 'How much cash?' : 'Put in your cash'}</h1><div class="am-amt num">${A.typed ? fmt(n) : '$0'}</div><p class="${A.msg || over ? 'am-bad' : ''}">${esc(A.msg || (over ? (out ? `The most you can take is ${fmt(top)}.` : `You have ${fmt(top)} in cash.`) : out ? `Up to ${fmt(top)}. Type it on the keypad.` : 'Click your notes below, or type an amount.'))}</p>`,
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
  if (k === 'cancel') return A.mode === 'in' && A.fed ? run('give') : A.mode === 'out' || A.mode === 'in' ? run('menu') : run('eject');
  if (A.mode === 'pin') {
    if (k === 'clear') { S.pin = ''; A.msg = ''; return draw(); }
    if (/^\d$/.test(k) && S.pin.length < 4) { S.pin += k; A.msg = ''; draw(); if (S.pin.length === 4) checkPin(); }
    return;
  }
  if (A.mode === 'out' || A.mode === 'in') {
    A.msg = '';
    if (k === 'enter') return run('confirm');
    if (A.mode === 'in' && A.fed) { if (k === 'clear') run('give'); return; } // notes are in: the keypad has nothing to type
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
  if (A.going) return;
  if (what === 'give') return giveBack();
  if (what === 'menu' || what === 'out' || what === 'in') { A.mode = what; A.typed = ''; A.msg = ''; return draw(); }
  if (what === 'max') { A.typed = String(A.mode === 'out' ? most() : cash()); return draw(); }
  if (what === 'confirm') { const n = A.mode === 'in' && A.fed || +A.typed; if (n > 0 && n <= (A.mode === 'out' ? most() : cash())) move(A.mode === 'out', n); return; }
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
  const byHand = !out && A.fed > 0;
  A.fed = A.seen = 0;
  await (out ? pay(n) : byHand ? count(n) : feed(n));
  if (!shown(el)) return;
  A.busy = false; A.mode = 'done'; draw();
  receipt(out, n);
}
/* A banknote, drawn once per value and reused as a picture (380 x 162, the shape of a real bill). San Andreas money, not a copy of
   any real note. Each value: [words, tint of the paper's middle, accent colour, who is on it, the landmark] */
const BILLS = {
  100: ['ONE HUNDRED', '#A9C3CF', '#8A6A2C', 'DEVIN WESTON', 'MAZE BANK TOWER'], 50: ['FIFTY', '#D3AFA6', '#8C3A3A', 'SOLOMON RICHARDS', 'VINEWOOD SIGN'],
  20: ['TWENTY', '#D9C79A', '#2F6B45', 'MICHAEL DE SANTA', 'DEL PERRO PIER'], 10: ['TEN', '#E0B98C', '#A0561F', 'CRIS FORMAGE', 'MOUNT CHILIAD'],
  5: ['FIVE', '#C2B1CF', '#5E4380', 'TREVOR PHILIPS', 'SANDY SHORES'], 1: ['ONE', '#C3CDB4', '#2E4A36', 'LESTER CREST', 'EL GORDO LIGHTHOUSE'],
};
/* the state's coastline and the Alamo Sea, and where each landmark is on it */
const STATE = 'M32.7 0.3L33.4 0.3L34.0 1.7L36.4 3.2L37.4 5.0L39.3 5.8L44.2 6.3L47.3 5.5L50.3 5.5L51.3 4.8L54.0 5.0L55.3 6.1L58.9 7.0L59.9 8.3L62.3 8.5L63.6 10.6L64.9 10.6L64.2 15.9L65.2 16.4L65.2 17.1L63.6 17.8L63.2 18.8L65.6 20.1L64.7 20.8L65.1 21.6L66.6 20.8L68.6 22.7L68.6 23.4L67.9 23.7L67.6 22.6L66.2 22.2L65.9 23.6L66.9 24.2L67.7 24.1L68.9 26.7L69.9 26.7L70.5 25.7L71.9 25.9L71.2 26.7L71.2 28.7L67.9 32.2L68.2 33.5L69.2 33.0L69.9 33.4L69.2 37.2L67.9 38.5L67.9 39.5L66.9 40.2L66.2 41.7L64.6 42.7L66.2 44.3L64.2 44.5L63.2 45.3L63.9 47.8L59.9 51.5L60.3 52.8L61.6 52.5L61.9 53.3L61.3 53.6L61.6 54.9L58.9 55.8L58.8 57.8L59.8 58.4L60.3 57.9L59.9 56.9L62.3 55.9L62.3 57.4L60.6 58.4L61.3 59.8L60.3 61.6L62.9 62.6L60.9 63.2L60.3 64.1L60.3 64.9L60.9 65.2L60.6 66.2L59.8 66.1L58.8 67.2L59.3 68.9L61.6 70.9L59.9 71.5L59.9 72.7L59.3 73.2L59.3 75.9L57.6 76.9L57.6 79.8L56.6 79.5L55.9 80.0L56.8 83.0L57.8 83.0L58.9 80.2L59.6 80.2L59.6 82.0L57.6 84.2L57.9 85.3L57.3 87.8L55.1 88.3L54.6 89.8L53.3 89.5L52.3 90.8L53.0 92.6L52.3 92.8L51.5 92.1L49.5 93.6L49.6 94.8L49.0 94.6L48.8 93.5L48.0 93.5L47.6 94.5L46.3 94.1L45.7 94.6L45.3 93.8L43.8 93.3L40.0 92.8L39.5 93.3L40.0 94.8L44.3 95.1L44.7 99.3L42.2 99.3L40.0 99.3L38.3 98.1L37.0 99.6L36.7 94.1L35.4 94.8L35.0 99.3L33.7 99.3L33.4 93.8L30.0 93.3L29.7 94.1L27.4 95.3L27.7 93.0L29.1 92.1L28.1 91.0L28.6 90.5L28.2 89.6L27.1 90.3L25.4 93.0L25.7 94.5L24.4 96.9L25.7 98.4L24.1 101.4L21.7 101.4L20.3 100.4L15.1 98.8L14.1 97.8L14.4 94.6L17.8 88.8L20.8 86.8L20.6 85.2L18.4 82.2L17.8 79.5L17.1 78.9L16.1 78.9L15.8 79.8L15.1 79.7L15.1 79.0L16.1 78.7L16.1 77.9L12.1 72.5L8.1 70.4L6.8 69.1L3.5 67.9L2.8 65.9L3.5 62.6L2.2 60.8L2.2 59.9L1.3 59.1L0.5 59.1L1.5 58.6L1.8 55.8L4.0 53.8L2.8 52.5L3.8 47.3L6.1 46.0L6.1 44.3L6.8 44.0L6.8 43.2L6.1 42.8L6.5 40.2L4.8 39.8L4.3 38.2L2.5 37.7L3.5 35.2L8.1 34.0L8.8 28.9L9.8 27.2L11.5 25.7L11.5 25.1L14.3 25.1L14.9 24.4L14.4 23.2L12.5 22.6L13.8 22.2L14.1 22.7L15.3 22.7L15.9 21.4L15.1 20.9L17.1 20.3L17.4 19.1L19.4 18.9L19.4 18.3L18.3 17.3L21.4 17.6L23.9 15.3L24.2 12.8L23.4 11.6L23.1 9.5L24.9 11.3L25.6 11.3L26.4 10.3L26.4 8.6L29.4 7.0L32.0 4.0Z';
const ALAMO = 'M52.6 25.1L54.3 25.4L54.9 26.4L54.3 29.4L54.6 30.2L53.3 31.5L52.3 31.5L51.0 30.7L49.3 30.7L47.8 31.5L46.6 31.4L47.0 31.7L46.6 32.5L45.7 32.2L44.0 33.9L41.7 33.9L40.7 33.4L39.0 34.2L35.0 34.2L34.0 32.9L33.4 32.4L31.9 32.7L31.0 31.4L31.0 28.7L32.4 27.9L34.7 27.9L35.0 28.6L36.4 28.2L37.4 29.4L40.7 29.4L41.3 28.7L43.0 28.7L43.3 27.9L44.3 27.9L44.7 28.6L46.0 28.2L48.0 26.2L51.0 25.9Z';
const SPOT = {"1":[64.6,19.4],"5":[50.3,33.1],"10":[36.7,15.7],"20":[16,78.5],"50":[39.1,56.4],"100":[31.7,75.2]};
/* landmarks, drawn in a 70 x 50 frame. i = ink, p = paper */
const SCENES = {
  100: (i, p) => `<path fill="${i}" d="M0 50V34h6v-6h7v8h4V24h6v26zM47 50V26h7v-5h6v13h4v-6h6v22z"/><path fill="${p}" stroke="${i}" d="M27 50V14l3-3V7h10v4l3 3v36z"/><path fill="none" stroke="${i}" stroke-width=".8" d="M30 15v35M33 11v39M35 11v39M37 11v39M40 15v35M35 7V1"/><path fill="none" stroke="${p}" stroke-width=".7" stroke-dasharray="1.500 2" d="M3 36v14M10 30v20M20 27v23M50 29v21M57 24v26M67 31v19"/><path fill="${i}" d="M31.500 13.500h7v-5h-7z"/><path fill="none" stroke="${p}" stroke-width=".9" d="M32.500 13V9.500h5V13M35 11v2"/>`,
  50: (i, p) => `<path fill="url(#h2)" stroke="${i}" d="M0 30Q12 20 24 23T48 17T70 24V50H0z"/><path fill="none" stroke="${i}" stroke-width=".7" d="M0 44q18-9 36-4t34-6M8 36v5M16 34.500v5M24 34v5M32 33.500v5M40 33v5M48 32v5M56 31.500v5M63 31v5"/><g font-family="Arial Black,Impact,Arial,sans-serif" font-weight="900" font-size="12.500" fill="${p}" stroke="${i}" stroke-width="1.800" paint-order="stroke">${[...'VINEWOOD'].map((c, k) => `<text x="${6.2 + k * 8.25}" y="${[33.5, 32.2, 33, 31.4, 32, 30.6, 31, 29.8][k]}" text-anchor="middle" textLength="7.300" lengthAdjust="spacingAndGlyphs">${c}</text>`).join('')}</g>`,
  20: (i, p) => { let w = ''; for (let k = 0; k < 12; k++) { const a = (k / 12) * Math.PI * 2, x = 43 + 16 * Math.cos(a), y = 19 + 16 * Math.sin(a); w += `<path d="M43 19L${x.toFixed(1)} ${y.toFixed(1)}" stroke="${i}" stroke-width=".7"/><circle cx="${x.toFixed(1)}" cy="${y.toFixed(1)}" r="1.700" fill="${i}"/>`; } return `<circle cx="43" cy="19" r="16" fill="none" stroke="${i}" stroke-width="1.400"/><circle cx="43" cy="19" r="11" fill="none" stroke="${i}" stroke-width=".6"/>${w}<path d="M43 19l-8 19M43 19l8 19" stroke="${i}" stroke-width="1.500"/><path fill="none" stroke="${i}" stroke-width="1.200" d="M2 38c4-12 8-13 12-4s8 6 10-4"/><path fill="${p}" stroke="${i}" d="M0 37h70v3.500H0z"/><path stroke="${i}" stroke-width="1.400" d="M5 41v7M15 41v7M25 41v7M35 41v7M45 41v7M55 41v7M65 41v7"/><path fill="none" stroke="${i}" stroke-width=".7" d="M0 46q4-2 8 0t8 0 8 0 8 0 8 0 8 0 8 0 8 0 8 0M0 49q4-2 8 0t8 0 8 0 8 0 8 0 8 0 8 0 8 0 8 0"/>`; },
  10: (i, p) => `<path fill="${p}" stroke="${i}" d="M0 48L14 33l8 4L38 13l5 6 5-3 22 30v4H0z"/><path fill="url(#h2)" d="M38 13l5 6 5-3 22 30v4H44c2-8-6-12-3-20z"/><path fill="none" stroke="${i}" stroke-width=".7" d="M38 13c-3 8-9 10-10 17s-7 8-8 18M38 13c0 8-3 12-1 18s-4 9-3 17"/><path stroke="${i}" stroke-width=".7" d="M2 40L38 14"/><path fill="${i}" d="M16 32h6v4h-6zM18.700 29h.8v3h-.8z"/><g><path d="M54 11l-6 13h16l-5-13z" fill="${i}" opacity=".16"/><ellipse cx="56.500" cy="9" rx="8.500" ry="2.500" fill="${i}"/><path d="M52 8q4.500-6.500 9 0z" fill="${p}" stroke="${i}" stroke-width=".8"/></g>`,
  5: (i, p) => `<path fill="url(#h1)" stroke="${i}" d="M0 27l12-9 9 5 13-11 11 9 9-6 16 11v4H0z"/><path fill="none" stroke="${i}" stroke-width=".7" d="M2 31h20M28 32h16M50 31h18M8 34h22M38 35h26M0 37h70"/><path fill="${p}" stroke="${i}" d="M24 41q0-4 4-4h22q4 0 4 4v5H24z"/><path fill="${i}" d="M28 39.500h5v3h-5zM36 39.500h5v3h-5zM46 39h4v7h-4zM24 43.500h22v1H24z"/><circle cx="31" cy="46.500" r="1.900" fill="${i}"/><path fill="none" stroke="${i}" stroke-width="1.300" stroke-linecap="round" d="M11 48V32M11 41H7v-5M11 38h4v-4M63 48V37M63 43h3v-4"/><path stroke="${i}" stroke-width=".9" d="M0 48h70"/><path stroke="${i}" stroke-width=".7" d="M57 48V9M57 9l6-4M57 9l1 7.500M57 9l-7-2.500"/>`,
  1: (i, p) => `<path fill="${i}" opacity=".16" d="M35 10L0 2v15zM35 10l35-8v15z"/><path fill="${p}" stroke="${i}" d="M31 14h8l2 25H29z"/><path fill="${i}" d="M30.500 20.500h9l.4 5h-9.800zM30 31h10.200l.4 5H29.500zM30 12.500h10V14H30z"/><path fill="${p}" stroke="${i}" d="M32 7.500h6v5h-6z"/><path fill="${i}" d="M31 7.500L35 3l4 4.500z"/><path fill="url(#h2)" stroke="${i}" d="M8 50c1-7 8-6 10-10 5-3 11-2 17-2s14 0 18 4c1 4 6 4 8 8z"/><path fill="${p}" stroke="${i}" d="M43 34l5-4 5 4v6H43z"/><path fill="none" stroke="${i}" stroke-width=".7" d="M0 44q3-2 6 0t6 0M0 48q3-2 6 0M58 44q3-2 6 0t6 0M62 48q3-2 8 0"/>`,
};
const bills = {};
const photos = {};
/* A character's photo, printed in the note's ink: light is paper, dark is ink, with fine engraving lines in the shadows */
function print(img) {
  const w = 480, h = 620, c = document.createElement('canvas'), x = c.getContext('2d');
  c.width = w; c.height = h;
  const k = Math.max(w / img.width, h / img.height), iw = img.width * k, ih = img.height * k;
  x.imageSmoothingQuality = 'high';
  x.drawImage(img, (w - iw) / 2, h - ih, iw, ih);
  const d = x.getImageData(0, 0, w, h), p = d.data, light = new Float32Array(w * h), count = new Uint32Array(256);
  let seen = 0;
  for (let i = 0; i < w * h; i++) {
    const l = p[i * 4] * 0.35 + p[i * 4 + 1] * 0.5 + p[i * 4 + 2] * 0.15;
    light[i] = l;
    if (p[i * 4 + 3] > 128) { count[l | 0]++; seen++; }
  }
  if (seen < w * h * 0.08) return null; // empty photo
  const at = (part) => { let n = 0; for (let l = 0; l < 256; l++) if ((n += count[l]) >= seen * part) return l; return 255; };
  const lo = at(0.02), hi = at(0.985);
  if (hi - lo < 25) return null; // blank photo
  const PAPER = [233, 235, 220], INK = [30, 46, 35];
  for (let i = 0; i < w * h; i++) {
    const X = i % w, Y = (i / w) | 0, dark = 1 - Math.pow(Math.min(1, Math.max(0, (light[i] - lo) / (hi - lo))), 0.8);
    const wave = Math.abs((((Y + X * 0.18 + dark * 5) / 5) % 1) - 0.5) * 2, line = Math.min(1, Math.max(0, (dark * 1.15 - wave) * 3));
    const ink = Math.min(1, dark * 0.8 + line * 0.24);
    for (let n = 0; n < 3; n++) p[i * 4 + n] = PAPER[n] + (INK[n] - PAPER[n]) * ink;
  }
  x.putImageData(d, 0, 0);
  return c.toDataURL('image/webp', 0.9);
}
addEventListener('message', (e) => {
  const m = e.data || {}, q = m.data || {};
  if (m.action !== 'portrait' || !BILLS[q.value]) return;
  const img = new Image(), done = () => post('portraitDone', {});
  img.crossOrigin = 'anonymous';
  img.onload = () => {
    try {
      const pic = print(img);
      if (pic) { photos[q.value] = pic; if (q.name) BILLS[q.value][3] = esc(q.name); delete bills[q.value]; }
    } catch { /* keep the stand-in */ }
    done();
  };
  img.onerror = done;
  img.src = q.src || `https://nui-img/${q.txd}/${q.txd}?t=${Date.now()}`;
});
function bill(v) {
  if (bills[v]) return bills[v];
  const [words, tint, big, who, place] = BILLS[v], ink = '#26382C', green = '#2C6A48', T = Math.PI * 2;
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
  const face = `<g clip-path="url(#ov)"><rect x="140" y="20" width="100" height="120" fill="#CBD1BA"/><rect x="140" y="20" width="100" height="120" fill="url(#h1)"/><image href="${photos[v] || FACES[v]}" x="143" y="24" width="94" height="121.600"/></g>`;
  const [sx, sy] = SPOT[v], spike = Array.from({ length: 10 }, (_, k) => { const a = -Math.PI / 2 + (k * Math.PI) / 5, q = k % 2 ? 2.6 : 6.2; return (k ? 'L' : 'M') + (sx + q * Math.cos(a)).toFixed(1) + ' ' + (sy + q * Math.sin(a)).toFixed(1); }).join('') + 'Z';
  const state = `<g transform="translate(240 37) scale(.89)" stroke-linejoin="round"><path d="${STATE}" fill="#DFE2CF"/><path d="${STATE}" fill="${big}" fill-opacity=".2" stroke="${ink}" stroke-width="1.300"/><path d="${STATE}" fill="url(#h1)" opacity=".55"/><path d="${ALAMO}" fill="#EEF0E2" stroke="${ink}" stroke-width=".8"/><path d="${spike}" fill="${big}" stroke="#F4F5EA" stroke-width="1.300" paint-order="stroke"/></g>`;
  const scene = `<g transform="translate(72 49)"><g clip-path="url(#sc)"><rect width="70" height="50" fill="#DFE2CF"/><rect width="70" height="50" fill="url(#h1)" opacity=".35"/>${SCENES[v](ink, '#EBEDDD')}</g><rect width="70" height="50" rx="2" fill="none" stroke="${ink}" stroke-width="1.200"/></g>`;
  const words2 = `${words} DOLLAR${v > 1 ? 'S' : ''}`;
  const plate = Math.max(66, words2.length * 5.1);
  const svg = `<svg xmlns="http://www.w3.org/2000/svg" width="760" height="324" viewBox="0 0 380 162"><defs>
    <linearGradient id="pp" x2="1"><stop stop-color="#D5DAC4"/><stop offset=".3" stop-color="#E4E5D2"/><stop offset=".52" stop-color="${tint}"/><stop offset=".75" stop-color="#E2E4D1"/><stop offset="1" stop-color="#CED5BD"/></linearGradient>
    <linearGradient id="fold" x2="1"><stop stop-color="#000" stop-opacity=".16"/><stop offset=".05" stop-opacity="0"/><stop offset=".485" stop-opacity="0"/><stop offset=".5" stop-opacity=".09"/><stop offset=".506" stop-color="#fff" stop-opacity=".17"/><stop offset=".53" stop-color="#fff" stop-opacity="0"/><stop offset=".95" stop-opacity="0"/><stop offset="1" stop-opacity=".18"/></linearGradient>
    <filter id="wear" x="0" y="0" width="1" height="1"><feTurbulence type="fractalNoise" baseFrequency=".035 .05" numOctaves="4" seed="${v}"/><feColorMatrix values="0 0 0 0 .22 0 0 0 0 .2 0 0 0 0 .12 .9 0 0 0 -.38"/></filter>
    <filter id="fib" x="0" y="0" width="1" height="1"><feTurbulence type="fractalNoise" baseFrequency=".5 .9" numOctaves="2" seed="3"/><feColorMatrix values="0 0 0 0 .2 0 0 0 0 .22 0 0 0 0 .15 .8 0 0 0 -.33"/></filter>
    <clipPath id="sc"><rect width="70" height="50" rx="2"/></clipPath><clipPath id="ov"><ellipse cx="190" cy="80" rx="41" ry="53"/></clipPath>${hatch('h1', 2.6, 0.55, 0)}${hatch('h2', 2.1, 0.8, 38)}${hatch('h3', 2.4, 1.2, -42)}</defs>
    <rect width="380" height="162" fill="url(#pp)"/><g fill="none" stroke="${green}" stroke-width=".45" opacity=".5">${waves}</g>
    ${v === 100 ? '<rect x="246" width="9" height="162" fill="#3C6FA6" opacity=".75"/><path d="M250.500 4V160" stroke="#BFD9F2" stroke-width="3" stroke-dasharray="4 7" opacity=".8"/>' : v > 1 ? '<rect x="126" width="2.500" height="162" fill="#3B5446" opacity=".28"/>' : ''}
    <g fill="none" stroke="${ink}" stroke-width=".8">${edge(13)}${edge(149)}${side(13)}${side(367)}</g><rect x="7.500" y="7.500" width="365" height="147" fill="none" stroke="${ink}" stroke-width="1.300"/><rect x="19" y="19" width="342" height="124" fill="none" stroke="${ink}" stroke-width=".9"/>
    <ellipse cx="190" cy="80" rx="46" ry="58" fill="#DDE0CD" stroke="${ink}" stroke-width="1.100"/><ellipse cx="190" cy="80" rx="43.500" ry="55.500" fill="none" stroke="${ink}" stroke-width="2.200" stroke-dasharray="1 1.300"/>${face}<ellipse cx="190" cy="80" rx="41" ry="53" fill="none" stroke="${ink}" stroke-width="1.200"/>
    <g font-family="Georgia,'Times New Roman',serif" fill="${ink}"><rect x="96" y="8" width="188" height="13" fill="#DDE0CC" stroke="${ink}" stroke-width=".8"/>${txt(190, 18, 9.5, 'SAN ANDREAS RESERVE NOTE', 'font-weight="700" letter-spacing="1"')}
      <path d="M${190 - plate} 129h${plate * 2}l7 9-7 9h-${plate * 2}l-7-9z" fill="#DDE0CC" stroke="${ink}"/>${txt(190, 142.5, 11.5, words2, 'font-weight="700" letter-spacing="1.200"')}
      ${scene}${txt(107, 106, 5.2, place, 'font-weight="700" letter-spacing=".3"')}${state}
      ${txt(190, 125.5, 6, who, 'font-weight="700" letter-spacing=".4" stroke="#DDE0CD" stroke-width="2.600" paint-order="stroke"')}
      <g fill="${green}">${seal(326, 80, green, '<path transform="translate(28 -4)" d="M298 75v17M291 79h14M291 79l-3 7h6zM305 79l-3 7h6zM293 93h10" fill="none" stroke="' + green + '" stroke-width="1.300"/>')}</g>
      <g fill="${green}" font-family="'Courier New',monospace" font-weight="700">${txt(264, 33, 9.5, serial)}${txt(105, 121, 9.5, serial)}</g>
      ${txt(116, 38, 4.5, v === 10 ? 'KIFFLOM! TENDER FOR ALL DEBTS' : 'LEGAL TENDER FOR ALL DEBTS')}${txt(116, 44, 4.5, 'PUBLIC, PRIVATE AND SHADY')}
      <path transform="translate(60 -8)" fill="none" stroke="${ink}" stroke-width=".9" d="M246 114c4-10 8-8 5-1s5-7 8-4 2 4 9-1 3 3 9 0"/>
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
const OUT = 182; // the middle of the shutter in .am-tray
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
    return x.animate([lay(OUT, -62, 50, 0), { ...lay(OUT + fan(k, all, 5), 62 + k * 2, 30, fan(k, all, 1.2)), offset: 0.72 }, lay(OUT + fan(k, all, 5), 50 + k * 2, 34, fan(k, all, 1.5))],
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
  const ends = el2.map((x, k) => x.animate([lay(OUT + fan(k, all, 5), 50 + k * 2, 34, fan(k, all, 1.5)), { ...lay(OUT + fan(k, all, 15), 92 + Math.abs(fan(k, all, 3)), 8, fan(k, all, 6), 1.1), offset: 0.42, easing: 'ease-in' }, lay(OUT + fan(k, all, 4), 300, 0, fan(k, all, 2), 1.15)],
    { duration: 780, easing: 'cubic-bezier(.2,.8,.3,1)', fill: 'both' }));
  setTimeout(() => { if (shown(el)) door(false); }, 420);
  ends[all - 1].finished.then(() => el2.forEach((x) => x.remove())).catch(() => {});
}
/* ---------- cash in ----------
   Its own slot. Your notes lie under the machine: each one you click turns, goes in short side first and is counted. They're only
   taken from you when you press Deposit. .am-feed is the layer they move in: its top edge is the slot. */
const IN = 522, PILE_Y = 116, NW = 136;
const at = (x, y, tilt, turn, size = 1) => lay(x, y, tilt, turn, size);
const HELD = at(IN, 104, 22, 90), BITE = at(IN, 70, 30, 90), EATEN = at(IN, -128, 40, 90);
/* the notes you can still put in */
function pile() {
  const p = $a('.am-pile'), on = A.mode === 'in';
  p.classList.toggle('on', on);
  if (!on) return;
  if (!p.firstChild) p.innerHTML = [100, 50, 20, 10, 5, 1].map((v) => `<button type="button" data-note="${v}" aria-label="Put in $${v}">${note(v)}<b class="num">$${v}</b></button>`).join('');
  [...p.children].forEach((b) => { b.disabled = cash() - A.fed < +b.dataset.note; });
}
/* where a note lies on the pile, in .am-feed */
const spot = (v) => ({ x: 490 + ([100, 50, 20, 10, 5, 1].indexOf(v) - 2.5) * (NW + 12), y: PILE_Y });
const mouth = (on) => A.el.classList.toggle('am-eat', on);
function sheet(v) {
  const x = document.createElement('i');
  x.innerHTML = note(v);
  $a('.am-feed').appendChild(x);
  return x;
}
const chirp = () => { tone(1320, 60, 0.03, 'sine'); tone(1760, 80, 0.03, 'sine', 60); };
async function feedOne(b) {
  const el = A.el, v = +b.dataset.note;
  if (A.busy || A.mode !== 'in' || cash() - A.fed < v || A.going > 5) return;
  A.fed += v; A.going++; A.typed = ''; A.msg = '';
  pile();
  if (A.fed === v) draw(); // the first note: the screen switches to counting
  if (!calm()) {
    const x = sheet(v), p = spot(v), ms = 820;
    flick();
    setTimeout(() => { if (shown(el)) { mouth(true); whirr(230); } }, ms * 0.66);
    await x.animate([{ ...at(p.x, p.y, 0, 0, NW / 194), offset: 0, easing: 'cubic-bezier(.3,0,.3,1)' }, { ...at((p.x * 2 + IN) / 3, p.y - 34, 10, 34, 0.86), offset: 0.26, easing: 'ease-out' },
      { ...HELD, offset: 0.52, easing: 'ease-out' }, { ...BITE, offset: 0.64 }, { ...BITE, offset: 0.7, easing: 'cubic-bezier(.4,0,.8,.6)' }, { ...EATEN, offset: 1 }], { duration: ms, fill: 'both' }).finished.catch(() => {});
    x.remove();
    if (!shown(el)) return;
  }
  A.going--; A.seen += v;
  if (!A.going) mouth(false);
  chirp(); draw();
}
/* changed your mind: the notes come back out and go to your pocket */
async function giveBack() {
  const el = A.el, list = notesFor(A.fed).reverse(), all = list.length;
  A.busy = true;
  screen(big('Take your cash back', fmt(A.fed)));
  if (!calm()) {
    mouth(true); whirr(200 + all * 60);
    await Promise.all(list.map((v, k) => {
      const x = sheet(v), p = spot(v);
      return x.animate([{ ...EATEN, offset: 0, easing: 'ease-out' }, { ...at(IN + fan(k, all, 2), 96, 22, 90 + fan(k, all, 2)), offset: 0.42 }, { ...at(IN + fan(k, all, 2), 96, 22, 90 + fan(k, all, 2)), offset: 0.55, easing: 'ease-in-out' }, { ...at(p.x, p.y, 0, 0, NW / 194), offset: 1 }],
        { duration: 1000, delay: k * 70, fill: 'both' }).finished.catch(() => {}).then(() => x.remove());
    }));
    if (!shown(el)) return;
    mouth(false);
  }
  A.fed = A.seen = 0; A.busy = false; A.msg = '';
  draw();
}
/* a typed amount: the whole stack is held up, squared, and goes in note by note */
async function feed(n) {
  if (calm()) return;
  const el = A.el, list = notesFor(n).reverse(), all = list.length, gap = 95; // biggest on top: it is the last one drawn
  screen(big('Put your cash in', 'Short side first.'));
  const on = list.map((v) => sheet(v));
  await Promise.all(on.map((x, k) => x.animate([{ ...at(IN + fan(k, all, 14), 330, 0, 90 + fan(k, all, 5), 1.1), easing: 'ease-out' }, { ...at(IN + fan(k, all, 14), 112, 10, 90 + fan(k, all, 5), 1.04), offset: 0.55, easing: 'ease-in-out' }, at(IN + fan(k, all, 0.8), 104, 22, 90)],
    { duration: 900, fill: 'both' }).finished.catch(() => {})));
  if (!shown(el)) return;
  mouth(true); whirr(all * gap + 200);
  await Promise.all(on.map((x, k) => {
    const turn = all - 1 - k; // top note first
    setTimeout(() => { if (shown(el)) flick(); }, turn * gap);
    return x.animate([at(IN + fan(k, all, 0.8), 104, 22, 90), { ...BITE, offset: 0.3, easing: 'cubic-bezier(.4,0,.8,.6)' }, EATEN], { duration: 340, delay: turn * gap, fill: 'forwards' }).finished.catch(() => {}).then(() => x.remove());
  }));
  if (!shown(el)) return;
  mouth(false);
  await count(n);
}
async function count(n) {
  const el = A.el;
  if (calm()) return;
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

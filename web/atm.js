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
  el.innerHTML = `<div class="am-body">${['l:12px;top:66px', 'r:12px;top:66px', 'l:12px;bottom:12px', 'r:12px;bottom:12px'].map((p, i) => `<i class="am-screw" style="${p.replace('l:', 'left:').replace('r:', 'right:')};--t:${[24, -38, 71, 8][i]}deg"></i>`).join('')}<div class="am-top"><span class="am-brand">${ico('flame', 24, 2.2)}<b class="num">${esc(D().bankName || 'Blaze Banking')}</b></span><span class="am-tag">ATM</span><i class="am-cam"></i><button type="button" class="am-x" data-k="close" aria-label="Leave the ATM">${ico('close', 18, 2)}</button></div>
    ${side('l')}<div class="am-bezel"><div class="am-scr" aria-live="polite"></div></div>${side('r')}
    <div class="am-reader"><span class="am-lab">Card</span><i class="am-mouth"></i><i class="am-slot"></i><i class="am-led"></i></div>
    <div class="am-keys">${KEYS.map(([k, l]) => (k ? `<button type="button" class="am-key num${l ? ' am-' + k : ''}" data-k="${k}">${l || k}</button>` : '<i class="am-blank"></i>')).join('')}<i class="am-blank"></i></div>
    <div class="am-rec"><span class="am-lab">Receipt</span><i class="am-slot"></i></div>
    <div class="am-cash"><span class="am-lab">Cash</span><i class="am-shut"></i></div><div class="am-speak"></div><div class="am-note">Check for anything fixed over the card slot. Cover your PIN.</div></div>
    <div class="am-wal"></div><div class="am-fly"></div>`;
  el.addEventListener('mousedown', (e) => { if (e.target.closest('button')) e.preventDefault(); }); // keep Enter for the machine
  el.addEventListener('click', (e) => {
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
  $a('.am-scr').innerHTML = `<div class="am-bar"><span>${esc(D().bankName || 'Blaze Banking')}</span><span class="num">${new Date().toTimeString().slice(0, 5)}</span></div><div class="am-head">${top}</div><div class="am-opts">${[0, 1, 2, 3].map((i) => row('l', i) + row('r', i)).join('')}</div>`;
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
  if (m === 'cards') return screen(big(A.msg || 'Insert your card', A.msg ? 'Choose another card or leave.' : 'Pick one from your wallet below.', false));
  if (m === 'wait') return screen(big('One moment', 'Do not leave the machine.'));
  if (m === 'pin') return screen(`<h1>Enter your PIN</h1><div class="am-pin" aria-label="${S.pin.length} of 4 digits">${[0, 1, 2, 3].map((i) => `<i class="${i < S.pin.length ? 'on' : ''}"></i>`).join('')}</div><p class="${A.msg ? 'am-bad' : ''}">${esc(A.msg || 'Cover the keypad.')}</p>`, { r3: ['Take card', 'eject'] });
  if (m === 'out' || m === 'in') {
    const out = m === 'out', n = +A.typed || 0, top = out ? most() : cash(), over = n > top;
    return screen(`<h1>${out ? 'How much cash?' : 'How much to put in?'}</h1><div class="am-amt num">${A.typed ? fmt(n) : '$0'}</div><p class="${A.msg || over ? 'am-bad' : ''}">${esc(A.msg || (over ? (out ? `The most you can take is ${fmt(top)}.` : `You have ${fmt(top)} in cash.`) : `Up to ${fmt(top)}. Type it on the keypad.`))}</p>`,
      { l3: [out ? `Most: ${fmt(top)}` : `All: ${fmt(top)}`, 'max', top < 1], r2: ['Confirm', 'confirm', !n || over], r3: ['Back', 'menu'] });
  }
  if (m === 'done') return screen(big(A.last.out ? 'Take your cash' : 'Cash received', `${fmt(A.last.n)} ${A.last.out ? 'out' : 'in'}. Your balance is ${fmt(acc().balance)}.`), { r2: ['Something else', 'menu'], r3: [outWord(), 'eject'] });
  const a = acc(), c = a.card, can = most();
  screen(`<small>${esc(acctLabel(a))}${c ? ` · card ending ${esc(c.last4)}` : ''}</small><div class="am-bal num">${fmt(a.balance)}</div><p class="${A.msg ? 'am-bad' : ''}">${esc(A.msg || [c ? `${fmt(c.left)} left of today’s ${fmt(c.limit)} limit` : '', fee() ? `${fmt(fee())} fee per withdrawal` : ''].filter(Boolean).join(' · ') || 'What would you like to do?')}</p>`,
    { ...Object.fromEntries([100, 250, 500, 1000].map((n, i) => ['l' + i, [fmt(n), 'cash:' + n, n > can]])), r0: ['Other amount', 'out', can < 1], r1: ['Deposit cash', 'in', cash() < 1], r3: [outWord(), 'eject'] });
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

/* ---------- card in and out ---------- */
/* p: how far the card is in the slot (0 = just below it, 1 = gone) */
const SLOT = { x: 757, y: 103, h: 82 };
const at = (p) => ({ transform: `translate(${SLOT.x}px,${SLOT.y - SLOT.h * p}px)`, clipPath: `inset(${SLOT.h * p}px 0 0 0)` });
async function slide(card, frames, ms) {
  if (calm()) return;
  const f = $a('.am-fly');
  f.innerHTML = Cards.face(card);
  f.style.display = 'block';
  await f.animate(frames, { duration: ms, easing: 'ease-in-out', fill: 'forwards' }).finished.catch(() => {});
  f.getAnimations().forEach((x) => x.cancel());
  f.style.display = 'none';
}
async function insert(b) {
  if (A.busy) return;
  const el = A.el, c = S.atm.cards.find((x) => x.id === b.dataset.card);
  if (!c) return;
  A.busy = true; A.msg = '';
  const k = +getComputedStyle(el).getPropertyValue('--k') || 1, r = b.getBoundingClientRect(), o = el.getBoundingClientRect();
  const from = { transform: `translate(${(r.left - o.left) / k}px,${(r.top - o.top) / k}px)`, clipPath: 'inset(0 0 0 0)' };
  b.style.visibility = 'hidden';
  if (c.blocked) {
    post('atmTried', { id: c.id });
    await slide(c, [from, { ...at(0), offset: 0.4 }, { ...at(0.45), offset: 0.6 }, { ...at(0), offset: 0.75 }, from], 1500);
    if (!shown(el)) return;
    nope(); b.style.visibility = ''; A.busy = false; A.msg = c.blocked;
    return draw();
  }
  await slide(c, [from, { ...at(0), offset: 0.6 }, at(1)], 850);
  if (!shown(el)) return;
  b.style.visibility = ''; tone(620, 90, 0.03, 'sine'); A.busy = false;
  S.atmCard = c; S.pin = ''; A.mode = 'pin';
  draw();
}
const inside = () => S.atmCard || (acc().card && { kind: 'personal', design: acc().card.design });
async function eject(then) {
  const el = A.el, c = inside();
  A.busy = true; S.atmCard = null;
  el.classList.remove('am-in');
  if (c) await slide(c, [at(1), { ...at(0), offset: 0.7 }, at(0)], 620);
  if (!shown(el)) return;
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
  const el = A.el, back = A.mode, design = (acc().card || {}).design;
  A.busy = true; A.mode = 'wait'; draw();
  const res = await post('action', { name: out ? 'withdraw' : 'deposit', data: { account: acc().id, amount: n } });
  if (!shown(el)) return;
  if (!res || !res.ok) { nope(); A.busy = false; A.mode = back; A.msg = (res && res.msg) || 'No answer from the bank. Try again.'; return draw(); }
  if (res.data) S.data = res.data;
  if (acc().card) acc().card.design = design;
  A.last = { out, n };
  whirr(700);
  await bills(out, n);
  if (!shown(el)) return;
  A.busy = false; A.mode = 'done'; draw();
  receipt(out, n);
}
/* a banknote: border, fine lines, seal (gradient free, so copies never clash) */
const NOTE = `<svg viewBox="0 0 160 88" aria-hidden="true"><rect width="160" height="88" fill="#CDD6C0"/><g fill="none" stroke="#6F8C6C" stroke-width=".6">${Array.from({ length: 15 }, (_, i) => `<path d="M8 ${10 + i * 4.8}Q44 ${2 + i * 4.8} 80 ${10 + i * 4.8}T152 ${10 + i * 4.8}"/>`).join('')}</g><rect x="5" y="5" width="150" height="78" fill="none" stroke="#3E5D42" stroke-width="3"/><rect x="9.500" y="9.500" width="141" height="69" fill="none" stroke="#3E5D42"/><ellipse cx="80" cy="44" rx="24" ry="29" fill="#E1E6D6" stroke="#3E5D42" stroke-width="2"/><path transform="translate(65 25) scale(1.500)" fill="#3E5D42" d="M11 0c1 5 7 7.500 7 14.500C18 20 14.500 24 10 24s-8-3.500-8-8.500C2 11 5 9.500 5.500 6c2 1 2.800 2.500 2.800 4.200C10.500 7.500 11.500 4 11 0Z"/><circle cx="127" cy="44" r="10" fill="#5E8A5F"/><g fill="#2F4B33" font-family="Georgia,serif" font-weight="700" font-size="15"><text x="13" y="25">100</text><text x="121" y="25">100</text><text x="13" y="74">100</text><text x="121" y="74">100</text></g></svg>`;

/* notes slide out of (or into) the shutter; the money itself has already moved */
async function bills(out, n) {
  if (calm()) return;
  const slot = $a('.am-cash'), stack = document.createElement('div'), notes = Math.max(1, Math.min(5, Math.ceil(n / 200)));
  stack.className = 'am-bills';
  stack.innerHTML = Array.from({ length: notes }, (_, i) => `<i style="left:${i * 7}px;top:${i * 3}px;transform:rotate(${[-1.2, 0.8, -0.4, 1.3, 0][i]}deg)">${NOTE}</i>`).join('');
  slot.classList.add('open');
  slot.appendChild(stack);
  const hid = { transform: 'translateY(-92px)', clipPath: 'inset(92px -60px 0 0)' }, vis = { transform: 'none', clipPath: 'inset(0 -60px -20px 0)' };
  const a = stack.animate(out ? [hid, vis] : [vis, hid], { duration: 900, easing: 'ease-in-out', fill: 'both' });
  await a.finished.catch(() => {});
  if (out) setTimeout(() => { stack.animate([{ transform: 'none' }, { transform: 'translateY(420px)' }], { duration: 420, easing: 'ease-in', fill: 'forwards' }).onfinish = () => { stack.remove(); slot.classList.remove('open'); }; }, 1300);
  else { stack.remove(); slot.classList.remove('open'); }
}
function receipt(out, n) {
  const old = A.el.querySelector('.am-paper');
  if (old) old.remove();
  const p = document.createElement('button'), d = new Date(), line = (a, b) => `<span><i>${a}</i><b>${b}</b></span>`;
  p.type = 'button'; p.className = 'am-paper num';
  p.setAttribute('aria-label', 'Receipt. Click to throw it away');
  p.innerHTML = `<strong>${esc(D().bankName || 'Blaze Banking')}</strong>${line(out ? 'Cash out' : 'Cash in', fmt(n))}${out && fee() ? line('Fee', fmt(fee())) : ''}${line('Balance', fmt(acc().balance))}${line('Time', d.toTimeString().slice(0, 5))}`;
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

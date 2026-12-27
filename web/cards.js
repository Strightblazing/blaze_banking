/* blaze_banking | CC BY-NC-SA 4.0 (see LICENSE) | cards: designs, ordering, the first-card welcome, My cards, Department cards
   Loaded after app.js and uses its helpers. FiveM's browser is older than yours: no container queries, :has() or color-mix(). */
'use strict';
(() => {
const $ = (id) => document.getElementById(id);
const calm = () => matchMedia('(prefers-reduced-motion:reduce)').matches;

/* ---------- artwork (drawn, no image files) ---------- */
const rnd=s=>()=>(s=(s*16807)%2147483647)/2147483647;
const flame=c=>`<svg viewBox="0 0 20 24" aria-hidden="true"><path fill="${c}" d="M11 0c1 5 7 7.500 7 14.500C18 20 14.500 24 10 24s-8-3.500-8-8.500C2 11 5 9.500 5.500 6c2 1 2.800 2.500 2.800 4.200C10.500 7.500 11.500 4 11 0Zm-.8 13c-.4 2.500-3 3.200-3 5.800 0 1.800 1.300 3 2.900 3s3-1.200 3-3.100c0-2.400-2-3.200-2.900-5.700Z"/></svg>`;
// Contour lines round two hot spots
function ember(){let o='';for(const [cx,cy,n,s] of [[330,70,13,3],[70,275,8,9]])for(let i=1;i<=n;i++){let p='';for(let a=0;a<=72;a++){const t=a/72*6.28318,r=i*17*(1+.16*Math.sin(t*3+s+i*.12)+.09*Math.sin(t*5+s*2));p+=(a?'L':'M')+(cx+r*1.25*Math.cos(t)).toFixed(1)+' '+(cy+r*Math.sin(t)).toFixed(1)}o+=`<path d="${p}Z" fill="none" style="stroke:var(--ember)" stroke-width="${i<4?1.8:1}" opacity="${(1-i/(n+2)).toFixed(2)}"/>`}return `<rect width="428" height="270" style="fill:var(--artBg)"/>${o}<defs><linearGradient id="eg" x2="0" y2="1"><stop offset=".5" style="stop-color:var(--artBg)" stop-opacity="0"/><stop offset=".74" style="stop-color:var(--artBg)" stop-opacity=".86"/></linearGradient></defs><rect width="428" height="270" fill="url(#eg)"/>`}
// City at night
function night(){const r=rnd(77);let o='',x=0;while(x<428){const w=20+r()*28,h=45+r()*105;o+=`<rect x="${x}" y="${270-h}" width="${w-2}" height="${h}" fill="#0A1322"/>`;for(let y=270-h+8;y<262;y+=9)for(let k=x+5;k<x+w-7;k+=7)if(r()<.36)o+=`<rect x="${k.toFixed(1)}" y="${y.toFixed(1)}" width="3" height="4" fill="${r()<.8?'#FFD48A':'#8FD0FF'}"/>`;x+=w}return `<defs><linearGradient id="ng" x2="0" y2="1"><stop stop-color="#16264A"/><stop offset="1" stop-color="#4B3C6E"/></linearGradient></defs><rect width="428" height="270" fill="url(#ng)"/>${o}<defs><linearGradient id="nv" x2="0" y2="1"><stop offset=".5" stop-color="#0A1322" stop-opacity="0"/><stop offset=".76" stop-color="#0A1322" stop-opacity=".88"/></linearGradient></defs><rect width="428" height="270" fill="url(#nv)"/>`}
// Vespucci sundown
function coast(){let o='';['#E9694A','#B8455A','#6E2F5E','#33204A'].forEach((c,i)=>{const y=142+i*31;let p=`M0 ${y}`;for(let x=0;x<=428;x+=8)p+=`L${x} ${(y+9*Math.sin(x/(44+i*9)+i*1.9)).toFixed(1)}`;o+=`<path d="${p}L428 270L0 270Z" fill="${c}"/>`});return `<rect width="428" height="270" fill="#C8502F"/><circle cx="300" cy="132" r="70" fill="#FFC36B"/>${o}`}
// Brushed steel
function steel(){const r=rnd(5);let o='';for(let i=0;i<150;i++)o+=`<path d="M0 ${(r()*270).toFixed(1)}H428" stroke="${r()<.5?'#fff':'#525b66'}" stroke-width=".6" opacity="${(r()*.3).toFixed(2)}"/>`;return `<defs><linearGradient id="sg" x2="1" y2=".6"><stop stop-color="#D3D8DE"/><stop offset=".45" stop-color="#9EA7B1"/><stop offset="1" stop-color="#C5CBD2"/></linearGradient></defs><rect width="428" height="270" fill="url(#sg)"/>${o}<path transform="translate(262 30) scale(9.500)" fill="none" stroke="#4d5661" stroke-width=".18" d="M11 0c1 5 7 7.500 7 14.500C18 20 14.500 24 10 24s-8-3.500-8-8.500C2 11 5 9.500 5.500 6c2 1 2.800 2.500 2.800 4.200C10.500 7.500 11.500 4 11 0Z"/>`}
// Department issue
function dept(){return `<rect width="428" height="270" fill="#E8EDF1"/><path d="M96 118H216l10-22 14 46 18-88 16 80 10-16H428" fill="none" stroke="#C4303A" stroke-width="5" stroke-linejoin="round"/><rect y="260" width="428" height="10" fill="#C4303A"/>`}

const veil=(c,id)=>`<defs><linearGradient id="${id}" x2="0" y2="1"><stop offset=".5" stop-color="${c}" stop-opacity="0"/><stop offset=".76" stop-color="${c}" stop-opacity=".9"/></linearGradient></defs><rect width="428" height="270" fill="url(#${id})"/>`;
function star(cx,cy,R,q,n){let p='';for(let i=0;i<n*2;i++){const a=-Math.PI/2+i*Math.PI/n,k=i%2?q:R;p+=(i?'L':'M')+(cx+k*Math.cos(a)).toFixed(1)+' '+(cy+k*Math.sin(a)).toFixed(1)}return p+'Z'}
// Police: engraved badge star on patrol blue
function police(){let o='';for(let i=0;i<9;i++)o+=`<path d="${star(322,136,86-i*8.6,48-i*4.8,7)}" fill="none" stroke="#9DB9E8" stroke-width="${i?1:2.4}" opacity="${(.9-i*.08).toFixed(2)}"/>`;return `<rect width="428" height="270" fill="#12264D"/>${o}${veil('#12264D','pv')}`}
// Fire: rear-of-the-engine chevrons
function fire(){let o='';for(let i=0;i<8;i++){const x=196+i*44;o+=`<path d="M${x} 0h22l-62 92h-22zM${x-84} 92h22l62 92h-22z" fill="#F2C230"/>`}return `<rect width="428" height="270" fill="#8E1B1B"/><g clip-path="url(#fc)">${o}</g><defs><clipPath id="fc"><path d="M262 44H428V166H262Z"/></clipPath></defs><rect y="182" width="428" height="88" fill="#6E1212"/>`}
// Mechanic: workshop blueprint
function mech(){let g='';for(let x=0;x<428;x+=18)g+=`<path d="M${x} 0V270" stroke="#fff" opacity=".09"/>`;for(let y=0;y<270;y+=18)g+=`<path d="M0 ${y}H428" stroke="#fff" opacity=".09"/>`;const gear=(cx,cy,R,n)=>{let p='';for(let i=0;i<n;i++)for(const [a,k] of [[-.32,R*.8],[-.2,R],[.2,R],[.32,R*.8]]){const t=(i+a)*6.28318/n;p+=(p?'L':'M')+(cx+k*Math.cos(t)).toFixed(1)+' '+(cy+k*Math.sin(t)).toFixed(1)}return `<path d="${p}Z" fill="none" stroke="#DDF1FA" stroke-width="2"/><circle cx="${cx}" cy="${cy}" r="${R*.55}" fill="none" stroke="#DDF1FA" stroke-width="1.200" stroke-dasharray="5 4"/><circle cx="${cx}" cy="${cy}" r="${R*.2}" fill="none" stroke="#DDF1FA" stroke-width="2"/>`};return `<rect width="428" height="270" fill="#1C5A78"/>${g}${gear(284,112,64,12)}${gear(374,164,38,8)}`}
// City hall: banknote engraving
function city(){let o='';for(let i=0;i<34;i++){let p='';for(let x=0;x<=428;x+=8)p+=(x?'L':'M')+x+' '+(i*8+13*Math.sin(x/38+i*.22)*Math.cos(x/120)).toFixed(1);o+=`<path d="${p}" fill="none" stroke="#3E7257" stroke-width=".8" opacity=".5"/>`}for(let i=0;i<24;i++)o+=`<ellipse cx="330" cy="116" rx="66" ry="22" transform="rotate(${i*7.5} 330 116)" fill="none" stroke="#24563E" stroke-width=".9"/>`;return `<rect width="428" height="270" fill="#DFE8DA"/>${o}${veil('#DFE8DA','cv')}`}
// Any other job: its own colour from the config
function plain(a, b, c) { return `<rect width="428" height="270" fill="${a}"/><path d="M428 0V270H214Z" fill="${b}"/><path d="M428 96V270H290Z" fill="${c}"/>`; }

const TAU = Math.PI * 2;
const EMS_ART = dept;
const art = {};
const FACES = {
  ember: { a: ember, fg: '#FFEFE4', chip: '#E2A868', back: '#24140C' }, night: { a: night, fg: '#F1F5FF', chip: '#C9D3E6', back: '#131E38' },
  coast: { a: coast, fg: '#FFF6EC', chip: '#FFE0A8', back: '#46244F' }, steel: { a: steel, fg: '#151A20', chip: '#E6C98C', back: '#AEB6BF' },
  ems: { a: EMS_ART, fg: '#17202A', chip: '#C9B27A', back: '#CFD7DE' }, police: { a: police, fg: '#F2F6FF', chip: '#D8C488', back: '#1B3365' },
  fire: { a: fire, fg: '#FFF3E6', chip: '#E3C37A', back: '#6E1212' }, mechanic: { a: mech, fg: '#F1FAFE', chip: '#D9DEE2', back: '#174A63' },
  city: { a: city, fg: '#143525', chip: '#C7A95E', back: '#C6D3C2' },
};
// a design name, a department look, or a '#rrggbb' colour (two lighter tones are made from it)
function face(key) {
  if (/^#[0-9a-f]{6}$/i.test(key || '')) {
    const c = [1, 3, 5].map((i) => parseInt(key.slice(i, i + 2), 16));
    const mix = (k) => `rgb(${c.map((v) => Math.round(v + (255 - v) * k)).join(',')})`;
    const light = c[0] * 0.299 + c[1] * 0.587 + c[2] * 0.114 > 150;
    return { svg: plain(key, mix(0.12), mix(0.26)), fg: light ? '#15191F' : '#FBF7FF', chip: '#E0CFA0', back: key };
  }
  const f = FACES[key] || FACES.ember;
  const k = FACES[key] ? key : 'ember';
  return { ...f, svg: art[k] || (art[k] = f.a()) };
}
// every drawing gets its own gradient ids: two cards sharing one lose their colours when the first is hidden
let uid = 0;
const own = (s) => { uid++; return s.replace(/id="(\w+)"/g, (_, i) => `id="${i}_${uid}"`).replace(/url\(#(\w+)\)/g, (_, i) => `url(#${i}_${uid})`); };
const mmyy = (ts) => { if (!ts) return ''; const d = new Date(ts * 1000); return String(d.getMonth() + 1).padStart(2, '0') + '/' + String(d.getFullYear()).slice(2); };

/* o: face, dept, title (bank or job label), last, name, exp (front, bottom right), id, acc, lim, foot (back, last cell) */
function front(o) {
  const k = face(o.face), size = Math.max(3.7, Math.min(5.2, 96 / Math.max(1, o.title.length))) / 100;
  return `<span class="bc-f" style="--fg:${k.fg};--chip:${k.chip}"><svg class="bc-art" viewBox="0 0 428 270" preserveAspectRatio="none" aria-hidden="true">${own(k.svg)}</svg><span class="bc-t"><span class="bc-r"><span class="bc-bank">${o.dept ? '' : Brand.mark()}<span class="bc-bn" style="font-size:calc(var(--w)*${size.toFixed(4)})">${esc(o.title)}</span></span><span class="bc-kind">${o.dept ? 'Department' : 'Debit'}</span></span><span class="bc-chip"></span><span><span class="bc-no">•••• •••• •••• ${esc(o.last || '••••')}</span><span class="bc-r bc-nm"><span>${esc(o.name)}</span><span class="num">${esc(o.exp || '')}</span></span></span></span></span>`;
}
function card3d(o) {
  const k = face(o.face), cell = (a, b) => `<span><small>${a}</small><b class="num">${esc(b)}</b></span>`;
  return `<button type="button" class="bc3" aria-label="Flip the ${esc(o.title)} card"><span class="bc-in">${front(o)}<span class="bc-f bc-bk" style="--fg:${k.fg};--back:${k.back}"><span class="bc-mag"></span><span class="bc-dl">${cell('Card ID', o.id || 'Set when it is made')}${cell('Account', o.acc)}${cell(o.dept ? 'Weekly limit' : 'Daily ATM limit', o.lim)}${cell(o.dept ? 'Works at' : 'Expires', o.foot)}</span><span class="bc-found">Found this card? Hand it in at any branch.</span></span></span><span class="bc-blank"></span><span class="bc-heat"></span></button>`;
}
function live(el) {
  el.onpointermove = (e) => {
    if (calm()) return;
    const b = el.getBoundingClientRect(), x = (e.clientX - b.left) / b.width, y = (e.clientY - b.top) / b.height;
    el.style.setProperty('--ry', (x - 0.5) * 22 + 'deg'); el.style.setProperty('--rx', (0.5 - y) * 18 + 'deg');
    el.style.setProperty('--gx', x * 100 + '%'); el.style.setProperty('--gy', y * 100 + '%');
  };
  el.onpointerleave = () => { el.style.setProperty('--rx', '0deg'); el.style.setProperty('--ry', '0deg'); };
}
const digits = (v, n) => String(v).replace(/\D/g, '').slice(0, n);
const amounts = (list, on, max) => list.map((v) => `<button type="button" data-n="${v}" aria-pressed="${v === on}"${v > max ? ' disabled' : ''}>${v ? fmt(v) : 'None'}</button>`).join('');
const pop = (el) => { if (!calm()) el.animate([{ transform: 'none' }, { transform: 'scale(1.06) rotate(-1.5deg)', offset: 0.35 }, { transform: 'none' }], { duration: 620, easing: 'ease-out' }); };

/* ---------- hold to burn the card in ----------
   The hot edge follows the hold; letting go cools it back. done() runs once at the end. Nothing may redraw the page meanwhile. */
function holdToBurn({ stage, hero, btn, idle, done }) {
  const cv = stage.querySelector('canvas'), cx = cv.getContext('2d');
  let p = 0, held = false, over = false, last = 0, running = false, bits = [];
  const label = (t) => { btn.firstElementChild.textContent = t; };
  const set = (v) => {
    p = v;
    const c = hero.querySelector('.bc3');
    c.style.setProperty('--p', v); btn.style.setProperty('--p', v);
    c.classList.toggle('burn', v > 0 && v < 1); btn.classList.toggle('hot', v > 0.45);
  };
  function tick(t) {
    if (!cv.isConnected) return;
    const dt = Math.min(0.05, (t - last) / 1000 || 0);
    last = t;
    if (!over) {
      if (held) set(Math.min(1, p + dt / 1.7)); else if (p > 0) set(Math.max(0, p - dt * 1.6));
      if (p >= 1) { over = true; held = false; label('Making your card'); done(); }
    } else if (over === 'cool') { set(Math.max(0, p - dt * 1.6)); if (p === 0) { over = false; label(idle()); } }
    const s = stage.getBoundingClientRect();
    if (cv.width !== (s.width | 0) || cv.height !== (s.height | 0)) { cv.width = s.width; cv.height = s.height; }
    if (held && !calm()) {
      const h = hero.getBoundingClientRect();
      for (let i = 0; i < 4; i++) bits.push({ x: h.left - s.left + h.width * p, y: h.top - s.top + Math.random() * h.height, vx: 40 + Math.random() * 190, vy: -120 + Math.random() * 170, l: 0.35 + Math.random() * 0.5 });
    }
    cx.clearRect(0, 0, cv.width, cv.height);
    bits = bits.filter((b) => (b.l -= dt) > 0);
    for (const b of bits) {
      b.vy += 430 * dt;
      const x = b.x, y = b.y;
      b.x += b.vx * dt; b.y += b.vy * dt;
      cx.strokeStyle = b.l > 0.4 ? '#FFE3B0' : '#FF7A3D'; cx.lineWidth = 1.8;
      cx.beginPath(); cx.moveTo(x, y); cx.lineTo(b.x, b.y); cx.stroke();
    }
    if (held || (p > 0 && over !== true) || bits.length) requestAnimationFrame(tick); else running = false;
  }
  const go = () => { if (!running) { running = true; last = performance.now(); requestAnimationFrame(tick); } };
  const press = () => { if (btn.disabled || over || S.busy) return; held = true; hero.querySelector('.bc3').classList.remove('flip'); label('Keep holding'); go(); };
  const letgo = () => { if (held && !over) label(idle()); held = false; };
  btn.onpointerdown = (e) => { btn.setPointerCapture(e.pointerId); press(); };
  btn.onpointerup = btn.onpointercancel = btn.onblur = letgo;
  btn.onkeydown = (e) => { if (e.key === ' ' || e.key === 'Enter') { e.preventDefault(); if (!e.repeat) press(); } };
  btn.onkeyup = letgo;
  return { active: () => p > 0 || over !== false, fail: () => { over = 'cool'; go(); }, press, letgo };
}

/* ---------- order a card ---------- */
let O = null;      // the order being filled in
let F = null;      // the department card being issued or edited
let hold = null;   // running hold
let made = null;   // the card that was just made
const order = () => D().cardOrder || { designs: [{ id: 'ember', label: 'Contour', price: 0 }], maxLimit: 5000, had: {} };
const cash = () => (D().player && D().player.cash) || 0;
const payable = () => accounts().filter((a) => a.kind === 'personal' || ((a.kind === 'shared' || a.kind === 'savings') && (a.role === 'owner' || a.role === 'member')));
const designOf = (id) => order().designs.find((x) => x.id === id) || order().designs[0];
const limits = () => { const m = order().maxLimit; return [500, 1000, 2500, 5000, m].filter((v, i, l) => v <= m && l.indexOf(v) === i); };

function newOrder() {
  const o = order(), acc = payable()[0] || {};
  O = { design: o.designs[0].id, account: acc.id, limit: o.maxLimit, dep: 0, typed: '', pin: ['', '', '', ''], show: false };
  if (o.deposit) O.dep = [500, 250, 0].find((v) => v <= cash() - costs().fee) || 0;
}
/* card fee + design. Paid in cash when there is enough next to the deposit, else from the bank (same rule as the server) */
function costs() {
  const o = order(), acc = accById(O.account) || {}, bank = (personal() || {}).balance || 0;
  const base = !(o.had || {})[O.account] && o.firstFree ? 0 : D().cardFee || 0;
  const fee = base + (designOf(O.design).price || 0), dep = o.deposit ? O.dep : 0;
  const fromCash = cash() >= fee + dep;
  const shortBy = dep > cash() ? dep - cash() : !fromCash && bank < fee ? fee - bank : 0;
  return { fee, dep, fromCash, shortBy, left: cash() - dep - (fromCash ? fee : 0), acc };
}
const orderFace = () => { const c = costs(); return { face: O.design, title: D().bankName || Brand.name, name: (D().player || {}).name || '', acc: c.acc.id ? acctLabel(c.acc) : '', lim: fmt(O.limit), foot: 'Set when it is made' }; };

function vOrder() {
  if (!O || !accById(O.account)) newOrder();
  const o = order(), list = o.designs.slice(0, 4), mineNow = (D().cards || []).find((c) => c.kind === 'personal' && c.holderIsMe && c.account === O.account);
  const gap = 141, left = Math.round((620 - 190 - (list.length - 1) * gap) / 2);
  return `<div class="bc-wrap"><section class="bc-stage" id="bcStage"><div class="bc-hero" id="bcHero"></div><div class="bc-dn num" id="bcName"></div><p class="bc-hint">Move over the card to tilt it. Click to flip.</p>
    <div class="bc-wal">${list.map((d, i) => `<button type="button" class="bc-slot" data-d="${esc(d.id)}" style="left:${left + i * gap}px" aria-label="${esc(d.label)}">${front({ ...orderFace(), face: d.id })}</button>`).join('')}<div class="bc-lea"></div>${list.map((d, i) => `<div class="bc-lb" style="left:${left + 20 + i * gap}px">${esc(d.label)}<span class="num">${d.price ? fmt(d.price) : 'Included'}</span></div>`).join('')}</div><canvas></canvas></section>
  <aside class="bc-side" id="bcSide"><div class="between"><h2 class="num">${o.first ? 'Your new debit card' : 'Order a debit card'}</h2>${(D().cards || []).length ? '<button type="button" class="btn sm" data-a="cardsBack">Back</button>' : ''}</div>
    <div class="bc-two"><label class="field">Linked account<select id="bcAcc">${payable().map((a) => `<option value="${esc(a.id)}"${a.id === O.account ? ' selected' : ''}>${esc(acctLabel(a))}</option>`).join('')}</select></label>
      <label class="field">Daily ATM limit<select id="bcLim" class="num">${limits().map((v) => `<option value="${v}"${v === O.limit ? ' selected' : ''}>${fmt(v)}</option>`).join('')}</select></label></div>
    ${o.deposit ? `<div><div class="bc-lab" id="bcDepL">Put money in to start</div><div class="bc-amt num" id="bcAmt" role="group" aria-labelledby="bcDepL"></div><div class="bc-own"><b>$</b><input id="bcOwn" class="num" inputmode="numeric" placeholder="Other amount" aria-label="Other amount" value="${esc(O.typed)}"><span>You have <b class="num">${fmt(cash())}</b> cash</span></div></div>` : ''}
    <div><div class="bc-lab" id="bcPinL">Choose a PIN</div><div class="bc-pin" id="bcPin" role="group" aria-labelledby="bcPinL">${O.pin.map((v, i) => `<input inputmode="numeric" type="${O.show ? 'text' : 'password'}" autocomplete="off" aria-label="PIN digit ${i + 1}" value="${esc(v)}">`).join('')}<button type="button" id="bcEye">${O.show ? 'Hide' : 'Show'}</button></div></div>
    <p class="bc-msg">${mineNow ? `This replaces your card ending ${esc(mineNow.last4)}, which stops working.` : 'You need this PIN at every ATM.'}</p>
    <div class="bc-sum" id="bcSum"></div><button type="button" class="bc-hold" id="bcHold" disabled><span></span></button></aside></div>`;
}
function orderIdle() {
  const c = costs();
  return c.shortBy ? 'Not enough money' : O.pin.join('').length === 4 ? 'Hold to make the card' : 'Enter a PIN first';
}
function orderSums() {
  const c = costs(), amt = $('bcAmt');
  $('bcSum').innerHTML = `<div>Card and design <b class="num">${c.fee ? fmt(c.fee) : 'Free'}</b></div>${c.fee && !c.fromCash ? '<div>Paid from <b>Your bank</b></div>' : ''}${order().deposit ? `<div>Into your account <b class="num">${fmt(c.dep)}</b></div>` : ''}<div>Cash you’ll have left <b class="num${c.shortBy ? ' out' : ''}">${c.shortBy ? 'Short ' + fmt(c.shortBy) : fmt(c.left)}</b></div>`;
  if (amt) amt.innerHTML = amounts([0, 250, 500, 1000], O.typed ? -1 : O.dep, cash());
  $('bcHold').disabled = !!c.shortBy || O.pin.join('').length !== 4;
  if (!hold || !hold.active()) $('bcHold').firstElementChild.textContent = orderIdle();
}
function pickDesign(from) {
  const hero = $('bcHero');
  hero.innerHTML = card3d(orderFace());
  const c = hero.firstElementChild;
  live(c);
  c.onclick = () => c.classList.toggle('flip');
  $('bcName').textContent = designOf(O.design).label;
  root.querySelectorAll('.bc-slot').forEach((s) => s.setAttribute('aria-pressed', s.dataset.d === O.design));
  orderSums();
  if (from && !calm()) {
    const h = hero.getBoundingClientRect();
    hero.animate([{ transform: `translate(${from.left + from.width / 2 - h.left - h.width / 2}px,${from.top + from.height / 2 - h.top - h.height / 2}px) scale(${from.width / h.width})` }, { transform: 'none' }], { duration: 480, easing: 'cubic-bezier(.2,.9,.25,1)' });
  }
}
function mountOrder() {
  const locked = () => hold && hold.active();
  hold = holdToBurn({ stage: $('bcStage'), hero: $('bcHero'), btn: $('bcHold'), idle: orderIdle, done: sendOrder });
  pickDesign();
  root.querySelectorAll('.bc-slot').forEach((s) => { s.onclick = () => { if (locked() || s.dataset.d === O.design) return; const from = s.getBoundingClientRect(); O.design = s.dataset.d; pickDesign(from); }; });
  $('bcAcc').onchange = (e) => { O.account = e.target.value; render(); };
  $('bcLim').onchange = (e) => { O.limit = +e.target.value; pickDesign(); };
  if ($('bcAmt')) {
    $('bcAmt').onclick = (e) => { const b = e.target.closest('[data-n]'); if (!b || b.disabled) return; O.dep = +b.dataset.n; O.typed = $('bcOwn').value = ''; orderSums(); const n = $('bcAmt').querySelector(`[data-n="${O.dep}"]`); if (n) n.focus(); };
    $('bcOwn').oninput = (e) => { O.typed = e.target.value = digits(e.target.value, 7); O.dep = +O.typed; orderSums(); };
  }
  const pins = [...$('bcPin').querySelectorAll('input')];
  pins.forEach((el, i) => {
    el.onfocus = () => el.select();
    el.oninput = () => {
      const v = digits(el.value, 4);
      el.value = v.slice(0, 1);
      let k = i;
      for (const ch of v.slice(1)) if (pins[k + 1]) pins[++k].value = ch;
      if (v && pins[k + 1]) pins[k + 1].focus();
      O.pin = pins.map((x) => x.value);
      orderSums();
    };
    el.onkeydown = (e) => { if (e.key === 'Backspace' && !el.value && pins[i - 1]) pins[i - 1].focus(); };
  });
  $('bcEye').onclick = () => { O.show = !O.show; pins.forEach((x) => { x.type = O.show ? 'text' : 'password'; }); $('bcEye').textContent = O.show ? 'Hide' : 'Show'; };
}
async function sendOrder() {
  const o = O, view = S.view;
  $('bcSide').querySelectorAll('input,select,button').forEach((x) => { x.disabled = true; });
  S.busy = true;
  const res = await post('action', { name: 'orderCard', data: { account: o.account, pin: o.pin.join(''), design: o.design, limit: o.limit, deposit: order().deposit ? o.dep : 0 } });
  S.busy = false;
  if (!res || !res.ok) {
    toast((res && res.msg) || 'No answer from the bank.', false);
    if (O !== o || !$('bcSide')) return;
    $('bcSide').querySelectorAll('input,select,button').forEach((x) => { x.disabled = false; });
    orderSums();
    hold.fail();
    return;
  }
  if (res.data) S.data = res.data;
  if (O !== o || S.view !== view || !$('bcHero')) return; // the bank was closed meanwhile
  made = res.extra || {};
  const first = made.first;
  if (!first || !/^Card issued/.test(res.msg || '')) toast(res.msg, true);
  S.card = Math.max(0, (D().cards || []).findIndex((c) => c.id === made.id));
  $('bcHero').querySelector('.bc-no').textContent = '•••• •••• •••• ' + (made.last4 || '••••');
  $('bcSide').innerHTML = `<h2 class="num">Your card is ready</h2><p class="muted" style="margin:0">It works at any ATM with your PIN.${made.deposit ? ` ${fmt(made.deposit)} is now in ${esc(acctLabel(accById(o.account) || { name: 'your account' }))}.` : ''}</p><button type="button" class="btn pri" data-a="cardsBack">See my cards</button>`;
  root.querySelectorAll('.bc-slot').forEach((s) => { s.disabled = true; });
  pop($('bcHero'));
  if (first) setTimeout(() => { if (O === o && $('bcHero')) welcome(o); }, calm() ? 0 : 650);
}

/* ---------- first card: welcome ---------- */
let wOn = false;
function welcome(o) {
  if (wOn) return;
  wOn = true;
  const from = $('bcHero').getBoundingClientRect(), shell = root.querySelector('.shell'), W = document.createElement('section');
  const acc = accById(o.account) || {}, c0 = (D().cards || []).find((c) => c.id === made.id), total = acc.balance || 0;
  const f = c0 ? cardFace(c0) : { ...orderFace(), last: made.last4 };
  W.className = 'bc-wel';
  W.setAttribute('aria-labelledby', 'bcWh');
  W.innerHTML = `<canvas></canvas><div class="bc-wc">${card3d(f)}</div><h2 class="num" id="bcWh"><span class="bc-roll"><span>Welcome to</span></span><span class="bc-roll"><span>${esc(D().bankName || Brand.name)}</span></span></h2><div class="bc-rule"></div><div class="bc-roll bc-wsub"><span>Your account is open, ${esc(String((D().player || {}).name || '').split(' ')[0])}. Your card is ready to use.</span></div>
    <div class="bc-fx"><div>Account<b class="num">${esc(acctLabel(acc))}</b></div><div>Card ending<b class="num">${esc(made.last4 || '')}</b></div><div>Balance<b class="num" id="bcBal">${fmt(total)}</b></div></div><button type="button" class="btn pri" id="bcGo">Go to my account</button><div class="bc-pk"></div>`;
  shell.appendChild(W);
  const c = W.querySelector('.bc-wc'), b = c.firstElementChild;
  live(b);
  b.onclick = () => b.classList.toggle('flip');
  $('bcGo').onclick = () => leave(W);
  $('bcGo').focus({ preventScroll: true });
  if (calm()) return;
  const t = c.getBoundingClientRect(), ease = 'cubic-bezier(.2,.85,.25,1)';
  c.animate([{ transform: `translate(${from.left + from.width / 2 - t.left - t.width / 2}px,${from.top + from.height / 2 - t.top - t.height / 2}px) scale(${from.width / t.width})` }, { transform: 'translate(0,-14px) scale(1.12)', offset: 0.6 }, { transform: 'none' }], { duration: 1150, easing: ease });
  b.querySelector('.bc-in').animate([{ transform: 'rotateY(0deg)' }, { transform: 'rotateY(360deg)' }], { duration: 1150, easing: ease });
  W.querySelectorAll('.bc-roll>span').forEach((e, i) => e.animate([{ transform: 'translateY(115%)' }, { transform: 'none' }], { duration: 620, delay: 620 + i * 130, easing: ease, fill: 'backwards' }));
  W.querySelector('.bc-rule').animate([{ transform: 'scaleX(0)' }, { transform: 'none' }], { duration: 700, delay: 900, easing: ease, fill: 'backwards' });
  [...W.querySelectorAll('.bc-fx div'), $('bcGo')].forEach((e, i) => e.animate([{ transform: 'translateY(420px)' }, { transform: 'none' }], { duration: 760, delay: 1050 + i * 90, easing: ease, fill: 'backwards' }));
  const cv = W.querySelector('canvas'), x = cv.getContext('2d'), t0 = performance.now(), mid = c.offsetTop + c.offsetHeight / 2;
  cv.width = W.clientWidth; cv.height = W.clientHeight;
  let bits = [], l = t0, burst = false;
  (function go(n) {
    if (!W.isConnected || S.view === null) return;
    const d = Math.max(0, Math.min(0.05, (n - l) / 1000)), e = (n - t0) / 1000;
    l = n;
    const bal = $('bcBal');
    if (bal) bal.textContent = fmt(total * Math.min(1, Math.max(0, (e - 1.4) / 0.9)) ** 0.6);
    if (!burst && e > 0.68) {
      burst = true;
      for (let i = 0; i < 150; i++) { const a = Math.random() * TAU, v = 140 + Math.random() * 460; bits.push({ x: cv.width / 2 + Math.cos(a) * 150, y: mid + Math.sin(a) * 90, vx: Math.cos(a) * v, vy: Math.sin(a) * v, l: 0.6 + Math.random() * 0.9, g: 220, s: 1.8 }); }
    }
    if (Math.random() < d * 38) bits.push({ x: Math.random() * cv.width, y: cv.height + 6, vx: -14 + Math.random() * 28, vy: -(45 + Math.random() * 105), l: 3 + Math.random() * 4, g: -6, s: 1.2 + Math.random() * 1.8, w: Math.random() * 6 });
    x.clearRect(0, 0, cv.width, cv.height);
    bits = bits.filter((p) => (p.l -= d) > 0);
    for (const p of bits) {
      p.vy += p.g * d; p.vx *= 1 - (p.g > 0 ? 1.6 * d : 0);
      const ox = p.x, oy = p.y;
      p.x += (p.vx + (p.w ? Math.sin(n / 600 + p.w) * 18 : 0)) * d; p.y += p.vy * d;
      x.globalAlpha = Math.min(1, p.l * 1.6); x.strokeStyle = p.l > 0.8 && p.g > 0 ? '#FFFFFF' : Brand.accent; x.lineWidth = p.s; x.lineCap = 'round';
      x.beginPath(); x.moveTo(ox, oy); x.lineTo(p.x + 0.1, p.y + (p.g < 0 ? p.s : 0)); x.stroke();
    }
    x.globalAlpha = 1;
    requestAnimationFrame(go);
  })(t0);
}
/* the card slides into the wallet, then My cards opens */
function leave(W) {
  const end = () => { if (wOn && S.view) { wOn = false; H.cardsBack(); } };
  if (calm()) return end();
  $('bcGo').disabled = true;
  const c = W.querySelector('.bc-wc'), p = W.querySelector('.bc-pk'), h = W.clientHeight, o = { fill: 'forwards' };
  c.firstElementChild.classList.remove('flip');
  W.querySelectorAll('h2,.bc-rule,.bc-wsub,.bc-fx,.btn').forEach((e, i) => e.animate([{ transform: 'none' }, { transform: `translateY(${h}px)` }], { ...o, duration: 420, delay: i * 25, easing: 'cubic-bezier(.6,0,.9,.4)' }));
  p.animate([{ transform: 'translateY(100%)' }, { transform: 'none' }], { ...o, duration: 520, delay: 220, easing: 'cubic-bezier(.2,.9,.3,1)' });
  c.animate([{ transform: 'none' }, { transform: 'translateY(-26px) rotate(-2deg)', offset: 0.3 }, { transform: `translateY(${h - c.offsetTop - 256}px)` }], { ...o, duration: 900, delay: 380, easing: 'cubic-bezier(.5,0,.4,1)' });
  setTimeout(end, 1500);
}

/* ---------- my cards ---------- */
const worksAt = (allowed, cats) => (allowed && allowed.any ? (cats || {}).any || 'Anything' : Object.keys(allowed || {}).filter((k) => allowed[k]).map((k) => (cats || {})[k] || k).join(', ')) || 'Nothing yet';
function cardFace(c) {
  const isDept = c.kind === 'dept';
  return { face: isDept ? c.look : c.design, dept: isDept, title: isDept ? c.accountName : D().bankName || Brand.name, last: c.last4, name: c.holder || '', id: c.id, acc: c.accountName,
    exp: isDept ? fmt(c.limit) + ' a week' : mmyy(c.expires), lim: fmt(c.limit), foot: isDept ? worksAt(c.allowed, D().categories) : c.expires ? mmyy(c.expires) : 'Never' };
}
const STATE = { active: ['Active', 'ok'], frozen: ['Frozen', ''], lost: ['Reported lost', 'bad'], locked: ['Locked · wrong PINs', 'bad'], expired: ['Expired', ''], cancelled: ['Cancelled', ''] };
const mineOrder = () => D().atm || S.cardMode === 'order' || !(D().cards || []).length;

function vCards() {
  const d = D(), cards = d.cards || [];
  if (mineOrder() && !d.atm) return vOrder();
  if (S.card >= cards.length) S.card = 0;
  const mine = cards.some((c) => c.kind === 'personal' && c.holderIsMe);
  return `<div class="bc-mine"><section><div class="bc-pile" id="bcPile" style="--n:${cards.length}">${cards.map((c) => `<div class="${c.state !== 'active' ? 'bc-off' : ''}">${card3d(cardFace(c))}</div>`).join('')}</div>
    <p class="bc-hint">${cards.length > 1 ? 'Click a card behind to bring it forward. ' : ''}Click the front card to flip it.</p><button type="button" class="btn" style="width:100%;min-height:48px" data-a="orderCard">${mine ? 'Order another or a replacement' : 'Order a debit card'}</button></section><section id="bcDet" class="stack" style="gap:16px;min-width:0">${detail(cards[S.card])}</section></div>`;
}
function detail(c) {
  const isDept = c.kind === 'dept', tag = STATE[c.state] || [c.state, ''], stopped = c.state === 'frozen' || c.state === 'lost';
  const meta = isDept
    ? [['Card ID', c.id], ['Charges to', c.accountName], ['Issued to', c.holder], ['Issued by', c.issuedBy || '—'], ['Purpose', c.purpose || 'General'], ['Expires', c.expires ? dateOnly(c.expires) : 'When you leave']]
    : [['Card ID', c.id], ['Linked account', c.accountName], ['Holder', c.holder], ['Issued', dateOnly(c.created)], ['PIN', c.hasPin ? `Set · ${c.wrongPins} wrong ${c.wrongPins === 1 ? 'try' : 'tries'}` : 'Not set'], ['Expires', c.expires ? dateOnly(c.expires) : 'Never']];
  return `<div class="card"><div class="between"><h2 style="font-size:18px">${isDept ? esc(c.accountName) + ' card' : 'Debit card'} ·· ${esc(c.last4)}</h2><span class="tag ${tag[1]}">${esc(tag[0])}</span></div>
      <div class="s13 faint" style="margin-top:4px">${stopped ? 'It won’t work anywhere until you unfreeze it.' : c.carried ? 'You’re carrying it.' : 'You’re not carrying it.'}</div>
      <div class="meta">${meta.map((m) => `<div><span class="label" style="font-size:11px">${esc(m[0])}</span><b class="num">${esc(m[1])}</b></div>`).join('')}</div></div>
    ${isDept ? `<div class="card stack" style="gap:12px"><div class="between"><h2>Spending limit this week</h2><span class="num s13 muted">${fmt(c.spent)} of ${fmt(c.limit)}</span></div><div class="bar"><i style="width:${c.limit ? Math.min(100, (c.spent / c.limit) * 100) : 0}%"></i></div><div class="s13 muted">Works at: ${esc(worksAt(c.allowed, D().categories))}. No cash or transfers. Only your boss can change the limit.</div></div>` : ''}
    ${c.canManage && c.state !== 'cancelled' ? `<div class="card stack" style="gap:12px"><h2>Card controls</h2><div class="gap10">
      <button class="btn" data-a="freeze" data-v="${esc(c.id)}" data-p="${stopped ? 0 : 1}">${stopped ? 'Unfreeze card' : 'Freeze card'}</button>
      ${isDept ? '' : `<button class="btn" data-a="setPin" data-v="${esc(c.id)}">${c.state === 'locked' ? 'Unlock + new PIN' : 'Change PIN'}</button>`}
      ${c.state !== 'lost' ? `<button class="btn" data-a="lost" data-v="${esc(c.id)}">Report lost or stolen</button>` : ''}
      ${isDept ? '' : `<button class="btn" data-a="atmLimit" data-v="${esc(c.id)}">Daily ATM limit: ${fmt(c.limit)}</button>`}</div>
      ${isDept ? '' : `<div class="s13 faint">A stolen card only works with its PIN. ${c.maxWrong} wrong PINs lock it until you set a new one here.</div>`}</div>` : ''}
    <div class="card"><h2 style="margin-bottom:6px">Card activity</h2>${(c.activity || []).map((t) => `<div class="between" style="padding:11px 0;border-bottom:1px solid var(--row);font-size:14px"><span class="muted" style="width:130px">${when(t.time)}</span><span class="grow">${esc(t.what || '')}</span><span class="num" style="font-weight:600">− ${fmt(t.amount)}</span></div>`).join('') || '<div class="faint s13">Not used yet.</div>'}</div>`;
}
function place() {
  const w = [...$('bcPile').children];
  w.map((_, i) => i).filter((i) => i !== S.card).concat(S.card).forEach((i, z) => {
    w[i].style.top = `calc(var(--step)*${z})`; w[i].style.zIndex = z;
    if (i !== S.card) w[i].firstElementChild.classList.remove('flip');
  });
}
function mountMine() {
  place();
  [...$('bcPile').children].forEach((w, i) => {
    const b = w.firstElementChild;
    live(b);
    b.onclick = () => { if (S.card === i) b.classList.toggle('flip'); else { S.card = i; place(); $('bcDet').innerHTML = detail(D().cards[i]); } };
  });
}

/* ---------- department cards (bosses) ---------- */
const deptList = () => S.soc.cards.filter((c) => c.status !== 'cancelled');
const online = () => S.soc.staff.filter((m) => m.online);
function fresh() { F = { job: S.soc.job, edit: null, cid: (online()[0] || {}).cid, limit: S.soc.defaultCardLimit, typed: '', purpose: '', allowed: { fuel: true }, done: null }; }
function editing() { return F.edit && deptList().find((c) => c.id === F.edit); }
function deptFace() {
  const s = S.soc, c = editing(), m = s.staff.find((x) => x.cid === F.cid) || {};
  return { face: s.cardLook, dept: true, title: s.label, last: c ? c.id.slice(-4) : F.done ? F.done.id.slice(-4) : '', name: c ? c.holder : F.done ? F.done.name : m.name || 'Employee', id: c ? c.id : F.done && F.done.id,
    acc: s.label, lim: fmt(F.limit), exp: fmt(F.limit) + ' a week', foot: worksAt(F.allowed, s.categories) };
}
function vDeptCards(s) {
  if (!F || F.job !== s.job) fresh();
  if (F.edit && !editing()) fresh();
  const list = deptList(), c = editing(), pct = (x) => (x.limit ? Math.min(100, (x.spent / x.limit) * 100) : 0);
  const mini = (x) => `<button type="button" class="${x.status !== 'active' ? 'bc-off' : ''}" aria-pressed="${F.edit === x.id}" data-a="deptPick" data-v="${esc(x.id)}"><span class="bc-mini">${front({ face: s.cardLook, dept: true, title: '', name: '' })}</span><span class="bc-x"><b>${esc(x.holder)}</b><span class="num">${x.status !== 'active' ? esc((STATE[x.status] || [x.status])[0]) : fmt(x.spent) + ' of ' + fmt(x.limit)}</span><span class="bc-br"><i style="width:${pct(x)}%"></i></span></span></button>`;
  const fields = `<div><div class="bc-lab" id="bcWl">Weekly limit</div><div class="bc-amt num" id="bcAmt" role="group" aria-labelledby="bcWl"></div><div class="bc-own"><b>$</b><input id="bcOwn" class="num" inputmode="numeric" placeholder="Other amount" aria-label="Other weekly limit" value="${esc(F.typed)}"><span>up to <b class="num">${fmt(s.maxCardLimit || 25000)}</b></span></div></div>
    <div><div class="bc-lab" id="bcWw">Where it works</div><div class="bc-chips" id="bcWhere" role="group" aria-labelledby="bcWw">${Object.entries(s.categories).map(([k, v]) => `<button type="button" data-k="${esc(k)}">${esc(v)}</button>`).join('')}</div></div>`;
  let side;
  if (F.done) side = `<h2 class="num">Handed to ${esc(F.done.name)}</h2><p class="muted" style="margin:0">They can spend ${fmt(F.limit)} a week. Works at: ${esc(worksAt(F.allowed, s.categories))}.</p><button type="button" class="btn pri" data-a="deptNew">Issue another</button>`;
  else if (c) side = `<div class="between"><h2 class="num">${esc(c.holder)}’s card</h2><button type="button" class="btn sm" data-a="deptNew">New card</button></div>
    <div><div class="between s13"><span class="muted">Used this week</span><b class="num">${fmt(c.spent)} of ${fmt(c.limit)}</b></div><span class="bc-br" style="height:8px"><i style="width:${pct(c)}%"></i></span></div>
    <div class="s13 muted">${esc(c.purpose || 'General use')} · issued by ${esc(c.issuedBy || '?')} · <span class="num">${esc(c.id)}</span></div>${fields}
    <button type="button" class="btn pri" id="bcSave" data-a="deptSave">Save changes</button><div class="gap10"><button type="button" class="btn" style="flex:1" data-a="deptFreeze">${c.status === 'active' ? 'Freeze card' : 'Unfreeze card'}</button><button type="button" class="btn warn" style="flex:1" data-a="deptCancel">Cancel card</button></div>
    <p class="bc-msg">Charges come out of the ${esc(s.label)} account under their name.</p>`;
  else side = `<h2 class="num">Issue a department card</h2><label class="field">Employee (online)<select id="bcWho">${online().map((m) => `<option value="${esc(m.cid)}"${m.cid === F.cid ? ' selected' : ''}>${esc(m.name)} · ${esc(m.gradeLabel)}</option>`).join('') || '<option value="">Nobody is online</option>'}</select></label>
    <label class="field">What it’s for<input id="bcFor" maxlength="60" placeholder="Fuel and supplies" value="${esc(F.purpose)}"></label>${fields}
    <p class="bc-msg" style="margin-top:auto">No cash and no transfers. It stops working if they leave the job.</p><button type="button" class="bc-hold" id="bcHold"><span></span></button>`;
  return `<div class="bc-wrap"><section class="bc-stage bc-dept" id="bcStage"><div class="bc-hero" id="bcHero"></div><p class="bc-hint">Move over the card to tilt it. Click to flip.</p>
    <div class="bc-who"><h3>${list.length ? 'Cards your staff carry' : 'Nobody has a card yet'}</h3><div class="bc-iss">${list.map(mini).join('')}</div></div><canvas></canvas></section><aside class="bc-side" id="bcSide">${side}</aside></div>`;
}
function deptProblem() {
  const max = S.soc.maxCardLimit || 25000;
  if (!F.edit && !F.cid) return 'Nobody is online';
  if (F.limit < 1 || F.limit > max) return `Limit is $1 to ${fmt(max)}`;
  return Object.values(F.allowed).some(Boolean) ? '' : 'Pick where it works';
}
const deptIdle = () => deptProblem() || 'Hold to issue the card';
function deptHero() {
  const hero = $('bcHero'), flipped = hero.firstElementChild && hero.firstElementChild.classList.contains('flip'), c = editing();
  hero.innerHTML = card3d(deptFace());
  hero.className = 'bc-hero' + (c && c.status !== 'active' ? ' bc-off' : '');
  const b = hero.firstElementChild;
  live(b);
  b.classList.toggle('flip', !!flipped);
  b.onclick = () => b.classList.toggle('flip');
}
function deptSync() {
  deptHero();
  if (!$('bcAmt')) return;
  $('bcAmt').innerHTML = amounts([500, 1000, 2500, 5000], F.typed ? -1 : F.limit, S.soc.maxCardLimit || 25000);
  $('bcWhere').querySelectorAll('button').forEach((b) => { b.setAttribute('aria-pressed', !!F.allowed[b.dataset.k]); b.disabled = !!F.allowed.any && b.dataset.k !== 'any'; });
  const bad = !!deptProblem();
  if ($('bcSave')) { $('bcSave').disabled = bad; $('bcSave').textContent = deptProblem() || 'Save changes'; }
  if ($('bcHold')) { $('bcHold').disabled = bad; $('bcHold').firstElementChild.textContent = deptIdle(); }
}
function mountDept() {
  const busy = () => hold && hold.active();
  hold = null;
  deptSync();
  if (!$('bcAmt')) return;
  $('bcAmt').onclick = (e) => { const b = e.target.closest('[data-n]'); if (!b || b.disabled || busy()) return; F.limit = +b.dataset.n; F.typed = $('bcOwn').value = ''; deptSync(); };
  $('bcOwn').oninput = (e) => { F.typed = e.target.value = digits(e.target.value, 6); F.limit = +F.typed; deptSync(); };
  $('bcWhere').onclick = (e) => { const b = e.target.closest('[data-k]'); if (!b || b.disabled || busy()) return; F.allowed[b.dataset.k] = !F.allowed[b.dataset.k]; deptSync(); };
  if ($('bcHold')) {
    $('bcWho').onchange = (e) => { F.cid = e.target.value; deptSync(); };
    $('bcFor').oninput = (e) => { F.purpose = e.target.value; };
    hold = holdToBurn({ stage: $('bcStage'), hero: $('bcHero'), btn: $('bcHold'), idle: deptIdle, done: sendDept });
  }
}
const picked = () => Object.fromEntries(Object.entries(F.allowed).filter((x) => x[1]));
async function sendDept() {
  const f = F, m = S.soc.staff.find((x) => x.cid === f.cid) || {};
  $('bcSide').querySelectorAll('input,select,button').forEach((x) => { x.disabled = true; });
  S.busy = true;
  const res = await post('societyAction', { job: S.soc.job, name: 'issueCard', data: { cid: f.cid, weekLimit: f.limit, purpose: f.purpose, allowed: picked() } });
  S.busy = false;
  toast((res && res.msg) || 'No answer from the bank.', !!(res && res.ok));
  if (F !== f || S.view !== 'society' || !$('bcSide')) return;
  if (!res || !res.ok) {
    $('bcSide').querySelectorAll('input,select,button').forEach((x) => { x.disabled = false; });
    hold.fail();
    return;
  }
  if (res.society) S.soc = res.society;
  F.done = { id: (res.extra || {}).id || '', name: m.name || 'them' };
  render();
  pop($('bcHero'));
}

Object.assign(H, {
  orderCard: () => { O = null; S.cardMode = 'order'; render(); },
  cardsBack: () => { O = null; S.cardMode = null; render(); },
  deptPick: (el) => {
    if (S.busy || (hold && hold.active())) return;
    const c = deptList().find((x) => x.id === el.dataset.v);
    if (!c || F.edit === c.id) fresh();
    else { fresh(); F.edit = c.id; F.limit = c.limit; F.typed = [500, 1000, 2500, 5000].includes(c.limit) ? '' : String(c.limit); F.allowed = { ...c.allowed }; }
    render();
  },
  deptNew: () => { fresh(); render(); },
  deptSave: () => { if (!deptProblem()) socAct('updateCard', { id: F.edit, weekLimit: F.limit, allowed: picked(), unlock: true }); },
  deptFreeze: () => { const c = editing(); if (c) socAct('updateCard', { id: c.id, frozen: c.status === 'active' }); },
  deptCancel: () => { const c = editing(); if (c) modal({ title: `Cancel ${c.holder}'s card?`, text: 'It stops working at once and can’t be turned back on. You can issue a new one.', confirm: 'Cancel card', danger: true, onSubmit: () => socAct('cancelCard', { id: c.id }) }); },
});
const goTab = H.tab;
H.tab = (el) => { S.cardMode = null; O = null; goTab(el); };

window.Cards = {
  vCards, vDeptCards,
  /* these screens fill the whole page area (no padding) */
  wide: () => (S.view === 'bank' && S.tab === 'cards' && !D().atm && mineOrder()) || (S.view === 'society' && S.socTab === 'cards'),
  mount: () => { hold = null; if ($('bcPile')) mountMine(); else if ($('bcAcc')) mountOrder(); else if ($('bcStage')) mountDept(); },
  reset: () => { O = null; F = null; made = null; hold = null; wOn = false; S.cardMode = null; },
  /* the front of a card, for the ATM */
  face: (c) => front({ face: c.kind === 'dept' ? c.look : c.design, dept: c.kind === 'dept', title: c.kind === 'dept' ? c.account || '' : D().bankName || Brand.name, last: c.last4, name: c.holder || '' }),
};
})();

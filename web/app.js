/* blaze_banking | CC BY-NC-SA 4.0 (see LICENSE) | the app screen: bank, ATM, society (bosses), city (government) */
'use strict';
const RES = typeof GetParentResourceName === 'function' ? GetParentResourceName() : 'blaze_banking';
const IN_GAME = typeof GetParentResourceName === 'function';
const root = document.getElementById('root');
const modalEl = document.getElementById('modal');
const toastEl = document.getElementById('toast');

const S = {
  view: null, data: null, tab: 'overview', filter: 'all', q: '', acctFilter: 'all', stub: 0, card: 0, acct: null,
  members: {}, soc: null, socTab: 'funds', payMode: 'all', payroll: {}, city: null, atm: null, atmCard: null, pin: '', atmMsg: '',
  form: {}, fromSociety: false, currency: 'USD', busy: false,
};

/* ---------- helpers ---------- */
const esc = (v) => String(v ?? '').replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
const fmt = (n) => { try { return new Intl.NumberFormat('en-US', { style: 'currency', currency: S.currency || 'USD', maximumFractionDigits: 0 }).format(Math.round(n || 0)); } catch { return '$' + Math.round(n || 0).toLocaleString('en-US'); } };
const signed = (n, dep) => (dep ? '+ ' : '− ') + fmt(Math.abs(n));
const MON = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
function when(ts) {
  if (!ts) return '';
  const d = new Date(ts * 1000), now = new Date();
  const hm = d.toTimeString().slice(0, 5);
  const day = (x) => new Date(x.getFullYear(), x.getMonth(), x.getDate()).getTime();
  const diff = Math.round((day(now) - day(d)) / 86400000);
  if (diff === 0) return 'Today ' + hm;
  if (diff === 1) return 'Yesterday ' + hm;
  return `${MON[d.getMonth()]} ${d.getDate()} ${hm}`;
}
const dateOnly = (ts) => { if (!ts) return '—'; const d = new Date(ts * 1000); return `${MON[d.getMonth()]} ${d.getDate()}, ${d.getFullYear()}`; };
const inDays = (ts) => { const d = Math.ceil((ts * 1000 - Date.now()) / 86400000); return d <= 0 ? 'today' : d === 1 ? 'tomorrow' : `in ${d} days`; };

const P = {
  home: 'M3 11l9-7 9 7v9a1 1 0 0 1-1 1h-5v-6H9v6H4a1 1 0 0 1-1-1z', list: 'M8 6h13M8 12h13M8 18h13M3 6h.01M3 12h.01M3 18h.01',
  stub: 'M14 3H6a2 2 0 0 0-2 2v14a2 2 0 0 0 2 2h12a2 2 0 0 0 2-2V9zM14 3v6h6M8 13h8M8 17h5', xfer: 'M7 7h13l-4-4M17 17H4l4 4',
  bill: 'M5 3h14v18l-3-2-2 2-2-2-2 2-2-2-3 2zM9 8h6M9 12h6', save: 'M3 17l6-6 4 4 8-8M15 7h6v6',
  card: 'M2 7a2 2 0 0 1 2-2h16a2 2 0 0 1 2 2v10a2 2 0 0 1-2 2H4a2 2 0 0 1-2-2zM2 10h20M6 15h4',
  users: 'M16 21v-2a4 4 0 0 0-4-4H6a4 4 0 0 0-4 4v2M9 11a4 4 0 1 0 0-8 4 4 0 0 0 0 8M22 21v-2a4 4 0 0 0-3-3.87M16 3.13a4 4 0 0 1 0 7.75',
  city: 'M3 21h18M5 21V7l7-4 7 4v14M9 9h.01M15 9h.01M9 13h.01M15 13h.01M10 21v-4h4v4', boss: 'M12 2l3 6 6 .9-4.5 4.3 1 6.3L12 16.6 6.5 19.5l1-6.3L3 8.9 9 8z',
  close: 'M18 6L6 18M6 6l12 12', search: 'M11 18a7 7 0 1 0 0-14 7 7 0 0 0 0 14zM21 21l-4.3-4.3', back: 'M15 18l-6-6 6-6',
  pay: 'M12 1v22M17 5H9.5a3.5 3.5 0 0 0 0 7h5a3.5 3.5 0 0 1 0 7H6', shop: 'M6 2L3 6v14a2 2 0 0 0 2 2h14a2 2 0 0 0 2-2V6l-3-4zM3 6h18M16 10a4 4 0 0 1-8 0',
  fund: 'M3 10h18M3 6h18v12H3zM7 15h3', flame: 'M12 2c1 3 4 5 4 9a4 4 0 0 1-8 0c0-2 1-3 2-4 0 2 1 3 2 3 0-3-1-5 0-8zM5 21h14',
  block: 'M12 22a10 10 0 1 0 0-20 10 10 0 0 0 0 20zM4.9 4.9l14.2 14.2', check: 'M5 12l5 5 9-11',
};
const ico = (n, s = 18, w = 1.8) => `<svg width="${s}" height="${s}" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="${w}" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="${P[n] || ''}"/></svg>`;

const CAT = { paycheck: 'Paycheck', bonus: 'Bonus', payroll: 'Payroll', transfer: 'Transfer', bill: 'Bills', card: 'Card', cash: 'Cash', fee: 'Fees', interest: 'Interest', income: 'Income', spending: 'Spending' };
const CAT_ICON = { paycheck: 'pay', bonus: 'pay', payroll: 'pay', interest: 'pay', income: 'pay', transfer: 'xfer', bill: 'bill', card: 'card', cash: 'card', fee: 'bill', spending: 'shop' };
function catOf(t) {
  if (t.category) return t.category;
  const s = `${t.title} ${t.message}`.toLowerCase();
  if (/paycheck|payroll|salary/.test(s)) return 'paycheck';
  if (/bonus/.test(s)) return 'bonus';
  if (/fee/.test(s)) return 'fee';
  if (/interest/.test(s)) return 'interest';
  if (/bill|invoice/.test(s)) return 'bill';
  if (/\batm\b|cash|deposit|withdr/.test(s)) return 'cash';
  if (/transfer|sent|→|\//.test(s)) return 'transfer';
  return t.trans_type === 'deposit' ? 'income' : 'spending';
}

async function post(name, body) {
  if (!IN_GAME) return Mock.post(name, body || {});
  try {
    const r = await fetch(`https://${RES}/${name}`, { method: 'POST', headers: { 'Content-Type': 'application/json; charset=UTF-8' }, body: JSON.stringify(body || {}) });
    return await r.json();
  } catch { return null; }
}

let toastT;
function toast(msg, ok = true) {
  if (!msg) return;
  toastEl.textContent = msg;
  toastEl.className = 'toast' + (ok ? '' : ' bad');
  clearTimeout(toastT);
  toastT = setTimeout(() => toastEl.classList.add('hidden'), 4200);
}

/* run an app action, refresh data */
async function act(name, data) {
  if (S.busy) return null;
  S.busy = true;
  const res = await post('action', { name, data });
  S.busy = false;
  if (!res) { toast('No answer from the bank.', false); return null; }
  if (res.data) S.data = res.data;
  toast(res.msg, res.ok);
  render();
  return res;
}

async function socAct(name, data) {
  if (S.busy) return null;
  S.busy = true;
  const res = await post('societyAction', { job: S.soc.job, name, data });
  S.busy = false;
  if (!res) return null;
  if (res.society) S.soc = res.society;
  toast(res.msg, res.ok);
  render();
  return res;
}

function close() {
  modalEl.innerHTML = '';
  root.classList.add('hidden');
  S.view = null;
  lastScreen = null;
  post('close');
}

/* ---------- modal ---------- */
function modal({ title, text, fields = [], confirm = 'Confirm', danger, onSubmit }) {
  const f = fields.map((x) => {
    if (x.type === 'select') return `<label class="field">${esc(x.label)}<select name="${x.name}">${x.options.map((o) => `<option value="${esc(o.value)}"${o.value === x.value ? ' selected' : ''}>${esc(o.label)}</option>`).join('')}</select></label>`;
    if (x.type === 'check') return `<label class="between s13"><span>${esc(x.label)}</span><input type="checkbox" name="${x.name}"${x.value ? ' checked' : ''} style="width:20px;height:20px"></label>`;
    if (x.type === 'textarea') return `<label class="field">${esc(x.label)}<textarea name="${x.name}" maxlength="${x.max || 120}" placeholder="${esc(x.placeholder || '')}">${esc(x.value || '')}</textarea></label>`;
    return `<label class="field">${esc(x.label)}<input name="${x.name}" type="${x.type || 'text'}" value="${esc(x.value ?? '')}" placeholder="${esc(x.placeholder || '')}"${x.max ? ` maxlength="${x.max}"` : ''}${x.type === 'number' ? ' min="0" step="1"' : ''}${x.mode ? ` inputmode="${x.mode}"` : ''}></label>`;
  }).join('');
  modalEl.innerHTML = `<div class="modalbg"><form class="modal fade" id="mform"><h2>${esc(title)}</h2>${text ? `<div class="s13 muted">${esc(text)}</div>` : ''}${f}
    <div class="gap10" style="justify-content:flex-end"><button type="button" class="btn" data-m="cancel">Cancel</button><button class="btn ${danger ? 'warn' : 'pri'}">${esc(confirm)}</button></div></form></div>`;
  const form = document.getElementById('mform');
  const first = form.querySelector('input,select,textarea');
  if (first) first.focus();
  form.querySelector('[data-m=cancel]').onclick = () => { modalEl.innerHTML = ''; };
  form.onsubmit = (e) => {
    e.preventDefault();
    const v = {};
    fields.forEach((x) => { const el = form.elements[x.name]; v[x.name] = x.type === 'check' ? el.checked : el.value; });
    modalEl.innerHTML = '';
    onSubmit(v);
  };
}

/* ---------- data helpers ---------- */
const D = () => S.data || {};
const accounts = () => D().accounts || [];
const personal = () => accounts().find((a) => a.kind === 'personal') || accounts()[0];
const accById = (id) => accounts().find((a) => a.id === id);
const savingsAcc = () => accounts().find((a) => a.kind === 'savings');
function allTx() {
  const out = [];
  accounts().filter((a) => a.kind !== 'society' && a.kind !== 'gang').forEach((a) => (a.transactions || []).forEach((t) => out.push({ ...t, acct: a.id, acctName: a.kind === 'personal' ? 'Personal checking' : a.name })));
  out.sort((x, y) => (y.time || 0) - (x.time || 0));
  return out;
}
const acctLabel = (a) => (a.kind === 'personal' ? 'Personal checking' : a.name);
const kindLabel = (a) => ({ personal: 'Personal checking', savings: 'Savings', shared: 'Shared', society: 'Society', gang: 'Gang' }[a.kind] || a.kind);

/* ---------- views ---------- */
// The fade-in plays only when the screen or tab changes, not on every redraw (typing a PIN or a search)
let lastScreen = null;
function render() {
  if (!S.view) return;
  const screen = [S.view, S.tab, S.socTab, !!S.atmCard].join('|');
  draw();
  if (screen === lastScreen) root.querySelectorAll('.fade').forEach((x) => x.classList.remove('fade'));
  lastScreen = screen;
}

function draw() {
  root.classList.remove('hidden');
  if (S.view === 'atmCards') return renderAtmCards();
  if (S.view === 'atm') return renderAtm();
  const nav = S.view === 'society' ? socNav() : S.view === 'cityOnly' ? cityNav() : bankNav();
  let body = '';
  if (S.view === 'society') body = renderSociety();
  else if (S.view === 'cityOnly' || S.tab === 'city') body = renderCity();
  else body = ({ overview: vOverview, activity: vActivity, stubs: vStubs, transfers: vTransfers, bills: vBills, savings: vSavings, cards: vCards, accounts: vAccounts }[S.tab] || vOverview)();
  root.innerHTML = `<div class="shell">${nav}<main class="main">${header()}<div class="body"><div class="fade">${body}</div></div></main></div>`;
}

function sidebarShell(sub, items, foot = '') {
  return `<aside class="side"><div class="brand"><div class="logo"><span style="color:var(--emberInk)">${ico('flame', 22, 2.2)}</span></div><div><b class="num">${esc(D().bankName || 'Blaze Banking')}</b><small>${esc(sub || '')}</small></div></div>
    <nav class="navs" aria-label="Sections">${items}</nav>${foot}</aside>`;
}
const navBtn = (id, label, icon, on, badge, attr = 'tab') => `<button class="nav${on ? ' on' : ''}" data-a="${attr}" data-v="${id}">${ico(icon)}<span>${esc(label)}</span>${badge ? `<i class="badge">${badge}</i>` : ''}</button>`;

function bankNav() {
  const d = D(), f = d.features || {};
  const bills = (d.bills && d.bills.open) ? d.bills.open.length : 0;
  const items = [['overview', 'Overview', 'home'], ['activity', 'Activity', 'list'], f.stubs && ['stubs', 'Pay stubs', 'stub'], ['transfers', 'Transfers', 'xfer'],
    f.bills && ['bills', 'Bills', 'bill', bills], f.savings && ['savings', 'Savings', 'save'], f.cards && ['cards', 'Cards', 'card'], ['accounts', 'Accounts & members', 'users'],
    d.government && ['city', 'City books', 'city']].filter(Boolean).map((x) => navBtn(x[0], x[1], x[2], S.tab === x[0], x[3])).join('');
  const boss = (d.bossOf || []).map((b) => navBtn(b.job, `Society · ${b.label}`, 'boss', false, 0, 'society')).join('');
  const foot = `<div class="cashbox"><div class="label">Cash on hand</div><div class="num" style="font-size:24px;font-weight:600">${fmt(d.player && d.player.cash)}</div>
    <div class="gap8"><button class="btn sm" style="flex:1" data-a="deposit">Deposit</button><button class="btn sm" style="flex:1" data-a="withdraw">Withdraw</button></div></div>`;
  return sidebarShell(d.branch || 'Bank', items + (boss ? `<div class="label" style="margin:14px 14px 4px">Boss</div>${boss}` : ''), foot);
}

function header() {
  const d = D(), p = d.player || {};
  let title = { overview: 'Overview', activity: 'Activity', stubs: 'Pay stubs', transfers: 'Transfers', bills: 'Bills', savings: 'Savings', cards: 'Cards', accounts: 'Accounts & members', city: 'City books' }[S.tab] || '';
  let sub = `${p.name || ''}${p.job ? ` · ${p.grade || ''}, ${p.job}` : ''}`;
  if (S.view === 'society') { title = { funds: 'Society funds', transactions: 'Transactions', payroll: 'Payroll', cards: 'Department cards' }[S.socTab]; sub = `${S.soc.label} · society account ${S.soc.job}`; }
  if (S.view === 'cityOnly') { title = 'City books'; sub = 'Read only · government'; }
  const search = S.view === 'bank' ? `<label class="search">${ico('search', 16, 2)}<input id="q" placeholder="Search transactions, people, notes" value="${esc(S.q)}" aria-label="Search transactions"></label>` : '';
  return `<header class="top"><div class="grow"><h1>${esc(title)}</h1><div class="sub">${esc(sub)}</div></div>${search}<button class="iconbtn" data-a="close" aria-label="Close">${ico('close', 18, 2)}</button></header>`;
}

/* ---- overview ---- */
/* paychecks waiting at the bank (server/collect.lua): collect at a branch */
function heldBanner() {
  const h = D().heldPay;
  if (!h || !h.count) return '';
  return `<section class="hero green" style="flex-direction:row;align-items:center;gap:20px;padding:20px 24px">
    <div class="grow"><div class="s13" style="color:#9FE6C8">Paychecks waiting for you</div>
      <div class="num" style="font-size:30px;font-weight:600;margin-top:4px">${fmt(h.total)}</div>
      <div class="small faint">${h.count === 1 ? '1 paycheck' : h.count + ' paychecks'}${h.oldest ? ' · oldest ' + when(h.oldest) : ''}</div></div>
    <button class="btn pri" data-a="collectPay" data-v="bank">Deposit to checking</button><button class="btn" data-a="collectPay" data-v="cash">Take as cash</button></section>`;
}

function vOverview() {
  const d = D(), acc = accById(S.acct) || personal();
  const others = accounts().filter((a) => a.id !== acc.id);
  const tx = allTx();
  const weekAgo = Date.now() / 1000 - 7 * 86400;
  const week = (acc.transactions || []).filter((t) => t.time > weekAgo).reduce((s, t) => s + (t.trans_type === 'deposit' ? t.amount : -t.amount), 0);
  // 14 day chart
  const days = [];
  const today = new Date(); today.setHours(0, 0, 0, 0);
  for (let i = 13; i >= 0; i--) days.push({ start: today.getTime() / 1000 - i * 86400, inn: 0, out: 0 });
  tx.forEach((t) => { const dd = days.find((x) => t.time >= x.start && t.time < x.start + 86400); if (dd) dd[t.trans_type === 'deposit' ? 'inn' : 'out'] += t.amount; });
  const max = Math.max(1, ...days.map((x) => Math.max(x.inn, x.out)));
  const stub = d.stubs && d.stubs.list && d.stubs.list[0];
  const up = [];
  ((d.bills && d.bills.open) || []).slice(0, 2).forEach((b) => up.push({ t: b.from, s: b.reason, a: fmt(b.amount), warn: true }));
  (d.recurring || []).filter((r) => !r.paused).slice(0, 2).forEach((r) => up.push({ t: r.toLabel || r.to, s: `Repeats ${inDays(r.nextRun)}`, a: fmt(r.amount) }));
  const sv = savingsAcc();
  if (sv) up.push({ t: 'Savings interest', s: `Pays ${inDays(sv.nextInterest)}`, a: '+ ' + fmt(sv.interestEstimate) });
  const cardTxt = (d.cards || []).find((c) => c.account === acc.id && c.kind === 'personal' && c.holderIsMe);
  return `<div class="stack">${heldBanner()}
  <div class="row">
    <section class="hero" style="flex:2"><div class="between" style="align-items:flex-start"><div>
      <div class="s13" style="color:#D9B9A4">${esc(acctLabel(acc))} · ${esc(acc.number || '')}</div>
      <div class="num big" style="margin-top:6px">${fmt(acc.balance)}</div>
      <div class="s13 ${week >= 0 ? 'in' : 'out'}" style="margin-top:4px">${week >= 0 ? '+' : '−'} ${fmt(Math.abs(week))} this week</div></div>
      ${cardTxt ? `<div class="small" style="color:#D9B9A4;padding:6px 10px;border-radius:8px;background:#2A1C12">Debit ·· ${esc(cardTxt.last4)}</div>` : ''}</div>
      <div class="gap10"><button class="btn pri" data-a="tab" data-v="transfers">Send money</button>${d.features.bills ? '<button class="btn" data-a="tab" data-v="bills">Pay a bill</button>' : ''}
      ${sv && acc.id !== sv.id ? '<button class="btn" data-a="toSavings">Move to savings</button>' : ''}${d.features.cards ? '<button class="btn" data-a="tab" data-v="cards">Manage cards</button>' : ''}
      ${acc.canDeposit ? `<button class="btn" data-a="deposit" data-v="${esc(acc.id)}">Deposit</button>` : ''}${acc.canWithdraw ? `<button class="btn" data-a="withdraw" data-v="${esc(acc.id)}">Withdraw</button>` : ''}</div>
    </section>
    <section style="flex:1;display:flex;flex-direction:column;gap:12px">${others.slice(0, 4).map((a) => `<button class="pick" style="flex:1" data-a="selAcct" data-v="${esc(a.id)}"><div class="grow"><div style="font-size:14px;font-weight:500">${esc(acctLabel(a))}</div><div class="small faint">${esc(kindLabel(a))}${a.role === 'boss' ? ' · boss' : ''}</div></div><div class="num" style="font-size:18px;font-weight:600">${fmt(a.balance)}</div></button>`).join('') || '<div class="card faint s13">Shared and savings accounts show here. Open one at Pacific Standard or Blaine County Savings.</div>'}</section>
  </div>
  <div class="row">
    <section class="card" style="flex:3"><div class="between"><h2>Money in and out · last 14 days</h2><div class="legend"><span><i style="background:var(--good)"></i>In</span><span><i style="background:var(--ember)"></i>Out</span></div></div>
      <div class="chart">${days.map((x) => `<div class="d"><i style="background:var(--good);height:${(x.inn / max) * 100}%"></i><i style="background:var(--ember);height:${(x.out / max) * 100}%"></i></div>`).join('')}</div>
      <div class="between small faint" style="margin-top:8px"><span>${when(days[0].start).replace(/ \d\d:\d\d$/, '')}</span><span>Today</span></div></section>
    <section class="card" style="flex:2;display:flex;flex-direction:column;gap:14px"><div class="between"><h2>Latest pay stub</h2>${d.features.stubs ? '<button class="btn sm" data-a="tab" data-v="stubs">All stubs</button>' : ''}</div>
      ${stub ? `<div class="between s13 muted"><span>${esc(stub.job || '')}${stub.grade ? ' · ' + esc(stub.grade) : ''}</span><span>${when(stub.time)}</span></div>
      <div style="display:flex;flex-direction:column;gap:8px;font-size:14px"><div class="between"><span class="muted">Gross pay</span><span class="num">${fmt(stub.gross)}</span></div>
      <div class="between"><span class="muted">Income tax</span><span class="num out">− ${fmt(stub.tax)}</span></div><div class="line"></div>
      <div class="between" style="font-weight:600"><span>Net to checking</span><span class="num in">${fmt(stub.net)}</span></div></div>
      <div class="small faint">${esc(({ paycheck: 'Automatic paycheck', payroll: 'Payroll run', bonus: 'Bonus' })[stub.kind] || 'Pay')} · paid from ${esc(stub.paidFrom || 'employer')}</div>` : '<div class="faint s13">Your next paycheck shows up here with its tax.</div>'}</section>
  </div>
  <div class="row">
    <section class="card" style="flex:3"><div class="between" style="margin-bottom:8px"><h2>Recent activity</h2><button class="btn sm" data-a="tab" data-v="activity">View all</button></div>${tx.slice(0, 6).map(txRow).join('') || '<div class="empty">No activity yet.</div>'}</section>
    <section class="card" style="flex:2;display:flex;flex-direction:column;gap:12px"><h2>Coming up</h2>${up.map((u) => `<div class="between" style="padding:12px 14px;border-radius:12px;background:var(--card2)"><div class="grow"><div style="font-size:14px;font-weight:500" class="ell">${esc(u.t)}</div><div class="small ${u.warn ? 'out' : 'faint'} ell">${esc(u.s)}</div></div><div class="num" style="font-weight:600">${u.a}</div></div>`).join('') || '<div class="faint s13">Nothing due.</div>'}</section>
  </div></div>`;
}

/* ---- transaction detail sheet ---- */
const txIdx = {};
let txSeq = 0;
// t: a transaction (personal / account: trans_type; society history: type). acct: account name it belongs to.
function txKey(t, acct) { const k = 't' + (++txSeq); txIdx[k] = { t, acct }; return k; }
function txSentence(t, dep, acct) {
  const who = t.by ? (t.byRank ? `${t.by} (${t.byRank})` : t.by) : null;
  const amt = fmt(t.amount);
  const at = new Date(t.time * 1000).toLocaleString('en-US', { month: 'long', day: 'numeric', hour: 'numeric', minute: '2-digit' });
  const place = acct || 'the account';
  if (who) return `${who} ${dep ? 'put' : 'took'} ${amt} ${dep ? 'into' : 'out of'} ${place} on ${at}.`;
  if (t.source) return `${t.source} ${dep ? 'added' : 'removed'} ${amt} ${dep ? 'to' : 'from'} ${place} on ${at}.`;
  return `${amt} ${dep ? 'came into' : 'went out of'} ${place} on ${at}.`;
}
function txDetail(key) {
  const it = txIdx[key];
  if (!it) return;
  const t = it.t, dep = (t.trans_type || t.type) === 'deposit';
  const cat = CAT[catOf({ ...t, trans_type: t.trans_type || t.type })] || 'Other';
  const facts = [
    ['Done by', t.by ? (t.byRank ? `${t.by} · ${t.byRank}` : t.by) : ''],
    ['Account', it.acct], [dep ? 'From' : 'Paid by', t.issuer], [dep ? 'Into' : 'To', t.receiver],
    ['Through', t.source], ['Category', cat],
    ['When', new Date(t.time * 1000).toLocaleString('en-US', { weekday: 'short', month: 'short', day: 'numeric', year: 'numeric', hour: 'numeric', minute: '2-digit', second: '2-digit' })],
    ['Reference', t.trans_id || t.id],
  ].filter((x) => x[1]).map(([k, v]) => `<div class="between s13" style="padding:7px 0;border-bottom:1px solid var(--row);gap:16px"><span class="faint">${k}</span><span style="text-align:right;word-break:break-word">${esc(v)}</span></div>`).join('');
  modalEl.innerHTML = `<div class="modalbg" data-m="bg"><div class="modal fade" style="width:460px"><div class="between"><h2>${esc(t.title || 'Transaction')}</h2><span class="tag ${dep ? 'ok' : 'bad'}">${dep ? 'Money in' : 'Money out'}</span></div>
    <div class="num ${dep ? 'in' : 'out'}" style="font-size:32px;font-weight:700">${signed(t.amount, dep)}</div>
    <div style="font-size:15px;line-height:1.45">${esc(txSentence(t, dep, it.acct))}</div>
    ${t.message ? `<div class="card s13" style="padding:12px;background:var(--card2)">${esc(t.message)}</div>` : ''}
    <div>${facts}</div>
    <div class="gap10" style="justify-content:flex-end"><button class="btn" data-m="cancel">Close</button></div></div></div>`;
  modalEl.querySelector('[data-m=bg]').onclick = (e) => { if (e.target.dataset.m === 'bg' || e.target.closest('[data-m=cancel]')) modalEl.innerHTML = ''; };
}

function txRow(t) {
  const c = catOf(t), dep = t.trans_type === 'deposit';
  return `<div class="trow" style="cursor:pointer" data-a="txOpen" data-k="${txKey(t, t.acctName)}"><div class="ticon">${ico(CAT_ICON[c] || 'list', 16)}</div><div class="grow"><div class="ell" style="font-size:14px;font-weight:500">${esc(t.title)}</div><div class="small faint ell">${esc(t.message || '')} · ${when(t.time)}</div></div><div class="num ${dep ? 'in' : 'out'}" style="font-size:15px;font-weight:600">${signed(t.amount, dep)}</div></div>`;
}

/* ---- activity ---- */
function vActivity() {
  const cats = ['all', 'paycheck', 'bonus', 'transfer', 'card', 'cash', 'bill', 'fee', 'interest', 'spending'];
  const q = S.q.trim().toLowerCase();
  let tx = allTx();
  if (S.acctFilter !== 'all') tx = tx.filter((t) => t.acct === S.acctFilter);
  if (S.filter !== 'all') tx = tx.filter((t) => catOf(t) === S.filter);
  if (q) tx = tx.filter((t) => `${t.title} ${t.message} ${t.issuer} ${t.receiver}`.toLowerCase().includes(q));
  const mStart = new Date(); mStart.setDate(1); mStart.setHours(0, 0, 0, 0);
  const month = allTx().filter((t) => t.time >= mStart.getTime() / 1000 && (S.acctFilter === 'all' || t.acct === S.acctFilter));
  const mIn = month.filter((t) => t.trans_type === 'deposit').reduce((s, t) => s + t.amount, 0);
  const mOut = month.filter((t) => t.trans_type !== 'deposit').reduce((s, t) => s + t.amount, 0);
  const fees = month.filter((t) => catOf(t) === 'fee').reduce((s, t) => s + t.amount, 0);
  const cols = 'grid-template-columns:130px minmax(0,1fr) 120px 170px 130px';
  return `<div class="stack" style="gap:18px">
    <div class="gap10" style="align-items:center">${cats.map((c) => `<button class="chip${S.filter === c ? ' on' : ''}" data-a="filter" data-v="${c}">${c === 'all' ? 'All' : CAT[c]}</button>`).join('')}
      <div class="grow"></div><label class="field" style="flex-direction:row;align-items:center;gap:8px">Account <select class="inp" style="height:40px" data-a-change="acctFilter"><option value="all">All accounts</option>${accounts().filter((a) => a.kind !== 'society' && a.kind !== 'gang').map((a) => `<option value="${esc(a.id)}"${S.acctFilter === a.id ? ' selected' : ''}>${esc(acctLabel(a))}</option>`).join('')}</select></label></div>
    <div class="row"><div class="stat"><div class="small faint">${MON[new Date().getMonth()]} in</div><div class="v num in">+ ${fmt(mIn)}</div></div><div class="stat"><div class="small faint">${MON[new Date().getMonth()]} out</div><div class="v num out">− ${fmt(mOut)}</div></div>
      <div class="stat"><div class="small faint">Fees this month</div><div class="v num">${fmt(fees)}</div></div><div class="stat"><div class="small faint">Showing</div><div class="v num">${tx.length} ${tx.length === 1 ? 'line' : 'lines'}</div></div></div>
    <section class="table"><div class="thead" style="${cols}"><span>When</span><span>Description</span><span>Category</span><span>Account</span><span style="text-align:right">Amount</span></div>
      ${tx.slice(0, 150).map((t) => { const dep = t.trans_type === 'deposit'; return `<div class="tr" style="${cols};cursor:pointer" data-a="txOpen" data-k="${txKey(t, t.acctName)}"><span class="s13 muted">${when(t.time)}</span><span class="grow"><span style="font-weight:500" class="ell">${esc(t.title)}</span><br><span class="small faint">${esc(t.message || '')}</span></span><span><span class="tag">${esc(CAT[catOf(t)] || 'Other')}</span></span><span class="s13 muted ell">${esc(t.acctName)}</span><span class="num ${dep ? 'in' : 'out'}" style="text-align:right;font-weight:600">${signed(t.amount, dep)}</span></div>`; }).join('') || '<div class="empty">Nothing here yet.</div>'}
    </section></div>`;
}

/* ---- pay stubs ---- */
function vStubs() {
  const st = D().stubs || { list: [] };
  if (!st.list.length) return '<div class="card faint">No pay stubs yet. Every paycheck, payroll run and bonus gets one here.</div>';
  const s = st.list[Math.min(S.stub, st.list.length - 1)];
  const label = { paycheck: 'Paycheck', payroll: 'Payroll run', bonus: 'Bonus' };
  const tag = { paycheck: 'Regular', payroll: 'Manual', bonus: 'Boss' };
  return `<div class="row" style="align-items:flex-start">
  <section style="width:380px;flex-shrink:0;display:flex;flex-direction:column;gap:10px">
    <div class="row" style="gap:12px"><div class="stat"><div class="small faint">Net this month</div><div class="v num" style="font-size:20px">${fmt(st.monthNet)}</div></div><div class="stat"><div class="small faint">Tax this month</div><div class="v num" style="font-size:20px">${fmt(st.monthTax)}</div></div></div>
    <div class="list" style="display:flex;flex-direction:column;gap:10px;max-height:640px;overflow:auto">${st.list.map((x, i) => `<button class="pick${i === S.stub ? ' on' : ''}" data-a="stub" data-v="${i}"><div class="grow"><div class="gap8" style="align-items:center"><b style="font-size:14px">${esc(label[x.kind] || 'Pay')}</b><span class="tag ember">${esc(tag[x.kind] || '')}</span></div><div class="small faint" style="margin-top:2px">${esc(x.job || '')} · ${when(x.time)}</div></div><div class="num" style="font-size:16px;font-weight:600">${fmt(x.net)}</div></button>`).join('')}</div>
  </section>
  <article class="paper"><div class="between" style="align-items:flex-start"><div><div class="k" style="color:#6B5B4E;letter-spacing:.12em">Earnings statement</div><h2 class="num" style="margin:6px 0 0;font-size:28px">${esc(s.job || 'Employer')}</h2><div class="s13" style="color:#5A6270">Paid from ${esc(s.paidFrom || '—')} · ${esc(D().bankName)}</div></div><div style="text-align:right"><div class="small" style="color:#5A6270">Stub no.</div><div class="num" style="font-size:18px;font-weight:600">#${s.id}</div></div></div>
    <div class="grid4"><div><div class="k">Employee</div><b style="display:block;margin-top:4px">${esc(s.name || (D().player || {}).name)}</b><div class="small" style="color:#5A6270">${esc((D().player || {}).cid || '')}</div></div>
      <div><div class="k">Rank</div><b style="display:block;margin-top:4px">${esc(s.grade || '—')}</b></div>
      <div><div class="k">Paid</div><b style="display:block;margin-top:4px">${when(s.time)}</b><div class="small" style="color:#5A6270">${esc(s.period || '')}</div></div>
      <div><div class="k">Issued by</div><b style="display:block;margin-top:4px">${esc(s.issuedBy || 'Automatic')}</b><div class="small" style="color:#5A6270">${esc(label[s.kind] || '')}</div></div></div>
    <div style="display:flex;flex-direction:column;gap:10px;font-size:15px"><div class="between"><span>${s.kind === 'payroll' && s.hours ? `Payroll · ${s.hours} h on duty` : label[s.kind] || 'Pay'}</span><span class="num">${fmt(s.gross)}</span></div>
      <div class="between" style="color:#8A3B12"><span>Income tax</span><span class="num">− ${fmt(s.tax)}</span></div>
      ${s.note ? `<div class="note">Note: ${esc(s.note)}</div>` : ''}
      <div class="between" style="align-items:baseline;padding-top:14px;border-top:2px solid #1B1F26"><b>Net pay to Personal checking</b><span class="num" style="font-size:30px;font-weight:700">${fmt(s.net)}</span></div></div>
    <div class="row" style="gap:16px;font-size:13px;color:#3F4652"><div>Year to date gross <b class="num">${fmt(st.yearGross)}</b></div><div>Year to date tax <b class="num">${fmt(st.yearTax)}</b></div>${s.hours ? `<div>Hours this period <b class="num">${s.hours} h</b></div>` : ''}</div>
    ${D().features.printStub ? `<div class="gap10"><button class="btn" data-a="printStub" data-v="${s.id}">Print as item</button></div>` : ''}
  </article></div>`;
}

/* ---- transfers ---- */
function vTransfers() {
  const d = D(), f = S.form;
  const from = accounts().filter((a) => a.canWithdraw);
  if (!f.from || !from.find((a) => a.id === f.from)) f.from = (from[0] || {}).id;
  const eco = d.economy || {};
  const recur = d.recurring || [];
  return `<div class="row" style="align-items:flex-start">
  <section class="card" style="flex:1;display:flex;flex-direction:column;gap:16px;padding:26px"><h2 style="font-size:18px">Send money</h2>
    <label class="field">From<select data-f="from">${from.map((a) => `<option value="${esc(a.id)}"${f.from === a.id ? ' selected' : ''}>${esc(acctLabel(a))} · ${fmt(a.balance)}${a.withdrawLeft != null ? ` (you can send ${fmt(a.withdrawLeft)} today)` : ''}</option>`).join('')}</select></label>
    <label class="field">To (server ID, citizen ID or account number)<input data-f="to" value="${esc(f.to || '')}" placeholder="e.g. 42, ABC12345 or BLZ-50112"></label>
    <div class="row" style="gap:12px"><label class="field" style="flex:1">Amount<input data-f="amount" class="num" type="number" min="1" value="${esc(f.amount || '')}" placeholder="0"></label>
      <label class="field" style="flex:2">Note (shows on both statements)<input data-f="note" maxlength="96" value="${esc(f.note || '')}"></label></div>
    ${d.features.recurring ? `<div class="between" style="padding:14px 16px;border-radius:12px;background:var(--card2)"><button class="toggle${f.repeat ? ' on' : ''}" data-a="toggleRepeat" aria-pressed="${!!f.repeat}" aria-label="Repeat this transfer"><span></span></button>
      <div class="grow"><div style="font-size:14px;font-weight:500">Repeat this transfer</div><div class="small faint">Rent, allowance, loan payments. Runs while you're offline.</div></div>
      ${f.repeat ? `<select class="inp" style="height:40px" data-f="every"><option value="day"${f.every === 'day' ? ' selected' : ''}>Every day</option><option value="week"${f.every !== 'day' ? ' selected' : ''}>Every week</option></select>` : ''}</div>` : ''}
    <div class="between"><span class="s13 faint" id="preview">${eco.transferRate > 0 ? `City transfer fee ${eco.transferRate}% to other people (max ${fmt(eco.transferCap)}). Your own accounts are free.` : 'No fee.'}</span><button class="btn pri" data-a="send" style="min-width:160px">Send</button></div>
  </section>
  ${d.features.recurring ? `<section class="card" style="width:420px;flex-shrink:0;display:flex;flex-direction:column;gap:12px"><h2>Repeating transfers</h2>
    ${recur.map((r) => `<div style="padding:14px 16px;border-radius:12px;background:var(--card2);display:flex;flex-direction:column;gap:10px"><div class="between"><b style="font-size:14px">${esc(r.toLabel || r.to)}</b><span class="num" style="font-weight:600">${fmt(r.amount)}</span></div>
      <div class="small faint">Every ${r.every} · ${r.paused ? 'paused' : 'next ' + when(r.nextRun)}${r.fails ? ` · ${r.fails} failed` : ''}${r.note ? ' · ' + esc(r.note) : ''}</div>
      <div class="gap8"><button class="btn sm" data-a="pauseRec" data-v="${r.id}" data-p="${r.paused ? 0 : 1}">${r.paused ? 'Resume' : 'Pause'}</button><button class="btn sm" data-a="editRec" data-v="${r.id}">Edit</button><button class="btn sm warn" data-a="delRec" data-v="${r.id}">Cancel</button></div></div>`).join('') || '<div class="faint s13">Turn on "Repeat this transfer" to set one up.</div>'}
  </section>` : ''}</div>`;
}

/* ---- bills ---- */
/* ---- bills ---- */
// Every bill row opens a detail sheet; rows are looked up by key here
const billIdx = {};
const initials = (t) => esc((t || '?').split(/\s+/).map((w) => w[0]).join('').slice(0, 2).toUpperCase());
function dueTag(x) {
  if (x.status === 'paid') return '<span class="tag ok">Paid</span>';
  if (x.status === 'cancelled') return '<span class="tag">Cancelled</span>';
  if (x.status === 'paying') return '<span class="tag blue">Paying…</span>';
  if (!x.due) return '<span class="tag">Open</span>';
  const left = x.due - Date.now() / 1000, days = Math.floor(Math.abs(left) / 86400);
  if (left < 0) return `<span class="tag bad">${days < 1 ? 'Overdue' : days + (days === 1 ? ' day' : ' days') + ' late'}</span>`;
  return `<span class="tag${days < 1 ? ' ember' : ''}">${days < 1 ? 'Due today' : 'Due ' + inDays(x.due)}</span>`;
}
function billRow(x, role, scope) {
  const key = `${scope}:${x.src || 'blaze'}:${x.id}`;
  billIdx[key] = { b: x, role, scope };
  const who = role === 'payer' ? x.from : x.to || 'Someone';
  const sub = [x.reason, `#${x.id}`, role !== 'payer' && x.issuer ? 'by ' + x.issuer : '', x.created ? when(x.created) : ''].filter(Boolean).map(esc).join(' · ');
  const action = x.status === 'open' && role === 'payer'
    ? `<button class="btn ${x.overdue ? 'pri' : ''}" style="min-width:88px" data-a="payBill" data-v="${x.id}" data-src="${esc(x.src || 'blaze')}" data-amt="${x.amount}" data-from="${esc(x.from)}">Pay</button>`
    : x.status === 'open' && role === 'manage' && x.src !== 'bs' ? `<button class="btn sm" style="min-width:88px" data-a="remindBill" data-v="${x.id}" data-scope="${scope}">Remind</button>` : '<div style="width:88px"></div>';
  return `<div class="trow" style="padding:12px;cursor:pointer" data-a="billOpen" data-k="${esc(key)}"><div class="ticon num" style="width:42px;height:42px;color:var(--emberSoft);font-weight:700">${initials(who)}</div>
    <div class="grow" style="min-width:0"><div style="font-size:15px;font-weight:600;white-space:nowrap;overflow:hidden;text-overflow:ellipsis">${esc(who)}${x.items && x.items.length > 1 ? ` <span class="small faint">· ${x.items.length} lines</span>` : ''}</div><div class="small faint" style="white-space:nowrap;overflow:hidden;text-overflow:ellipsis">${sub}</div></div>
    ${dueTag(x)}<div class="num" style="width:100px;text-align:right;font-size:16px;font-weight:600">${fmt(x.amount)}</div>${action}</div>`;
}
function billSearch(list) {
  const q = (S.bq || '').trim().toLowerCase();
  return q ? list.filter((x) => `${x.id} ${x.from} ${x.to} ${x.issuer} ${x.reason} ${x.note} ${(x.items || []).map((l) => l.label).join(' ')}`.toLowerCase().includes(q)) : list;
}
function bizView(z, scope) {
  const f = S.bizFilter || 'open';
  let list = z.bills || [];
  if (f === 'open') list = list.filter((x) => x.status === 'open');
  else if (f === 'overdue') list = list.filter((x) => x.overdue);
  else if (f === 'paid') list = list.filter((x) => x.status === 'paid');
  list = billSearch(list);
  const chips = [['open', 'Open'], ['overdue', 'Overdue'], ['paid', 'Paid'], ['all', 'All']].map(([k, l]) => `<button class="chip soft${f === k ? ' on' : ''}" data-a="bizFilter" data-v="${k}">${l}</button>`).join('');
  return `<div class="row"><div class="stat"><div class="small faint">Waiting to be paid</div><div class="v num">${fmt(z.openTotal)}</div><div class="small faint">${z.openCount} bill${z.openCount === 1 ? '' : 's'}</div></div>
      <div class="stat${z.overdueCount ? ' warn' : ''}"><div class="small ${z.overdueCount ? '' : 'faint'}" style="${z.overdueCount ? 'color:var(--emberSoft)' : ''}">Overdue</div><div class="v num">${fmt(z.overdueTotal)}</div><div class="small faint">${z.overdueCount} past due</div></div>
      <div class="stat"><div class="small faint">Paid this week</div><div class="v num in">${fmt(z.paidWeek)}</div><div class="small faint">${z.paidWeekCount} bill${z.paidWeekCount === 1 ? '' : 's'}</div></div></div>
    <div class="row" style="align-items:flex-start">
      <section class="card" style="flex:2.4;min-width:0;padding:12px"><div class="gap10" style="flex-wrap:wrap;margin:0 0 6px 4px">${chips}</div>${list.map((x) => billRow(x, 'manage', scope)).join('') || '<div class="empty">Nothing here.</div>'}</section>
      <section class="card" style="flex:1;min-width:0"><h2 style="margin-bottom:4px">Who billed what</h2><div class="small faint" style="margin-bottom:10px">Last 30 days</div>
        ${(z.staff || []).map((p) => `<div class="between" style="padding:10px 0;border-bottom:1px solid var(--row);gap:10px"><div style="min-width:0"><div style="font-weight:600;font-size:14px">${esc(p.name)}</div><div class="small faint">${p.count} bill${p.count === 1 ? '' : 's'} · ${fmt(p.paid)} paid</div></div><div class="num" style="font-weight:600">${fmt(p.total)}</div></div>`).join('') || '<div class="faint s13">No bills in the last 30 days.</div>'}</section></div>`;
}
function vBills() {
  const b = D().bills || { open: [], paid: [], sent: [], business: [] };
  const biz = b.business || [];
  const tabs = [['pay', `To pay${b.open.length ? ' · ' + b.open.length : ''}`], ['paid', 'Paid'], ['sent', 'Sent']].concat(biz.map((z) => ['biz:' + z.job, z.label]));
  if (!tabs.some((t) => t[0] === S.billTab)) S.billTab = 'pay';
  const t = S.billTab;
  const head = `<div class="gap10" style="align-items:center;flex-wrap:wrap">${tabs.map(([k, l]) => `<button class="chip${t === k ? ' on' : ''}" data-a="billTab" data-v="${esc(k)}">${k.startsWith('biz:') ? ico('fund', 14, 2) + ' ' : ''}${esc(l)}</button>`).join('')}
    <div class="grow"></div><label class="search" style="width:260px">${ico('search', 16, 2)}<input id="bq" placeholder="Search bills" value="${esc(S.bq || '')}" aria-label="Search bills"></label></div>`;
  let body = '';
  if (t === 'pay') {
    const open = b.open.reduce((a, x) => a + x.amount, 0);
    const late = b.open.filter((x) => x.overdue);
    const paidMonth = b.paid.filter((x) => x.paid && new Date(x.paid * 1000).getMonth() === new Date().getMonth()).reduce((a, x) => a + x.amount, 0);
    const own = b.open.filter((x) => x.src !== 'bs');
    body = `<div class="row"><div class="stat"><div class="small faint">To pay</div><div class="v num">${fmt(open)}</div><div class="small faint">${b.open.length} bill${b.open.length === 1 ? '' : 's'}</div></div>
        <div class="stat${late.length ? ' warn' : ''}"><div class="small ${late.length ? '' : 'faint'}" style="${late.length ? 'color:var(--emberSoft)' : ''}">Overdue</div><div class="v num">${late.length}</div><div class="small faint">${fmt(late.reduce((a, x) => a + x.amount, 0))}</div></div>
        <div class="stat"><div class="small faint">Paid this month</div><div class="v num">${fmt(paidMonth)}</div></div>
        ${own.length > 1 ? `<div style="display:flex;align-items:center"><button class="btn pri" data-a="payAllBills" data-amt="${own.reduce((a, x) => a + x.amount, 0)}" data-n="${own.length}">Pay all · ${fmt(own.reduce((a, x) => a + x.amount, 0))}</button></div>` : ''}</div>
      <section class="card" style="padding:8px 12px">${billSearch(b.open).map((x) => billRow(x, 'payer', 'me')).join('') || '<div class="empty">No open bills. You are all paid up.</div>'}</section>`;
  } else if (t === 'paid') {
    body = `<section class="card" style="padding:8px 12px">${billSearch(b.paid).map((x) => billRow(x, 'payer', 'me')).join('') || '<div class="empty">No paid bills yet.</div>'}</section>`;
  } else if (t === 'sent') {
    const sent = b.sent || [];
    const waiting = sent.filter((x) => x.status === 'open');
    body = `<div class="row"><div class="stat"><div class="small faint">Waiting on</div><div class="v num">${fmt(waiting.reduce((a, x) => a + x.amount, 0))}</div><div class="small faint">${waiting.length} open</div></div>
        <div class="stat"><div class="small faint">Collected</div><div class="v num in">${fmt(sent.filter((x) => x.status === 'paid').reduce((a, x) => a + x.amount, 0))}</div><div class="small faint">of your last ${sent.length}</div></div></div>
      <section class="card" style="padding:8px 12px">${billSearch(sent).map((x) => billRow(x, 'manage', 'me')).join('') || '<div class="empty">You haven\'t sent any bills.</div>'}</section>`;
  } else {
    const z = biz.find((x) => 'biz:' + x.job === t);
    body = z ? bizView(z, 'me') : '';
  }
  return `<div class="stack" style="gap:16px">${head}${body}
    <div class="s13 faint">Click a bill to see its lines and dates. Paying here pays the business's account and shows on your statement.${b.canSend ? ` Send a bill to someone near you with <b>/${esc(b.command || 'bill')}</b>.` : ''}</div></div>`;
}

function billDetail(key) {
  const it = billIdx[key];
  if (!it) return;
  const x = it.b, role = it.role;
  const lines = (x.items && x.items.length ? x.items : [{ label: x.reason || 'Bill', qty: 1, price: x.amount }])
    .map((l) => `<div class="between" style="padding:9px 0;border-bottom:1px solid var(--row);gap:12px;font-size:14px"><span>${esc(l.label)}${l.qty > 1 ? ` <span class="faint">×${l.qty} · ${fmt(l.price)} each</span>` : ''}</span><span class="num">${fmt(l.qty * l.price)}</span></div>`).join('');
  const facts = [
    ['From', x.from], ['To', x.to], ['Sent by', x.issuer], ['Sent', x.created && when(x.created)],
    ['Due', x.due && (new Date(x.due * 1000).toLocaleDateString('en-US', { month: 'short', day: 'numeric' }) + (x.overdue ? ' · overdue' : ''))],
    ['Paid', x.status === 'paid' && x.paid && when(x.paid)], ['Cancelled by', x.status === 'cancelled' && x.closedBy], ['Last reminder', x.reminded && when(x.reminded)],
  ].filter((f) => f[1]).map(([k, v]) => `<div class="between s13" style="padding:4px 0"><span class="faint">${k}</span><span>${esc(v)}</span></div>`).join('');
  const btns = [];
  if (x.status === 'open' && role === 'payer') btns.push(`<button class="btn pri" data-a="payBill" data-v="${x.id}" data-src="${esc(x.src || 'blaze')}" data-amt="${x.amount}" data-from="${esc(x.from)}">Pay ${fmt(x.amount)}</button>`);
  if (x.status === 'open' && role === 'manage' && x.src !== 'bs') {
    btns.push(`<button class="btn warn" data-a="cancelBill" data-v="${x.id}" data-scope="${it.scope}">Cancel bill</button>`);
    btns.push(`<button class="btn pri" data-a="remindBill" data-v="${x.id}" data-scope="${it.scope}">Send a reminder</button>`);
  }
  modalEl.innerHTML = `<div class="modalbg" data-m="bg"><div class="modal fade" style="width:480px"><div class="between"><h2>Bill #${x.id}</h2>${dueTag(x)}</div>
    <div class="num" style="font-size:30px;font-weight:700">${fmt(x.amount)}</div>
    <div>${lines}<div class="between" style="padding:10px 0 0;font-weight:700"><span>Total</span><span class="num">${fmt(x.amount)}</span></div></div>
    ${x.note ? `<div class="card s13" style="padding:12px;background:var(--card2)">${esc(x.note)}</div>` : ''}
    <div>${facts}</div>${x.imported ? '<div class="small faint">Moved over from bs_billing.</div>' : ''}
    <div class="gap10" style="justify-content:flex-end;flex-wrap:wrap"><button class="btn" data-m="cancel">Close</button>${btns.join('')}</div></div></div>`;
  const box = modalEl.querySelector('.modal');
  modalEl.querySelector('[data-m=bg]').onclick = (e) => { if (e.target.dataset.m === 'bg') modalEl.innerHTML = ''; };
  box.onclick = (e) => {
    if (e.target.closest('[data-m=cancel]')) { modalEl.innerHTML = ''; return; }
    const el = e.target.closest('[data-a]');
    if (!el) return;
    modalEl.innerHTML = '';
    H[el.dataset.a](el);
  };
}

/* ---- savings ---- */
function vSavings() {
  const d = D(), sv = savingsAcc(), cfg = d.savings || {};
  if (!sv) return `<div class="card" style="display:flex;flex-direction:column;gap:12px;max-width:640px"><h2>Savings</h2><div class="muted">A savings account pays ${cfg.rate || 0}% interest every week on up to ${fmt(cfg.maxBalance)}.</div>
    ${d.features.canCreate ? '<div><button class="btn pri" data-a="createAcct" data-v="savings">Open a savings account</button></div>' : '<div class="faint s13">Open one at a bank branch that opens accounts (Pacific Standard or Blaine County Savings).</div>'}</div>`;
  const pct = sv.goal ? Math.min(100, (sv.balance / sv.goal) * 100) : 0;
  const ints = (sv.transactions || []).filter((t) => catOf(t) === 'interest').slice(0, 8);
  return `<div class="stack"><div class="row">
    <section class="hero green" style="flex:2;gap:14px"><div class="s13" style="color:#9FD9C0">${esc(sv.name)} · ${esc(sv.number)}</div><div class="num big">${fmt(sv.balance)}</div>
      <div class="gap10" style="font-size:14px;color:#C6E8DA;gap:24px"><span>${cfg.rate}% interest every week</span><span>Next payout ${inDays(sv.nextInterest)} · ~ ${fmt(sv.interestEstimate)}</span></div>
      <div class="gap10"><button class="btn pri" data-a="toSavings">Add money</button><button class="btn" data-a="fromSavings">Move to checking</button></div></section>
    <section class="card" style="flex:1;display:flex;flex-direction:column;gap:12px"><div class="between"><h2>${sv.goal ? 'Goal · ' + esc(sv.goalLabel || 'Savings') : 'Savings goal'}</h2>${sv.role === 'owner' ? '<button class="btn sm" data-a="setGoal">' + (sv.goal ? 'Edit' : 'Set a goal') + '</button>' : ''}</div>
      ${sv.goal ? `<div class="num" style="font-size:26px;font-weight:600">${fmt(sv.balance)} <span class="faint" style="font-size:15px">of ${fmt(sv.goal)}</span></div><div class="bar green"><i style="width:${pct}%"></i></div><div class="s13 muted">${pct >= 100 ? 'Goal reached.' : fmt(sv.goal - sv.balance) + ' to go'}</div>` : '<div class="s13 faint">Set a target and watch it fill up.</div>'}</section></div>
    <section class="card"><h2 style="margin-bottom:8px">Interest history</h2>${ints.map((t) => `<div class="between" style="padding:12px 0;border-bottom:1px solid var(--row);font-size:14px"><span class="muted">${when(t.time)}</span><span>${esc(t.message)}</span><span class="num in" style="font-weight:600">+ ${fmt(t.amount)}</span></div>`).join('') || '<div class="faint s13">The first payout comes a week after opening.</div>'}
    <div class="small faint" style="margin-top:12px">Interest is paid on up to ${fmt(cfg.maxBalance)}, at most ${fmt(cfg.maxInterest)} a week.</div></section></div>`;
}

/* ---- cards ---- */
function vCards() {
  const d = D(), cards = d.cards || [];
  const order = `<button class="btn" style="min-height:48px" data-a="orderCard">${cards.some((c) => c.kind === 'personal' && c.holderIsMe) ? 'Order a replacement card' : 'Order a debit card'} · ${fmt(d.cardFee)}</button>`;
  if (!cards.length) return `<div class="card" style="display:flex;flex-direction:column;gap:12px;max-width:640px"><h2>Cards</h2><div class="muted">A debit card is an item you carry. ATMs need it and its PIN. Your first card for each account is free.</div><div>${order}</div></div>`;
  const c = cards[Math.min(S.card, cards.length - 1)];
  const off = c.state !== 'active';
  const stateTag = { active: ['Active', 'ok'], frozen: ['Frozen', ''], lost: ['Reported lost', 'bad'], locked: ['Locked · wrong PINs', 'bad'], expired: ['Expired', ''], cancelled: ['Cancelled', ''] }[c.state] || [c.state, ''];
  const meta = c.kind === 'dept'
    ? [['Card ID', c.id], ['Charges to', c.accountName], ['Issued to', c.holder], ['Issued by', c.issuedBy || '—'], ['Purpose', c.purpose || 'General'], ['Expires', c.expires ? dateOnly(c.expires) : 'When you leave']]
    : [['Card ID', c.id], ['Linked account', c.accountName], ['Holder', c.holder], ['Issued', dateOnly(c.created)], ['PIN', c.hasPin ? `Set · ${c.wrongPins} wrong ${c.wrongPins === 1 ? 'try' : 'tries'}` : 'Not set'], ['Expires', c.expires ? dateOnly(c.expires) : 'Never']];
  const allowed = Object.keys(c.allowed || {}).filter((k) => c.allowed[k]).map((k) => (d.categories || {})[k] || k);
  return `<div class="row" style="align-items:flex-start">
  <section style="width:420px;flex-shrink:0;display:flex;flex-direction:column;gap:14px">${cards.map((x, i) => `<button class="bcard ${x.state !== 'active' ? 'off' : x.kind}${i === S.card ? ' on' : ''}" data-a="card" data-v="${i}" aria-label="Show card ${esc(x.last4)}">
    <div class="between"><span class="num" style="font-size:16px;font-weight:700">${esc(x.kind === 'dept' ? x.accountName : (d.bankName + ' Debit'))}</span><span class="tag ${x.kind === 'dept' ? 'blue' : 'ember'}" style="font-weight:700">${x.state !== 'active' ? esc(x.state.toUpperCase()) : x.kind === 'dept' ? 'DEPT ISSUE' : 'PERSONAL'}</span></div>
    <div class="chipx"></div><div class="num no">•••• •••• •••• ${esc(x.last4)}</div><div class="between small" style="opacity:.85"><span>${esc((x.holder || '').toUpperCase())}</span><span>${x.expires ? esc(new Date(x.expires * 1000).toLocaleDateString('en-US', { month: '2-digit', year: '2-digit' })) : ''}</span></div></button>`).join('')}
    ${d.atm ? '' : order}</section>
  <section class="grow" style="display:flex;flex-direction:column;gap:16px">
    <div class="card"><div class="between"><h2 style="font-size:18px">${c.kind === 'dept' ? esc(c.accountName) + ' department card' : 'Debit card'} ·· ${esc(c.last4)}</h2><span class="tag ${stateTag[1]}">${esc(stateTag[0])}</span></div>
      <div class="s13 faint" style="margin-top:4px">Stored on the card item${c.carried ? ' · in your pockets' : ' · not on you'}</div>
      <div class="meta">${meta.map((m) => `<div><span class="label" style="font-size:11px">${esc(m[0])}</span><b class="num">${esc(m[1])}</b></div>`).join('')}</div></div>
    ${c.kind === 'dept' ? `<div class="card" style="display:flex;flex-direction:column;gap:12px"><div class="between"><h2>Spending limit this week</h2><span class="num s13 muted">${fmt(c.spent)} of ${fmt(c.limit)}</span></div>
      <div class="bar"><i style="width:${c.limit ? Math.min(100, (c.spent / c.limit) * 100) : 0}%"></i></div><div class="s13 muted">Works at: ${esc(allowed.join(', ') || 'nothing yet')}. No cash or transfers.</div>
      <div class="s13 faint">Charges go to the ${esc(c.accountName)} account with your name. Only your boss can change the limit or cancel the card.</div></div>` : ''}
    ${c.canManage && c.state !== 'cancelled' ? `<div class="card" style="display:flex;flex-direction:column;gap:12px"><h2>Card controls</h2><div class="gap10">
      <button class="btn" data-a="freeze" data-v="${esc(c.id)}" data-p="${c.state === 'frozen' || c.state === 'lost' ? 0 : 1}">${c.state === 'frozen' || c.state === 'lost' ? 'Unfreeze card' : 'Freeze card'}</button>
      ${c.kind === 'personal' ? `<button class="btn" data-a="setPin" data-v="${esc(c.id)}">${c.state === 'locked' ? 'Unlock + new PIN' : 'Change PIN'}</button>` : ''}
      ${c.state !== 'lost' ? `<button class="btn" data-a="lost" data-v="${esc(c.id)}">Report lost or stolen</button>` : ''}
      ${c.kind === 'personal' ? `<button class="btn" data-a="atmLimit" data-v="${esc(c.id)}">Daily ATM limit: ${fmt(c.limit)}</button>` : ''}</div>
      <div class="s13 faint">A stolen card only works with its PIN. ${c.maxWrong} wrong PINs lock it until you set a new one here.</div></div>` : ''}
    <div class="card"><h2 style="margin-bottom:6px">Card activity</h2>${(c.activity || []).map((t) => `<div class="between" style="padding:11px 0;border-bottom:1px solid var(--row);font-size:14px"><span class="muted" style="width:130px">${when(t.time)}</span><span class="grow">${esc(t.what || '')}</span><span class="num" style="font-weight:600">− ${fmt(t.amount)}</span></div>`).join('') || '<div class="faint s13">Not used yet.</div>'}</div>
  </section></div>`;
}

/* ---- accounts ---- */
function vAccounts() {
  const d = D(), list = accounts();
  if (!S.acct || !accById(S.acct)) S.acct = (list.find((a) => a.kind === 'shared') || list[0]).id;
  const a = accById(S.acct);
  const m = S.members[a.id];
  if (a.kind !== 'personal' && a.kind !== 'society' && !m) { S.members[a.id] = { loading: true }; act('getMembers', { account: a.id }).then((r) => { if (r && r.extra) { S.members[a.id] = r.extra; render(); } }); }
  const boss = (d.bossOf || []).find((b) => b.job === a.id);
  return `<div class="row" style="align-items:flex-start">
  <section style="width:420px;flex-shrink:0;display:flex;flex-direction:column;gap:10px">${list.map((x) => `<button class="pick${x.id === a.id ? ' on' : ''}" data-a="selAcct2" data-v="${esc(x.id)}"><div class="grow"><div style="font-size:15px;font-weight:600">${esc(acctLabel(x))}</div><div class="small faint">${esc(x.number)} · ${esc(kindLabel(x))}${x.role === 'boss' ? ' · you are boss' : x.role === 'owner' && x.kind !== 'personal' ? ' · yours' : ''}${x.members > 1 ? ` · ${x.members} members` : ''}</div></div><div class="num" style="font-size:16px;font-weight:600">${fmt(x.balance)}</div></button>`).join('')}
    ${d.features.canCreate ? '<button class="btn pri" style="min-height:48px" data-a="createAcct" data-v="shared">Open a shared account</button>' + (d.features.savings && !savingsAcc() ? '<button class="btn" style="min-height:48px" data-a="createAcct" data-v="savings">Open a savings account</button>' : '') : '<div class="small faint" style="padding:4px">Shared and savings accounts are opened at Pacific Standard or Blaine County Savings.</div>'}</section>
  <section class="card grow" style="display:flex;flex-direction:column;gap:16px;padding:24px">
    <div class="between"><div><h2 style="font-size:18px">${esc(acctLabel(a))}</h2><div class="s13 faint">${esc(a.number)} · ${esc(kindLabel(a))}</div></div>
      <div class="gap8">${a.role === 'owner' && a.kind !== 'personal' ? `<button class="btn" data-a="rename" data-v="${esc(a.id)}">Rename</button><button class="btn warn" data-a="closeAcct" data-v="${esc(a.id)}">Close account</button>` : ''}</div></div>
    ${a.kind === 'personal' ? '<div class="muted s13">Your personal checking account. Paychecks land here; your citizen ID is its account number.</div>' : ''}
    ${a.kind === 'society' ? `<div class="warnbox">${a.role === 'boss' ? 'You run this account. Payroll, department cards and who can withdraw are in the society screen.' : `Your rank can ${a.canDeposit ? 'deposit' : 'only view'}${a.canWithdraw ? ` and withdraw ${a.withdrawLeft != null ? fmt(a.withdrawLeft) + ' more today' : ''}` : ''}.`}</div>${boss ? `<div><button class="btn pri" data-a="society" data-v="${esc(a.id)}">Open the society screen</button></div>` : ''}` : ''}
    ${a.kind !== 'personal' && a.kind !== 'society' ? membersBlock(a, m) : ''}
  </section></div>`;
}

function membersBlock(a, m) {
  if (!m || m.loading) return '<div class="faint s13">Loading members…</div>';
  const can = m.canManage;
  const cols = 'grid-template-columns:minmax(0,1fr) 90px 90px 70px';
  return `<div class="between"><h3>Members and what they can do</h3>${can ? `<button class="btn sm" data-a="addMember" data-v="${esc(a.id)}">Add by server ID</button>` : ''}</div>
    <div class="thead" style="${cols};padding:0 4px;border:0"><span>Member</span><span>Deposit</span><span>Withdraw</span><span></span></div>
    ${(m.members || []).map((x) => `<div class="tr" style="${cols};padding:10px 4px"><span><b>${esc(x.name)}</b> <span class="small faint">${x.owner ? 'Owner' : 'Member'}</span></span>
      ${x.owner || !can ? `<span class="${x.deposit ? 'in' : 'out'}">${x.deposit ? 'Yes' : 'No'}</span><span class="${x.withdraw ? 'in' : 'out'}">${x.withdraw ? 'Yes' : 'No'}</span><span></span>`
      : `<span><button class="toggle${x.deposit ? ' on' : ''}" data-a="perm" data-acc="${esc(a.id)}" data-cid="${esc(x.cid)}" data-k="deposit" aria-label="Deposit"><span></span></button></span><span><button class="toggle${x.withdraw ? ' on' : ''}" data-a="perm" data-acc="${esc(a.id)}" data-cid="${esc(x.cid)}" data-k="withdraw" aria-label="Withdraw"><span></span></button></span>
      <button class="btn sm warn" data-a="removeMember" data-acc="${esc(a.id)}" data-cid="${esc(x.cid)}" data-n="${esc(x.name)}">Remove</button>`}</div>`).join('')}`;
}

/* ---- city (government) ---- */
function cityNav() { return sidebarShell('Government', navBtn('city', 'City books', 'city', true)); }
function renderCity() {
  const c = S.city;
  if (!c) { post('city').then((r) => { S.city = r || { denied: true }; render(); }); return '<div class="faint">Loading the city books…</div>'; }
  if (c.denied) return '<div class="card faint">Only the mayor\'s office can see the city books.</div>';
  const maxTax = Math.max(1, ...c.taxes.map((t) => t.total));
  const cols = 'grid-template-columns:minmax(0,1fr) 130px 120px 120px 120px 130px';
  return `<div class="stack">
    <div class="row"><section class="hero" style="flex:2;gap:10px"><div class="s13" style="color:#D9B9A4">${esc(c.cityLabel)} · read only</div><div class="num big">${fmt(c.cityBalance)}</div>
      <div class="gap10" style="gap:24px;font-size:14px"><span class="in">+ ${fmt(c.cityIn)} in this week</span><span class="out">− ${fmt(c.cityOut)} out this week</span></div></section>
      <section class="card" style="flex:1;display:flex;flex-direction:column;gap:10px"><h2>Tax rates</h2>${c.rates ? Object.entries(c.rates).map(([k, v]) => `<div class="between s13"><span class="muted">${esc(k[0].toUpperCase() + k.slice(1))}</span><span class="num">${v}%</span></div>`).join('') : '<div class="faint s13">Blaze Economy is not running.</div>'}</section></div>
    <div class="row"><section class="card" style="flex:1"><h2 style="margin-bottom:12px">Tax collected · last 7 days</h2>${c.taxes.map((t) => `<div style="margin-bottom:12px"><div class="between s13"><span>${esc(t.kind[0].toUpperCase() + t.kind.slice(1))}</span><span class="num">${fmt(t.total)}</span></div><div class="bar" style="height:8px;margin-top:6px"><i style="width:${(t.total / maxTax) * 100}%"></i></div></div>`).join('') || '<div class="faint s13">No tax collected this week.</div>'}</section>
      <section class="card" style="flex:1"><h2 style="margin-bottom:6px">City account history</h2>${c.recent.slice(0, 8).map((t) => `<div class="between" style="padding:9px 0;border-bottom:1px solid var(--row);font-size:13px"><span class="faint" style="width:110px">${when(t.time)}</span><span class="grow ell">${esc(t.message || t.title)}</span><span class="num ${t.type === 'deposit' ? 'in' : 'out'}">${signed(t.amount, t.type === 'deposit')}</span></div>`).join('') || '<div class="faint s13">Nothing yet.</div>'}</section></div>
    <section class="table"><div class="thead" style="${cols}"><span>Department</span><span>Balance</span><span>In · 7 days</span><span>Out · 7 days</span><span>Payroll</span><span>Dept cards</span></div>
      ${c.departments.map((x) => `<div class="tr" style="${cols}"><span><b>${esc(x.label)}</b><br><span class="small faint">${x.staff} online · ${x.stubs} pay stubs this week</span></span><span class="num" style="font-weight:600">${fmt(x.balance)}</span><span class="num in">+ ${fmt(x.weekIn)}</span><span class="num out">− ${fmt(x.weekOut)}</span><span class="num">${fmt(x.payroll)}</span><span class="num">${fmt(x.cardSpend)} <span class="small faint">· ${x.cards} cards</span></span></div>`).join('')}
    </section><div class="s13 faint">Read only. Department money is managed by each department's boss.</div></div>`;
}

/* ---- society (bosses) ---- */
function socNav() {
  const s = S.soc;
  const items = [['funds', 'Society funds', 'fund'], ['transactions', 'Transactions', 'list'], s.payrollOn && ['payroll', 'Payroll', 'pay'], s.cardsOn && ['cards', 'Department cards', 'card'], s.billsOn && ['bills', 'Bills', 'bill']].filter(Boolean)
    .map((x) => navBtn(x[0], x[1], x[2], S.socTab === x[0], 0, 'socTab')).join('');
  const back = S.fromSociety ? `<button class="nav" data-a="backToBank">${ico('back')}<span>Back to the bank</span></button>` : '';
  const foot = `<div class="cashbox"><div class="label">Balance</div><div class="num" style="font-size:24px;font-weight:600">${fmt(s.balance)}</div>${s.balance < s.lowWarn ? `<div class="small out">Below ${fmt(s.lowWarn)}</div>` : ''}</div>`;
  return sidebarShell(s.label, items + back, foot);
}

function renderSociety() {
  const s = S.soc;
  if (S.socTab === 'payroll') return vPayroll(s);
  if (S.socTab === 'cards') return vDeptCards(s);
  if (S.socTab === 'transactions') return vSocTx(s);
  if (S.socTab === 'bills') return `<div class="stack" style="gap:16px">${s.bills ? bizView(s.bills, 'soc') : ''}<div class="s13 faint">Click a bill to see its lines. Bills your staff send for ${esc(s.label)} pay into this account.</div></div>`;
  const cols = 'grid-template-columns:minmax(130px,1fr) 44px 60px 96px 60px;gap:10px';
  return `<div class="stack" style="gap:16px">
    <div class="row"><div class="stat"><div class="small faint">In this week</div><div class="v num in">+ ${fmt(s.weekIn)}</div></div><div class="stat"><div class="small faint">Out this week</div><div class="v num out">− ${fmt(s.weekOut)}</div></div>
      <div class="stat${s.balance < s.lowWarn ? ' warn' : ''}"><div class="small faint">Weeks left at this pace</div><div class="v num">${s.runwayWeeks != null ? s.runwayWeeks : 'Growing'}</div></div>
      <div style="display:flex;flex-direction:column;gap:8px;justify-content:center"><button class="btn pri" data-a="deposit" data-v="${esc(s.job)}">Deposit</button><button class="btn" data-a="withdraw" data-v="${esc(s.job)}">Withdraw</button></div></div>
    ${s.collectOn ? `<section class="card between" style="gap:20px;padding:18px 24px"><div class="grow"><h2 style="margin-bottom:4px">Paychecks</h2>
      <div class="small faint">${s.paycheckMode === 'collect' ? 'Automatic paychecks wait at any bank branch until staff collect them, as cash or into checking.' : 'Automatic paychecks go straight into staff bank accounts.'} Payroll runs and bonuses always go to the bank.${s.paycheckWaiting && s.paycheckWaiting.total > 0 ? ` <span class="in">${fmt(s.paycheckWaiting.total)} waiting for ${s.paycheckWaiting.people} ${s.paycheckWaiting.people === 1 ? 'person' : 'people'}.</span>` : ''}</div></div>
      <div class="gap10" style="flex-shrink:0"><button class="chip soft${s.paycheckMode !== 'collect' ? ' on' : ''}" data-a="payCollect" data-v="deposit">Direct deposit</button><button class="chip soft${s.paycheckMode === 'collect' ? ' on' : ''}" data-a="payCollect" data-v="collect">Collect at the bank</button></div></section>` : ''}
    <div class="row" style="align-items:flex-start">
      <section class="card" style="flex:1.25;min-width:0"><h2 style="margin-bottom:6px">Who can touch the money</h2><div class="small faint" style="margin-bottom:10px">Withdraw per day: 0 = no, -1 = no limit. Boss grades always have full access.</div>
        <div class="thead" style="${cols};padding:0 0 8px;border:0"><span>Rank</span><span>View</span><span>Deposit</span><span>Withdraw/day</span><span></span></div>
        ${s.grades.map((g) => `<div class="tr" style="${cols};padding:9px 0">${g.isboss ? `<span>${esc(g.name)} <span class="small faint">boss</span></span><span class="in">Yes</span><span class="in">Yes</span><span class="num">No limit</span><span></span>`
          : `<span>${esc(g.name)}</span><span><input type="checkbox" data-g="${g.level}" data-k="view"${g.view ? ' checked' : ''} aria-label="View" style="width:20px;height:20px"></span><span><input type="checkbox" data-g="${g.level}" data-k="deposit"${g.deposit ? ' checked' : ''} aria-label="Deposit" style="width:20px;height:20px"></span>
            <span><input class="inp num" style="height:36px;width:100%;min-width:0" type="number" min="-1" data-g="${g.level}" data-k="withdrawDaily" value="${g.withdrawDaily}" aria-label="Withdraw per day"></span><button class="btn sm" data-a="saveGrade" data-v="${g.level}">Save</button>`}</div>`).join('')}</section>
      <section class="card" style="flex:1"><h2 style="margin-bottom:6px">History · who did what</h2>${s.history.slice(0, 14).map((h) => `<div class="between" style="padding:9px 0;border-bottom:1px solid var(--row);font-size:13px"><span class="faint" style="width:100px;flex-shrink:0">${when(h.time)}</span><span class="grow ell">${esc(h.title)}${h.message && h.message !== h.title ? ' · ' + esc(h.message) : ''}</span><span class="num ${h.type === 'deposit' ? 'in' : 'out'}" style="font-weight:600">${signed(h.amount, h.type === 'deposit')}</span></div>`).join('') || '<div class="faint s13">Nothing yet.</div>'}</section>
    </div></div>`;
}

/* society account: every transaction, with filters and search */
function vSocTx(s) {
  const all = (s.history || []).map((h) => ({ ...h, trans_type: h.type }));
  const kinds = [['all', 'All'], ['in', 'Money in'], ['out', 'Money out'], ['payroll', 'Payroll'], ['bonus', 'Bonuses'], ['card', 'Dept cards'], ['cash', 'Cash'], ['transfer', 'Transfers']];
  const q = (S.sq || '').trim().toLowerCase();
  const f = S.sfilter || 'all';
  let tx = all;
  if (f === 'in') tx = tx.filter((t) => t.type === 'deposit');
  else if (f === 'out') tx = tx.filter((t) => t.type !== 'deposit');
  else if (f === 'payroll') tx = tx.filter((t) => ['payroll', 'paycheck'].includes(catOf(t)));
  else if (f !== 'all') tx = tx.filter((t) => catOf(t) === f);
  if (q) tx = tx.filter((t) => `${t.title} ${t.message} ${t.issuer} ${t.receiver}`.toLowerCase().includes(q));
  const sum = (list, dep) => list.filter((t) => (t.type === 'deposit') === dep).reduce((a, t) => a + t.amount, 0);
  const cols = 'grid-template-columns:120px minmax(0,1fr) 110px 150px 120px';
  return `<div class="stack" style="gap:16px">
    <div class="gap10" style="align-items:center;flex-wrap:wrap">${kinds.map(([k, l]) => `<button class="chip${f === k ? ' on' : ''}" data-a="sfilter" data-v="${k}">${l}</button>`).join('')}
      <div class="grow"></div><label class="search" style="width:280px">${ico('search', 16, 2)}<input id="sq" placeholder="Search people, notes" value="${esc(S.sq || '')}" aria-label="Search society transactions"></label></div>
    <div class="row"><div class="stat"><div class="small faint">In (shown)</div><div class="v num in">+ ${fmt(sum(tx, true))}</div></div><div class="stat"><div class="small faint">Out (shown)</div><div class="v num out">− ${fmt(sum(tx, false))}</div></div>
      <div class="stat"><div class="small faint">Balance</div><div class="v num">${fmt(s.balance)}</div></div><div class="stat"><div class="small faint">Showing</div><div class="v num">${tx.length} of ${all.length}</div></div></div>
    <section class="table"><div class="thead" style="${cols}"><span>When</span><span>Description</span><span>Category</span><span>By / to</span><span style="text-align:right">Amount</span></div>
      ${tx.map((t) => { const dep = t.type === 'deposit'; const who = t.by || (dep ? t.issuer : t.receiver); return `<div class="tr" style="${cols};cursor:pointer" data-a="txOpen" data-k="${txKey(t, s.label)}"><span class="s13 muted">${when(t.time)}</span><span style="min-width:0"><span class="ell" style="display:block;font-weight:500">${esc(t.title)}</span><span class="small faint ell" style="display:block">${esc(t.message || '')}</span></span><span><span class="tag">${esc(CAT[catOf(t)] || 'Other')}</span></span><span class="s13 muted ell">${esc(who || '')}</span><span class="num ${dep ? 'in' : 'out'}" style="text-align:right;font-weight:600">${signed(t.amount, dep)}</span></div>`; }).join('') || '<div class="empty">No transactions match.</div>'}
    </section><div class="s13 faint">The last ${all.length} transactions on the ${esc(s.label)} account.</div></div>`;
}

function payLine(s, m) {
  const p = S.payroll;
  if (!(m.cid in p)) p[m.cid] = { on: true, amount: Math.round((m.hours || 0) * (m.rate || 0)) };
  return p[m.cid];
}

function vPayroll(s) {
  const modes = [['all', 'Everyone'], ['one', 'Pay one person'], ['bonus', 'Bonus']];
  const rate = s.incomeRate || 0;
  const chips = `<div class="gap10" style="align-items:center">${modes.map((m) => `<button class="chip soft${S.payMode === m[0] ? ' on' : ''}" data-a="payMode" data-v="${m[0]}">${m[1]}</button>`).join('')}<div class="grow"></div><span class="s13 faint">Hours since ${when(s.payrollSince)}${rate ? ` · income tax ${rate}%` : ''}</span></div>`;
  const staff = s.staff.filter((m) => !m.isMe);
  if (S.payMode !== 'all') {
    const bonus = S.payMode === 'bonus';
    return `<div class="stack" style="gap:16px">${chips}<section class="card" style="max-width:640px;display:flex;flex-direction:column;gap:14px"><h2>${bonus ? 'Give a bonus' : 'Pay one person'}</h2>
      <label class="field">Employee<select data-f="payCid">${staff.map((m) => `<option value="${esc(m.cid)}"${S.form.payCid === m.cid ? ' selected' : ''}>${esc(m.name)} · ${esc(m.gradeLabel)}${m.online ? '' : ' (offline)'}</option>`).join('')}</select></label>
      <label class="field">Amount (max ${fmt(bonus ? s.maxBonus : s.maxPay)})<input data-f="payAmount" type="number" min="1" class="num" value="${esc(S.form.payAmount || '')}"></label>
      <label class="field">Note on the pay stub<input data-f="payNote" maxlength="120" value="${esc(S.form.payNote || '')}" placeholder="${bonus ? 'Great work on the Paleto call' : 'Overtime for the weekend'}"></label>
      <div class="between"><span class="s13 faint">${rate ? `They get the amount minus ${rate}% income tax.` : ''} They get a pay stub, even offline.</span><button class="btn pri" data-a="payOne">${bonus ? 'Pay bonus' : 'Pay'}</button></div></section></div>`;
  }
  let gross = 0, n = 0;
  const cols = 'grid-template-columns:40px minmax(0,1fr) 140px 80px 90px 120px 110px';
  const rows = s.staff.map((m) => {
    const l = payLine(s, m);
    if (l.on && !m.isMe && l.amount > 0) { gross += l.amount; n++; }
    return `<div class="tr" style="${cols};padding:11px 16px;opacity:${l.on && !m.isMe ? 1 : .45}">
      <button class="toggle${l.on && !m.isMe ? ' on' : ''}" style="width:24px;height:24px;border-radius:6px;padding:0;justify-content:center;align-items:center" data-a="payToggle" data-v="${esc(m.cid)}" aria-label="Include ${esc(m.name)}"${m.isMe ? ' disabled' : ''}>${l.on && !m.isMe ? ico('check', 14, 3) : ''}</button>
      <span><b>${esc(m.name)}</b> <span class="small faint">${m.isMe ? 'you' : m.online ? (m.onduty ? 'on duty' : 'online') : 'offline'}</span></span><span class="muted">${esc(m.gradeLabel)}</span><span class="num">${(m.hours || 0).toFixed(1)} h</span><span class="num muted">${fmt(m.rate)}/h</span>
      <input class="inp num" style="height:36px" type="number" min="0" data-pay="${esc(m.cid)}" value="${l.amount}" aria-label="Pay for ${esc(m.name)}"${m.isMe ? ' disabled' : ''}><span class="num" style="text-align:right;font-weight:600">${fmt(l.amount * (1 - rate / 100))}</span></div>`;
  }).join('');
  return `<div class="stack" style="gap:14px">${chips}
    <section class="table"><div class="thead" style="${cols};padding:12px 16px"><span></span><span>Employee</span><span>Rank</span><span>Hours</span><span>Rate</span><span>Pay</span><span style="text-align:right">Net (est.)</span></div>${rows || '<div class="empty">Nobody in this job yet.</div>'}</section>
    <div class="row" style="gap:16px;align-items:stretch"><section class="card" style="flex:1;display:flex;flex-direction:column;gap:10px"><label class="field">Note on every pay stub (optional)<input data-f="runNote" maxlength="120" value="${esc(S.form.runNote || '')}"></label>
      <div class="small faint">Pay starts at hours on duty × the rank's hourly rate; change any amount. Offline staff are paid too and see the stub next login. You can't pay yourself here.</div></section>
      <section class="hero" style="width:360px;flex-shrink:0;padding:16px 18px;gap:8px"><div class="between s13"><span style="color:#D9B9A4">${n} people · gross</span><span class="num" id="pg">${fmt(gross)}</span></div>
        <div class="between s13"><span style="color:#D9B9A4">Income tax</span><span class="num out" id="pt">− ${fmt(gross * rate / 100)}</span></div><div class="between s13"><span style="color:#D9B9A4">Balance after</span><span class="num" id="pa">${fmt(s.balance - gross)}</span></div>
        <button class="btn pri" data-a="runPayroll"${n ? '' : ' disabled'}>Pay ${n} ${n === 1 ? 'person' : 'people'}</button></section></div></div>`;
}

function vDeptCards(s) {
  const cols = 'grid-template-columns:minmax(140px,1.3fr) minmax(90px,1fr) 130px 86px 84px;gap:10px';
  const online = s.staff.filter((m) => m.online);
  const allowed = S.form.allowed || (S.form.allowed = { fuel: true });
  const tagFor = (st) => ({ active: 'ok', frozen: '', lost: 'bad', cancelled: '' }[st] || '');
  return `<div class="row" style="align-items:flex-start;gap:16px">
    <section class="table grow" style="min-width:0"><div class="thead" style="${cols};padding:12px 16px"><span>Holder · card</span><span>Purpose</span><span>Spent this week</span><span>Status</span><span></span></div>
      ${s.cards.map((c) => { const pct = c.limit ? Math.min(100, (c.spent / c.limit) * 100) : 0; return `<div class="tr" style="${cols};padding:12px 16px"><span><b>${esc(c.holder)}</b><br><span class="small faint num">${esc(c.id)} · by ${esc(c.issuedBy || '?')}</span></span><span class="s13 muted">${esc(c.purpose || Object.keys(c.allowed).map((k) => (s.categories || {})[k] || k).join(', '))}</span>
        <span><span class="num s13">${fmt(c.spent)} / ${fmt(c.limit)}</span><span class="bar" style="height:6px;margin-top:6px;display:block"><i style="width:${pct}%;${pct > 90 ? 'background:var(--emberSoft)' : ''}"></i></span></span>
        <span><span class="tag ${tagFor(c.status)}">${esc(c.status[0].toUpperCase() + c.status.slice(1))}</span></span>${c.status !== 'cancelled' ? `<button class="btn sm" data-a="manageCard" data-v="${esc(c.id)}">Manage</button>` : '<span></span>'}</div>`; }).join('') || '<div class="empty">No department cards yet.</div>'}</section>
    <section class="card" style="width:340px;flex-shrink:0;display:flex;flex-direction:column;gap:12px"><h2>Issue a department card</h2>
      <label class="field">Employee (online)<select data-f="cardCid">${online.map((m) => `<option value="${esc(m.cid)}"${S.form.cardCid === m.cid ? ' selected' : ''}>${esc(m.name)} · ${esc(m.gradeLabel)}</option>`).join('') || '<option value="">Nobody online</option>'}</select></label>
      <div class="row" style="gap:10px"><label class="field" style="flex:1">Limit / week<input data-f="cardLimit" type="number" min="1" class="num" value="${esc(S.form.cardLimit || s.defaultCardLimit)}"></label>
        <label class="field" style="flex:1">Purpose<input data-f="cardPurpose" maxlength="60" value="${esc(S.form.cardPurpose || '')}" placeholder="Fuel + supplies"></label></div>
      <div class="s13 muted">Works at</div><div class="gap8">${Object.entries(s.categories).map(([k, v]) => `<button class="chip soft${allowed[k] ? ' on' : ''}" aria-pressed="${!!allowed[k]}" data-a="cardCat" data-v="${k}">${esc(v)}</button>`).join('')}</div>
      <div class="small faint">The card is an item. Its card ID, holder, department, limit and who issued it go on the item; every charge is checked against them. It stops working if they leave the job.</div>
      <button class="btn pri" data-a="issueCard"${online.length ? '' : ' disabled'}>Issue card · hand to employee</button></section></div>`;
}

/* ---------- ATM ---------- */
function renderAtmCards() {
  const a = S.atm || { cards: [] };
  const screen = S.atmCard
    ? `<div style="flex:1;display:flex;flex-direction:column;gap:16px;align-items:center;justify-content:center"><div class="s13 muted">${esc(S.atmCard.name)} · ${esc(S.atmCard.account)}</div><h1 style="margin:0;font-size:26px">Enter your PIN</h1>
        <div class="dots">${[0, 1, 2, 3].map((i) => `<i class="${i < S.pin.length ? 'f' : ''}"></i>`).join('')}</div><div class="s13 ${S.atmMsg ? 'out' : 'faint'}">${esc(S.atmMsg || 'Wrong PINs lock the card until its owner unlocks it')}</div>
        <button class="opt" style="text-align:center;min-width:200px" data-a="atmEject">Take card</button></div>`
    : `<h1 style="margin:0;font-size:26px">Insert a card</h1><div class="s13 muted">Cards in your pockets. Each one opens its own account with its PIN.</div>
        ${a.cards.map((c) => `<button class="opt" data-a="atmInsert" data-v="${esc(c.id)}" style="display:flex;align-items:center;gap:16px"${c.blocked ? ' aria-describedby="b' + esc(c.id) + '"' : ''}><span style="width:64px;height:42px;border-radius:8px;background:${c.kind === 'dept' ? '#0F1A24' : '#1C130D'};border:1px solid var(--line2);flex-shrink:0"></span>
          <span class="grow"><span style="display:block">${esc(c.name)}</span><span class="small faint" style="display:block;font-weight:400">${esc(c.holder)} · ${esc(c.account)}</span></span><span class="small ${c.blocked ? 'out' : 'in'}" id="b${esc(c.id)}">${esc(c.blocked ? (c.kind === 'dept' ? 'No cash' : 'Blocked') : 'Ready')}</span></button>`).join('') || '<div class="card faint">You have no bank card. Order one at a bank branch.</div>'}`;
  root.innerHTML = atmShell(screen, S.atmCard ? `Read ${S.atmCard.name} · PIN required` : 'Waiting for a card');
}

function atmShell(screen, reader) {
  const keys = ['1', '2', '3', '4', '5', '6', '7', '8', '9', 'C', '0', 'OK'];
  return `<div class="atm fade"><div class="screen"><div class="between"><div class="num" style="font-size:18px;font-weight:700">${esc(D().bankName || 'Blaze Banking')} ATM</div><button class="iconbtn" data-a="close" aria-label="Close">${ico('close', 18, 2)}</button></div>${screen}</div>
    <div class="pad"><div class="card" style="padding:18px;border-radius:18px"><div class="label">Card reader</div><div style="font-size:14px;margin-top:6px">${esc(reader)}</div></div>
      <div class="keys">${keys.map((k) => `<button class="key num" data-a="key" data-v="${k}" aria-label="${k === 'C' ? 'Clear' : k === 'OK' ? 'Confirm' : 'Digit ' + k}" style="color:${k === 'C' ? 'var(--emberSoft)' : k === 'OK' ? 'var(--in)' : 'var(--text)'}">${k}</button>`).join('')}</div>
      <div class="small faint" style="padding:0 4px">Type with your keyboard or the keypad.</div></div></div>`;
}

function renderAtm() {
  const acc = accounts()[0] || {};
  const eco = D().economy || {};
  const card = acc.card;
  const quick = [100, 250, 500, 1000];
  const screen = `<div class="hero" style="padding:18px 20px;gap:4px"><div class="s13" style="color:#D9B9A4">${esc(acctLabel(acc))}${card ? ' · card ·· ' + esc(card.last4) : ''}</div><div class="num" style="font-size:36px;font-weight:600">${fmt(acc.balance)}</div>
      ${card ? `<div class="small" style="color:#D9B9A4">${fmt(card.left)} of today's ${fmt(card.limit)} ATM limit left${eco.atmFee ? ` · fee ${fmt(eco.atmFee)}` : ''}</div>` : eco.atmFee ? `<div class="small" style="color:#D9B9A4">Fee ${fmt(eco.atmFee)} per withdrawal</div>` : ''}</div>
    <div class="label">Fast cash</div><div style="display:grid;grid-template-columns:repeat(4,minmax(0,1fr));gap:12px">${quick.map((q) => `<button class="opt num" style="text-align:center" data-a="atmCash" data-v="${q}"${card && q > card.left ? ' disabled' : ''}>${fmt(q)}</button>`).join('')}</div>
    <div style="display:grid;grid-template-columns:repeat(2,minmax(0,1fr));gap:12px"><button class="opt" data-a="withdraw" data-v="${esc(acc.id)}">Other amount</button><button class="opt" data-a="deposit" data-v="${esc(acc.id)}">Deposit cash</button>
      <button class="opt" data-a="close">${card ? 'Take card' : 'Done'}</button><div class="card" style="display:flex;align-items:center;font-size:13px;color:var(--faint)">Cash on hand ${fmt((D().player || {}).cash)}</div></div>`;
  root.innerHTML = atmShell(screen, card ? `Card ${card.id} · PIN OK` : 'Signed in');
}

async function atmKey(k) {
  if (S.view !== 'atmCards' || !S.atmCard) return;
  if (k === 'C') { S.pin = ''; S.atmMsg = ''; return render(); }
  if (k === 'OK') return;
  if (S.pin.length >= 4) return;
  S.pin += k;
  render();
  if (S.pin.length === 4) {
    const res = await post('atmPin', { id: S.atmCard.id, pin: S.pin });
    S.pin = '';
    if (res && res.ok) { S.data = res.data; S.view = 'atm'; S.atmMsg = ''; }
    else { S.atmMsg = (res && res.msg) || 'Wrong PIN.'; if (res && res.locked) { S.atmCard = null; S.atm = await post('atmCards'); } }
    render();
  }
}

/* ---------- events ---------- */
const amountModal = (title, onOk, extra = []) => modal({ title, fields: [{ name: 'amount', label: 'Amount', type: 'number', mode: 'numeric' }, ...extra], onSubmit: (v) => onOk(v) });

const H = {
  close,
  tab: (el) => { S.tab = el.dataset.v; S.city = el.dataset.v === 'city' ? null : S.city; render(); },
  filter: (el) => { S.filter = el.dataset.v; render(); },
  selAcct: (el) => { S.acct = el.dataset.v; render(); },
  selAcct2: (el) => { S.acct = el.dataset.v; render(); },
  stub: (el) => { S.stub = +el.dataset.v; render(); },
  card: (el) => { S.card = +el.dataset.v; render(); },
  deposit: (el) => { const id = el.dataset.v || (personal() || {}).id; amountModal('Deposit cash', (v) => act('deposit', { account: id, amount: v.amount, note: v.note }), [{ name: 'note', label: 'Note (optional)', max: 96 }]); },
  withdraw: (el) => { const id = el.dataset.v || (personal() || {}).id; amountModal('Withdraw cash', (v) => act('withdraw', { account: id, amount: v.amount, note: v.note }), [{ name: 'note', label: 'Note (optional)', max: 96 }]); },
  toSavings: () => { const sv = savingsAcc(); if (!sv) return; amountModal('Move to savings', (v) => act('transfer', { from: personal().id, to: sv.id, amount: v.amount, note: 'To savings' })); },
  fromSavings: () => { const sv = savingsAcc(); if (!sv) return; amountModal('Move to checking', (v) => act('transfer', { from: sv.id, to: personal().id, amount: v.amount, note: 'From savings' })); },
  setGoal: () => { const sv = savingsAcc(); modal({ title: 'Savings goal', text: 'Leave the amount at 0 to remove the goal.', fields: [{ name: 'label', label: 'What for', value: sv.goalLabel || '', max: 60 }, { name: 'goal', label: 'Target amount', type: 'number', value: sv.goal || '' }], confirm: 'Save', onSubmit: (v) => act('setGoal', { account: sv.id, goal: v.goal, label: v.label }) }); },
  toggleRepeat: () => { S.form.repeat = !S.form.repeat; render(); },
  send: () => {
    const f = S.form;
    if (!f.to || !(+f.amount > 0)) return toast('Fill in who and how much.', false);
    const go = () => (f.repeat ? act('addRecurring', { from: f.from, to: f.to, amount: f.amount, every: f.every || 'week', note: f.note, startNow: true }) : act('transfer', { from: f.from, to: f.to, amount: f.amount, note: f.note }))
      .then((r) => { if (r && r.ok) { S.form.to = ''; S.form.amount = ''; S.form.note = ''; S.form.repeat = false; render(); } });
    post('action', { name: 'previewTransfer', data: { to: f.to, amount: f.amount } }).then((r) => {
      if (!r || !r.ok) return toast((r && r.msg) || 'Nobody found with that ID.', false);
      const x = r.extra;
      modal({ title: `Send ${fmt(f.amount)}${f.repeat ? ` every ${f.every || 'week'}` : ''}`, text: `To ${x.label}${x.fee > 0 ? ` · ${fmt(x.fee)} city transfer fee` : ''}${f.note ? ` · "${f.note}"` : ''}`, confirm: 'Send', onSubmit: go });
    });
  },
  pauseRec: (el) => act('pauseRecurring', { id: +el.dataset.v, paused: el.dataset.p === '1' }),
  delRec: (el) => modal({ title: 'Cancel this repeating transfer?', confirm: 'Cancel it', danger: true, onSubmit: () => act('deleteRecurring', { id: +el.dataset.v }) }),
  editRec: (el) => { const r = (D().recurring || []).find((x) => x.id === +el.dataset.v); modal({ title: 'Edit repeating transfer', fields: [{ name: 'amount', label: 'Amount', type: 'number', value: r.amount }, { name: 'every', label: 'How often', type: 'select', value: r.every, options: [{ value: 'day', label: 'Every day' }, { value: 'week', label: 'Every week' }] }], confirm: 'Save', onSubmit: (v) => act('editRecurring', { id: r.id, amount: v.amount, every: v.every }) }); },
  payBill: (el) => modal({ title: `Pay ${fmt(+el.dataset.amt)}?`, text: `Bill #${el.dataset.v} from ${el.dataset.from}, from your bank account.`, confirm: 'Pay', onSubmit: () => act('payBill', { id: +el.dataset.v, src: el.dataset.src }) }),
  cancelBill: (el) => modal({ title: `Cancel bill #${el.dataset.v}?`, text: 'They will no longer be able to pay it.', confirm: 'Cancel bill', danger: true,
    onSubmit: () => (el.dataset.scope === 'soc' ? socAct('cancelBill', { id: +el.dataset.v }) : act('cancelBill', { id: +el.dataset.v })) }),
  remindBill: (el) => (el.dataset.scope === 'soc' ? socAct('remindBill', { id: +el.dataset.v }) : act('remindBill', { id: +el.dataset.v })),
  payAllBills: (el) => modal({ title: `Pay all ${el.dataset.n} bills?`, text: `${fmt(+el.dataset.amt)} from your bank account, oldest first. It stops if your bank runs out.`, confirm: 'Pay all', onSubmit: () => act('payAllBills', {}) }),
  billTab: (el) => { S.billTab = el.dataset.v; S.bizFilter = 'open'; render(); },
  bizFilter: (el) => { S.bizFilter = el.dataset.v; render(); },
  billOpen: (el) => billDetail(el.dataset.k),
  txOpen: (el) => txDetail(el.dataset.k),
  printStub: (el) => act('printStub', { id: +el.dataset.v }),
  orderCard: () => {
    const opts = accounts().filter((a) => a.kind === 'personal' || ((a.kind === 'shared' || a.kind === 'savings') && (a.role === 'owner' || a.role === 'member'))).map((a) => ({ value: a.id, label: acctLabel(a) }));
    modal({ title: 'Order a debit card', text: `The card goes in your pockets. ${D().cardFee ? `Costs ${fmt(D().cardFee)} unless it's your first card for the account. ` : ''}A replacement cancels the old card.`, fields: [{ name: 'account', label: 'Account', type: 'select', options: opts, value: opts[0] && opts[0].value }, { name: 'pin', label: 'Choose a 4-digit PIN', type: 'password', max: 4, mode: 'numeric' }], confirm: 'Order card', onSubmit: (v) => act('orderCard', v) });
  },
  freeze: (el) => act('freezeCard', { id: el.dataset.v, frozen: el.dataset.p === '1' }),
  lost: (el) => modal({ title: 'Report this card lost or stolen?', text: 'It stops working at once. Order a replacement at a branch.', confirm: 'Report', danger: true, onSubmit: () => act('reportLost', { id: el.dataset.v }) }),
  setPin: (el) => modal({ title: 'New PIN', fields: [{ name: 'pin', label: '4-digit PIN', type: 'password', max: 4, mode: 'numeric' }], confirm: 'Save PIN', onSubmit: (v) => act('setPin', { id: el.dataset.v, pin: v.pin }) }),
  atmLimit: (el) => modal({ title: 'Daily ATM limit', fields: [{ name: 'limit', label: 'Most cash per day', type: 'number' }], confirm: 'Save', onSubmit: (v) => act('setAtmLimit', { id: el.dataset.v, limit: v.limit }) }),
  createAcct: (el) => modal({ title: el.dataset.v === 'savings' ? 'Open a savings account' : 'Open a shared account', fields: [{ name: 'name', label: 'Name', max: 40, value: el.dataset.v === 'savings' ? 'Savings' : '' }], confirm: 'Open', onSubmit: (v) => act('createAccount', { kind: el.dataset.v, name: v.name }) }),
  rename: (el) => modal({ title: 'Rename account', fields: [{ name: 'name', label: 'Name', max: 40 }], confirm: 'Save', onSubmit: (v) => act('renameAccount', { account: el.dataset.v, name: v.name }) }),
  closeAcct: (el) => modal({ title: 'Close this account?', text: 'What is left moves to your checking. Cards for it stop working.', confirm: 'Close account', danger: true, onSubmit: () => act('closeAccount', { account: el.dataset.v }).then(() => { S.acct = null; render(); }) }),
  addMember: (el) => modal({ title: 'Add a member', fields: [{ name: 'target', label: 'Server ID or citizen ID' }, { name: 'withdraw', label: 'Can withdraw', type: 'check' }], confirm: 'Add', onSubmit: (v) => act('addMember', { account: el.dataset.v, target: v.target, withdraw: v.withdraw }).then(() => { delete S.members[el.dataset.v]; render(); }) }),
  removeMember: (el) => modal({ title: `Remove ${el.dataset.n}?`, confirm: 'Remove', danger: true, onSubmit: () => act('removeMember', { account: el.dataset.acc, cid: el.dataset.cid }).then(() => { delete S.members[el.dataset.acc]; render(); }) }),
  perm: (el) => { const m = S.members[el.dataset.acc].members.find((x) => x.cid === el.dataset.cid); m[el.dataset.k] = !m[el.dataset.k]; act('setMemberPerms', { account: el.dataset.acc, cid: m.cid, deposit: m.deposit, withdraw: m.withdraw }); },
  society: async (el) => { const d = await post('society', { job: el.dataset.v }); if (!d) return toast('Only bosses can open this.', false); S.soc = d; S.view = 'society'; S.socTab = 'funds'; S.fromSociety = true; S.payroll = {}; render(); },
  backToBank: () => { S.view = 'bank'; render(); },
  socTab: (el) => { S.socTab = el.dataset.v; render(); },
  sfilter: (el) => { S.sfilter = el.dataset.v; render(); },
  payMode: (el) => { S.payMode = el.dataset.v; render(); },
  payCollect: (el) => { if (el.dataset.v !== S.soc.paycheckMode) socAct('paycheckMode', { mode: el.dataset.v }); },
  collectPay: (el) => act('collectPay', { to: el.dataset.v }),
  payToggle: (el) => { const l = S.payroll[el.dataset.v]; l.on = !l.on; render(); },
  saveGrade: (el) => { const g = el.dataset.v; const q = (k) => root.querySelector(`[data-g="${g}"][data-k="${k}"]`); socAct('setAccess', { grade: +g, view: q('view').checked, deposit: q('deposit').checked, withdrawDaily: +q('withdrawDaily').value }); },
  runPayroll: () => {
    const lines = S.soc.staff.filter((m) => !m.isMe && S.payroll[m.cid] && S.payroll[m.cid].on && S.payroll[m.cid].amount > 0).map((m) => ({ cid: m.cid, amount: S.payroll[m.cid].amount, hours: m.hours }));
    const total = lines.reduce((s, l) => s + l.amount, 0);
    modal({ title: `Pay ${lines.length} ${lines.length === 1 ? 'person' : 'people'} ${fmt(total)}?`, text: `From ${S.soc.label}. Everyone gets a pay stub.`, confirm: 'Run payroll', onSubmit: () => socAct('payroll', { lines, note: S.form.runNote, since: S.soc.payrollSince }).then((r) => { if (r && r.ok) S.payroll = {}; render(); }) });
  },
  payOne: () => {
    const cid = S.form.payCid || (S.soc.staff.find((m) => !m.isMe) || {}).cid;
    const amount = +S.form.payAmount;
    if (!cid || !(amount > 0)) return toast('Pick someone and an amount.', false);
    const m = S.soc.staff.find((x) => x.cid === cid);
    const bonus = S.payMode === 'bonus';
    modal({ title: `${bonus ? 'Bonus' : 'Pay'} ${fmt(amount)} to ${m.name}?`, confirm: bonus ? 'Pay bonus' : 'Pay', onSubmit: () => (bonus ? socAct('bonus', { cid, amount, note: S.form.payNote }) : socAct('payroll', { lines: [{ cid, amount }], note: S.form.payNote })).then((r) => { if (r && r.ok) { S.form.payAmount = ''; S.form.payNote = ''; render(); } }) });
  },
  cardCat: (el) => { const a = S.form.allowed; a[el.dataset.v] = !a[el.dataset.v]; render(); },
  issueCard: () => {
    const cid = S.form.cardCid || (S.soc.staff.find((m) => m.online) || {}).cid;
    socAct('issueCard', { cid, weekLimit: +(S.form.cardLimit || S.soc.defaultCardLimit), purpose: S.form.cardPurpose, allowed: S.form.allowed });
  },
  manageCard: (el) => {
    const c = S.soc.cards.find((x) => x.id === el.dataset.v);
    modal({ title: `Card ${c.id} · ${c.holder}`, fields: [{ name: 'weekLimit', label: 'Weekly limit', type: 'number', value: c.limit },
      ...Object.entries(S.soc.categories).map(([k, v]) => ({ name: 'cat_' + k, label: 'Works at: ' + v, type: 'check', value: !!c.allowed[k] })),
      { name: 'frozen', label: 'Frozen', type: 'check', value: c.status === 'frozen' }, { name: 'cancel', label: 'Cancel this card for good', type: 'check' }], confirm: 'Save',
      onSubmit: (v) => {
        if (v.cancel) return socAct('cancelCard', { id: c.id });
        const allowed = {};
        Object.keys(S.soc.categories).forEach((k) => { if (v['cat_' + k]) allowed[k] = true; });
        socAct('updateCard', { id: c.id, weekLimit: +v.weekLimit, allowed, frozen: v.frozen, unlock: true });
      } });
  },
  atmInsert: (el) => { const c = S.atm.cards.find((x) => x.id === el.dataset.v); if (c.blocked) return toast(c.blocked, false); S.atmCard = c; S.pin = ''; S.atmMsg = ''; render(); },
  atmEject: () => { S.atmCard = null; S.pin = ''; render(); },
  key: (el) => atmKey(el.dataset.v),
  atmCash: (el) => act('withdraw', { account: accounts()[0].id, amount: +el.dataset.v }),
};

root.addEventListener('click', (e) => {
  const el = e.target.closest('[data-a]');
  if (!el || el.disabled) return;
  const fn = H[el.dataset.a];
  if (fn) fn(el);
});

root.addEventListener('input', (e) => {
  const el = e.target;
  if (el.id === 'q') { S.q = el.value; if (S.tab !== 'activity') { S.tab = 'activity'; render(); const q = document.getElementById('q'); q.focus(); q.setSelectionRange(q.value.length, q.value.length); } else { rerenderKeepFocus('q'); } return; }
  if (el.id === 'sq') { S.sq = el.value; rerenderKeepFocus('sq'); return; }
  if (el.id === 'bq') { S.bq = el.value; rerenderKeepFocus('bq'); return; }
  if (el.dataset.f) { S.form[el.dataset.f] = el.value; return; }
  if (el.dataset.pay) {
    S.payroll[el.dataset.pay].amount = Math.max(0, Math.floor(+el.value || 0));
    // update totals without a full re-render (keeps typing smooth)
    const rate = S.soc.incomeRate || 0;
    let gross = 0;
    S.soc.staff.forEach((m) => { const l = S.payroll[m.cid]; if (l && l.on && !m.isMe) gross += l.amount; });
    const set = (id, v) => { const x = document.getElementById(id); if (x) x.textContent = v; };
    set('pg', fmt(gross)); set('pt', '− ' + fmt(gross * rate / 100)); set('pa', fmt(S.soc.balance - gross));
  }
});

root.addEventListener('change', (e) => {
  const el = e.target;
  if (el.dataset.aChange === 'acctFilter') { S.acctFilter = el.value; render(); }
  if (el.dataset.f && el.tagName === 'SELECT') { S.form[el.dataset.f] = el.value; }
});

function rerenderKeepFocus(id) {
  const el = document.getElementById(id);
  const pos = el ? el.selectionStart : 0;
  render();
  const n = document.getElementById(id);
  if (n) { n.focus(); n.setSelectionRange(pos, pos); }
}

document.addEventListener('keydown', (e) => {
  if (!S.view) return;
  if (e.key === 'Escape') { if (modalEl.innerHTML) modalEl.innerHTML = ''; else close(); return; }
  if (S.view === 'atmCards' && S.atmCard && !modalEl.innerHTML) {
    if (/^\d$/.test(e.key)) atmKey(e.key);
    else if (e.key === 'Backspace') { S.pin = S.pin.slice(0, -1); render(); }
  }
});

window.addEventListener('message', (e) => {
  const m = e.data || {};
  if (m.action === 'locale') { S.currency = (m.data && m.data.currency) || 'USD'; return; }
  S.form = {}; S.members = {}; S.city = null; S.payroll = {}; S.q = ''; S.sq = ''; S.sfilter = 'all'; S.filter = 'all'; S.acctFilter = 'all'; S.fromSociety = false; S.acct = null;
  if (m.action === 'open') { S.data = m.data; S.view = m.data && m.data.atm ? 'atm' : 'bank'; S.tab = 'overview'; }
  else if (m.action === 'openAtm') { S.atm = m.data; S.atmCard = null; S.pin = ''; S.atmMsg = ''; S.view = 'atmCards'; S.data = S.data || { bankName: 'Blaze Banking' }; }
  else if (m.action === 'openSociety') { S.soc = m.data; S.view = 'society'; S.socTab = (m.data && m.data.openTab) || 'funds'; S.data = S.data || { bankName: 'Blaze Banking' }; }
  else if (m.action === 'openCity') { S.city = m.data; S.view = 'cityOnly'; S.data = S.data || { bankName: 'Blaze Banking' }; }
  else return;
  render();
});

/* ---------- browser preview (outside the game) ---------- */
const Mock = {
  post(name, body) {
    const now = Math.floor(Date.now() / 1000), h = 3600, d = 86400;
    if (name === 'close') return { ok: true };
    if (name === 'city') return { cityLabel: 'City of Los Santos', cityBalance: 1284500, cityIn: 96210, cityOut: 74000, economyOn: true, rates: { income: 7, sales: 6, transfer: 1, business: 10 },
      taxes: [{ kind: 'income', total: 41200 }, { kind: 'sales', total: 30110 }, { kind: 'business', total: 14900 }, { kind: 'transfer', total: 2100 }],
      recent: [{ title: 'City', message: 'Budget · ambulance', amount: 28000, type: 'withdraw', time: now - 5 * h }, { title: 'City', message: 'income tax', amount: 144, type: 'deposit', time: now - h }],
      departments: [{ job: 'police', label: 'LSPD', balance: 412300, weekIn: 52000, weekOut: 38100, payroll: 21400, stubs: 61, cards: 9, cardSpend: 4320, staff: 7 }, { job: 'ambulance', label: 'Los Santos EMS', balance: 286940, weekIn: 48210, weekOut: 31604, payroll: 18200, stubs: 48, cards: 5, cardSpend: 1840, staff: 4 }] };
    if (name === 'society') return Mock.soc();
    if (name === 'societyAction') return { ok: true, msg: 'Done (preview).', society: Mock.soc() };
    if (name === 'atmPin') return { ok: true, data: { ...Mock.data(), atm: true, accounts: [{ ...Mock.data().accounts[0], card: { id: 'BLZ-C-4821', last4: '4821', limit: 5000, left: 4700 } }] } };
    if (name === 'atmCards') return Mock.atm();
    if (name === 'action') {
      if (body.name === 'previewTransfer') return { ok: true, extra: { label: 'Mara Quinn', fee: Math.min(5000, Math.round((+body.data.amount || 0) * 0.01)) } };
      if (body.name === 'getMembers') return { ok: true, extra: { canManage: true, members: [{ cid: 'ABC12345', name: 'Alex Rivera', owner: true, deposit: true, withdraw: true }, { cid: 'QRS55555', name: 'Mara Quinn', deposit: true, withdraw: false }] } };
      return { ok: true, msg: 'Done (preview).', data: Mock.data() };
    }
    return null;
  },
  data() {
    const now = Math.floor(Date.now() / 1000), h = 3600, d = 86400;
    const tx = (title, message, amount, type, ago, category) => ({ title, message, amount, trans_type: type, time: now - ago, category, issuer: '', receiver: '' });
    return {
      bankName: 'Blaze Banking', currency: 'USD', branch: 'Fleeca · Legion Square',
      player: { cid: 'ABC12345', name: 'Alex Rivera', job: 'Los Santos EMS', grade: 'Captain', cash: 1284 },
      features: { cards: true, stubs: true, savings: true, recurring: true, bills: true, printStub: true, canCreate: true, collect: true },
      heldPay: { count: 3, total: 3168, oldest: now - 26 * 60 },
      economy: { on: true, transferRate: 1, transferCap: 5000, incomeRate: 12, cardFee: 150, atmFee: 2 }, cardFee: 150,
      categories: { fuel: 'Fuel', pharmacy: 'Pharmacy', hardware: 'Hardware', food: 'Food', mechanic: 'Mechanic', any: 'Anything legal' },
      savings: { rate: 1.5, maxBalance: 250000, maxInterest: 5000 }, government: true, bossOf: [{ job: 'ambulance', label: 'Los Santos EMS' }],
      accounts: [
        { id: 'ABC12345', number: 'ABC12345', name: 'Alex Rivera', kind: 'personal', role: 'owner', balance: 18452, canDeposit: true, canWithdraw: true, transactions: [
          tx('Paycheck', 'Los Santos EMS · stub #2291 · $144 tax', 1056, 'deposit', 2 * h, 'paycheck'), tx('24/7 Supermarket', 'Card ·· 4821', 64, 'withdraw', 3 * h, 'card'),
          tx('Transfer · Alex Rivera → Mara Quinn', 'Dinner + gas', 250, 'withdraw', d + 2 * h, 'transfer'), tx('Transfer fee', '1% city transfer fee', 3, 'withdraw', d + 2 * h, 'fee'),
          tx('Bonus', 'Los Santos EMS · stub #2290', 440, 'deposit', d + 5 * h, 'bonus'), tx('Repeating · Alex Rivera → Apartment 4B', 'Rent', 600, 'withdraw', 2 * d, 'transfer'),
          tx('ATM withdrawal', 'ATM · Legion Square', 300, 'withdraw', 3 * d, 'cash'), tx('Paycheck', 'Los Santos EMS · stub #2271', 1056, 'deposit', 5 * d, 'paycheck')] },
        { id: 'BLZ-48211', number: 'BLZ-48211', name: 'House fund', kind: 'savings', role: 'owner', balance: 42310, canDeposit: true, canWithdraw: true, goal: 60000, goalLabel: 'House down payment', nextInterest: now + 3 * d, interestEstimate: 634, members: 1,
          transactions: [tx('Interest', 'Weekly interest · 1.5%', 623, 'deposit', 4 * d, 'interest'), tx('Interest', 'Weekly interest · 1.5%', 590, 'deposit', 11 * d, 'interest')] },
        { id: 'BLZ-50112', number: 'BLZ-50112', name: 'Apartment 4B', kind: 'shared', role: 'owner', balance: 3120, canDeposit: true, canWithdraw: true, members: 2, transactions: [] },
        { id: 'ambulance', number: 'ambulance', name: 'Los Santos EMS', kind: 'society', role: 'boss', balance: 286940, canDeposit: true, canWithdraw: true, transactions: [tx('Dept card ·· 0917', 'Ron fuel · Alex Rivera', 92, 'withdraw', 2 * d, 'card')] }],
      stubs: { monthNet: 14872, monthTax: 2028, yearGross: 61800, yearTax: 7416, list: [
        { id: 2291, kind: 'paycheck', job: 'Los Santos EMS', grade: 'Captain', gross: 1200, tax: 144, net: 1056, paidFrom: 'ambulance', issuedBy: 'Automatic', period: 'Every 10 min on duty', time: now - 2 * h },
        { id: 2290, kind: 'bonus', job: 'Los Santos EMS', grade: 'Captain', gross: 500, tax: 60, net: 440, paidFrom: 'ambulance', issuedBy: 'Dr. A. Reyes', note: 'Great work on the Paleto pileup.', time: now - d - 5 * h },
        { id: 2284, kind: 'payroll', job: 'Los Santos EMS', grade: 'Captain', gross: 1189, tax: 143, net: 1046, paidFrom: 'ambulance', issuedBy: 'Dr. A. Reyes', hours: 14.5, period: 'Dec 8 – Dec 14', time: now - 2 * d }] },
      cards: [
        { id: 'BLZ-C-4821', last4: '4821', kind: 'personal', account: 'ABC12345', accountName: 'Personal checking', holder: 'Alex Rivera', holderIsMe: true, canManage: true, state: 'active', hasPin: true, wrongPins: 0, maxWrong: 3, created: now - 90 * d, expires: now + 900 * d, spent: 300, limit: 5000, carried: true, activity: [{ amount: 300, what: 'ATM withdrawal', time: now - 3 * d }] },
        { id: 'AMBU-D-0917', last4: '0917', kind: 'dept', account: 'ambulance', accountName: 'Los Santos EMS', holder: 'Alex Rivera', holderIsMe: true, canManage: true, state: 'active', issuedBy: 'Dr. A. Reyes', purpose: 'Fuel + supplies', allowed: { fuel: true, pharmacy: true }, spent: 1340, limit: 2500, created: now - 30 * d, carried: true, activity: [{ amount: 92, what: 'Ron fuel · Route 68', time: now - 2 * d }] },
        { id: 'BLZ-C-3307', last4: '3307', kind: 'personal', account: 'BLZ-50112', accountName: 'Apartment 4B', holder: 'Alex Rivera', holderIsMe: true, canManage: true, state: 'lost', hasPin: true, wrongPins: 3, maxWrong: 3, created: now - 200 * d, expires: now + 400 * d, spent: 0, limit: 5000, activity: [] }],
      bills: (() => { const sentBills = [{ id: 1210, src: 'blaze', to: 'Jordan Lee', from: 'Los Santos EMS', issuer: 'Alex Rivera', reason: 'Treatment + 1 more', amount: 470, status: 'open', created: now - 3600, due: now + 2 * d, items: [{ label: 'Treatment', qty: 1, price: 350 }, { label: 'Bandages', qty: 3, price: 40 }], note: 'Pay at Pillbox or in the app.' }, { id: 1204, src: 'blaze', to: 'Sam Okafor', from: 'Los Santos EMS', issuer: 'Alex Rivera', reason: 'Medical report', amount: 120, status: 'paid', created: now - 2 * d, paid: now - d, items: [{ label: 'Medical report', qty: 1, price: 120 }] }, { id: 1188, src: 'blaze', to: 'Riley Park', from: 'Los Santos EMS', issuer: 'Alex Rivera', reason: 'Ambulance transport', amount: 500, status: 'open', created: now - 6 * d, due: now - 3 * d, overdue: true, reminded: now - d, items: [{ label: 'Ambulance transport', qty: 1, price: 500 }] }];
        return { canSend: true, command: 'bill', sent: sentBills,
          open: [{ id: 1201, src: 'blaze', from: 'LSPD', issuer: 'Ofc. Daniels', reason: 'Speeding + 1 more', amount: 750, created: now - 4 * d, due: now - d, overdue: true, status: 'open', items: [{ label: 'Speeding', qty: 1, price: 250 }, { label: 'Reckless driving', qty: 1, price: 500 }], note: '92 in a 55 on Route 68.' }, { id: 1199, src: 'blaze', from: "Benny's Motorworks", issuer: 'Benny', reason: 'Repair + 2 more', amount: 1180, created: now - d, due: now + 2 * d, status: 'open', items: [{ label: 'Repair', qty: 1, price: 600 }, { label: 'Bodywork', qty: 1, price: 400 }, { label: 'Parts', qty: 2, price: 90 }] }],
          paid: [{ id: 1182, src: 'blaze', from: 'Pillbox Pharmacy', reason: 'Prescription', amount: 85, created: now - 2 * d, paid: now - d, status: 'paid' }],
          business: [{ job: 'ambulance', label: 'Los Santos EMS', openTotal: 970, openCount: 2, overdueCount: 1, overdueTotal: 500, paidWeek: 2340, paidWeekCount: 9,
            staff: [{ name: 'Alex Rivera', count: 6, total: 2150, paid: 1650 }, { name: 'Mara Quinn', count: 4, total: 1160, paid: 690 }], bills: sentBills.concat([{ id: 1179, src: 'blaze', to: 'Casey Wu', from: 'Los Santos EMS', issuer: 'Mara Quinn', reason: 'Check-up', amount: 150, status: 'paid', created: now - 3 * d, paid: now - 2 * d }]) }] }; })(),
      recurring: [{ id: 1, to: 'BLZ-50112', toLabel: 'Apartment 4B', amount: 600, every: 'week', note: 'Rent', nextRun: now + 4 * d, paused: false }, { id: 2, to: 'QRS55555', toLabel: 'Jay Park', amount: 150, every: 'day', nextRun: now + d, paused: true }],
    };
  },
  soc() {
    const now = Math.floor(Date.now() / 1000), d = 86400;
    return { job: 'ambulance', label: 'Los Santos EMS', balance: 286940, weekIn: 48210, weekOut: 31604, lowWarn: 50000, runwayWeeks: null, payrollSince: now - 7 * d, payrollOn: true, cardsOn: true, maxBonus: 5000, maxPay: 25000, incomeRate: 12, defaultCardLimit: 1000,
      categories: { fuel: 'Fuel', pharmacy: 'Pharmacy', hardware: 'Hardware', food: 'Food', mechanic: 'Mechanic', any: 'Anything legal' },
      grades: [{ level: 0, name: 'Trainee', view: true, deposit: false, withdrawDaily: 0 }, { level: 1, name: 'EMT', view: true, deposit: true, withdrawDaily: 0 }, { level: 2, name: 'Paramedic', view: true, deposit: true, withdrawDaily: 0 }, { level: 3, name: 'Captain', view: true, deposit: true, withdrawDaily: 5000 }, { level: 4, name: 'Chief', isboss: true }],
      staff: [{ cid: 'ABC12345', name: 'Alex Rivera', gradeLabel: 'Chief', hours: 18, rate: 120, online: true, onduty: true, isMe: true }, { cid: 'QRS55555', name: 'Mara Quinn', gradeLabel: 'Paramedic', hours: 21, rate: 64, online: false }, { cid: 'JKL22222', name: 'Jordan Lee', gradeLabel: 'EMT', hours: 9.5, rate: 54, online: true, onduty: true }, { cid: 'SAM33333', name: 'Sam Okafor', gradeLabel: 'Trainee', hours: 3, rate: 30, online: true }],
      cards: [{ id: 'AMBU-D-0917', holder: 'Alex Rivera', purpose: 'Fuel + supplies', limit: 2500, spent: 1340, status: 'active', allowed: { fuel: true, pharmacy: true }, issuedBy: 'Dr. A. Reyes' }, { id: 'AMBU-D-0922', holder: 'Mara Quinn', purpose: 'Fuel', limit: 500, spent: 480, status: 'active', allowed: { fuel: true }, issuedBy: 'Alex Rivera' }, { id: 'AMBU-D-0901', holder: 'Casey Ward', limit: 500, spent: 0, status: 'cancelled', allowed: { fuel: true } }],
      billsOn: true, bills: Mock.data().bills.business[0], collectOn: true, paycheckMode: 'collect', paycheckWaiting: { people: 3, total: 5412 }, history: [{ title: 'Withdrawal · Supplies run', message: 'Supplies run (Boss menu)', amount: 1, type: 'withdraw', time: now - 600, by: 'Alex Rivera', byRank: 'Captain', source: 'Boss menu', issuer: 'Los Santos EMS', receiver: 'Boss menu', id: 'TX-88213' }, { title: 'Payroll · Mara Quinn', message: 'Weekly payroll', amount: 1344, type: 'withdraw', time: now - d, by: 'Alex Rivera', byRank: 'Captain', issuer: 'Los Santos EMS', receiver: 'Mara Quinn', id: 'TX-88190' }, { title: 'Bill paid', message: 'Treatment · J. Doe', amount: 350, type: 'deposit', time: now - d }, { title: 'City', message: 'Budget · Blaze Economy', amount: 40000, type: 'deposit', time: now - 2 * d }] };
  },
  atm() { return { requireCard: true, cards: [{ id: 'BLZ-C-4821', kind: 'personal', name: 'Blaze Banking Debit ·· 4821', holder: 'Alex Rivera', account: 'Personal checking' }, { id: 'AMBU-D-0917', kind: 'dept', name: 'Los Santos EMS ·· 0917', holder: 'Alex Rivera', account: 'Los Santos EMS', blocked: "Department cards can't take cash." }] }; },
};

if (!IN_GAME) {
  // preview in a normal browser: ?view=atm | society | city
  const v = new URLSearchParams(location.search).get('view');
  window.postMessage(v === 'atm' ? { action: 'openAtm', data: Mock.atm() } : v === 'society' ? { action: 'openSociety', data: Mock.soc() } : v === 'city' ? { action: 'openCity', data: Mock.post('city') } : { action: 'open', data: Mock.data() }, '*');
  if (v === 'atm' || v === 'society' || v === 'city') S.data = Mock.data();
}

/* blaze_banking | CC BY-NC-SA 4.0 (see LICENSE) | the Governor's Office, the request pad on its front desk and the approval form.
   What shows here comes from server/governor.lua, which checks every click again. */
'use strict';
window.Office = (() => {
  const GOV = { id: 'bank', name: "Governor's Office", color: '#1F4E8C', accent: '#6FA8E8', stripe: '#C9A24B' };
  const wait = (ms) => new Promise((r) => setTimeout(r, ms));
  const SOON = { wait: 'Can wait', week: 'This week', now: 'Urgent' };
  const G = { d: null, tab: 'home', draft: {}, tell: true, pick: null, bank: false };
  const O = () => G.d || {};
  const pct = (n) => `${+(+n || 0).toFixed(2)}%`;
  const day = (t) => { const d = new Date((t || Date.now() / 1000) * 1000); return `${MON[d.getMonth()]} ${d.getDate()}, ${d.getFullYear()}`; };
  const set = (d) => { G.d = d; Paychecks.useSign(d.signature); };

  /* ---- numbers the pages share ---- */
  const dept = (id) => O().depts.find((d) => d.id === id) || (O().others || {})[id] || { id, name: id, balance: 0, inn: 0, out: 0, month: 0 };
  const lasts = (d) => { const loss = (d.out - d.inn) / 7; return loss <= 0 ? null : Math.floor(d.balance / loss); };
  const lastsTxt = (d) => { const n = lasts(d); return n == null ? (d.inn > d.out ? 'Growing' : 'Steady') : n > 365 ? 'Over a year' : `${n} days`; };
  const openReq = () => O().req.filter((r) => r.st === 'open');
  const changed = () => O().taxes.filter((t) => G.draft[t.id] != null && G.draft[t.id] !== t.rate);
  const atRate = (t, v) => (v === t.rate ? fmt(t.got) : t.rate > 0 ? fmt(t.got * v / t.rate) : v > 0 ? 'New' : fmt(0));
  const rTag = (r) => (r.st === 'yes' ? '<span class="tag in">Approved</span>' : r.st === 'no' ? '<span class="tag out">Denied</span>' : `<span class="tag${r.soon === 'now' ? ' ember' : ''}">${r.soon === 'now' ? 'Urgent' : 'Waiting'}</span>`);
  const toggle = (on, a, label, x = '') => `<button class="toggle${on ? ' on' : ''}" role="switch" aria-checked="${!!on}" aria-label="${esc(label)}" data-a="${a}" ${x}><span></span></button>`;

  /* ---- frame ---- */
  const pages = () => {
    const o = O();
    return [['home', 'Dashboard', 'home'], o.on.requests && ['req', 'Fund requests', 'xfer'], (o.on.taxes || o.elsewhere) && ['tax', 'Tax rates', 'stub'], (o.on.budgets || o.on.send) && ['dep', 'Departments', 'users'],
      o.on.money && ['money', 'City money', 'fund'], o.on.say && ['say', 'Announcements', 'list'], o.full && ['can', 'Office access', 'boss'], ['log', 'Records', 'bill']].filter(Boolean);
  };
  const nav = () => `<aside class="side"><div class="brand"><div class="logo seal">${ico('city', 24)}</div><div><b class="num" style="font-size:16px">Governor's Office</b><small>${esc(O().label)}</small></div></div>
    <nav class="navs" aria-label="Sections">${pages().map((x) => navBtn(x[0], x[1], x[2], G.tab === x[0], x[0] === 'req' ? openReq().length : 0, 'gTab')).join('')}</nav>
    <div class="cashbox"><div class="label">${esc(O().treasuryLabel)}</div><div class="num" style="font-size:22px;font-weight:600">${fmt(O().treasury)}</div></div>${G.bank ? `<button class="btn sm" data-a="gBank" style="margin-top:10px">${ico('back', 14)} Back to the bank</button>` : ''}<img class="maker" src="mark.png" alt=""></aside>`;
  const head = () => `<header class="top"><div class="grow"><h1>${(pages().find((x) => x[0] === G.tab) || ['', ''])[1]}</h1><div class="sub">${esc(O().name)} · ${esc(O().title)}</div></div><button class="iconbtn" data-a="close" aria-label="Close">${ico('close', 18, 2)}</button></header>`;
  function draw() {
    Brand.set(GOV);
    if (!pages().some((x) => x[0] === G.tab)) G.tab = 'home';
    root.innerHTML = `<div class="shell gov">${nav()}<main class="main">${head()}<div class="body"><div class="fade">${V[G.tab]()}</div></div></main></div>`;
  }

  /* ---- pages ---- */
  const stat = (l, v, s) => `<div class="stat"><div class="small faint">${l}</div><div class="v num">${v}</div><div class="small faint" style="margin-top:4px">${s}</div></div>`;
  const logRows = (n) => O().log.slice(0, n).map((l) => `<div class="g-l"><span class="faint g-t">${when(l.at)}</span><span class="grow">${esc(l.text)}</span><span class="muted">${esc(l.who)}</span></div>`).join('') || '<div class="faint s13" style="padding:10px 0">Nothing yet.</div>';
  const V = {
    home() {
      const o = O(), s = o.stats, top = Math.max(1, ...o.days), sorted = [...o.taxes].sort((a, b) => b.got - a.got), big = Math.max(1, sorted[0] ? sorted[0].got : 1);
      const todo = [...openReq().map((r) => `<div class="g-l"><span class="grow"><b>${esc(r.dept)}</b> asks for <b class="num">${fmt(r.amount)}</b> · ${esc(r.what)}</span>${rTag(r)}<button class="btn sm" data-a="rqPick" data-v="${r.no}">Look at it</button></div>`),
        ...o.depts.filter((d) => { const n = lasts(d); return n != null && n < 14; }).map((d) => `<div class="g-l"><span class="grow"><b>${esc(d.name)}</b> runs out of money in about ${lasts(d)} days</span>${o.on.budgets || o.on.send ? '<button class="btn sm" data-a="gTab" data-v="dep">Help them</button>' : ''}</div>`)];
      return `<div class="stack">${todo.length ? `<section class="card" style="padding-top:18px;padding-bottom:12px"><h2 style="margin-bottom:4px">Needs your attention</h2>${todo.join('')}</section>` : ''}
      <div class="row"><section class="hero bal" style="flex:2;gap:14px"><svg class="rose" viewBox="-260 -260 520 520" aria-hidden="true">${ROSE}</svg><div style="position:relative"><div class="s13" style="color:var(--tint)">${esc(o.treasuryLabel)}</div><div class="num big" style="margin-top:4px">${fmt(o.treasury)}</div><div class="gap10 s13" style="gap:20px;margin-top:8px"><span class="in">+ ${fmt(o.inn)} this week</span><span class="out">− ${fmt(o.out)} this week</span></div></div>
        <div class="gap10" style="position:relative">${o.on.taxes && o.can.tax && !o.elsewhere ? '<button class="btn pri" data-a="gTab" data-v="tax">Change taxes</button>' : ''}${o.on.send && o.can.send && o.depts.length ? '<button class="btn" data-a="gSend">Send money</button>' : ''}${o.on.say && o.can.say ? '<button class="btn" data-a="gTab" data-v="say">Make an announcement</button>' : ''}</div></section>
        <section class="card" style="flex:1"><h2>Taxes per day</h2><div class="chart" style="height:120px">${o.days.map((v) => `<div class="d" title="${fmt(v)}"><i style="background:var(--ember);height:${v / top * 100}%"></i></div>`).join('')}</div><div class="between small faint" style="margin-top:8px"><span>7 days ago</span><span>Today</span></div></section></div>
      <div class="row">${stat('People in the city', s.online, s.week != null ? `${s.week} seen this week` : 'Online now')}${stat('Average bank balance', fmt(s.average), `Half have less than ${fmt(s.middle)}`)}${stat('Without a job', s.jobless, `of ${s.online} online`)}${stat('Money in the state', short(s.total), 'People, departments, businesses')}</div>
      <div class="row"><section class="card" style="flex:1"><h2 style="margin-bottom:14px">Where the money comes from · 7 days</h2>${sorted.map((t) => `<div style="margin-bottom:12px"><div class="between s13"><span>${esc(t.name)} <span class="faint">${pct(t.rate)}</span></span><span class="num">${fmt(t.got)}</span></div><div class="bar" style="height:8px;margin-top:6px"><i style="width:${t.got / big * 100}%"></i></div></div>`).join('')}</section>
        <section class="card" style="flex:1"><h2 style="margin-bottom:6px">Departments right now</h2>${o.depts.map((d) => `<div class="g-l"><span class="grow"><b style="font-weight:600">${esc(d.name)}</b></span><span class="${d.on ? 'in' : 'out'} s13">${d.on} on duty</span><span class="num" style="width:90px;text-align:right">${fmt(d.balance)}</span></div>`).join('') || '<div class="faint s13">No departments are set up.</div>'}<h2 style="margin:22px 0 6px">Latest decisions</h2>${logRows(3)}</section></div></div>`;
    },
    tax() {
      const o = O(), may = o.can.tax && !o.elsewhere && !o.wait, n = changed().length;
      const why = o.elsewhere ? 'Blaze Economy is running and sets the rates, so they can only be seen here.' : !o.can.tax ? 'Your rank can see the rates but not change them.' : o.wait ? `Taxes can be changed again in ${Math.ceil(o.wait / 3600)} ${o.wait <= 3600 ? 'hour' : 'hours'}.` : o.rateHours ? `Everything collected goes to the treasury. ${o.rateHours === 24 ? 'You can change rates once a day.' : `You can change rates every ${o.rateHours} hours.`}` : 'Everything collected goes to the treasury.';
      return `<div class="stack"><section class="card"><h2>Tax rates</h2><div class="s13 faint" style="margin-top:4px">${why}</div>
        <div class="tx-r tx-h"><span>Tax</span><span>Rate</span><span></span><span style="text-align:right">Last 7 days</span><span style="text-align:right">At this rate</span></div>
        ${o.taxes.map((t) => { const v = G.draft[t.id] ?? t.rate; return `<div class="tx-r"><span><b>${esc(t.name)}</b><small>${esc(t.text)}</small></span><span><input type="range" min="0" max="${t.max}" step="0.5" value="${v}" data-tx="${esc(t.id)}" aria-label="${esc(t.name)}"${may ? '' : ' disabled'}><small class="between"><i>0%</i><i>${pct(t.max)}</i></small></span><b class="num tx-v" id="v-${esc(t.id)}">${pct(v)}</b><span class="num muted" style="text-align:right">${fmt(t.got)}</span><span class="num" id="e-${esc(t.id)}" style="text-align:right">${atRate(t, v)}</span></div>`; }).join('')}
        ${may ? `<div class="acc-bar"><span class="grow s13 gap8" style="align-items:center">${o.on.say ? `${toggle(G.tell, 'gTell', 'Tell the whole city')}Tell the whole city` : ''}</span><span class="s13 muted" id="txn">${n ? n + ' changed' : 'No changes'}</span><button class="btn sm" data-a="gUndo">Undo</button><button class="btn pri sm" data-a="gSign">Sign into law</button></div>` : ''}</section></div>`;
    },
    dep() {
      const o = O(), sum = o.depts.reduce((a, d) => a + d.share, 0), b = o.on.budgets, edit = b && o.can.send, send = o.on.send && o.can.send;
      return `<div class="stack"><section class="card"><h2>${b ? 'Department budgets' : 'Departments'}</h2>${b ? `<div class="s13 faint" style="margin-top:4px">Each day at ${o.budgetHour}:00, departments get their share of the taxes collected. The rest stays in the treasury.</div>
        <div class="split">${o.depts.filter((d) => d.share).map((d, i) => `<i style="width:${d.share}%;opacity:${Math.max(0.3, 1 - i * 0.2)}"></i>`).join('')}</div><div class="between small faint"><span>${sum}% to departments</span><span>${100 - sum}% kept in the treasury</span></div>` : ''}
        <div class="dp-r tx-h"><span>Department</span><span>On duty</span><span>Balance</span><span>${b ? 'Daily share' : ''}</span><span></span></div>
        ${o.depts.map((d) => `<div class="dp-r"><b>${esc(d.name)}</b><span class="muted">${d.on}</span><span class="num">${fmt(d.balance)}</span>${!b ? '<span></span>' : edit ? `<span class="step"><button data-a="gShare" data-v="${esc(d.id)}" data-n="-5" aria-label="Less">−</button><b class="num">${d.share}%</b><button data-a="gShare" data-v="${esc(d.id)}" data-n="5" aria-label="More">+</button></span>` : `<b class="num">${d.share}%</b>`}${send ? `<button class="btn sm" data-a="gSend" data-v="${esc(d.id)}">Send money</button>` : '<span></span>'}</div>`).join('')}</section></div>`;
    },
    say() {
      const o = O();
      return `<div class="stack"><section class="card" style="max-width:760px"><h2>Speak to the city</h2><div class="s13 faint" style="margin:4px 0 16px">Everyone online sees this at the top of their screen.</div><label class="field">Message<textarea id="gmsg" maxlength="160" placeholder="What do you want to say?"></textarea></label>
        <div class="say"><span class="logo seal">${ico('city', 22)}</span><div><b>Office of the Governor</b><div class="muted" id="gshow">Your message shows here.</div></div></div>
        <div class="between"><span class="s13 faint">${o.can.say ? (o.sayEvery ? `One every ${o.sayEvery} minutes` : '') : 'Your rank can\'t make announcements.'}</span>${o.can.say ? '<button class="btn pri" data-a="gSay">Send to everyone</button>' : ''}</div></section></div>`;
    },
    can() {
      const o = O(), K = [['see', 'See the office'], ['tax', 'Change taxes'], ['send', 'Send money'], ['say', 'Announce'], ['fund', 'Approve funds']];
      return `<div class="stack"><section class="card"><h2>Office access</h2><div class="s13 faint" style="margin-top:4px">Choose what each rank in your office can do.</div><div class="cn-r tx-h"><span>Rank</span>${K.map((k) => `<span>${k[1]}</span>`).join('')}</div>
        ${o.access.map((g) => `<div class="cn-r"><b>${esc(g.name)}</b>${g.full ? '<span class="muted" style="grid-column:2/-1">Full access</span>' : K.map((k) => toggle(g.can[k[0]], 'gCan', `${g.name}: ${k[1]}`, `data-v="${g.grade}" data-k="${k[0]}"`)).join('')}</div>`).join('')}</section>
        ${o.on.public ? `<section class="card between"><div><h2>Let citizens see the tax rates</h2><div class="s13 faint" style="margin-top:4px">Adds a small "Taxes" box to everyone's bank app.</div></div>${toggle(o.public, 'gPub', 'Citizens see the rates')}</section>` : ''}</div>`;
    },
    log: () => `<div class="stack"><section class="card"><h2 style="margin-bottom:6px">Every decision, and who made it</h2>${logRows(60)}</section></div>`,
    money() {
      const o = O(), J = o.stats.jobs, most = Math.max(1, ...J.map((j) => j.n));
      return `<div class="stack"><section class="card"><h2>Departments · last 7 days</h2><div class="mn-r tx-h"><span>Department</span><span>Money in</span><span>Money out</span><span>Of that, wages</span><span>Balance</span><span>Money lasts</span></div>${o.depts.map((d) => { const n = lasts(d); return `<div class="mn-r"><b>${esc(d.name)}</b><span class="num in">${fmt(d.inn)}</span><span class="num out">${fmt(d.out)}</span><span class="num muted">${fmt(d.wages)}</span><span class="num">${fmt(d.balance)}</span><b class="${n != null && n < 14 ? 'out' : ''}">${lastsTxt(d)}</b></div>`; }).join('')}</section>
        <div class="row"><section class="card" style="flex:1.2"><h2 style="margin-bottom:8px">Businesses · last 7 days</h2>${o.biz.length ? `<div class="bz-r tx-h"><span>Business</span><span>Online</span><span>Earned</span><span>Tax paid</span></div>${o.biz.map((b) => `<div class="bz-r"><b>${esc(b.name)}</b><span class="muted">${b.staff}</span><span class="num">${fmt(b.earned)}</span><span class="num in">${o.elsewhere ? '–' : fmt(b.tax)}</span></div>`).join('')}` : '<div class="faint s13">No business earned anything this week.</div>'}</section>
          <section class="card" style="flex:1"><h2 style="margin-bottom:6px">Treasury in and out</h2>${o.moves.map((t) => `<div class="g-l"><span class="faint g-t">${when(t.at)}</span><span class="grow ell">${esc(t.text)}</span><span class="num ${t.amount > 0 ? 'in' : 'out'}">${t.amount > 0 ? '+' : '−'} ${fmt(Math.abs(t.amount))}</span></div>`).join('') || '<div class="faint s13">Nothing yet.</div>'}</section></div>
        <section class="card"><h2 style="margin-bottom:14px">What people online do for work</h2><div class="jb">${J.map((j) => `<div><b class="num">${j.n}</b><span class="s13 muted">${esc(j.name)}</span><div class="bar" style="height:6px"><i style="width:${j.n / most * 100}%"></i></div></div>`).join('') || '<div class="faint s13">Nobody is online.</div>'}</div></section></div>`;
    },
    req() {
      const o = O(), r = o.req.find((x) => x.no === G.pick) || o.req[0];
      const auto = o.on.auto && o.full ? `<section class="card between"><div class="grow"><h2>Approve small requests automatically</h2><div class="s13 faint" style="margin-top:4px">Once a day per department, paid from the treasury. You still see every one of them here.</div></div><div class="seg">${[0, 2500, 5000, 10000].map((n) => `<button class="${o.auto === n ? 'on' : ''}" data-a="rqAuto" data-v="${n}">${n ? 'Up to ' + fmt(n) : 'Off'}</button>`).join('')}</div></section>` : '';
      if (!r) return `<div class="stack"><section class="card"><h2>No requests yet</h2><div class="s13 faint" style="margin-top:6px">Department bosses ask for money on the pad at your front desk. Their requests show up here.</div></section>${auto}</div>`;
      const d = dept(r.d), tight = r.amount > o.treasury, open = r.st === 'open';
      return `<div class="stack"><div class="row" style="align-items:flex-start"><section style="width:330px;flex:none;display:flex;flex-direction:column;gap:10px">${o.req.map((q) => `<button class="pick${q === r ? ' on' : ''}" data-a="rqPick" data-v="${q.no}"><div class="grow" style="min-width:0"><b class="ell" style="font-size:14px;display:block">${esc(q.dept)}</b><div class="small faint" style="margin-top:4px">${esc(q.what)} · ${when(q.at)}</div></div><div style="text-align:right"><b class="num">${fmt(q.amount)}</b><div style="margin-top:6px">${rTag(q)}</div></div></button>`).join('')}</section>
      <section class="card" style="flex:1;min-width:0"><div class="between" style="align-items:flex-start"><div><div class="small faint">Request No. ${r.no}</div><h2 style="font-size:20px;margin-top:4px">${esc(r.dept)}</h2><div class="s13 muted" style="margin-top:4px">${esc(r.who)} · ${when(r.at)} · ${SOON[r.soon] || ''}</div></div><div class="num" style="font-size:32px;font-weight:600">${fmt(r.amount)}</div></div>
        <div class="rq-why"><b>${esc(r.what)}</b>${esc(r.why)}</div>
        <div class="rq-f">${[['In their account', fmt(d.balance)], ['Spent in 7 days', fmt(d.out)], ['Their money lasts', lastsTxt(d)], ['Approved this month', fmt(d.month)]].map(([l, v]) => `<div><span class="small faint">${l}</span><b class="num">${v}</b></div>`).join('')}</div>
        ${open && o.can.fund ? `<div class="gap10" style="align-items:flex-end;margin-top:20px"><label class="field" style="width:170px">Amount to give<input class="inp" id="rqa" type="number" min="1" value="${r.amount}"></label><label class="field grow">Note to the department<input class="inp" id="rqn" maxlength="120" placeholder="Optional. Needed if you deny it."></label></div>
          <div class="between" style="margin-top:18px"><span class="s13 ${tight ? 'out' : 'faint'}">${tight ? 'The treasury doesn\'t have this much. You can give less.' : `Treasury after this: ${fmt(o.treasury - r.amount)}`}</span><div class="gap10"><button class="btn" data-a="rqNo" data-v="${r.no}">Deny</button><button class="btn pri" data-a="rqYes" data-v="${r.no}">Approve and sign</button></div></div>`
        : open ? '<div class="rq-d s13 faint">Your rank can\'t decide this one.</div>'
        : `<div class="between rq-d"><span>${r.st === 'yes' ? `Approved ${fmt(r.got)}${r.got < r.amount ? ` of ${fmt(r.amount)}` : ''}` : 'Denied'}${r.note ? `<br><span class="muted">"${esc(r.note)}"</span>` : ''}</span><div class="gap10" style="align-items:center">${r.st === 'yes' ? `<button class="btn sm" data-a="rqForm" data-v="${r.no}">See the form</button>` : ''}${rTag(r)}</div></div>`}</section></div>${auto}</div>`;
    },
  };
  const short = (n) => (n >= 1e9 ? `${fmt(0).replace(/0.*$/, '')}${(n / 1e9).toFixed(1)}B` : n >= 1e6 ? `${fmt(0).replace(/0.*$/, '')}${(n / 1e6).toFixed(1)}M` : fmt(n));

  /* ---- papers ---- */
  let box = null;
  const endScene = () => { if (box) { box.remove(); box = null; } };
  function scene(html) {
    endScene();
    box = document.createElement('div');
    box.id = 'scene';
    box.innerHTML = html;
    document.body.appendChild(box);
    return box;
  }
  const seal = (s) => `<span class="bill-s">${ico('city', 34)}</span><small>${esc(String(s || O().label || '').toUpperCase())}</small>`;
  function formPaper(r, state, done) {
    const row = (l, v) => `<div class="between"><span>${l}</span><b>${esc(v)}</b></div>`;
    const ink = done && Array.isArray(r.sig) ? Paychecks.art(r.sig) : esc(r.by || '');
    return `<div class="bill fa${done ? ' stamped' : ' in-up'}">${seal(state)}<h3>Funding Approval No. ${r.no}</h3><div class="fa-r">${row('Department', r.dept)}${row('Asked by', r.who)}${row('What it is for', r.what)}${row('Asked for', fmt(r.amount))}${row('Approved', fmt(r.got))}${row('Date', day(r.on))}</div><p class="fa-w">${esc(r.why)}</p>${r.note ? `<p class="fa-w"><b>Governor's note:</b> ${esc(r.note)}</p>` : ''}<div class="bill-g"><u class="ck-ink${done ? ' on still' : ''}">${ink}</u><small>${esc(r.title === 'Automatic' ? 'Office of the Governor' : r.title || 'Governor')}</small></div><div class="ck-stamp">APPROVED</div></div>`;
  }
  async function readForm(no, r) {
    r = r || await post('approval', { no });
    if (!r) return toast('That form can\'t be found.', false);
    const s = scene(`<div class="sc-mid">${formPaper(r, O().label || 'State of San Andreas', true)}<button class="btn pri" id="ok">Put it away</button></div>`);
    s.querySelector('#ok').onclick = () => { endScene(); if (S.view === 'form') close(); };
  }
  /** Show a paper, sign it, stamp it, then do the work */
  function signPaper(paper, work) {
    const s = scene(`<div class="sc-mid">${paper}<div class="gap10"><button class="btn" id="no">Not now</button><button class="btn pri" id="ok">Sign</button></div></div>`);
    s.querySelector('#no').onclick = endScene;
    s.querySelector('#ok').onclick = async () => {
      const b = s.querySelector('.gap10');
      b.style.visibility = 'hidden';
      if (!await Paychecks.sign(s.querySelector('.ck-ink'))) { b.style.visibility = ''; return; }
      await wait(1150);
      if (box !== s) return;
      const r = await work(); // the stamp only comes down when the server said yes
      if (box !== s) return;
      if (r) { s.querySelector('.bill').classList.add('stamped'); await wait(1300); }
      if (box === s) endScene();
      render();
      if (last) toast(last.msg, last.ok);
    };
  }

  /* ---- talking to the server ---- */
  let last = null;
  async function act(name, data, quiet) {
    last = await post('officeAction', { name, data }) || { ok: false, msg: 'No answer from the server.' };
    if (last.office) set(last.office);
    if (!quiet) { if (last.ok && S.view === 'gov') render(); toast(last.msg, last.ok); }
    return last.ok;
  }

  document.addEventListener('input', (e) => {
    if (S.view !== 'gov' || !G.d) return;
    if (e.target.id === 'gmsg') { document.getElementById('gshow').textContent = e.target.value || 'Your message shows here.'; return; }
    const id = e.target.dataset && e.target.dataset.tx, t = id && O().taxes.find((x) => x.id === id);
    if (!t) return;
    const v = +e.target.value, n = (G.draft[id] = v, changed().length);
    document.getElementById('v-' + id).textContent = pct(v);
    document.getElementById('e-' + id).textContent = atRate(t, v);
    document.getElementById('txn').textContent = n ? n + ' changed' : 'No changes';
  });
  const val = (id) => { const x = document.getElementById(id); return x ? x.value.trim() : ''; };
  Object.assign(H, {
    openOffice: async () => { const d = await post('office'); if (!d) return toast('You don\'t work in this office.', false); G.bank = true; open(d); },
    gBank: () => { S.view = 'bank'; G.bank = false; Brand.set(S.brand || { id: 'fleeca', name: 'Fleeca', color: '#1E8A3C', accent: '#4CC96A', stripe: '#0C0F0D' }); render(); },
    gTab: (el) => { G.tab = el.dataset.v; render(); }, gUndo: () => { G.draft = {}; render(); }, gTell: () => { G.tell = !G.tell; render(); },
    gCan: (el) => act('access', { grade: +el.dataset.v, key: el.dataset.k, value: !el.classList.contains('on') }), gPub: (el) => act('public', { value: !el.classList.contains('on') }),
    gShare: (el) => { const d = dept(el.dataset.v); act('share', { job: d.id, share: Math.max(0, d.share + +el.dataset.n) }); },
    gSay: () => { const m = val('gmsg'); if (m.length < 3) return toast('Write a message first.', false); act('say', { text: m }); },
    gSend: (el) => modal({ title: 'Send money from the treasury', text: `The treasury has ${fmt(O().treasury)}.`, fields: [{ name: 'to', label: 'Department', type: 'select', value: el.dataset.v, options: O().depts.map((d) => ({ value: d.id, label: d.name })) }, { name: 'a', label: 'Amount', type: 'number' }, { name: 'n', label: 'Reason', max: 60 }], confirm: 'Send', onSubmit: (v) => act('send', { job: v.to, amount: v.a, note: v.n }) }),
    gSign: () => {
      const ch = changed();
      if (!ch.length) return toast('Move a rate first.', false);
      const rates = Object.fromEntries(ch.map((t) => [t.id, G.draft[t.id]]));
      signPaper(`<div class="bill in-up">${seal()}<h3>Tax Order No. ${O().order}</h3><p>By order of the ${esc(O().title)}, from today:</p>${ch.map((t) => `<div class="between"><span>${esc(t.name)}</span><b>${pct(t.rate)} → ${pct(G.draft[t.id])}</b></div>`).join('')}<div class="bill-g"><u class="ck-ink">${esc(O().name)}</u><small>${esc(O().title)}</small></div><div class="ck-stamp">SIGNED</div></div>`,
        async () => { const ok = await act('taxes', { rates, tell: G.tell }, true); if (ok) G.draft = {}; return ok; });
    },
    rqPick: (el) => { G.tab = 'req'; G.pick = +el.dataset.v; render(); }, rqForm: (el) => readForm(+el.dataset.v), rqAuto: (el) => act('auto', { value: +el.dataset.v }),
    rqYes: (el) => {
      const r = O().req.find((x) => x.no === +el.dataset.v), a = Math.floor(+val('rqa') || 0), note = val('rqn');
      if (a < 1) return toast('Enter an amount.', false);
      if (a > r.amount) return toast('You can\'t give more than they asked for.', false);
      if (a > O().treasury) return toast('The treasury doesn\'t have that much.', false);
      G.pick = r.no;
      signPaper(formPaper({ ...r, got: a, note, on: 0, by: O().name, title: O().title }, null, false), () => act('approve', { no: r.no, amount: a, note }, true));
    },
    rqNo: (el) => { const n = val('rqn'); if (n.length < 3) { document.getElementById('rqn').focus(); return toast('Tell them why in the note first.', false); } G.pick = +el.dataset.v; act('deny', { no: G.pick, note: n }); },
  });

  /* ---- the pad on the front desk (department bosses) ---- */
  let pad = null, P = {};
  const endPad = () => { if (pad) { pad.remove(); pad = null; } };
  function drawPad(d) {
    const top = pad && pad.querySelector('.tb-l') ? pad.querySelector('.tb-l').scrollTop : 0, first = !pad;
    if (first) { pad = document.createElement('div'); pad.id = 'dk'; document.body.appendChild(pad); }
    const busy = d.list.some((r) => r.st === 'open' || r.st === 'paying'), p = pad;
    p.innerHTML = `<div class="tb${first ? ' in-up' : ''}"><div class="tb-s"><header><span class="logo seal">${ico('city', 22)}</span><div class="grow"><b>Ask for state funding</b><small>Office of the Governor</small></div><button class="iconbtn" data-k="x" aria-label="Close">${ico('close', 18, 2)}</button></header>
      <div class="tb-b"><div class="tb-l">${busy ? `<div class="tb-w"><span>${ico('xfer', 28)}</span><b>Your request is with the governor</b><span class="muted s13">You'll get a message when there is an answer. You can send the next one after that.</span><button class="btn sm" data-k="back">Take it back</button></div>` : `
        <div class="between"><div><div class="small faint">Your department</div><b style="font-size:17px">${esc(d.dept)}</b></div><div style="text-align:right"><div class="small faint">In the account</div><b class="num">${fmt(d.balance)}</b></div></div>
        <label class="field">How much do you need?<input class="inp" id="pda" type="number" min="1" max="${d.max}" value="${esc(P.amount || '')}" placeholder="$"></label>
        <div class="field">What is it for?<div class="ch">${d.what.map((w) => `<button class="${P.what === w ? 'on' : ''}" data-k="what" data-v="${esc(w)}">${esc(w)}</button>`).join('')}</div></div>
        <div class="field">How soon?<div class="ch">${Object.keys(SOON).map((k) => `<button class="${P.soon === k ? 'on' : ''}" data-k="soon" data-v="${k}">${SOON[k]}</button>`).join('')}</div></div>
        <label class="field">Why do you need it?<textarea id="pdw" maxlength="240" placeholder="Tell the governor what happened and what you'll buy.">${esc(P.why || '')}</textarea></label>
        <div class="tb-g"><div><u class="ck-ink">${esc(d.name)}</u><small>Your signature</small></div><button class="btn pri" data-k="send">Sign and send</button></div>`}</div>
      <div class="tb-r"><b class="s13">Your department's requests</b>${d.list.map((r) => `<div class="tb-q"><div class="between"><b class="num">${fmt(r.amount)}</b>${rTag(r)}</div><small>${esc(r.what)} · ${when(r.at)}</small>${r.st === 'yes' && r.got < r.amount ? `<small>Given: ${fmt(r.got)}</small>` : ''}${r.note ? `<small>"${esc(r.note)}"</small>` : ''}${r.st === 'yes' ? `<button class="fa-i" data-k="form" data-v="${r.no}">${ico('stub', 22)}<span><b>Approval form</b><small>Click to read</small></span></button>` : ''}</div>`).join('') || '<small class="faint">None yet.</small>'}</div></div></div></div>`;
    if (top) p.querySelector('.tb-l').scrollTop = top;
    p.oninput = (e) => { if (e.target.id === 'pda') P.amount = e.target.value; if (e.target.id === 'pdw') P.why = e.target.value; };
    p.onclick = async (e) => {
      const b = e.target.closest('[data-k]');
      if (!b || b.disabled) return;
      const k = b.dataset.k;
      if (k === 'x') return close();
      if (k === 'form') { G.d = G.d || { label: d.label }; return readForm(0, d.list.find((r) => r.no === +b.dataset.v)); }
      if (k === 'what' || k === 'soon') { P[k] = b.dataset.v; return drawPad(d); }
      if (k === 'send') {
        const a = Math.floor(+P.amount || 0);
        if (a < 1 || a > d.max) return toast(`Enter an amount up to ${fmt(d.max)}.`, false);
        if (!P.what) return toast('Pick what it\'s for.', false);
        if ((P.why || '').trim().length < 10) return toast('Write a short reason.', false);
      }
      b.disabled = true;
      if (k === 'send') {
        if (!await Paychecks.sign(p.querySelector('.ck-ink'))) { b.disabled = false; return; }
        await wait(1200);
        if (pad !== p) return;
      }
      const r = await post('deskAction', k === 'send' ? { name: 'ask', data: { amount: P.amount, what: P.what, soon: P.soon, why: P.why } } : { name: 'back' }) || { ok: false, msg: 'No answer from the server.' };
      if (pad !== p) return;
      if (r.ok && k === 'send') P = { soon: 'week' };
      toast(r.msg, r.ok);
      if (r.desk) drawPad(r.desk); else b.disabled = false;
    };
  }

  /* ---- opening ---- */
  const reset = () => { endScene(); endPad(); G.d = null; };
  function open(d) { set(d); G.tab = 'home'; G.draft = {}; G.pick = null; S.view = 'gov'; render(); }
  return {
    draw, reset, tab: () => (S.view === 'gov' ? G.tab : ''),
    message(m) {
      if (m.action === 'openOffice') { G.bank = false; open(m.data); return true; }
      if (m.action === 'openDesk') { Brand.set(GOV); S.view = 'desk'; root.classList.add('hidden'); P = { soon: 'week' }; Paychecks.useSign(m.data.signature); drawPad(m.data); return true; }
      if (m.action === 'openForm') { Brand.set(GOV); S.view = 'form'; root.classList.add('hidden'); readForm(0, m.data); return true; }
      return false;
    },
    escape: () => { if (box) { const f = S.view === 'form'; endScene(); return !f; } return false; },
  };
})();

/* ---------- browser preview: ?view=gov (the office) and ?view=desk (the pad) ---------- */
Mock.gov = (() => {
  const now = Math.floor(Date.now() / 1000), h = 3600, d = 86400;
  const o = { name: 'Alex Rivera', title: 'Governor', full: true, can: { see: true, tax: true, send: true, say: true, fund: true }, label: 'State of San Andreas', treasuryLabel: 'State treasury', treasury: 1284500, inn: 96210, out: 74000,
    on: { taxes: true, budgets: true, requests: true, auto: true, send: true, say: true, money: true, public: true, form: true },
    taxes: [['income', 'Income tax', 'Taken from paychecks and bonuses', 7, 20, 31360], ['sales', 'Sales tax', 'Added when people buy from shops', 6, 15, 42180], ['business', 'Business tax', 'Share of what businesses earn from bills', 10, 25, 14900], ['transfer', 'Transfer fee', 'When people send money to someone else', 1, 5, 2170], ['vehicle', 'Vehicle tax', 'Each week, on the value of owned vehicles', 0.5, 2, 3900], ['property', 'Property tax', 'Each week, on the value of owned homes', 1, 3, 1700]].map(([id, name, text, rate, max, got]) => ({ id, name, text, rate, max, got })),
    days: [9800, 12400, 11050, 15900, 13200, 17460, 16400], elsewhere: false, wait: 0, rateHours: 24, order: 14, budgetHour: 6, sayEvery: 15,
    stats: { average: 38400, middle: 14200, week: 187, total: 7214000, online: 42, jobless: 9, jobs: [['Police', 6], ["Benny's Motorworks", 7], ['Los Santos EMS', 5], ['San Andreas Fire', 4], ['Taxi', 3], ['Without a job', 9]].map(([name, n]) => ({ name, n })) },
    depts: [['police', 'Los Santos Police', 412300, 35, 6, 96400, 267400, 171000, 0], ['ambulance', 'Los Santos EMS', 286940, 30, 4, 88200, 151200, 92400, 12000], ['firefighter', 'San Andreas Fire', 158200, 20, 3, 51000, 189700, 118300, 0]].map(([id, name, balance, share, on, inn, out, wages, month]) => ({ id, name, balance, share, on, inn, out, wages, month })), others: {},
    biz: [["Benny's Motorworks", 64800, 6480, 7], ['Burger Shot', 41300, 4130, 11], ['Bahama Mamas', 28900, 2890, 5], ['Premium Deluxe Motorsport', 14000, 1400, 4]].map(([name, earned, tax, staff]) => ({ name, earned, tax, staff })),
    moves: [[1, 'Sales tax', 6140], [10, 'From the governor · San Andreas Fire', -25000], [13, 'State budget · Los Santos Police', -5740], [30, 'State funding · Los Santos EMS', -12000], [32, 'Income tax', 4480], [36, 'Vehicle tax', 3900]].map(([a, text, amount]) => ({ at: now - a * h, text, amount })),
    req: [{ no: 31, d: 'firefighter', dept: 'San Andreas Fire', who: 'Chief Dana Holt', amount: 85000, what: 'Emergency funds', soon: 'now', why: 'Engine 7 was totaled on the Senora Freeway. We only have one engine left for the north side of the county.', at: now - h, st: 'open' },
      { no: 30, d: 'police', dept: 'Los Santos Police', who: 'Capt. Ray Mercer', amount: 40000, what: 'Equipment', soon: 'week', why: 'New vests and radios for 12 officers. The old vests are past their date.', at: now - 6 * h, st: 'open' },
      { no: 29, d: 'ambulance', dept: 'Los Santos EMS', who: 'Mara Quinn', amount: 12000, what: 'Training', soon: 'wait', why: 'First aid class for new EMTs and any citizen who wants to join.', at: now - 30 * h, st: 'yes', got: 12000, note: 'Good idea. Invite the whole city.', by: 'Alex Rivera', title: 'Governor', on: now - 29 * h },
      { no: 28, d: 'police', dept: 'Los Santos Police', who: 'Capt. Ray Mercer', amount: 150000, what: 'Vehicles', soon: 'wait', why: 'Two sports cars for highway patrol.', at: now - 3 * d, st: 'no', note: 'Too much right now. Ask again next month.' }],
    auto: 0, public: true,
    access: [{ grade: 0, name: 'Aide', can: { see: true } }, { grade: 1, name: 'Lieutenant Governor', can: { see: true, say: true } }, { grade: 2, name: 'Governor', full: true, can: {} }],
    log: [[1, 'Raised sales tax from 5% to 6%', 'Governor Alex Rivera'], [10, 'Sent $25,000 to San Andreas Fire · new engine', 'Governor Alex Rivera'], [13, 'Department budgets paid · $61,300 to 3 departments', 'Automatic'], [40, 'Lowered income tax from 8% to 7%', 'Governor Alex Rivera']].map(([a, text, who]) => ({ at: now - a * h, text, who })) };
  const note = (text) => o.log.unshift({ at: now, text, who: 'Governor Alex Rivera' });
  const move = (j, a, t) => { const x = o.depts.find((q) => q.id === j); o.treasury -= a; o.out += a; x.balance += a; x.inn += a; o.moves.unshift({ at: now, text: `${t} · ${x.name}`, amount: -a }); return x; };
  const A = {
    taxes: (v) => { o.taxes.forEach((t) => { const n = v.rates[t.id]; if (n == null) return; note(`${n > t.rate ? 'Raised' : 'Lowered'} ${t.name.toLowerCase()} from ${t.rate}% to ${n}%`); t.rate = n; }); o.order++; return v.tell ? 'Signed. The whole city has been told.' : 'Signed.'; },
    share: (v) => { o.depts.find((x) => x.id === v.job).share = v.share; }, access: (v) => { o.access.find((g) => g.grade === v.grade).can[v.key] = v.value; }, public: (v) => { o.public = v.value; }, auto: (v) => { o.auto = v.value; },
    send: (v) => { const x = move(v.job, +v.amount, 'From the governor'); note(`Sent ${fmt(v.amount)} to ${x.name}`); return `${fmt(v.amount)} sent to ${x.name}.`; }, say: (v) => { note(`Announcement: ${v.text}`); return 'Sent to everyone.'; },
    approve: (v) => { const r = o.req.find((x) => x.no === v.no); move(r.d, v.amount, 'State funding'); Object.assign(r, { st: 'yes', got: v.amount, note: v.note, by: o.name, title: o.title, on: now }); note(`Approved ${fmt(v.amount)} for ${r.dept} · ${r.what}`); return `${fmt(v.amount)} is in ${r.dept}'s account.`; },
    deny: (v) => { Object.assign(o.req.find((x) => x.no === v.no), { st: 'no', note: v.note }); return 'Denied. They\'ve been told why.'; },
  };
  const desk = () => ({ job: 'ambulance', dept: 'Los Santos EMS', name: 'Mara Quinn', balance: o.depts[1].balance, max: 1000000, label: o.label, list: o.req.filter((r) => r.d === 'ambulance'),
    what: ['Operational payroll', 'Department funds', 'Starting a department', 'Emergency funds', 'Equipment', 'Vehicles', 'Building', 'Training', 'Other'] });
  const DA = { ask: (v) => { o.req.unshift({ no: o.req.reduce((a, r) => Math.max(a, r.no), 0) + 1, d: 'ambulance', dept: 'Los Santos EMS', who: 'Mara Quinn', amount: +v.amount, what: v.what, soon: v.soon, why: v.why, at: now, st: 'open' }); return 'Sent to the governor.'; }, back: () => { o.req = o.req.filter((r) => r.d !== 'ambulance' || r.st !== 'open'); return 'Taken back.'; } };
  const copy = (x) => JSON.parse(JSON.stringify(x));
  return { office: () => copy(o), desk: () => copy(desk()), post: (name, b) => (name === 'office' ? copy(o) : name === 'approval' ? copy(o.req.find((r) => r.no === b.no) || false) : name === 'signature' ? true
    : name === 'officeAction' ? { ok: true, msg: A[b.name](b.data), office: copy(o) } : name === 'deskAction' ? { ok: true, msg: DA[b.name](b.data || {}), desk: copy(desk()) } : undefined) };
})();

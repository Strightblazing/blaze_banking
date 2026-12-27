/* blaze_banking | CC BY-NC-SA 4.0 (see LICENSE) | collecting paychecks at a branch: an envelope, paper checks, your signature.
   Signing can be turned off (Config.paychecks.sign). The money moves on the server (server/collect.lua), one check at a time or all at once. */
'use strict';
window.Paychecks = (() => {
  const wait = (ms) => new Promise((r) => setTimeout(r, ms));
  const day = (t) => { const d = t ? new Date(t * 1000) : new Date(); return `${MON[d.getMonth()]} ${d.getDate()}, ${d.getFullYear()}`; };
  const ONES = ['', 'one', 'two', 'three', 'four', 'five', 'six', 'seven', 'eight', 'nine', 'ten', 'eleven', 'twelve', 'thirteen', 'fourteen', 'fifteen', 'sixteen', 'seventeen', 'eighteen', 'nineteen'];
  const TENS = ['', '', 'twenty', 'thirty', 'forty', 'fifty', 'sixty', 'seventy', 'eighty', 'ninety'];
  function words(n) {
    n = Math.max(0, Math.floor(+n || 0));
    const three = (x) => [x > 99 ? ONES[Math.floor(x / 100)] + ' hundred' : '', x % 100 < 20 ? ONES[x % 100] : TENS[Math.floor((x % 100) / 10)] + (x % 10 ? '-' + ONES[x % 10] : '')].filter(Boolean).join(' ');
    const out = [];
    [[1e9, ' billion'], [1e6, ' million'], [1e3, ' thousand'], [1, '']].forEach(([v, w]) => { const p = Math.floor(n / v) % 1000; if (p) out.push(three(p) + w); });
    const t = out.join(' ') || 'zero';
    return t[0].toUpperCase() + t.slice(1);
  }

  /* ---- signature: strokes drawn on the pad ([[x,y],...]), or 'type' = the name in handwriting. Saved per character ---- */
  let sig = null;
  function art(ks) {
    const all = ks.flat(), xs = all.map((p) => p[0]), ys = all.map((p) => p[1]), x = Math.min(...xs) - 4, y = Math.min(...ys) - 4;
    const d = ks.map((k) => {
      let t = `M${k[0]}`;
      for (let i = 1; i < k.length - 1; i++) t += `Q${k[i]} ${(k[i][0] + k[i + 1][0]) / 2} ${(k[i][1] + k[i + 1][1]) / 2}`;
      const e = k[k.length - 1];
      return t + `L${k.length < 2 ? [e[0] + 1, e[1]] : e}`;
    }).join('');
    return `<svg viewBox="${x} ${y} ${Math.max(...xs) - x + 4} ${Math.max(...ys) - y + 4}" preserveAspectRatio="xMinYMid meet" aria-label="Signature"><path d="${d}"/></svg>`;
  }
  let shutPad = null;
  function pad() {
    return new Promise((done) => {
      const W = 560, H2 = 190, p = document.createElement('div');
      p.id = 'pad';
      p.innerHTML = `<div class="pad"><b>Sign your name</b><span class="s13">Hold the left mouse button and write on the line. It's saved for next time.</span>
        <svg id="pd" viewBox="0 0 ${W} ${H2}" width="${W}" height="${H2}"><line x1="30" x2="${W - 30}" y1="146" y2="146"/><path/></svg>
        <div class="gap10"><button class="btn" data-k="no">Cancel</button><button class="btn" data-k="type">Write it for me</button><div class="grow"></div><button class="btn" data-k="clear">Clear</button><button class="btn pri" data-k="ok" disabled>Use this signature</button></div></div>`;
      document.body.appendChild(p);
      const pd = p.querySelector('#pd'), path = pd.querySelector('path'), ok = p.querySelector('[data-k=ok]');
      let ks = [], cur = null;
      const count = () => ks.reduce((a, k) => a + k.length, 0);
      const at = (e) => { const b = pd.getBoundingClientRect(); return [Math.max(2, Math.min(W - 2, Math.round((e.clientX - b.left) * W / b.width))), Math.max(2, Math.min(H2 - 2, Math.round((e.clientY - b.top) * H2 / b.height)))]; };
      const ink = () => { path.setAttribute('d', ks.map((k) => 'M' + k.join('L') + (k.length < 2 ? 'l1 0' : '')).join('')); ok.disabled = count() < 12; };
      const end = (res) => { shutPad = null; p.remove(); done(res); };
      shutPad = () => end(false);
      pd.onpointerdown = (e) => { if (e.button || ks.length >= 40 || count() >= 1200) return; cur = [at(e)]; ks.push(cur); try { pd.setPointerCapture(e.pointerId); } catch { /* fine without */ } ink(); };
      pd.onpointermove = (e) => { if (!cur || count() >= 1200) return; const q = at(e), l = cur[cur.length - 1]; if (Math.hypot(q[0] - l[0], q[1] - l[1]) >= 3) { cur.push(q); ink(); } };
      pd.onpointerup = pd.onpointercancel = () => { cur = null; };
      p.onclick = (e) => {
        const k = e.target.dataset && e.target.dataset.k;
        if (!k) return;
        if (k === 'clear') { ks = []; ink(); return; }
        if (k === 'no') { end(false); return; }
        sig = k === 'type' ? 'type' : ks;
        post('signature', { sig });
        end(true);
      };
    });
  }
  async function sign(el) {
    if (!sig && !await pad()) return false;
    if (sig !== 'type') el.innerHTML = art(sig);
    el.classList.add('on');
    return true;
  }

  /* ---- the paper ---- */
  function fit(root2) {
    root2.querySelectorAll('.ck-hand, .ck-amt b, .ck-ink, .ck-from b').forEach((el) => {
      let px = parseFloat(getComputedStyle(el).fontSize);
      while (px > 9 && el.scrollWidth > el.clientWidth) el.style.fontSize = (px -= 0.5) + 'px';
    });
  }
  const stamp = '<div class="ck-stamp"><span>DEPOSITED</span><small></small></div>';
  function check(c, me) {
    return `<div class="ck in-up"><div class="ck-in"><div class="ck-f">
      <svg class="ck-rose" viewBox="-260 -260 520 520" aria-hidden="true">${ROSE}</svg>
      <div class="ck-top"><div class="ck-from"><b>${esc(c.job || 'Employer')}</b><span>San Andreas</span></div><div class="ck-bank"><span class="ck-m">${Brand.mark(26)}</span><b>${esc(Brand.name)}</b><i>PAYROLL</i></div><div class="ck-no">${esc(c.no)}<span>Date <u>${day(c.time)}</u></span></div></div>
      <div class="ck-to"><small>Pay to the<br>order of</small><u class="ck-hand">${esc(me)}</u><div class="ck-amt"><b>${fmt(c.amount)}</b></div></div>
      <div class="ck-words"><u class="ck-hand">${words(c.amount)} and 00/100</u></div>
      <div class="ck-bot"><div class="ck-memo"><small>For</small><u class="ck-hand">${esc(c.memo)}</u></div><div class="ck-sig"><u class="ck-ink on still">${esc(c.job || 'Payroll')}</u><small>Authorized signature</small></div></div>
      <div class="ck-micr">052 000 113 · ${esc(String(c.no).padStart(8, '0'))}</div>${stamp}
    </div><div class="ck-b"><div class="ck-end"><small>ENDORSE HERE</small><u class="ck-ink">${esc(me)}</u><small>Do not write below this line</small></div>${stamp}</div></div></div>`;
  }

  /* ---- the scene ---- */
  let box = null;
  const shut = () => { if (shutPad) shutPad(); if (box) { box.remove(); box = null; } };
  async function open() {
    const h = D().heldPay, o = D().payOptions || {};
    if (!h || !h.count || box) return;
    const list = h.list || [], me = (D().player || {}).name || '', signing = o.sign !== false;
    sig = o.signature || sig;
    const s = box = document.createElement('div');
    s.id = 'scene';
    s.innerHTML = `<div class="sc-top"><b>Checks waiting for you</b><button class="btn sm" id="sx">Close</button></div><div class="sc-mid" id="mid"></div>
      <div class="sc-bar"><div class="grow"><div class="small faint">Collected</div><div class="num" id="sum" style="font-size:24px;font-weight:600">${fmt(0)}</div></div><div class="gap10" id="btns"></div></div>`;
    document.body.appendChild(s);
    const $ = (q) => s.querySelector(q), here = () => box === s, mid = $('#mid');
    $('#sx').onclick = shut;
    const ask = (opts) => new Promise((r) => {
      $('#btns').innerHTML = opts.map((x, n) => `<button class="btn${n ? '' : ' pri'}" data-r="${x[0]}">${x[1]}</button>`).join('');
      $('#btns').onclick = (e) => { const b = e.target.closest('[data-r]'); if (b) { $('#btns').innerHTML = ''; r(b.dataset.r); } };
    });
    const pay = async (to, id) => {
      const res = await post('action', { name: 'collectPay', data: { to, id } });
      if (res && res.data) { S.data = res.data; if (S.view === 'bank') render(); }
      if (!res || !res.ok) { toast((res && res.msg) || 'No answer from the bank.', false); return false; }
      return true;
    };
    let sum = 0, left = h.count;
    const count = async (to) => { const from = sum; sum = to; for (let k = 1; k <= 12; k++) { await wait(22); if (!here()) return; $('#sum').textContent = fmt(from + (sum - from) * k / 12); } };

    mid.innerHTML = `<div class="env"><div class="env-c">${list.slice(0, 4).map((_, n) => `<i style="--n:${n}"></i>`).join('')}</div><div class="env-f"><span class="env-m">${Brand.mark(30)}</span><b>${esc(me)}</b><small>${h.count} ${h.count === 1 ? 'check' : 'checks'} inside</small></div><div class="env-p"></div></div>`;
    await ask([['go', 'Open the envelope']]);
    $('.env').classList.add('open');
    await wait(1200);

    let all = null; // set once everything has been paid in one go: the rest is only shown
    for (let i = 0; i < list.length; i++) {
      if (!here()) return;
      const c = list[i];
      mid.innerHTML = `<div class="faint s13">${h.count > 1 ? `${i + 1} of ${h.count}` : '&nbsp;'}</div>${check(c, me)}<div class="pf"><b>${esc(c.memo)}</b><span>Paycheck from ${esc(c.job || 'your job')} · ${when(c.time)}</span></div>`;
      const el = $('.ck');
      fit(el);
      if (all) await wait(350);
      if (signing) {
        if (!all) await ask([['sign', 'Turn over and sign']]);
        if (!here()) return;
        el.classList.add('flip');
        await wait(all ? 350 : 750);
        if (!here()) return;
        if (!await sign(el.querySelector('.ck-b .ck-ink'))) { shut(); return; }
        await wait(all ? 350 : 1100);
        if (!here()) return;
      }
      let how = all;
      if (!how) {
        const opts = [['bank', 'Deposit to checking'], ['cash', 'Take as cash']];
        if (left > 1) opts.push(['allbank', `Deposit all ${left}`], ['allcash', `All ${left} as cash`]);
        const pick = await ask(opts), every = pick.startsWith('all');
        how = every ? pick.slice(3) : pick;
        if (!await pay(how, every ? undefined : c.id)) { shut(); return; }
        if (every) all = how;
      }
      if (!here()) return;
      el.querySelectorAll('.ck-stamp').forEach((x) => { x.firstChild.textContent = how === 'cash' ? 'CASHED' : 'DEPOSITED'; x.lastChild.textContent = `${Brand.name} · ${day()}`; });
      el.classList.add('stamped');
      await wait(all ? 380 : 700);
      if (!here()) return;
      left--;
      await count(sum + c.amount);
      el.classList.add('away');
      await wait(420);
    }
    if (!here()) return;
    if (left > 0 && !all) { // more checks than are shown one by one
      mid.innerHTML = `<div class="sc-done"><span>${ico('stub', 30)}</span><div class="num big">${left} more</div><div class="muted">These are the same kind of paycheck.</div></div>`;
      all = (await ask([['bank', `Deposit the other ${left}`], ['cash', 'Take them as cash']]));
      if (!await pay(all)) { shut(); return; }
    }
    if (!here()) return;
    if (sum < h.total) await count(h.total);
    if (!here()) return;
    mid.innerHTML = `<div class="sc-done"><span>${ico('stub', 30)}</span><div class="num big">${fmt(h.total)}</div><div class="muted">${h.count === 1 ? 'Paycheck collected.' : `All ${h.count} paychecks collected.`}</div></div>`;
    await ask([['ok', 'Done']]);
    shut();
  }
  return {
    open, sign, art, useSign: (v) => { sig = v || sig; }, close: shut, reset: () => { shut(); sig = null; },
    escape: () => { if (shutPad) { shutPad(); return true; } if (box) { shut(); return true; } return false; },
    newSign: async () => { if (await pad()) toast('Signature saved.'); },
  };
})();

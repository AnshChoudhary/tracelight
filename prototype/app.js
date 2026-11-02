(function () {
  'use strict';
  const { apps, pending, catalogue, lookups, destinations, grade, domainInfo, countries: COUNTRY, appTrackers, insights: INS } = window.TL;
  const INFO = (d) => domainInfo[d] || { co: 'Unknown', cat: 'Unknown', cc: 'US', kind: 'shared' };

  /* ───────── helpers ───────── */
  const el = (tag, cls, html) => { const e = document.createElement(tag); if (cls) e.className = cls; if (html != null) e.innerHTML = html; return e; };
  const esc = (s) => String(s).replace(/[&<>"]/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c]));
  const STILL = /[?&]still=1/.test(location.search);
  const reduceMotion = () => STILL || matchMedia('(prefers-reduced-motion: reduce)').matches;
  const RISK = { A: 'Lower risk', B: 'Moderate risk', C: 'Elevated risk', D: 'High risk', F: 'Very high risk' };
  const stripRisk = (v) => { const s = v.replace(/^[^:]+:\s*/, ''); return s.charAt(0).toUpperCase() + s.slice(1); };
  const byId = (id) => apps.find((a) => a.id === id);

  const ICONS = {
    shield: '<path d="M12 3.2l7 2.8v5.2c0 4.4-3 7.9-7 9.6-4-1.7-7-5.2-7-9.6V6l7-2.8z"/>',
    apps: '<rect x="4" y="4" width="6.5" height="6.5" rx="2"/><rect x="13.5" y="4" width="6.5" height="6.5" rx="2"/><rect x="4" y="13.5" width="6.5" height="6.5" rx="2"/><rect x="13.5" y="13.5" width="6.5" height="6.5" rx="2"/>',
    pulse: '<path d="M3 12h3.5l2.5-6 4 13 3-9 1.5 2H21"/>',
    lock: '<rect x="5" y="10.5" width="14" height="10" rx="3"/><path d="M8.5 10.5V8a3.5 3.5 0 017 0v2.5"/>',
    chevR: '<path d="M9.5 6l6 6-6 6"/>', chevL: '<path d="M14.5 5.5L8 12l6.5 6.5"/>', back: '<path d="M19 12H5M11 6l-6 6 6 6"/>',
    search: '<circle cx="11" cy="11" r="6.5"/><path d="M20 20l-4.2-4.2"/>', plus: '<path d="M12 5v14M5 12h14"/>',
    sliders: '<path d="M4 7.5h9M17 7.5h3M4 16.5h3M11 16.5h9"/><circle cx="15" cy="7.5" r="2"/><circle cx="9" cy="16.5" r="2"/>',
    check: '<path d="M5 12.5l4.5 4.5L19 7.5"/>', x: '<path d="M6.5 6.5l11 11M17.5 6.5l-11 11"/>', bang: '<path d="M12 6.5v7M12 17.5h.01"/>',
    link: '<path d="M10 14a4 4 0 005.7 0l3-3a4 4 0 00-5.7-5.7l-1 1"/><path d="M14 10a4 4 0 00-5.7 0l-3 3a4 4 0 005.7 5.7l1-1"/>',
    copy: '<rect x="8" y="8" width="12" height="12" rx="3"/><path d="M16 8V6.5A2.5 2.5 0 0013.5 4h-7A2.5 2.5 0 004 6.5v7A2.5 2.5 0 006.5 16H8"/>',
    ext: '<path d="M8 16L16 8M9.5 8H16v6.5"/>', trash: '<path d="M5 7h14M10 7V5h4v2M7 7l1 12.5h8L17 7"/>',
    user: '<circle cx="12" cy="8.5" r="3.5"/><path d="M5 20c1-4 4-5.5 7-5.5s6 1.5 7 5.5"/>', bell: '<path d="M6 16v-5a6 6 0 0112 0v5l1.5 2h-15L6 16z"/><path d="M10 20.5a2 2 0 004 0"/>',
    eye: '<path d="M2.5 12S6 5.5 12 5.5 21.5 12 21.5 12 18 18.5 12 18.5 2.5 12 2.5 12z"/><circle cx="12" cy="12" r="3"/>', phone: '<rect x="7" y="2.5" width="10" height="19" rx="3"/><path d="M11 18.5h2"/>',
    sms: '<path d="M4 5.5h16v10.5H9.5L5 20V5.5z"/><path d="M8.5 9.5h7M8.5 12.5h4"/>', key: '<circle cx="8" cy="15" r="3.5"/><path d="M10.5 12.5L19 4M16 7l2.5 2.5"/>',
    chart: '<path d="M5 20v-7M10 20V5M15 20v-9M20 20V9"/>',
    moon: '<path d="M19.5 14.5A7.5 7.5 0 019.5 4.5a7.5 7.5 0 1010 10z"/>',
    globe: '<circle cx="12" cy="12" r="8.5"/><path d="M3.5 12h17M12 3.5c2.3 2.4 3.5 5.2 3.5 8.5s-1.2 6.1-3.5 8.5c-2.3-2.4-3.5-5.2-3.5-8.5s1.2-6.1 3.5-8.5z"/>',
    building: '<rect x="5" y="3.5" width="14" height="17" rx="2.5"/><path d="M9 8h2M13 8h2M9 12h2M13 12h2M10.5 20.5v-3h3v3"/>',
    clock: '<circle cx="12" cy="12" r="8.5"/><path d="M12 7.5V12l3 2"/>',
    list: '<path d="M9 6.5h11M9 12h11M9 17.5h11"/><circle cx="4.5" cy="6.5" r=".8"/><circle cx="4.5" cy="12" r=".8"/><circle cx="4.5" cy="17.5" r=".8"/>',
    share: '<path d="M12 14.5V3.5M8 7.5l4-4 4 4"/><path d="M6.5 11v8a1.5 1.5 0 001.5 1.5h8a1.5 1.5 0 001.5-1.5v-8"/>',
  };
  const ic = (n, cls) => `<svg class="${cls || ''}" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">${ICONS[n]}</svg>`;

  /* ───────── springs (Apple-style response/damping, velocity aware) ───────── */
  function spring({ from, to, velocity = 0, response = 0.4, damping = 1, onUpdate, onDone }) {
    if (reduceMotion()) { onUpdate(to); onDone && onDone(); return { stop() {} }; }
    const k = (2 * Math.PI / response) ** 2, c = 4 * Math.PI * damping / response;
    let x = from, v = velocity, last = performance.now(), raf, stopped = false;
    const tick = (now) => {
      if (stopped) return;
      const dt = Math.min((now - last) / 1000, 0.032); last = now;
      const n = Math.max(1, Math.ceil(dt / (1 / 240))), h = dt / n;
      for (let i = 0; i < n; i++) { v += (-k * (x - to) - c * v) * h; x += v * h; }
      if (Math.abs(x - to) < 0.15 && Math.abs(v) < 2) { onUpdate(to); onDone && onDone(); return; }
      onUpdate(x); raf = requestAnimationFrame(tick);
    };
    raf = requestAnimationFrame(tick);
    return { stop() { stopped = true; cancelAnimationFrame(raf); } };
  }
  const project = (v, d = 0.998) => (v / 1000) * d / (1 - d);
  const rubber = (over, dim, c = 0.55) => (over * dim * c) / (dim + c * Math.abs(over));
  function track() { const h = []; return { add(t, p) { h.push([t, p]); while (h.length > 6) h.shift(); }, vel() { if (h.length < 2) return 0; const a = h[0], b = h[h.length - 1]; const dt = (b[0] - a[0]) / 1000; return dt > 0 ? (b[1] - a[1]) / dt : 0; } }; }

  /* ───────── the trace map: light from the phone to where data tries to go ───────── */
  let UID = 0;
  function traceSvg({ on = true, h = 236, device = 'iPhone' } = {}) {
    const W = 330, px = 30, py = h / 2, fx = 150, dx = 234, top = 20, bot = h - 20, n = destinations.length;
    const still = reduceMotion();
    let back = '', front = '', pulses = '', labels = '';
    destinations.forEach((d, i) => {
      const y = top + i * (bot - top) / (n - 1), yF = py + (y - py) * 0.5;
      const s1 = `M${px + 14} ${py} C${px + 64} ${py} ${fx - 56} ${yF} ${fx} ${yF}`;
      const tail = `C${fx + 44} ${yF} ${dx - 46} ${y} ${dx} ${y}`;
      const full = `${s1} ${tail}`, isApp = !d.blocked, stopped = on && !isApp, leak = !on && !isApp;
      const sw = isApp ? 1.2 : (0.9 + (d.blocked / 420) * 1.8);
      if (stopped) {
        back += `<path class="tr-tail" d="M${fx} ${yF} ${tail}"/>`;
        front += `<path class="tr-stop" d="${s1}" style="stroke-width:${sw.toFixed(2)}"/><circle class="tr-hit" cx="${fx}" cy="${yF}" r="3"/>`;
      } else {
        back += `<path class="${leak ? 'tr-leak' : 'tr-pass'}" d="${full}" style="stroke-width:${sw.toFixed(2)}"/>`;
      }
      if (!still && !isApp) for (let k = 0; k < 2; k++) {
        const dur = (stopped ? 1.9 : 2.8) + (i % 3) * 0.27, begin = -(k * dur / 2 + i * 0.37);
        pulses += `<circle class="${leak ? 'tr-leak-pulse' : 'tr-pulse'}" r="2" opacity="0"><animateMotion dur="${dur}s" begin="${begin}s" repeatCount="indefinite" path="${stopped ? s1 : full}"/><animate attributeName="opacity" values="0;1;1;0" keyTimes="0;.12;.8;1" dur="${dur}s" begin="${begin}s" repeatCount="indefinite"/></circle>`;
      }
      const sub = isApp ? `${d.allowed.toLocaleString()} allowed` : on ? `${d.blocked} stopped` : `${d.blocked} getting through`;
      labels += `<g class="tr-dest ${stopped ? 'is-stopped' : leak ? 'is-leak' : 'is-pass'}" data-a="dest" data-v="${d.id}" style="cursor:pointer"><rect class="tr-hitbox" x="${dx - 14}" y="${y - 17}" width="${W - dx + 14}" height="34"/>
        <circle class="tr-dot" cx="${dx}" cy="${y}" r="3.2"/><text class="tr-name" x="${dx + 11}" y="${y - 1}">${d.name}</text><text class="tr-sub" x="${dx + 11}" y="${y + 12}">${sub}</text></g>`;
    });
    const wall = on ? `<line class="tr-wall" x1="${fx}" y1="2" x2="${fx}" y2="${h - 2}"/><text class="tr-wall-l" x="${fx}" y="-4" text-anchor="middle">ON-DEVICE FILTER</text>` : '';
    return `<svg class="trace" viewBox="0 -14 ${W} ${h + 18}" role="img" aria-label="${on ? 'Trackers stopped on this ' + device + ' before reaching Google, Meta, ByteDance and ad networks' : 'Protection is off: trackers are reaching their servers'}">
      ${back}${wall}${front}${pulses}
      <circle class="tr-halo" cx="${px}" cy="${py}" r="24"/><circle class="tr-ring" cx="${px}" cy="${py}" r="12"/><circle class="tr-core" cx="${px}" cy="${py}" r="5"/>
      <text class="tr-dev" x="${px}" y="${py + 30}" text-anchor="middle">This ${device}</text>
      ${labels}
    </svg>`;
  }

  /* ───────── scam checker (local heuristics) ───────── */
  function scamCheck(text) {
    const t = text.toLowerCase(), flags = [];
    const host = ((t.match(/https?:\/\/([^\/\s?#]+)/) || [])[1] || '');
    if (/https?:\/\/(bit\.ly|tinyurl\.com|t\.co|cutt\.ly|rb\.gy|is\.gd)/.test(t)) flags.push('A shortened link hides where it really goes.');
    if (/https?:\/\/\d+\.\d+\.\d+\.\d+/.test(t)) flags.push('The link points to a bare IP address.');
    if (/xn--/.test(t)) flags.push('The address uses look-alike characters.');
    if (/http:\/\//.test(t)) flags.push('The link isn’t encrypted (http).');
    if (/(urgent|suspend|verify your|final notice|within 24|act now|prize|claim your|unpaid|customs fee|delivery fee|fine)/.test(t)) flags.push('It pushes you to act fast or pay a small fee.');
    const brands = { 'emirates post': 'emiratespost.ae', 'dewa': 'dewa.gov.ae', 'aramex': 'aramex.com', 'etisalat': 'etisalat.ae', 'careem': 'careem.com' };
    let mismatch = false;
    Object.keys(brands).forEach((b) => { if (host && t.includes(b) && !host.endsWith(brands[b])) { mismatch = true; flags.push(`It says it’s from ${b.replace(/\b\w/g, (c) => c.toUpperCase())}, but the link isn’t ${brands[b]}.`); } });
    return { level: mismatch || flags.length >= 2 ? 'bad' : flags.length === 1 ? 'warn' : 'ok', flags };
  }

  /* ───────── deletion request letter ───────── */
  const LAWS = { CCPA: { name: 'CCPA / CPRA (California)', ref: 'the California Consumer Privacy Act (CCPA/CPRA)', note: '' }, GDPR: { name: 'GDPR (EU / UK)', ref: 'Article 17 of the General Data Protection Regulation (GDPR)', note: '' }, PDPL: { name: 'UAE PDPL', ref: 'the UAE Personal Data Protection Law (Federal Decree-Law 45/2021)', note: 'The PDPL’s Executive Regulations still weren’t issued as of Oct 2026, so there’s no practical way to enforce this yet. Companies may still honour it.' } };
  const letter = (app, law) => `Subject: Request to delete my personal data (${LAWS[law].name})

To the Data Protection team at ${app.name},

Under ${LAWS[law].ref}, I ask you to:

1. Delete all personal data you hold about me, including data shared with advertising and analytics partners.
2. Stop selling or sharing my personal data.
3. Confirm in writing when this is done, and which third parties were told to delete it.

Account email or phone: [add yours]

If you need to verify my identity, tell me what you need.

Thank you.`;

  /* ═════════════════════════ The phone ═════════════════════════ */
  class Phone {
    constructor(stage, platform) {
      this.stage = stage; this.p = platform; this.ios = platform === 'ios';
      this.scale = 1; this.on = true; this.tabName = 'today'; this.stack = []; this.checked = {}; this.filter = 0; this.query = '';
      this.pendingApps = pending.map((a) => ({ ...a })); this.feed = []; this.feedI = 0; this.lfilter = 0; this.period = 0; this.logQ = ''; this.overrides = {}; this.appAllow = {}; this.unread = 3; this.shareNames = false; this.prefs = { breach: 1, policy: 1, digest: 1 };
      this.build(); this.seedFeed();
      this.timer = setInterval(() => this.tickFeed(), 2600);
      this.startOnboarding();
    }

    q(s) { return this.root.querySelector(s); }
    W() { return this.screen.offsetWidth; }
    dev() { return this.ios ? 'iPhone' : 'phone'; }

    /* ───── DOM ───── */
    build() {
      const ios = this.ios;
      const root = this.root = el('div', `phone ${this.p}`);
      root.innerHTML = `
        <div class="bezel"></div>
        <div class="screen">
          <div class="main">
            ${['today', 'apps', 'activity', 'security'].map((t) => `<div class="tabpage" data-tab="${t}"></div>`).join('')}
            <nav class="tabbar ${ios ? 'glass' : ''}" role="tablist" aria-label="Sections">
              <i class="lens"></i>
              ${[['today', 'Today', 'shield'], ['apps', 'Apps', 'apps'], ['activity', 'Insights', 'chart'], ['security', 'Security', 'lock']].map(([k, l, i]) =>
                `<button role="tab" data-a="tab" data-v="${k}" aria-selected="false"><span class="pillbg">${ic(i)}</span><span>${l}</span></button>`).join('')}
            </nav>
            <button class="fab" data-a="sheet" data-v="add">${ic('plus')}<span>Add app</span></button>
          </div>
          <div class="nav-layer"></div>
          <div class="sheet-layer"></div>
          <div class="toast ${ios ? 'glass' : ''}" role="status"></div>
          <div class="status"><span class="num">9:41</span><span class="r">
            <svg viewBox="0 0 18 12"><rect x="0" y="8" width="3" height="4" rx=".8"/><rect x="5" y="5.5" width="3" height="6.5" rx=".8"/><rect x="10" y="3" width="3" height="9" rx=".8"/><rect x="15" y="0" width="3" height="12" rx=".8"/></svg>
            <svg viewBox="0 0 17 12"><path d="M8.5 2.3c2.3 0 4.4.9 6 2.4l1-1.1A10.3 10.3 0 008.5.8 10.3 10.3 0 001.5 3.6l1 1.1a8.8 8.8 0 016-2.4zm0 3.6c1.4 0 2.6.5 3.6 1.4l1-1.1a7 7 0 00-9.2 0l1 1.1c1-.9 2.2-1.4 3.6-1.4zM8.5 9.2c.7 0 1.3.3 1.8.7L8.5 12 6.7 9.9c.5-.4 1.1-.7 1.8-.7z"/></svg>
            <svg viewBox="0 0 27 12" style="height:12px"><rect x=".5" y=".5" width="22" height="11" rx="3.2" fill="none" stroke="currentColor" opacity=".45"/><rect x="2" y="2" width="17" height="8" rx="2"/><rect x="24" y="4" width="2" height="4" rx="1" opacity=".5"/></svg></span></div>
          ${ios ? '<div class="island"></div>' : '<div class="punch"></div>'}
          <div class="home-ind"></div>
          <div class="onb"></div>
        </div>`;
      this.stage.append(root);
      this.screen = this.q('.screen'); this.main = this.q('.main'); this.navLayer = this.q('.nav-layer'); this.sheetLayer = this.q('.sheet-layer'); this.toastEl = this.q('.toast');
      this.screen.addEventListener('click', (e) => { const t = e.target.closest('[data-a]'); if (t && this.screen.contains(t)) this.act(t.dataset.a, t.dataset.v, t, e); });
      ['today', 'apps', 'activity', 'security'].forEach((t) => this.renderTab(t));
      this.setTab('today', true);
    }

    navbar(title, { actions = '', lead = '' } = {}) {
      if (this.ios) return `<div class="navbar"><div class="fade"></div><div class="row">${lead || '<span style="width:44px"></span>'}<span class="ttl">${esc(title)}</span>${actions || '<span style="width:44px"></span>'}</div></div>`;
      return `<div class="navbar"><div class="row">${lead}<span class="ttl">${esc(title)}</span>${actions}</div></div>`;
    }
    btnIcon(icon, a, v, label) { return `<button class="${this.ios ? 'circle-btn glass' : 'icon-btn'}" data-a="${a}" ${v ? `data-v="${v}"` : ''} aria-label="${label}">${ic(icon)}</button>`; }
    settingsBtn() { return this.btnIcon('sliders', 'sheet', 'settings', 'Settings'); }
    backBtn() { return this.ios ? this.btnIcon('chevL', 'back', '', 'Back') : this.btnIcon('back', 'back', '', 'Back'); }
    largeTitle(t, sub) { return `<h1 class="large">${esc(t)}</h1>${sub ? `<p class="sub-large">${sub}</p>` : ''}`; }
    bindScroll(page) {
      const sc = page.querySelector('.scroll'), nb = page.querySelector('.navbar'); if (!sc || !nb) return;
      sc.addEventListener('scroll', () => nb.classList.toggle('scrolled', sc.scrollTop > (this.ios ? 40 : 4)), { passive: true });
    }
    mono(a, size) { return `<div class="mono ${size || ''}" aria-hidden="true">${a.letter}</div>`; }
    glyph(a, size = 'gs') { return `<span class="g ${size} g-${a.grade}" aria-label="Grade ${a.grade}">${a.grade}</span>`; }

    /* ───── tabs ───── */
    renderTab(t) {
      const page = this.q(`.tabpage[data-tab="${t}"]`);
      page.innerHTML = this[`view_${t}`]();
      this.bindScroll(page);
      if (t === 'apps') this.bindApps(page);
      if (t === 'activity') this.bindActivity(page);
    }
    setTab(t, instant) {
      this.tabName = t;
      this.root.querySelectorAll('.tabpage').forEach((p) => p.classList.toggle('on', p.dataset.tab === t));
      const tabs = [...this.root.querySelectorAll('.tabbar button')], i = tabs.findIndex((b) => b.dataset.v === t);
      tabs.forEach((b, j) => b.setAttribute('aria-selected', j === i));
      this.q('.lens').style.transform = `translateX(${i * 100}%)`;
      this.q('.fab').classList.toggle('show', t === 'apps' && !this.ios);
      if (t === 'today') this.countUp(this.q('.tabpage[data-tab="today"]'));
    }
    countUp(pg) {
      pg.querySelectorAll('[data-count]').forEach((n) => { const to = +n.dataset.count; if (reduceMotion() || !to) { n.textContent = to.toLocaleString(); return; } const t0 = performance.now(); const f = (t) => { const p = Math.min(1, (t - t0) / 1100), e = 1 - Math.pow(1 - p, 4); n.textContent = Math.round(to * e).toLocaleString(); if (p < 1) requestAnimationFrame(f); }; requestAnimationFrame(f); });
    }

    /* ───── Today ───── */
    quickWins() { return [...apps].sort((a, b) => a.score - b.score).slice(0, 3).map((a) => ({ a, f: a.fixes[0], key: `${a.id}:0` })); }
    winsHtml(items, title) {
      const done = items.filter((x) => this.checked[x.key]).length;
      return `<div class="wins" data-keys="${items.map((x) => x.key).join(',')}"><div class="label">${title} <span class="wins-n">${done} of ${items.length} done</span></div>
        <div class="card" style="padding:16px 20px 4px"><div class="progress"><i style="width:${done / items.length * 100}%"></i></div>${items.map((x) => this.stepHtml(x.key, x.t, x.d)).join('')}</div></div>`;
    }
    stepHtml(key, title, desc) { return `<button class="step ${this.checked[key] ? 'done' : ''}" data-a="fix" data-v="${key}" aria-pressed="${!!this.checked[key]}"><span class="check">${ic('check')}</span><span><div class="st">${esc(title)}</div><div class="sd">${esc(desc)}</div></span></button>`; }
    view_today() {
      const avg = Math.round(apps.reduce((s, a) => s + a.score, 0) / apps.length), g = grade(avg);
      const worst = [...apps].sort((a, b) => a.score - b.score).slice(0, 3);
      const risky = apps.filter((a) => a.score < 70).length;
      const counts = 'ABCDF'.split('').map((k) => [k, apps.filter((a) => a.grade === k).length]);
      const date = new Date().toLocaleDateString('en-GB', { weekday: 'long', day: 'numeric', month: 'long' });
      return `${this.navbar('Today', { actions: this.navActions([['bell', 'updates', '', 'Updates', this.unread > 0], ['sliders', 'sheet', 'settings', 'Settings']]) })}
      <div class="scroll">
        ${this.largeTitle('Today', date)}
        <section class="lightbox ${this.on ? '' : 'off'}">
          <div class="lb-head"><div><div class="lb-num num" data-count="${this.on ? 1284 : 0}">${this.on ? '1,284' : '0'}</div>
            <div class="lb-cap">${this.on ? 'trackers stopped today' : 'Protection is paused. Trackers are getting through.'}</div></div>
            <span class="lb-live"><i></i>${this.on ? 'Protected' : 'Paused'}</span></div>
          ${traceSvg({ on: this.on, device: this.ios ? 'iPhone' : 'phone' })}
          <div class="lb-ctrl"><div class="grow"><b>Protection</b><span>${this.on ? 'On. Nothing you browse reaches our servers.' : 'Turn it back on to block trackers.'}</span></div>
            <button class="switch" role="switch" aria-checked="${this.on}" aria-label="Protection" data-a="protect"></button></div>
        </section>
        <div class="label">For you</div>
        <div class="carousel">${this.forYou().map((c) => `<article class="icard"><span class="ic-ico">${ic(c.icon)}</span><h3>${c.title}</h3><p>${c.body}</p><button class="btn sm secondary" data-a="${c.a}" data-v="${c.v}">${c.cta}</button></article>`).join('')}</div>
        <div class="label">Your phone</div>
        <section class="card gradeblock">
          <div class="gb"><span class="g gxl g-${g}" aria-label="Grade ${g}">${g}</span>
            <div><h2>${g === 'C' ? 'Worth tidying up' : g < 'C' ? 'In decent shape' : 'Needs attention'}</h2><p>${risky} of your ${apps.length} reviewed apps are elevated or high risk. Average score ${avg}.</p></div></div>
          <div class="dist" aria-hidden="true">${[...apps].sort((a, b) => b.score - a.score).map((a, i) => `<i class="bg-${a.grade}" style="flex:1;animation-delay:${i * 60}ms"></i>`).join('')}</div>
          <div class="dist-legend">${counts.map(([k, c]) => `<span><b class="g-${k}">${k}</b>${c}</span>`).join('')}</div>
        </section>
        <div class="label">Start here</div>
        <div class="list">${worst.map((a) => this.appRow(a)).join('')}</div>
        ${this.winsHtml(this.quickWins().map(({ a, f, key }) => ({ key, t: `${a.name}: ${f.t.toLowerCase()}`, d: f[this.p] })), 'Quick wins')}
        <p class="foot-note">We rate risk. We never call an app safe.<br><button class="btn link" style="font-size:12.5px;color:inherit" data-a="sheet" data-v="method">How grades work</button></p>
      </div>`;
    }
    forYou() {
      return [
        { icon: 'chart', title: 'Your week in privacy is ready', body: '8,090 trackers stopped, the busiest app, and who wanted your data most.', cta: 'See your week', a: 'digest', v: '' },
        { icon: 'moon', title: 'TikTok was busy overnight', body: '166 tracker lookups between 1 and 5 am, while you weren\u2019t using it.', cta: 'Open TikTok\u2019s report', a: 'report', v: 'tiktok' },
        { icon: 'building', title: 'Meta is inside 2 of your apps', body: 'WhatsApp and Talabat both send data to Meta. We stopped 312 of those lookups today.', cta: 'See the details', a: 'dest', v: 'meta' },
        { icon: 'globe', title: '41% of lookups went to the US', body: 'Most of it is Google and Meta analytics, from apps you use in the UAE.', cta: 'See where it goes', a: 'gotab', v: 'activity' },
        { icon: 'shield', title: 'Protected 12 days in a row', body: 'Your filter hasn\u2019t been off since 21 October.', cta: 'Share your report card', a: 'share', v: '' },
      ];
    }
    appRow(a) { return `<button class="li" data-a="report" data-v="${a.id}">${this.mono(a)}<div class="grow"><div class="t">${a.name}</div><div class="s">${esc(a.why)}</div></div>${this.glyph(a)}${ic('chevR', 'chev')}</button>`; }

    /* ───── Apps ───── */
    segc(labels, i) { return `<div class="segc" role="tablist"><i class="pill" style="left:calc(var(--pad) + ${i} * (100% - 2 * var(--pad)) / ${labels.length});width:calc((100% - 2 * var(--pad)) / ${labels.length})"></i>${labels.map((l, j) => `<button role="tab" aria-selected="${i === j}" data-i="${j}">${l}</button>`).join('')}</div>`; }
    view_apps() {
      return `${this.navbar('Apps', { actions: this.ios ? this.btnIcon('plus', 'sheet', 'add', 'Add an app') : this.settingsBtn() })}
      <div class="scroll">
        ${this.largeTitle('Apps', this.ios ? 'The apps you actually use, recognised from their lookups.' : 'Every app installed on this phone, read with your permission.')}
        <label class="search">${ic('search')}<input type="search" placeholder="Search your apps" aria-label="Search your apps"></label>
        ${this.segc(['All', 'High risk', 'In review'], this.filter)}
        <div class="applist"></div>
        <p class="foot-note">${this.ios ? 'Apps that stay offline never show up.' : 'Missing something?'} <button class="btn link" style="font-size:12.5px" data-a="sheet" data-v="add">Add one by hand</button></p>
      </div>`;
    }
    appRows() {
      const q = this.query.trim().toLowerCase();
      let list = [...apps, ...this.pendingApps];
      if (this.filter === 1) list = list.filter((a) => a.grade && a.score < 55); if (this.filter === 2) list = list.filter((a) => !a.grade);
      if (q) list = list.filter((a) => a.name.toLowerCase().includes(q));
      if (!list.length) return `<div class="card muted" style="text-align:center">No apps${q ? ` match “${esc(q)}”` : ' here'}.</div>`;
      return `<div class="list">${list.map((a) => a.grade ? this.appRow(a)
        : `<div class="li pending">${this.mono(a)}<div class="grow"><div class="t">${a.name}</div><div class="s">Reviewing now${a.seen ? ` · seen ${a.seen}` : ''}</div></div><span class="spin" aria-label="In review"></span></div>`).join('')}</div>`;
    }
    bindApps(page) {
      const list = page.querySelector('.applist'); list.innerHTML = this.appRows();
      const input = page.querySelector('.search input'); input.value = this.query;
      input.addEventListener('input', () => { this.query = input.value; list.innerHTML = this.appRows(); });
      this.bindSeg(page.querySelector('.segc'), (i) => { this.filter = i; list.innerHTML = this.appRows(); });
    }
    bindSeg(seg, cb) {
      const n = seg.querySelectorAll('button').length;
      seg.addEventListener('click', (e) => { const b = e.target.closest('button'); if (!b) return; e.stopPropagation(); const i = +b.dataset.i; seg.querySelectorAll('button').forEach((x, j) => x.setAttribute('aria-selected', j === i)); seg.querySelector('.pill').style.left = `calc(var(--pad) + ${i} * (100% - 2 * var(--pad)) / ${n})`; cb(i); });
    }

    /* ───── Insights ───── */
    view_activity() {
      return `${this.navbar('Insights', { actions: this.settingsBtn() })}
      <div class="scroll">
        ${this.largeTitle('Insights', 'What your apps did, and who they talked to.')}
        ${this.segc(['Today', '7 days', '30 days'], this.period)}
        <div class="ins-body"></div>
      </div>`;
    }
    bindActivity(page) {
      const body = page.querySelector('.ins-body');
      const draw = () => { body.innerHTML = this.insightsBody(); this.bindChart(body.querySelector('.chart')); };
      draw();
      this.bindSeg(page.querySelector('.segc'), (i) => { this.period = i; draw(); });
    }
    insightsBody() {
      const P = INS.periods[this.period], f = P.factor, pct = Math.round(P.stopped / P.total * 100);
      const companies = INS.companies.map(([n, v]) => [n, Math.round(v * f)]);
      const maxC = Math.max(...INS.countries.map((c) => c[1]));
      return `
        <section class="card chartcard">
          <div class="cc-head"><div><div class="cc-k">Lookups</div><div class="cc-n num">${P.total.toLocaleString()}</div></div>
            <div class="cc-r"><b class="num">${P.stopped.toLocaleString()}</b> stopped<br><span>${pct}% of all lookups</span></div></div>
          <div class="chart">${this.chartSvg(P)}<div class="tip"></div></div>
          <div class="cc-legend"><span><i class="lg-all"></i>All lookups</span><span><i class="lg-stop"></i>Stopped</span><span style="margin-left:auto">Drag to explore</span></div>
        </section>
        <div class="label">Most stopped <button class="btn link" style="font-size:13px" data-a="log" data-v="1">See all</button></div>
        <div class="list">${INS.topStopped.slice(0, 5).map(([d, c]) => this.domainRow(d, `${INFO(d).co} · ${INFO(d).cat}`, Math.round(c * f).toLocaleString())).join('')}</div>
        <div class="label">Who your apps talk to</div>
        <section class="card">${this.donut(companies, P.total)}</section>
        <div class="label">Where it goes</div>
        <section class="card" style="padding:6px 18px">${INS.countries.map(([cc, p]) => `<div class="crow"><span class="flag" aria-hidden="true">${COUNTRY[cc][1]}</span><div class="grow"><div class="cr-top"><span>${COUNTRY[cc][0]}</span><b class="num">${p}%</b></div><div class="bar"><i style="width:${p / maxC * 100}%"></i></div></div></div>`).join('')}</section>
        <div class="label">Why we stopped it</div>
        <div class="list">${INS.reasons.map(([n, v, s]) => `<div class="li noicon" style="min-height:58px"><div class="grow"><div class="t">${n}</div><div class="s">${s}</div></div><span class="cnt num">${Math.round(v * f).toLocaleString()}</span></div>`).join('')}</div>
        <div class="label">Everything</div>
        <div class="list"><button class="li" data-a="log" data-v="0"><span class="ti-s">${ic('list')}</span><div class="grow"><div class="t">Every lookup</div><div class="s">Live, searchable, matched to your apps</div></div>${ic('chevR', 'chev')}</button></div>
        <p class="foot-note">Sample data. All of this is worked out on your ${this.dev()}.</p>`;
    }
    chartSvg(P) {
      const W = 330, H = 132, pad = 4, n = P.all.length, max = Math.max(...P.all) * 1.08, base = H - 20;
      const X = (i) => pad + i * (W - 2 * pad) / (n - 1), Y = (v) => base - v / max * (base - 8);
      const path = (arr) => arr.map((v, i) => { if (!i) return `M${X(0).toFixed(1)} ${Y(v).toFixed(1)}`; const x0 = X(i - 1), x1 = X(i), cx = (x0 + x1) / 2; return `C${cx.toFixed(1)} ${Y(arr[i - 1]).toFixed(1)} ${cx.toFixed(1)} ${Y(v).toFixed(1)} ${x1.toFixed(1)} ${Y(v).toFixed(1)}`; }).join(' ');
      this.chartGeo = { W, pad, n, X, Y };
      return `<svg class="csvg" viewBox="0 0 ${W} ${H}" role="img" aria-label="${P.total} lookups, ${P.stopped} stopped">
        <path class="c-area" d="${path(P.all)} L${X(n - 1)} ${base} L${X(0)} ${base} Z"/><path class="c-all" d="${path(P.all)}"/><path class="c-stop" d="${path(P.stop)}"/>
        <line class="c-base" x1="0" x2="${W}" y1="${base}" y2="${base}"/>
        ${P.ticks.map(([i, l]) => `<text class="c-tick" x="${X(i)}" y="${H - 4}" text-anchor="${i === 0 ? 'start' : i === n - 1 ? 'end' : 'middle'}">${l}</text>`).join('')}
        <line class="c-cursor" x1="0" x2="0" y1="0" y2="${base}"/><circle class="c-dot1" r="3.5"/><circle class="c-dot2" r="3.5"/></svg>`;
    }
    bindChart(box) {
      const svg = box.querySelector('svg'), tip = box.querySelector('.tip'), P = INS.periods[this.period], { W, pad, n, X, Y } = this.chartGeo;
      const cur = svg.querySelector('.c-cursor'), d1 = svg.querySelector('.c-dot1'), d2 = svg.querySelector('.c-dot2');
      const show = (e) => {
        const r = svg.getBoundingClientRect(), x = (e.clientX - r.left) / r.width * W;
        const i = Math.max(0, Math.min(n - 1, Math.round((x - pad) / ((W - 2 * pad) / (n - 1)))));
        cur.setAttribute('x1', X(i)); cur.setAttribute('x2', X(i)); d1.setAttribute('cx', X(i)); d1.setAttribute('cy', Y(P.all[i])); d2.setAttribute('cx', X(i)); d2.setAttribute('cy', Y(P.stop[i]));
        svg.classList.add('scrub'); tip.classList.add('on'); tip.style.left = `${Math.max(18, Math.min(82, X(i) / W * 100))}%`;
        tip.innerHTML = `${P.labels[i]} · <b>${P.all[i].toLocaleString()}</b> lookups · <b>${P.stop[i].toLocaleString()}</b> stopped`;
      };
      const hide = () => { svg.classList.remove('scrub'); tip.classList.remove('on'); };
      svg.addEventListener('pointermove', show); svg.addEventListener('pointerdown', show); svg.addEventListener('pointerleave', hide); svg.addEventListener('pointercancel', hide);
    }
    donut(rows, total) {
      const r = 50, C = 2 * Math.PI * r, shades = [100, 70, 48, 32, 20, 10].map((p) => `color-mix(in srgb, var(--text) ${p}%, transparent)`);
      let off = 0;
      const segs = rows.map(([, v], i) => { const len = v / total * C; const s = `<circle cx="66" cy="66" r="${r}" fill="none" stroke="${shades[i]}" stroke-width="16" stroke-dasharray="${Math.max(0, len - 2).toFixed(2)} ${C.toFixed(2)}" stroke-dashoffset="${(-off).toFixed(2)}" transform="rotate(-90 66 66)"/>`; off += len; return s; }).join('');
      const ids = { Google: 'google', Meta: 'meta', ByteDance: 'bytedance' };
      return `<div class="donut"><svg viewBox="0 0 132 132" aria-hidden="true">${segs}<text class="dn-c num" x="66" y="66" text-anchor="middle">${total >= 10000 ? Math.round(total / 1000) + 'k' : total.toLocaleString()}</text><text class="dn-s" x="66" y="82" text-anchor="middle">lookups</text></svg>
        <div class="dleg">${rows.map(([nm, v], i) => `<button ${ids[nm] ? `data-a="dest" data-v="${ids[nm]}"` : 'disabled'}><i style="background:${shades[i]}"></i><span>${nm}</span><b>${Math.round(v / total * 100)}%</b></button>`).join('')}</div></div>`;
    }

    /* ───── Every lookup (pushed) ───── */
    seedFeed() { for (let i = 0; i < 10; i++) this.feed.push({ ...lookups[i], t: i === 0 ? 'now' : `${i * 7}s`, id: i }); this.feedI = 10; }
    isBlocked(d) { const o = this.overrides[d]; return o ? o === 'block' : !!INFO(d).list; }
    domHtml(d) { const r = d.split('.').slice(-2).join('.'); return `<span class="dsub">${esc(d.slice(0, d.length - r.length))}</span>${esc(r)}`; }
    domainRow(d, sub, right, extra = '') { return `<button class="li" data-a="domain" data-v="${d}" ${extra}><div class="mono sm">${INFO(d).co[0]}</div><div class="grow"><div class="t dom">${this.domHtml(d)}</div><div class="s">${sub}</div></div>${right ? `<span class="cnt num">${right}</span>` : ''}${ic('chevR', 'chev')}</button>`; }
    logHtml() {
      return `${this.navbar('Every lookup', { lead: this.backBtn(), actions: this.ios ? '<span style="width:44px"></span>' : '' })}
      <div class="scroll">
        <h1 class="large">Every lookup</h1><p class="sub-large">Live on this ${this.dev()}. Tap one to see where it went.</p>
        <label class="search">${ic('search')}<input type="search" placeholder="Search domains or apps" aria-label="Search domains or apps"></label>
        ${this.segc(['All', 'Stopped', 'Allowed'], this.lfilter)}
        <div class="loglist"></div>
      </div>`;
    }
    logRows() {
      const q = this.logQ.trim().toLowerCase();
      const f = this.feed.filter((x) => (this.lfilter === 0 || (this.lfilter === 1) === this.isBlocked(x.d)) && (!q || x.d.includes(q) || (x.app || '').toLowerCase().includes(q))).slice(0, 40);
      if (!f.length) return `<div class="card muted" style="text-align:center">No lookups${q ? ` match “${esc(q)}”` : ' yet'}.</div>`;
      return `<div class="list">${f.map((x) => this.domainRow(x.d, `${this.isBlocked(x.d) ? '<b class="st">Stopped</b>' : 'Allowed'} · ${x.app ? esc(x.app) + (x.kind === 'shared' ? ' (likely)' : '') : 'No app match'} · ${x.t === 'now' ? 'now' : x.t + ' ago'}`, '', `data-f="${x.id}"`).replace('class="li"', `class="li logrow ${x.fresh ? 'new' : ''}"`)).join('')}</div>`;
    }
    openLog(filter) {
      this.lfilter = +filter || 0; this.logQ = '';
      const pg = this.push(this.logHtml()), list = pg.querySelector('.loglist'), draw = () => { list.innerHTML = this.logRows(); };
      draw(); this.logPage = pg; this.drawLog = draw;
      pg.querySelector('.search input').addEventListener('input', (e) => { this.logQ = e.target.value; this.feed.forEach((x) => { x.fresh = false; }); draw(); });
      this.bindSeg(pg.querySelector('.segc'), (i) => { this.lfilter = i; this.feed.forEach((x) => { x.fresh = false; }); draw(); });
    }
    tickFeed() {
      if (!this.root.isConnected) return clearInterval(this.timer);
      if (!this.on) return;
      this.feed.forEach((x) => { x.fresh = false; x.t = x.t === 'now' ? '3s' : `${parseInt(x.t, 10) + 3}s`; });
      this.feed.unshift({ ...lookups[this.feedI % lookups.length], t: 'now', id: this.feedI++, fresh: true }); this.feed = this.feed.slice(0, 40);
      if (this.logPage && this.stack[this.stack.length - 1] === this.logPage && !this.sheetLayer.children.length) this.drawLog();
    }

    /* ───── Security ───── */
    checks() {
      return this.ios
        ? [['Screen lock', 'Passcode is set', 1], ['Face ID', 'On for unlock and payments', 1], ['Find My', 'Turned on', 1], ['iOS update', 'An update is waiting to install', 0], ['App tracking', '2 apps can still ask to track you', 0], ['Stolen Device Protection', 'Turned on', 1], ['Auto-Lock', 'After 30 seconds', 1]]
        : [['Screen lock', 'PIN is set', 1], ['Play Protect', 'Scanning apps', 1], ['Find Hub', 'Turned on', 1], ['Security update', 'Last patch is 2 months old', 0], ['Advertising ID', 'Still switched on', 0], ['Unknown apps', 'No app can install others', 1], ['Auto-lock', 'After 30 seconds', 1]];
    }
    view_security() {
      const ch = this.checks(), ok = ch.filter((c) => c[2]), warn = ch.filter((c) => !c[2]);
      const row = (c) => `<div class="li noicon"><span class="sdot ${c[2] ? 'ok' : 'warn'}">${ic(c[2] ? 'check' : 'bang')}</span><div class="grow"><div class="t">${c[0]}</div><div class="s">${c[1]}</div></div>${c[2] ? '' : `<button class="btn sm secondary" data-a="osfix" data-v="${esc(c[0])}">Fix</button>`}</div>`;
      return `${this.navbar('Security', { actions: this.settingsBtn() })}
      <div class="scroll">
        ${this.largeTitle('Security', 'Your phone’s settings and your data, in one place.')}
        <section class="card"><div class="ch-top"><span class="big num">${ok.length}<small>/${ch.length}</small></span><div><h2>checks look good</h2><p>Read from ${this.ios ? 'iPhone' : 'Android'} settings. Nothing is uploaded.</p></div></div>
          <div class="ticks" aria-hidden="true">${ch.map((c) => `<i class="${c[2] ? '' : 'w'}"></i>`).join('')}</div></section>
        <div class="label">Needs attention <span>${warn.length}</span></div>
        <div class="list">${warn.map(row).join('')}</div>
        <div class="label">Tools</div>
        <div class="tiles">${[['scam', 'sms', 'Scam checker', 'Paste a text or link you didn’t expect'], ['deletion', 'trash', 'Delete my data', 'Ready-made GDPR, CCPA and PDPL requests'], ['accounts', 'key', 'Connected accounts', 'Remove old Google, Apple and Meta sign-ins'], ['breach', 'bell', 'Breach alerts', 'Hear when an app you use is breached', true]]
          .map(([k, i, t, s, paid]) => `<button class="tile" data-a="sheet" data-v="${k}"><span class="ti">${ic(i)}</span><span><b>${t}${paid ? '<span class="paid">Paid</span>' : ''}</b><span>${s}</span></span></button>`).join('')}</div>
        <div class="label">Looking good <span>${ok.length}</span></div>
        <div class="list">${ok.map(row).join('')}</div>
        <p class="foot-note">Sample values for the prototype.</p>
      </div>`;
    }

    /* ───── Report card (pushed) ───── */
    reportHtml(a) {
      const g = a.grade;
      return `${this.navbar(a.name, { lead: this.backBtn(), actions: this.btnIcon('share', 'share', a.id, 'Share report') })}
      <div class="scroll">
        <div class="r-id">${this.mono(a)}<div><div class="t">${a.name}</div><div class="s mono-t" style="font-size:12px">${a.pkg}</div></div></div>
        <div class="r-hero"><span class="g gxxl g-${g}" aria-label="Grade ${g}">${g}</span><div class="meta"><div class="risk g-${g}">${RISK[g]}</div><div class="sc num">${a.score}<small> / 100</small></div></div></div>
        <p class="r-verdict">${esc(stripRisk(a.verdict))}</p>
        <div class="label">How the score adds up</div><div class="card scorebar" style="padding:16px 16px 6px">
          <div class="sb-track"><div class="sb-keep bg-${g}" style="flex:${a.score}">${a.score}</div>${a.deductions.map(([, p]) => `<div class="sb-cut" style="flex:${p}">−${p}</div>`).join('')}</div>
          <div class="ded-list">${a.deductions.map(([l, p]) => `<div class="ded"><span>${esc(l)}</span><b>−${p}</b></div>`).join('')}</div>
          <p style="margin:4px 0 10px"><button class="btn link" data-a="sheet" data-v="method">How grades work</button></p></div>
        <div class="label">What it knows about you</div>
        <div class="chips">${a.knows.map((k) => `<span class="chip">${esc(k)}</span>`).join('')}</div>
        <div class="label">What we found</div>
        <div class="card" style="padding:6px 20px"><ol class="findings">${a.findings.map((f) => `<li><span>${esc(f)}</span></li>`).join('')}</ol></div>
        <div class="label">The evidence</div>
        <div class="card" style="padding:6px 20px"><dl class="kv">
          <div><dt>Trackers</dt><dd>${a.trackers ? esc(a.trackers) : '<span class="nc">Not checked yet</span>'}</dd></div>
          <div><dt>Breaches and fines</dt><dd>${esc(a.breaches)}</dd></div>
          <div><dt>What it says vs what it does</dt><dd>${esc(a.says)}</dd></div></dl></div>
        ${this.trackersHtml(a)}
        ${this.winsHtml(a.fixes.map((f, i) => ({ key: `${a.id}:${i}`, t: f.t, d: f[this.p] })), 'Fix it')}
        <div class="label">Sources</div>
        <div class="list">${a.sources.map((s) => `<button class="li noicon" data-a="src" style="min-height:52px">${ic('link', 'chev')}<span class="grow" style="font-size:15px">${esc(s)}</span>${ic('ext', 'chev')}</button>`).join('')}</div>
        <p class="foot-note">Static analysis finds tracker code; it doesn’t prove a tracker is active. We rate risk. We never call an app safe.</p>
      </div>
      <div class="actionbar ${this.ios ? 'glass' : ''}"><button class="btn" data-a="deletion" data-v="${a.id}">${ic('trash')} Ask ${a.name} to delete my data</button></div>`;
    }

    trackersHtml(a) {
      const list = appTrackers[a.id] || [];
      return `<div class="label">Trackers it contacted today <span>${list.reduce((s, x) => s + x[2], 0)} lookups</span></div>
        <div class="list">${list.map(([d, co, c]) => `<div class="li trk"><button class="trk-main" data-a="domain" data-v="${d}" data-app="${a.name}"><div class="mono sm">${co[0]}</div><span class="grow"><div class="t dom">${this.domHtml(d)}</div><div class="s">${co} \u00b7 ${c} lookups</div></span></button>
          <button class="switch" role="switch" aria-checked="${!this.appAllow[a.id + '|' + d]}" data-a="trk" data-v="${a.id}|${d}" aria-label="Block ${d} for ${a.name}"></button></div>`).join('')}</div>
        <p class="hint">On means blocked. Switch one off to let it through for ${a.name} only.</p>`;
    }

    /* ───── Engagement: updates, notifications, weekly digest, share ───── */
    navActions(btns) {
      const b = ([i, a, v, l, badge]) => `<button class="${this.ios ? '' : 'icon-btn'}" data-a="${a}" ${v ? `data-v="${v}"` : ''} aria-label="${l}">${ic(i)}${badge ? '<i class="badge"></i>' : ''}</button>`;
      return this.ios ? `<div class="capsule glass">${btns.map(b).join('')}</div>` : btns.map(b).join('');
    }
    updates() {
      return [
        { n: 1, icon: 'list', t: 'Talabat changed its privacy policy', b: 'It now says your order history may be used to improve AI features.', time: '2h', a: 'sheet', v: 'policy' },
        { n: 1, icon: 'chart', t: 'Your week in privacy is ready', b: '8,090 trackers stopped. See who wanted your data most.', time: 'Sun', a: 'digest' },
        { n: 1, icon: 'shield', t: 'New tracker in Truecaller', b: 'It started contacting app.adjust.com on Friday. We stopped it.', time: 'Fri', a: 'report', v: 'truecaller' },
        { icon: 'apps', t: 'New app spotted: Noon', b: 'Recognised from its lookups. Its review is in progress.', time: 'Thu', a: 'gotab', v: 'apps' },
        { icon: 'bell', t: 'TikTok’s grade dropped to D', b: 'A €530M regulator fine now counts toward its score.', time: '27 Oct', a: 'report', v: 'tiktok' },
      ];
    }
    openUpdates() {
      this.unread = 0; this.root.querySelectorAll('.badge').forEach((x) => x.remove());
      const row = (u) => `<button class="li upd" data-a="${u.a}" ${u.v ? `data-v="${u.v}"` : ''}><span class="ti-s">${ic(u.icon)}</span><div class="grow"><div class="u-top"><span class="t">${u.t}</span><time>${u.time}</time></div><div class="u-b">${u.b}</div></div>${u.n ? '<i class="unread" aria-label="New"></i>' : ''}</button>`;
      const all = this.updates();
      this.push(`${this.navbar('Updates', { lead: this.backBtn(), actions: this.ios ? '<span style="width:44px"></span>' : '' })}
        <div class="scroll"><h1 class="large">Updates</h1><p class="sub-large">What changed in the apps you use.</p>
          <div class="label">New</div><div class="list">${all.filter((u) => u.n).map(row).join('')}</div>
          <div class="label">Earlier</div><div class="list">${all.filter((u) => !u.n).map(row).join('')}</div>
          <p class="foot-note"><button class="btn link" style="font-size:13px" data-a="sheet" data-v="notifs">Choose what we notify you about</button></p></div>`);
    }
    sheet_policy() {
      this.openSheet('Talabat’s policy changed', `<p class="muted" style="margin-top:0">Changed on 30 October. We re-read the whole policy for you; here’s what’s different.</p>
        <div class="card diff">
          <div class="df add"><span>+</span><p>We may use your order history and in-app activity to <b>develop and improve AI features</b>.</p></div>
          <div class="df add"><span>+</span><p>We may share data with <b>other companies in our group</b> for the same purpose.</p></div>
          <div class="df del"><span>−</span><p>We do not use your personal data to train machine learning models.</p></div></div>
        <div class="label">What it means for its grade</div>
        <div class="card"><div style="display:flex;gap:14px;align-items:center"><span class="g g-C">C</span><p style="margin:0" class="muted">Still <b style="color:var(--text)">65</b>. AI training isn’t in our rubric yet, so we flag it here instead of guessing a penalty.</p></div></div>
        <div style="display:grid;gap:12px;margin-top:18px;justify-items:center"><button class="btn" data-a="policyopt">Opt out of AI use</button><button class="btn link" data-a="report" data-v="talabat">Open Talabat’s report</button></div>
        <p class="foot-note">Sample change for the prototype.</p>`);
    }
    sheet_notifs() {
      const rows = [['breach', 'Breaches in apps you use', 'Within a day of a public notice'], ['policy', 'Privacy policy changes', 'When an app changes what it collects'], ['tracker', 'New trackers in your apps', 'When an app starts contacting a new one'], ['digest', 'Weekly digest', 'Sundays at 6 pm'], ['newapp', 'New apps spotted', 'The first time we recognise an app']];
      this.openSheet('Notifications', `<p class="muted" style="margin-top:0">Only things that change your risk. You pick.</p>
        <div class="list">${rows.map(([k, t, s]) => `<div class="li noicon"><div class="grow"><div class="t">${t}</div><div class="s">${s}</div></div><button class="switch" role="switch" aria-checked="${!!this.prefs[k]}" data-a="pref" data-v="${k}" aria-label="${t}"></button></div>`).join('')}</div>
        <p class="foot-note">We never send marketing notifications. Focus and quiet hours are respected.</p>`);
    }
    notify(n) {
      const old = this.q('.notif'); if (old) old.remove();
      const w = el('button', `notif ${this.ios ? 'glass' : ''}`, `<span class="nf-ico"><span class="po-mark"></span></span><span class="nf-b"><span class="nf-h"><b>Tracelight</b><span>now</span></span><span class="nf-t">${n.t}</span><span class="nf-s">${n.b}</span></span>`);
      w.dataset.a = n.a; if (n.v) w.dataset.v = n.v;
      this.screen.append(w);
      let y = -150, anim = null; const set = (v) => { y = v; w.style.transform = `translateY(${v}px)`; };
      const go = (to, vel = 0, done) => { anim && anim.stop(); anim = spring({ from: y, to, velocity: vel, response: 0.5, damping: to === 0 ? 0.82 : 1, onUpdate: set, onDone: done }); };
      const dismiss = (vel) => go(-170, vel, () => w.remove());
      set(-150); go(0);
      const tr = track(); let st = null; const py = (e) => e.clientY / this.scale;
      w.addEventListener('pointerdown', (e) => { st = { y0: py(e), base: y }; tr.add(performance.now(), y); w.setPointerCapture(e.pointerId); });
      w.addEventListener('pointermove', (e) => { if (!st) return; let ny = st.base + py(e) - st.y0; if (ny > 0) ny = rubber(ny, 120); tr.add(performance.now(), ny); set(ny); });
      w.addEventListener('pointerup', () => { if (!st) return; st = null; const v = tr.vel(); if (y + project(v, 0.99) < -40) { w.dataset.gone = '1'; dismiss(v); } else go(0, v); });
      if (!STILL) setTimeout(() => { if (w.isConnected && !w.dataset.gone) dismiss(0); }, 6500);
    }
    NOTES() {
      return { policy: { t: 'Talabat changed its privacy policy', b: 'It now says your order history may train AI features. See what changed.', a: 'sheet', v: 'policy' },
        tracker: { t: 'New tracker in Truecaller', b: 'It started contacting app.adjust.com. We stopped it.', a: 'report', v: 'truecaller' },
        digest: { t: 'Your week in privacy', b: '8,090 trackers stopped. See who wanted your data most.', a: 'digest' } };
    }

    openDigest() {
      this.closeSheets(); const old = this.q('.story'); if (old) old.remove();
      const done = Object.values(this.checked).filter(Boolean).length, dev = this.dev();
      const days = [['T', 120], ['W', 150], ['T', 190], ['F', 140], ['S', 170], ['S', 210], ['M', 160]];
      const slides = [
        `<p class="st-k">Your week · 26 Oct – 1 Nov</p><div class="st-big num">8,090</div><h1>trackers stopped before they left your ${dev}.</h1><p class="st-l">6% more than last week, mostly from TikTok and Truecaller.</p>`,
        `<p class="st-k">Busiest tracker app</p><h1 class="st-name">TikTok</h1><div class="st-big num">1,140</div><p class="st-l">tracker lookups this week. Most came between 1 and 5 am, while you weren’t using it.</p>
          <div class="st-days">${days.map(([d, v]) => `<div><i style="height:${18 + (v - 120) / 90 * 82}%;opacity:${v === 210 ? 1 : 0.55}"></i><span>${d}</span></div>`).join('')}</div>`,
        `<p class="st-k">Who wanted your data most</p><h1 class="st-name">Google</h1><div class="st-rank">${[['Google', 38], ['Meta', 22], ['ByteDance', 11], ['Apple', 12]].sort((a, b) => b[1] - a[1]).map(([n, p]) => `<div><span>${n}</span><b class="num">${p}%</b><i><em style="width:${p / 38 * 100}%"></em></i></div>`).join('')}</div><p class="st-l">Mostly analytics SDKs built into Careem, Talabat and Truecaller.</p>`,
        done ? `<p class="st-k">You took action</p><div class="st-big num">${done}</div><h1>${done === 1 ? 'fix' : 'fixes'} done this week.</h1><p class="st-l">Each one shuts a door an app had left open.</p>`
          : `<p class="st-k">One thing to try</p><h1>Three quick wins take about two minutes.</h1><p class="st-l">Turning off tracking for TikTok alone would have stopped hundreds of requests from even being made.</p><button class="btn st-cta" data-a="storyfix">Show me</button>`,
        `<p class="st-k">Your phone</p><span class="g gxxl g-C st-grade">C</span><h1>Same as last week.</h1><p class="st-l">4 of 5 apps are elevated or high risk. Grades only move when apps change what they do.</p>
          <div class="st-ctas"><button class="btn st-cta" data-a="share" data-v="">Share your week</button><button class="btn st-cta ghostw" data-a="closestory">Done</button></div>`,
      ];
      const o = el('div', 'story', `<div class="st-bars">${slides.map(() => '<i><b></b></i>').join('')}</div><button class="xbtn st-x" data-a="closestory" aria-label="Close">${ic('x')}</button>
        <div class="st-slides">${slides.map((s) => `<section class="st-slide">${s}</section>`).join('')}</div><button class="st-prev" data-a="storynav" data-v="-1" aria-label="Previous"></button><button class="st-next" data-a="storynav" data-v="1" aria-label="Next"></button>`);
      this.screen.append(o); this.root.classList.add('dark-top'); this.storyI = -1; this.storyGo(0);
    }
    storyGo(i) {
      const o = this.q('.story'); if (!o) return; const n = o.querySelectorAll('.st-slide').length;
      if (i >= n) return this.closeStory(); i = Math.max(0, i); this.storyI = i;
      o.querySelectorAll('.st-slide').forEach((s, j) => { s.classList.toggle('on', j === i); s.classList.toggle('past', j < i); });
      o.querySelectorAll('.st-bars i').forEach((b, j) => { b.className = j < i ? 'done' : j === i ? 'run' : ''; });
      clearTimeout(this.storyT); if (!STILL && i < n - 1) this.storyT = setTimeout(() => this.storyGo(this.storyI + 1), 6000);
    }
    closeStory() { clearTimeout(this.storyT); const o = this.q('.story'); this.root.classList.remove('dark-top'); if (!o) return; o.classList.add('out'); setTimeout(() => o.remove(), STILL ? 0 : 260); }

    sheet_share(appId) {
      const a = appId && byId(appId);
      const draw = (w) => { w.querySelector('.poster').innerHTML = a ? this.posterApp(a) : this.posterPhone(this.shareNames); };
      this.openSheet(a ? 'Share this report' : 'Share your report card', `<div class="poster"></div>
        ${a ? '' : `<div class="list" style="margin-top:14px"><div class="li noicon"><div class="grow"><div class="t">Show app names</div><div class="s">Off keeps which apps you use private</div></div><button class="switch" role="switch" aria-checked="${!!this.shareNames}" data-a="sharenames" aria-label="Show app names"></button></div></div>`}
        <div class="sh-acts"><button class="btn" data-a="sharego">${ic('share')} Share</button><button class="btn secondary" data-a="saveimg">Save image</button></div>`, { onMount: draw });
      this.redrawPoster = () => { const w = this.sheetLayer.querySelector('.sheet-wrap:last-child'); if (w) draw(w); };
    }
    posterPhone(names) {
      const counts = 'ABCDF'.split('').map((k) => [k, apps.filter((x) => x.grade === k).length]);
      return `<div class="po-top"><span class="po-mark"></span>Tracelight<span class="po-date">2 Nov 2026</span></div>
        <div class="po-hero"><span class="g gxl g-C">C</span><div><div class="po-k">My phone’s privacy grade</div><div class="po-v">Worth tidying up</div></div></div>
        <div class="po-stats"><div><b class="num">1,284</b><span>trackers stopped today</span></div><div><b class="num">38%</b><span>of lookups went to Google</span></div></div>
        <div class="po-apps">${names ? [...apps].sort((x, y) => x.score - y.score).map((x) => `<div><span>${x.name}</span><span class="g g-${x.grade}">${x.grade}</span></div>`).join('') : `<div class="po-counts">${counts.map(([k, c]) => `<span><b>${k}</b> ${c}</span>`).join('')}</div>`}</div>
        <div class="po-foot">Checked on my ${this.dev()}. Nothing left it.</div>`;
    }
    posterApp(a) {
      return `<div class="po-top"><span class="po-mark"></span>Tracelight<span class="po-date">2 Nov 2026</span></div>
        <div class="po-hero"><span class="g gxl g-${a.grade}">${a.grade}</span><div><div class="po-k">${a.name} · ${RISK[a.grade].toLowerCase()}</div><div class="po-v">${a.score} out of 100</div></div></div>
        <p class="po-verdict">${esc(stripRisk(a.verdict))}</p>
        <div class="po-apps">${a.deductions.map(([l, p]) => `<div><span>${esc(l)}</span><b class="num">−${p}</b></div>`).join('')}</div>
        <div class="po-foot">Every grade links to its evidence. tracelight.app</div>`;
    }
    popAll() { this.navLayer.innerHTML = ''; this.stack = []; this.main.style.transform = ''; this.main.style.opacity = ''; }

    /* ───── nav stack ───── */
    setNavX(pg, x) {
      const W = this.W(), t = x / W;
      if (this.ios) { pg.style.transform = `translateX(${x}px)`; const below = this.stack.length > 1 ? this.stack[this.stack.length - 2] : this.main; below.style.transform = `translateX(${-(1 - t) * W * 0.28}px)`; below.style.opacity = String(1 - (1 - t) * 0.25); }
      else { pg.style.transform = `translateX(${x * 0.1}px)`; pg.style.opacity = String(1 - t); }
    }
    push(html) {
      const pg = el('div', 'pushed', html); this.navLayer.append(pg); this.stack.push(pg); this.bindScroll(pg);
      const W = this.W(); this.setNavX(pg, W);
      spring({ from: W, to: 0, response: this.ios ? 0.5 : 0.4, damping: 1, onUpdate: (x) => this.setNavX(pg, x) });
      if (this.ios) this.bindEdge(pg);
      return pg;
    }
    pop() {
      const pg = this.stack[this.stack.length - 1]; if (!pg || pg.dataset.closing) return; pg.dataset.closing = '1';
      spring({ from: this.curX(pg), to: this.W(), response: 0.38, damping: 1, onUpdate: (x) => this.setNavX(pg, x), onDone: () => this.finishPop(pg) });
    }
    curX(pg) { const m = /translateX\((-?[\d.]+)px\)/.exec(pg.style.transform); const v = m ? parseFloat(m[1]) : 0; return this.ios ? v : v / 0.1; }
    finishPop(pg) { const below = this.stack.length > 1 ? this.stack[this.stack.length - 2] : this.main; this.stack = this.stack.filter((p) => p !== pg); pg.remove(); below.style.transform = ''; below.style.opacity = ''; }
    bindEdge(pg) {
      let st = null; const tr = track();
      const local = (e) => (e.clientX - this.screen.getBoundingClientRect().left) / this.scale;
      pg.addEventListener('pointerdown', (e) => { if (local(e) > 28 || pg.dataset.closing) return; st = { id: e.pointerId, x0: local(e) }; pg.setPointerCapture(e.pointerId); tr.add(performance.now(), 0); });
      pg.addEventListener('pointermove', (e) => { if (!st || e.pointerId !== st.id) return; const x = Math.max(0, local(e) - st.x0); tr.add(performance.now(), x); this.setNavX(pg, x); });
      const end = (e) => { if (!st || e.pointerId !== st.id) return; st = null; const W = this.W(), cur = this.curX(pg), v = tr.vel(), to = cur + project(v, 0.99) > W / 2 ? W : 0;
        if (to === W) pg.dataset.closing = '1';
        spring({ from: cur, to, velocity: v, response: 0.38, damping: 0.9, onUpdate: (x) => this.setNavX(pg, x), onDone: () => { if (to === W) this.finishPop(pg); } }); };
      pg.addEventListener('pointerup', end); pg.addEventListener('pointercancel', end);
    }

    /* ───── sheets ───── */
    openSheet(title, body, { onMount } = {}) {
      const wrap = el('div', 'sheet-wrap'); wrap.innerHTML = `<div class="scrim"></div><div class="sheet" role="dialog" aria-label="${esc(title)}"><div class="sheet-head"><i class="grabber"></i><div class="row"><h3>${esc(title)}</h3><button class="xbtn" data-a="closesheet" aria-label="Close">${ic('x')}</button></div></div><div class="sheet-body">${body}</div></div>`;
      this.sheetLayer.append(wrap);
      const sheet = wrap.querySelector('.sheet'), scrim = wrap.querySelector('.scrim'), head = wrap.querySelector('.sheet-head');
      const op = +getComputedStyle(this.root).getPropertyValue('--scrim') || 0.3;
      let h = sheet.offsetHeight + 16, y = h, anim = null;
      const set = (v) => { y = v; sheet.style.transform = `translateY(${v}px)`; scrim.style.opacity = String(Math.max(0, Math.min(1, 1 - v / h)) * op); };
      const go = (to, v = 0, after) => { anim && anim.stop(); anim = spring({ from: y, to, velocity: v, response: to === 0 ? 0.44 : 0.34, damping: to === 0 && Math.abs(v) > 300 ? 0.85 : 1, onUpdate: set, onDone: after }); };
      set(h); go(0);
      wrap.close = () => { if (wrap.dataset.closing) return; wrap.dataset.closing = '1'; go(h + 20, 0, () => wrap.remove()); };
      scrim.addEventListener('click', wrap.close);
      const tr = track(); let drag = null;
      const py = (e) => (e.clientY - this.screen.getBoundingClientRect().top) / this.scale;
      head.addEventListener('pointerdown', (e) => { if (e.target.closest('.xbtn')) return; anim && anim.stop(); head.setPointerCapture(e.pointerId); drag = { id: e.pointerId, off: py(e) - y }; tr.add(performance.now(), y); });
      head.addEventListener('pointermove', (e) => { if (!drag || e.pointerId !== drag.id) return; let ny = py(e) - drag.off; if (ny < 0) ny = rubber(ny, 200); tr.add(performance.now(), ny); set(ny); });
      const up = (e) => { if (!drag || e.pointerId !== drag.id) return; drag = null; const v = tr.vel(); if (y + project(v, 0.99) > h * 0.5) { wrap.dataset.closing = '1'; go(h + 20, v, () => wrap.remove()); } else go(0, v); };
      head.addEventListener('pointerup', up); head.addEventListener('pointercancel', up);
      onMount && onMount(wrap);
      return wrap;
    }
    closeSheets() { this.sheetLayer.querySelectorAll('.sheet-wrap').forEach((w) => w.close && w.close()); }

    sheet_settings() {
      this.openSheet('Settings', `
        <div class="list"><div class="li noicon"><div class="grow"><div class="t">Protection</div><div class="s">Block trackers on this ${this.dev()}</div></div><button class="switch" role="switch" aria-checked="${this.on}" data-a="protect" aria-label="Protection"></button></div></div>
        <div class="label">How we see your apps</div>
        <div class="card"><p style="margin:0">${this.ios ? '<b>Apps you actually use.</b> We recognise them from the lookups your iPhone makes. iPhone doesn’t let any app list what’s installed, so we never claim to see everything.' : '<b>Every installed app.</b> Android lets a security app read the app list, with your permission. If you say no, we fall back to recognising apps from their lookups.'}</p></div>
        <div class="label">Privacy</div>
        <div class="card"><p style="margin:0"><b>We never see your phone.</b> Filtering and matching happen on the device. No account, and no traffic through our servers.</p></div>
        <div class="label">About</div>
        <div class="list"><button class="li noicon" data-a="sheet" data-v="method"><div class="grow"><div class="t">How grades work</div></div>${ic('chevR', 'chev')}</button><button class="li noicon" data-a="sheet" data-v="notifs"><div class="grow"><div class="t">Notifications</div></div>${ic('chevR', 'chev')}</button><button class="li noicon" data-a="replay"><div class="grow"><div class="t">Replay the welcome</div></div>${ic('chevR', 'chev')}</button></div>`);
    }
    sheet_method() {
      const rows = [['Ad or ad-capable SDKs', '−10, or −25 above 10'], ['Says it tracks you across apps, or shows third-party ads', '−10'], ['Sensitive data: precise location, contacts, texts, calls, face, voice or typing', '−10 to −15'], ['Fine or breach in the last 5 years', '−15, or −5 if older'], ['Sends data to a country a regulator found unsafe', '−15'], ['Says one thing, does another (with evidence)', '−20']];
      this.openSheet('How grades work', `
        <p class="muted" style="margin-top:0">Every app starts at 100. We only subtract what we can show you evidence for.</p>
        <div class="bands">${[['A', '85+'], ['B', '70–84'], ['C', '55–69'], ['D', '40–54'], ['F', '<40']].map(([g, r]) => `<div><span class="g g-${g}">${g}</span><span>${r}</span></div>`).join('')}</div>
        <div class="card" style="padding:4px 20px">${rows.map(([s, d], i) => `<div class="ded" style="${i === rows.length - 1 ? 'border:0' : ''}"><span>${s}</span><b style="white-space:nowrap">${d}</b></div>`).join('')}</div>
        <div class="label">Our promises</div>
        <div class="list">${['Every grade links to its evidence.', 'This method is public.', 'We rate risk. We never call an app safe.'].map((t) => `<div class="li noicon" style="min-height:52px"><span class="sdot ok">${ic('check')}</span><span class="grow">${t}</span></div>`).join('')}</div>`);
    }
    sheet_add() {
      const have = new Set([...apps, ...this.pendingApps].map((a) => a.id));
      const draw = (wrap, q = '') => { const l = wrap.querySelector('.addlist'); const items = catalogue.filter((c) => !have.has(c.id) && c.name.toLowerCase().includes(q.toLowerCase())); l.innerHTML = items.length ? `<div class="list">${items.map((c) => `<button class="li" data-a="addapp" data-v="${c.id}">${this.mono(c)}<div class="grow"><div class="t">${c.name}</div><div class="s">${this.ios ? 'iPhone and Android versions paired' : 'Matched on package name'}</div></div><span class="btn sm secondary" style="pointer-events:none">Add</span></button>`).join('')}</div>` : '<p class="muted" style="text-align:center;padding:20px">No match. Try another name.</p>'; };
      this.openSheet('Add an app', `<p class="muted" style="margin-top:0">${this.ios ? 'Apps that stay offline never show up from lookups. Find them here instead.' : 'Pick any app we couldn’t see. We match on store IDs, never names.'}</p><label class="search">${ic('search')}<input type="search" placeholder="Search all apps" aria-label="Search all apps"></label><div class="addlist"></div>`, { onMount: (w) => { draw(w); w.querySelector('input').addEventListener('input', (e) => draw(w, e.target.value)); } });
    }
    sheet_domain(d, ctx) {
      const inf = INFO(d), blocked = this.isBlocked(d), country = COUNTRY[inf.cc] || ['Unknown', ''];
      const app = (ctx && ctx.app) || inf.app, shared = inf.kind === 'shared', via = ctx && ctx.via;
      const seen = (INS.topStopped.find((x) => x[0] === d) || [0, 8 + (d.length * 7) % 60])[1];
      const rows = [
        ['phone', app ? `From <b>${esc(app)}</b>${shared ? ' (likely)' : ''}` : 'From <b>an app we couldn’t match</b>'],
        ['building', `Owned by <b>${esc(inf.co)}</b> · ${esc(inf.cat)}`],
        ['globe', `Headed to <b>${country[0]}</b> ${country[1]}`],
        blocked ? ['shield', `Stopped by <b>${this.overrides[d] ? 'your block list' : esc(inf.list)}</b>`] : ['check', this.overrides[d] ? 'Allowed by <b>you</b>' : 'Allowed: the app needs it to work'],
        ['clock', `Seen <b class="num">${seen}</b> times today`],
      ];
      const how = !shared ? `Only <b>${esc(app || inf.co)}</b> uses this address, so one lookup is enough to know it’s running.`
        : app ? `Many apps use this address, so it can’t identify one alone. We matched it to <b>${esc(app)}</b>${via ? ` because <span class="mono-t">${esc(via)}</span>` : ' from the lookups around it'}.`
        : 'Many apps use this address and nothing nearby gave it away. We don’t guess; it stays as tracker evidence.';
      this.openSheet('Lookup', `
        <div class="dhead"><div class="dom big">${this.domHtml(d)}</div><span class="pill ${blocked ? 'stop' : 'pass'}">${ic(blocked ? 'shield' : 'check')}${blocked ? 'Stopped on this ' + this.dev() : 'Allowed'}</span></div>
        <div class="card drows">${rows.map(([i, t]) => `<div class="drow">${ic(i)}<span>${t}</span></div>`).join('')}</div>
        <div class="label">How we matched it</div>
        <div class="card"><p style="margin:0" class="muted">${how}</p></div>
        <div class="dact"><button class="btn ${blocked ? 'secondary' : ''}" data-a="override" data-v="${d}">${blocked ? 'Allow this domain' : 'Block this domain'}</button>
          ${app || shared ? '<button class="btn link" data-a="wrongmatch">Wrong app? Tell us</button>' : ''}</div>`);
    }
    sheet_dest(id) {
      const d = destinations.find((x) => x.id === id); if (!d) return;
      const isApp = !d.blocked, from = d.apps.map(byId).filter(Boolean);
      this.openSheet(d.name, `<p class="muted" style="margin-top:0">${esc(d.sub)}</p>
        <div class="card"><div class="ch-top"><span class="big num" style="color:var(--text)">${(isApp ? d.allowed : d.blocked).toLocaleString()}</span><div><p>${isApp ? 'lookups allowed today' : this.on ? 'lookups stopped today' : 'lookups got through today'}</p></div></div></div>
        <div class="label">Sent by</div>
        <div class="list">${from.map((a) => this.appRow(a)).join('')}</div>
        <p class="foot-note">${isApp ? 'Apps need these to work, so we let them through.' : 'These requests never left your phone.'} Sample data.</p>`);
    }
    sheet_scam() {
      this.openSheet('Scam checker', `<p class="muted" style="margin-top:0">Paste a message or link you weren’t expecting. It’s checked on this ${this.dev()}; nothing is uploaded.</p><textarea class="field" placeholder="Paste a message or link"></textarea>
        <div style="display:flex;gap:10px;margin-top:12px"><button class="btn" data-a="scamrun" style="flex:1">Check it</button><button class="btn secondary" data-a="scamex" style="width:auto">Try an example</button></div><div class="scam-out"></div>`);
    }
    sheet_deletion(id) {
      const a = byId(id) || apps[0]; let law = 'CCPA';
      this.openSheet(`Delete my data`, `<p class="muted" style="margin-top:0">We’ve written a request to <b style="color:var(--text)">${a.name}</b>. Pick the law that covers you.</p>${this.segc(['CCPA', 'GDPR', 'UAE PDPL'], 0)}<div class="law-note"></div><div class="letter"></div>
        <button class="btn" data-a="copyletter">${ic('copy')} Copy request</button><p class="foot-note" style="padding-top:12px">With the paid plan, we send it and track the reply for you.</p>`,
        { onMount: (w) => { const draw = () => { w.querySelector('.letter').textContent = letter(a, law); w.querySelector('.law-note').innerHTML = LAWS[law].note ? `<div class="result warn" style="margin:0 0 12px;font-size:14px">${esc(LAWS[law].note)}</div>` : ''; }; draw(); this.bindSeg(w.querySelector('.segc'), (i) => { law = ['CCPA', 'GDPR', 'PDPL'][i]; draw(); }); } });
    }
    sheet_accounts() {
      this.openSheet('Connected accounts', `<p class="muted" style="margin-top:0">Apps you signed into with these can keep reading your data. Remove the ones you no longer use.</p><div class="list">${[['Google', 'Sign in with Google'], ['Apple', 'Sign in with Apple'], ['Meta', 'Facebook and Instagram logins']].map(([n, s]) => `<button class="li noicon" data-a="src"><div class="grow"><div class="t">${n}</div><div class="s">${s}</div></div>${ic('ext', 'chev')}</button>`).join('')}</div><p class="foot-note">Each opens the provider’s own settings page.</p>`);
    }
    sheet_breach() {
      this.openSheet('Breach alerts', `<p class="muted" style="margin-top:0">We watch public breach notices and match them to the apps you use, not your email address.</p><div class="list">${[apps[0], apps[1]].map((a) => `<button class="li" data-a="report" data-v="${a.id}">${this.mono(a)}<div class="grow"><div class="t">${a.name}</div><div class="s">${esc(a.breaches)}</div></div>${ic('chevR', 'chev')}</button>`).join('')}</div>
        <div style="margin-top:18px"><button class="btn" data-a="paid">Turn on alerts</button></div><p class="foot-note" style="padding-top:12px">Part of the paid plan.</p>`);
    }

    /* ───── toast / dialog ───── */
    toast(msg) { const t = this.toastEl; t.textContent = msg; t.classList.remove('show'); void t.offsetWidth; t.classList.add('show'); clearTimeout(this.tt); this.tt = setTimeout(() => t.classList.remove('show'), 2200); }
    dialog({ title, msg, ok, cancel = 'Don’t Allow', onOk }) {
      const w = el('div', 'dialog-wrap');
      w.innerHTML = this.ios
        ? `<div class="dialog glass" role="alertdialog"><div class="d-body"><h4>${esc(title)}</h4><p class="muted">${esc(msg)}</p></div><div class="d-btns"><button data-r="0">${cancel}</button><button data-r="1">${ok}</button></div></div>`
        : `<div class="dialog" role="alertdialog"><h4>${esc(title)}</h4><p>${esc(msg)}</p><div class="d-btns"><button data-r="0">Cancel</button><button data-r="1">${ok}</button></div></div>`;
      this.screen.append(w);
      w.querySelectorAll('button').forEach((b) => b.addEventListener('click', (e) => { e.stopPropagation(); w.remove(); if (b.dataset.r === '1') onOk && onOk(); }));
    }

    /* ───── actions ───── */
    updateWins(key) {
      this.root.querySelectorAll(`[data-a="fix"][data-v="${key}"]`).forEach((n) => { n.classList.toggle('done', !!this.checked[key]); n.setAttribute('aria-pressed', !!this.checked[key]); });
      this.root.querySelectorAll('.wins').forEach((w) => { const keys = w.dataset.keys.split(','), done = keys.filter((k) => this.checked[k]).length; w.querySelector('.wins-n').textContent = `${done} of ${keys.length} done`; w.querySelector('.progress i').style.width = `${done / keys.length * 100}%`; });
    }
    act(a, v, node) {
      if (node && node.classList && node.classList.contains('notif')) node.remove();
      if (a !== 'closestory' && a !== 'storynav' && a !== 'storyfix' && this.q('.story')) this.closeStory();
      switch (a) {
        case 'tab': if (v !== this.tabName) this.setTab(v); else { const sc = this.q(`.tabpage[data-tab="${v}"] .scroll`); sc && sc.scrollTo({ top: 0, behavior: 'smooth' }); } break;
        case 'report': { const app = byId(v); if (!app) break; this.closeSheets(); this.push(this.reportHtml(app)); break; }
        case 'back': this.pop(); break;
        case 'protect': this.on = !this.on; this.renderTab('today'); this.setTab(this.tabName, true);
          this.sheetLayer.querySelectorAll('.switch').forEach((s) => s.setAttribute('aria-checked', this.on));
          this.toast(this.on ? 'Protection on' : 'Protection paused'); break;
        case 'sheet': { const fn = this[`sheet_${v}`]; fn && fn.call(this); break; }
        case 'closesheet': { const w = node.closest('.sheet-wrap'); w && w.close(); break; }
        case 'dest': this.sheet_dest(v); break;
        case 'fix': { this.checked[v] = !this.checked[v]; this.updateWins(v); if (this.checked[v]) this.toast('Nice. One less thing.'); break; }
        case 'domain': { const f = node.dataset.f != null ? this.feed.find((x) => x.id === +node.dataset.f) : node.dataset.app ? { app: node.dataset.app } : null; this.sheet_domain(v, f); break; }
        case 'log': this.closeSheets(); this.openLog(v); break;
        case 'override': { const was = this.isBlocked(v); this.overrides[v] = was ? 'allow' : 'block'; this.closeSheets(); this.toast(was ? 'Allowed. Your apps can reach it again.' : 'Blocked on this ' + this.dev()); if (this.drawLog && this.logPage && this.logPage.isConnected) this.drawLog(); break; }
        case 'wrongmatch': this.closeSheets(); this.toast('Thanks. Your correction is anonymous.'); break;
        case 'trk': { const [app, d] = v.split('|'), k = v; this.appAllow[k] = !this.appAllow[k]; node.setAttribute('aria-checked', !this.appAllow[k]); const nm = byId(app).name; this.toast(this.appAllow[k] ? `Allowed for ${nm} only` : `Blocked for ${nm}`); break; }
        case 'gotab': this.closeSheets(); this.popAll(); this.setTab(v); break;
        case 'addapp': { const c = catalogue.find((x) => x.id === v); if (!c) break; this.pendingApps.push({ ...c, seen: 'just now' }); this.renderTab('apps'); this.setTab(this.tabName, true); this.closeSheets(); this.toast(`${c.name} added. Reviewing now.`); break; }
        case 'deletion': this.sheet_deletion(v); break;
        case 'copyletter': { const t = this.q('.letter').textContent; try { navigator.clipboard.writeText(t); } catch (e) { /* clipboard blocked */ } this.toast('Request copied'); break; }
        case 'scamex': this.q('.sheet-body .field').value = 'Emirates Post: your parcel is on hold. Pay AED 3.50 customs fee within 24 hours to release it: http://emiratespost-track.top/pay'; this.act('scamrun'); break;
        case 'scamrun': { const f = this.q('.sheet-body .field'), out = this.q('.scam-out'); if (!f.value.trim()) { out.innerHTML = '<div class="result ok">Paste something to check.</div>'; break; } const r = scamCheck(f.value);
          out.innerHTML = `<div class="result ${r.level}"><div class="rh">${{ bad: 'Very likely a scam.', warn: 'Be careful with this one.', ok: 'No red flags found.' }[r.level]}</div>${r.flags.length ? `<ul>${r.flags.map((x) => `<li>${esc(x)}</li>`).join('')}</ul>` : '<div style="margin-top:6px" class="muted">That’s not a guarantee. Never share codes or card details from a message you didn’t expect.</div>'}</div>`; break; }
        case 'src': this.toast('Opens the source'); break;
        case 'share': this.sheet_share(v); break;
        case 'updates': this.openUpdates(); break;
        case 'digest': this.openDigest(); break;
        case 'storynav': this.storyGo(this.storyI + +v); break;
        case 'closestory': this.closeStory(); break;
        case 'storyfix': this.closeStory(); this.closeSheets(); this.popAll(); this.setTab('today'); setTimeout(() => { const w = this.q('.tabpage[data-tab="today"] .wins'); w && w.scrollIntoView({ behavior: STILL ? 'auto' : 'smooth', block: 'center' }); }, 50); break;
        case 'sharenames': this.shareNames = !this.shareNames; node.setAttribute('aria-checked', this.shareNames); this.redrawPoster && this.redrawPoster(); break;
        case 'sharego': this.toast('Opens the share sheet'); break;
        case 'saveimg': this.toast(this.ios ? 'Saved to Photos' : 'Saved to Gallery'); break;
        case 'policyopt': this.toast('Opens Talabat\u2019s privacy settings'); break;
        case 'pref': this.prefs[v] = !this.prefs[v]; node.setAttribute('aria-checked', !!this.prefs[v]); break;
        case 'osfix': this.toast(`Opens ${this.ios ? 'Settings' : 'system settings'}`); break;
        case 'paid': this.toast('The paid plan isn’t in this prototype'); break;
        case 'replay': this.closeSheets(); setTimeout(() => this.startOnboarding(), 200); break;
        case 'onb': this.onbNext(); break;
        case 'onbskip': this.finishOnboarding(); break;
        case 'onballow': this.onbAllow(); break;
      }
    }

    /* ───── onboarding ───── */
    startOnboarding() {
      this.reset(); const o = this.q('.onb'); o.style.display = 'flex'; this.onbStep = 0; 
      const ios = this.ios, dev = this.dev();
      o.innerHTML = `<div class="slides">
        <div class="slide"><div class="art">${traceSvg({ on: true, h: 250, device: ios ? 'iPhone' : 'phone' })}</div><div class="eyebrow">Tracelight</div><h1>See where your apps <em>send</em> your data.</h1><p class="lead">We block trackers, then tell you in plain words which app sent them and what to do about it.</p></div>
        <div class="slide"><div class="eyebrow">Private by design</div><h1>Everything stays on this ${dev}.</h1>
          <div class="points">${[['phone', 'Filtering runs on your ' + dev, 'No cloud server in the middle, and no VPN we sell you.'], ['eye', 'Matching runs on your ' + dev, 'What you browse never reaches us.'], ['user', 'No account', 'Install it and go.']].map(([i, t, s]) => `<div>${ic(i)}<span><b>${t}</b><span>${s}</span></span></div>`).join('')}</div></div>
        <div class="slide"><div class="eyebrow">One switch</div><h1>Turn on the filter.</h1>
          <p class="lead">${ios ? 'Tracelight adds a private DNS setting to your iPhone. It blocks trackers and recognises your apps from the lookups they make.' : 'Tracelight sets up a VPN that runs only on this phone; your traffic never goes to us. It also reads your app list, with your permission.'}</p>
          <div class="promise"><b>${ios ? 'Apps you actually use.' : 'Every app you have installed.'}</b><span>${ios ? 'iPhone keeps the installed-app list private, so this is the honest promise.' : 'If you’d rather not share the list, you can add apps by hand.'}</span></div>
          <div class="art" style="margin-top:auto;margin-bottom:8px">${traceSvg({ on: true, h: 190, device: ios ? 'iPhone' : 'phone' })}</div></div>
        <div class="slide"><div class="eyebrow">Almost there</div><h1 class="scan-h"></h1><p class="lead scan-p"></p><div class="scan-list"></div></div>
      </div>
      <div class="foot"><div class="dots">${[0, 1, 2, 3].map(() => '<i></i>').join('')}</div><button class="btn" data-a="onb">Continue</button><button class="btn ghostd onb-sec" data-a="onbskip">Skip</button></div>`;
      this.onbGo(0);
    }
    onbGo(i) {
      i = Math.max(0, Math.min(3, i)); this.onbStep = i; const o = this.q('.onb');
      o.querySelectorAll('.slide').forEach((s, j) => { s.classList.toggle('on', j === i); s.classList.toggle('past', j < i); });
      o.querySelectorAll('.dots i').forEach((d, j) => d.classList.toggle('on', j === i));
      const btn = o.querySelector('.foot .btn'), sec = o.querySelector('.onb-sec');
      btn.textContent = ['Get started', 'Continue', 'Turn on protection', 'Show my apps'][i];
      btn.dataset.a = i === 2 ? 'onballow' : 'onb'; btn.disabled = false;
      sec.textContent = i === 2 ? 'Not now' : 'Skip'; sec.style.visibility = i === 3 ? 'hidden' : 'visible';
      if (i === 3) this.scan();
    }
    onbNext() { if (this.onbStep >= 3) this.finishOnboarding(); else this.onbGo(this.onbStep + 1); }
    onbAllow() {
      if (this.ios) this.dialog({ title: '“Tracelight” Would Like to Add DNS Settings', msg: 'Tracelight will filter lookups on this iPhone. Matching stays on your device.', ok: 'Allow', onOk: () => this.onbGo(3) });
      else this.dialog({ title: 'Connection request', msg: 'Tracelight wants to set up a VPN connection that allows it to monitor network traffic. Only accept if you trust the source.', ok: 'OK', onOk: () => this.onbGo(3) });
    }
    scan() {
      const list = this.q('.scan-list'), btn = this.q('.onb .foot .btn'), h = this.q('.scan-h'), p = this.q('.scan-p');
      list.innerHTML = ''; btn.disabled = true;
      h.textContent = this.ios ? 'Listening for your apps…' : 'Reading your apps…';
      p.textContent = this.ios ? 'Each app gives itself away the first time it goes online.' : 'This only takes a moment.';
      const token = this.scanToken = (this.scanToken || 0) + 1, gap = STILL ? 0 : 480;
      apps.forEach((a, i) => setTimeout(() => { if (this.scanToken !== token) return; list.append(el('div', 'li', `${this.mono(a)}<div class="grow"><div class="t">${a.name}</div><div class="s">${this.ios ? 'Recognised from its lookups' : a.pkg}</div></div>${ic('check', 'ok')}`)); }, gap + i * gap));
      setTimeout(() => { if (this.scanToken !== token) return; h.textContent = `Found ${apps.length} apps.`; p.textContent = this.ios ? 'More will appear as you use them. Offline apps can be added by hand.' : 'The list updates when you install or remove an app.'; btn.disabled = false; }, gap * (apps.length + 1) + 200);
    }
    finishOnboarding() {
      const o = this.q('.onb'); this.scanToken = (this.scanToken || 0) + 1; this.root.classList.remove('dark-top');
      if (!this.notified) { this.notified = true; setTimeout(() => this.notify(this.NOTES().policy), STILL ? 0 : 2600); }
      o.style.transition = 'opacity .4s, transform .5s cubic-bezier(.2,.8,.2,1)'; o.style.opacity = '0'; o.style.transform = 'scale(1.05)';
      setTimeout(() => { o.style.display = 'none'; o.style.opacity = ''; o.style.transform = ''; o.style.transition = ''; this.setTab('today'); }, STILL ? 0 : 420);
    }

    /* ───── navigation helpers ───── */
    reset() {
      this.sheetLayer.innerHTML = ''; this.navLayer.innerHTML = ''; this.stack = []; this.main.style.transform = ''; this.main.style.opacity = '';
      this.screen.querySelectorAll('.dialog-wrap').forEach((d) => d.remove()); this.q('.onb').style.display = 'none'; this.root.classList.remove('dark-top'); this.screen.querySelectorAll('.story, .notif').forEach((x) => x.remove()); clearTimeout(this.storyT);
    }
    goto(name) {
      if (name === 'onboarding') return this.startOnboarding();
      this.reset();
      if (['today', 'apps', 'activity', 'security'].includes(name)) return this.setTab(name);
      if (name === 'log') { this.setTab('activity'); return this.openLog(0); }
      if (name === 'updates') { this.setTab('today'); return this.openUpdates(); }
      if (name === 'digest') { this.setTab('today'); return this.openDigest(); }
      if (name === 'share') { this.setTab('today'); return this.sheet_share(); }
      if (name === 'notification') { this.setTab('today'); return this.notify(this.NOTES().policy); }
      if (name === 'policy') { this.setTab('today'); return this.sheet_policy(); }
      if (name === 'domain') { this.setTab('activity'); return this.sheet_domain('app-measurement.com', { app: 'Careem', via: 'api.careem.com 2s earlier' }); }
      this.setTab('apps'); this.push(this.reportHtml(apps[0]));
      if (name === 'deletion') setTimeout(() => this.sheet_deletion('careem'), STILL ? 0 : 520);
    }
    setMode(m) { this.root.dataset.mode = m; }
  }

  /* ═════════════════════════ Page chrome ═════════════════════════ */
  const body = document.body, phones = {};
  const SIZES = { ios: [415, 874], android: [430, 910] };
  const mq = matchMedia('(prefers-color-scheme: dark)');
  const mode = () => (body.dataset.theme === 'auto' ? (mq.matches ? 'dark' : 'light') : body.dataset.theme);
  function applyMode() { const m = mode(); body.dataset.mode = m; Object.values(phones).forEach((p) => p.setMode(m)); }

  function layout() {
    const bare = innerWidth < 620; body.classList.toggle('bare', bare);
    if (bare && body.dataset.view === 'both') setView(/Android/i.test(navigator.userAgent) ? 'android' : 'ios');
    const view = body.dataset.view, shown = view === 'both' ? ['ios', 'android'] : [view];
    const chromeH = document.querySelector('.chrome').offsetHeight;
    ['ios', 'android'].forEach((k) => {
      const stage = document.getElementById(`stage-${k}`), ph = phones[k]; if (!ph) return;
      const [pw, phh] = SIZES[k];
      if (bare) { stage.style.width = innerWidth + 'px'; stage.style.height = (innerHeight - chromeH) + 'px'; ph.root.style.transform = 'none'; ph.scale = 1; ph.root.style.width = innerWidth + 'px'; ph.root.style.height = (innerHeight - chromeH) + 'px'; return; }
      ph.root.style.width = ''; ph.root.style.height = '';
      const availH = innerHeight - chromeH - 64, availW = (innerWidth - 48 - (shown.length > 1 ? 56 : 0)) / shown.length;
      const s = Math.min(1, availH / phh, availW / pw);
      stage.style.width = pw * s + 'px'; stage.style.height = phh * s + 'px'; ph.root.style.transform = `scale(${s})`; ph.scale = s;
    });
  }
  function setView(v) { body.dataset.view = v; document.querySelectorAll('#seg-view button').forEach((b) => b.setAttribute('aria-pressed', b.dataset.view === v)); layout(); }

  ['ios', 'android'].forEach((k) => { phones[k] = new Phone(document.getElementById(`stage-${k}`), k); });
  document.getElementById('seg-view').addEventListener('click', (e) => { const b = e.target.closest('button'); if (b) setView(b.dataset.view); });
  document.getElementById('seg-theme').addEventListener('click', (e) => { const b = e.target.closest('button'); if (!b) return; body.dataset.theme = b.dataset.theme; document.querySelectorAll('#seg-theme button').forEach((x) => x.setAttribute('aria-pressed', x === b)); applyMode(); });
  document.getElementById('jump').addEventListener('click', (e) => { const b = e.target.closest('button'); if (b) Object.values(phones).forEach((p) => p.goto(b.dataset.go)); });
  mq.addEventListener('change', applyMode); addEventListener('resize', layout);
  applyMode(); layout();
  window.__tl = phones;

  // Deep links for review: ?view=ios|android|both &theme=light|dark &go=today|apps|report|activity|security|deletion|onboarding &still=1
  const qs = new URLSearchParams(location.search);
  if (qs.get('theme')) { body.dataset.theme = qs.get('theme'); document.querySelectorAll('#seg-theme button').forEach((x) => x.setAttribute('aria-pressed', x.dataset.theme === qs.get('theme'))); applyMode(); }
  if (qs.get('view')) setView(qs.get('view'));
  if (qs.get('go')) Object.values(phones).forEach((p) => p.goto(qs.get('go')));
  if (qs.get('step')) Object.values(phones).forEach((p) => p.onbGo(+qs.get('step')));
  if (qs.get('slide')) Object.values(phones).forEach((p) => p.storyGo(+qs.get('slide')));
})();

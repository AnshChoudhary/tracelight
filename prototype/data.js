// Sample data. The five report cards are the fixtures from the product write-up (section 7 of BRIEF.md).
// Anything marked `null` was not checked in that research round and is shown as "Not checked yet".
(function () {
  const grade = (s) => (s >= 85 ? 'A' : s >= 70 ? 'B' : s >= 55 ? 'C' : s >= 40 ? 'D' : 'F');

  const apps = [
    {
      id: 'careem', name: 'Careem', letter: 'C', color: '#1f9d55', pkg: 'com.careem.acma',
      score: 75, seen: '2 min ago', lookups: 142,
      verdict: 'Moderate risk: knows where you go, and says it uses your IDs to track you for ads.',
      findings: [
        'The App Store label declares identifiers and usage data used to track you across other companies’ apps, plus device ID for third-party advertising.',
        '2018 breach: names, emails, phone numbers and trip history of up to 14 million users accessed (Careem’s own disclosure).',
        'Android build has 5 trackers, all analytics or crash reporting (Dynatrace, Crashlytics, Firebase Analytics, Sentry); no ad SDKs found.',
      ],
      knows: ['Name, email, phone', 'Precise location and trip history', 'Payments and wallet activity', 'Device and user IDs'],
      trackers: '5 on Android (Exodus v26.1, Jan 2026): analytics and crash reporting only.',
      breaches: 'Jan 2018 breach, disclosed Apr 2018: up to 14M customers and 558k captains. Careem says passwords and card numbers were not shown to be affected.',
      says: 'None found. Exodus shows no ad SDKs, while the label declares ad tracking; that may happen server-side, so it is not a contradiction.',
      deductions: [['Declared cross-app tracking', 10], ['Precise location', 10], ['Breach older than 5 years', 5]],
      fixes: [
        { t: 'Turn off tracking', ios: 'Settings > Privacy & Security > Tracking, turn off for Careem.', android: 'Settings > Privacy > Ads, delete your advertising ID.' },
        { t: 'Limit location', ios: 'Set location to While Using the App.', android: 'Set location to Allow only while using the app.' },
        { t: 'Delete your account', ios: 'Delete in-app. Careem says deletion takes up to 90 days and logging in cancels it.', android: 'Delete in-app. Careem says deletion takes up to 90 days and logging in cancels it.' },
        { t: 'Ask for your data', ios: 'Request a copy via Careem’s subject access request page.', android: 'Request a copy via Careem’s subject access request page.' },
      ],
      sources: ['Careem 2018 security notice', 'Exodus report', 'App Store listing (privacy label)', 'Careem account deletion'],
    },
    {
      id: 'talabat', name: 'Talabat', letter: 'T', color: '#f26b1d', pkg: 'com.talabat',
      score: 65, seen: '1 hr ago', lookups: 88,
      verdict: 'Elevated risk: says it uses your location and contact details to track you across other apps.',
      findings: [
        'Ad-capable SDKs found in the app.',
        'The store label declares location and contact details used to track you across other companies’ apps.',
        'A breach at the parent group counts against the score at a reduced weight.',
      ],
      knows: ['Precise location', 'Contact details', 'Device and user IDs'],
      trackers: 'Ad-capable SDKs found. Full list not shown in this prototype.',
      breaches: 'Breach at the parent group, older than 5 years.',
      says: 'None found this round.',
      deductions: [['Ad-capable SDK', 10], ['Declared cross-app tracking', 10], ['Location', 10], ['Parent-group breach', 5]],
      fixes: [
        { t: 'Turn off tracking', ios: 'Settings > Privacy & Security > Tracking, turn off for Talabat.', android: 'Settings > Privacy > Ads, delete your advertising ID.' },
        { t: 'Limit location', ios: 'Set location to While Using the App.', android: 'Set location to Allow only while using the app.' },
        { t: 'Review contacts access', ios: 'Settings > Privacy & Security > Contacts, turn off for Talabat.', android: 'Settings > Apps > Talabat > Permissions > Contacts, deny.' },
      ],
      sources: ['Talabat privacy policy', 'App Store listing (privacy label)', 'Exodus report'],
    },
    {
      id: 'whatsapp', name: 'WhatsApp', letter: 'W', color: '#25a244', pkg: 'com.whatsapp',
      score: 60, seen: 'Just now', lookups: 311,
      verdict: 'Elevated risk: messages are end-to-end encrypted, but it now uses coarse location and IDs for ads, and has been fined over transparency.',
      findings: [
        'Message content is end-to-end encrypted.',
        'It declares coarse location and IDs used for ads.',
        'Contacts are uploaded to its servers, and regulators have fined it over transparency.',
      ],
      knows: ['Phone number', 'Contacts (uploaded)', 'Coarse location', 'Device and ad IDs'],
      trackers: null,
      breaches: 'Regulator fines in the last 5 years over transparency.',
      says: 'None found this round.',
      deductions: [['Ad use declared', 10], ['Contact upload', 15], ['Regulator fines in 5 years', 15]],
      fixes: [
        { t: 'Stop contact syncing', ios: 'Settings > Privacy & Security > Contacts, turn off for WhatsApp.', android: 'Settings > Apps > WhatsApp > Permissions > Contacts, deny.' },
        { t: 'Limit location', ios: 'Set location to While Using the App, or Never.', android: 'Set location to Allow only while using the app, or deny.' },
        { t: 'Turn off tracking', ios: 'Settings > Privacy & Security > Tracking, turn off for WhatsApp.', android: 'Settings > Privacy > Ads, delete your advertising ID.' },
      ],
      sources: ['WhatsApp privacy policy', 'Regulator decision on transparency', 'App Store listing (privacy label)'],
    },
    {
      id: 'truecaller', name: 'Truecaller', letter: 'T', color: '#2b6cf6', pkg: 'com.truecaller',
      score: 50, seen: '3 hr ago', lookups: 57,
      verdict: 'High risk: 30 ad and tracking SDKs, and it asks for access to your calls and texts.',
      findings: [
        '30 ad and tracking SDKs found by static analysis (this does not prove each one is active).',
        'It asks for access to your calls, texts and contacts.',
        'The store label declares data used to track you across other apps.',
      ],
      knows: ['Calls and texts', 'Contacts', 'Phone number', 'Device and ad IDs'],
      trackers: '30 ad and tracking SDKs found (Exodus static analysis).',
      breaches: 'None found in our sources.',
      says: 'None found this round.',
      deductions: [['More than 10 ad SDKs', 25], ['Declared cross-app tracking', 10], ['SMS, call log and contacts', 15]],
      fixes: [
        { t: 'Revoke calls and texts access', ios: 'Settings > Privacy & Security > Contacts, turn off for Truecaller.', android: 'Settings > Apps > Truecaller > Permissions, deny Call logs and SMS.' },
        { t: 'Turn off tracking', ios: 'Settings > Privacy & Security > Tracking, turn off for Truecaller.', android: 'Settings > Privacy > Ads, delete your advertising ID.' },
        { t: 'Consider removing it', ios: 'If you can live without caller ID, delete the app.', android: 'If you can live without caller ID, uninstall the app.' },
      ],
      sources: ['Exodus report', 'App Store listing (privacy label)', 'Truecaller privacy policy'],
    },
    {
      id: 'tiktok', name: 'TikTok', letter: 'T', color: '#161823', pkg: 'com.zhiliaoapp.musically',
      score: 45, seen: '12 min ago', lookups: 506,
      verdict: 'High risk: collects how you type and what is in your videos, and was fined €530M over data access from China.',
      findings: [
        'Collects keystroke patterns, and face and voice data from videos.',
        'Fined €530M by a regulator over data transfers to China.',
        'Ad SDKs found in the app.',
      ],
      knows: ['How you type', 'Video content (faces, voice)', 'Device and user IDs'],
      trackers: 'Ad SDKs found.',
      breaches: '€530M regulator fine over data access from China, within the last 5 years.',
      says: 'None found this round. TikTok’s App Store label was not checked.',
      deductions: [['Ad SDKs', 10], ['Keystroke, face and voice data', 15], ['Regulator fines in 5 years', 15], ['Transfers to an inadequate jurisdiction', 15]],
      fixes: [
        { t: 'Turn off tracking', ios: 'Settings > Privacy & Security > Tracking, turn off for TikTok.', android: 'Settings > Privacy > Ads, delete your advertising ID.' },
        { t: 'Limit camera and mic', ios: 'Settings > Privacy & Security > Camera / Microphone, allow only when needed.', android: 'Settings > Apps > TikTok > Permissions, allow only while using.' },
        { t: 'Delete your account', ios: 'In-app: Profile > Settings and privacy > Account > Delete account.', android: 'In-app: Profile > Settings and privacy > Account > Delete account.' },
      ],
      sources: ['Regulator decision (€530M)', 'Exodus report', 'TikTok privacy policy'],
    },
  ];
  apps.forEach((a) => { a.grade = grade(a.score); });

  // Reviews still being produced: shows the honest "pending" state.
  const pending = [
    { id: 'noon', name: 'Noon', letter: 'N', color: '#d9b300', seen: '5 hr ago' },
    { id: 'spotify', name: 'Spotify', letter: 'S', color: '#1db954', seen: 'Yesterday' },
  ];

  // Apps the user can add by hand (search-and-select fallback).
  const catalogue = [
    { id: 'instagram', name: 'Instagram', letter: 'I', color: '#c13584' },
    { id: 'snapchat', name: 'Snapchat', letter: 'S', color: '#e6c200' },
    { id: 'phonepe', name: 'PhonePe', letter: 'P', color: '#5f259f' },
    { id: 'paytm', name: 'Paytm', letter: 'P', color: '#0b6fd1' },
    { id: 'swiggy', name: 'Swiggy', letter: 'S', color: '#f2661c' },
    { id: 'zomato', name: 'Zomato', letter: 'Z', color: '#d3202e' },
    { id: 'uber', name: 'Uber', letter: 'U', color: '#222' },
  ];

  // Simulated DNS lookups for the Activity tab. `unique` = identifies one app alone; `shared` = counts only in combination.
  const lookups = [
    { d: 'api.careem.com', kind: 'unique', app: 'Careem', status: 'allowed', label: 'First-party' },
    { d: 'app-measurement.com', kind: 'shared', app: 'Careem', via: 'api.careem.com 2s earlier', status: 'blocked', label: 'Analytics (Firebase)' },
    { d: 'graph.facebook.com', kind: 'shared', app: 'WhatsApp', via: 'media.whatsapp.net 1s earlier', status: 'blocked', label: 'Ad and analytics SDK' },
    { d: 'media.whatsapp.net', kind: 'unique', app: 'WhatsApp', status: 'allowed', label: 'First-party' },
    { d: 'log.tiktokv.com', kind: 'unique', app: 'TikTok', status: 'blocked', label: 'First-party telemetry' },
    { d: 'doubleclick.net', kind: 'shared', app: null, status: 'blocked', label: 'Ad network' },
    { d: 'api.talabat.com', kind: 'unique', app: 'Talabat', status: 'allowed', label: 'First-party' },
    { d: 'settings.crashlytics.com', kind: 'shared', app: null, status: 'blocked', label: 'Crash reporting' },
    { d: 'ads.truecaller.com', kind: 'unique', app: 'Truecaller', status: 'blocked', label: 'First-party ads' },
    { d: 'firebaseio.com', kind: 'shared', app: null, status: 'allowed', label: 'Shared platform domain' },
    { d: 'sentry.io', kind: 'shared', app: 'Careem', via: 'api.careem.com 4s earlier', status: 'blocked', label: 'Crash reporting' },
    { d: 'api.tiktokv.com', kind: 'unique', app: 'TikTok', status: 'allowed', label: 'First-party' },
  ];

  // One-line "why" for list rows, written from each card's deductions.
  const why = {
    careem: 'Tracks you across apps · precise location',
    talabat: 'Tracks you across apps · location · ad SDK',
    whatsapp: 'Uploads your contacts · fined over transparency',
    truecaller: '30 ad SDKs · reads calls and texts',
    tiktok: 'Keystrokes, face and voice · €530M fine',
  };
  apps.forEach((a) => { a.why = why[a.id]; });

  // Where today's lookups tried to go, for the trace map (sample numbers; blocked sums to 1,284).
  const destinations = [
    { id: 'google', name: 'Google', sub: 'Firebase and Crashlytics SDKs', blocked: 420, apps: ['careem', 'talabat', 'truecaller'] },
    { id: 'meta', name: 'Meta', sub: 'Ads and analytics SDK', blocked: 312, apps: ['whatsapp', 'talabat'] },
    { id: 'bytedance', name: 'ByteDance', sub: 'TikTok telemetry', blocked: 266, apps: ['tiktok'] },
    { id: 'truecaller', name: 'Truecaller', sub: 'In-app ad servers', blocked: 151, apps: ['truecaller'] },
    { id: 'adnets', name: 'Ad networks', sub: 'DoubleClick and others', blocked: 135, apps: ['tiktok', 'truecaller', 'talabat'] },
    { id: 'apps', name: 'App servers', sub: 'What your apps need to work', blocked: 0, allowed: 2140, apps: ['careem', 'talabat', 'whatsapp', 'tiktok', 'truecaller'] },
  ];

  // Who owns each domain, where it's headed and which list stopped it. `kind: unique` identifies one app alone.
  const crash = { co: 'Google', cat: 'Crash reporting', cc: 'US', list: 'Analytics SDKs', kind: 'shared' };
  const dclick = { co: 'Google', cat: 'Ads', cc: 'US', list: 'Ad networks', kind: 'shared' };
  const sentry = { co: 'Sentry', cat: 'Crash reporting', cc: 'US', list: 'Analytics SDKs', kind: 'shared' };
  const domainInfo = {
    'app-measurement.com': { co: 'Google', cat: 'Analytics', cc: 'US', list: 'Analytics SDKs', kind: 'shared' },
    'graph.facebook.com': { co: 'Meta', cat: 'Ads and analytics', cc: 'IE', list: 'Tracker list', kind: 'shared' },
    'log.tiktokv.com': { co: 'ByteDance', cat: 'Telemetry', cc: 'SG', list: 'Tracker list', kind: 'unique', app: 'TikTok' },
    'mon.tiktokv.com': { co: 'ByteDance', cat: 'Telemetry', cc: 'SG', list: 'Tracker list', kind: 'unique', app: 'TikTok' },
    'firebase-settings.crashlytics.com': crash, 'settings.crashlytics.com': crash,
    'ads.truecaller.com': { co: 'Truecaller', cat: 'Ads', cc: 'IN', list: 'Ad networks', kind: 'unique', app: 'Truecaller' },
    'googleads.g.doubleclick.net': dclick, 'doubleclick.net': dclick,
    'app.adjust.com': { co: 'Adjust', cat: 'Install attribution', cc: 'DE', list: 'Ad networks', kind: 'shared' },
    'o0.ingest.sentry.io': sentry, 'sentry.io': sentry,
    'api.careem.com': { co: 'Careem', cat: 'App server', cc: 'AE', kind: 'unique', app: 'Careem' },
    'media.whatsapp.net': { co: 'Meta', cat: 'App server', cc: 'IE', kind: 'unique', app: 'WhatsApp' },
    'api.talabat.com': { co: 'Talabat', cat: 'App server', cc: 'AE', kind: 'unique', app: 'Talabat' },
    'api.tiktokv.com': { co: 'ByteDance', cat: 'App server', cc: 'SG', kind: 'unique', app: 'TikTok' },
    'firebaseio.com': { co: 'Google', cat: 'App platform', cc: 'US', kind: 'shared' },
  };
  const countries = { US: ['United States', '\u{1F1FA}\u{1F1F8}'], IE: ['Ireland', '\u{1F1EE}\u{1F1EA}'], AE: ['United Arab Emirates', '\u{1F1E6}\u{1F1EA}'], SG: ['Singapore', '\u{1F1F8}\u{1F1EC}'], DE: ['Germany', '\u{1F1E9}\u{1F1EA}'], IN: ['India', '\u{1F1EE}\u{1F1F3}'] };

  // Trackers each app contacted today: [domain, owner, lookups].
  const appTrackers = {
    careem: [['app-measurement.com', 'Google', 46], ['firebase-settings.crashlytics.com', 'Google', 31], ['o0.ingest.sentry.io', 'Sentry', 12]],
    talabat: [['graph.facebook.com', 'Meta', 58], ['app-measurement.com', 'Google', 40], ['app.adjust.com', 'Adjust', 22]],
    whatsapp: [['graph.facebook.com', 'Meta', 74]],
    truecaller: [['ads.truecaller.com', 'Truecaller', 97], ['googleads.g.doubleclick.net', 'Google', 41], ['app.adjust.com', 'Adjust', 18]],
    tiktok: [['log.tiktokv.com', 'ByteDance', 166], ['mon.tiktokv.com', 'ByteDance', 61], ['googleads.g.doubleclick.net', 'Google', 29]],
  };

  // Insights over three periods. Series are shaped curves normalised to the period totals (today matches the Today tab).
  const wave = (n, shape, seed) => Array.from({ length: n }, (_, i) => Math.max(0.06, shape(n > 1 ? i / (n - 1) : 0) + 0.14 * Math.sin(i * 1.7 + seed) + 0.08 * Math.cos(i * 3.1 + seed)));
  const fit = (arr, total) => { const s = arr.reduce((a, b) => a + b, 0), out = arr.map((v) => Math.round(v / s * total)); out[out.length - 1] += total - out.reduce((a, b) => a + b, 0); return out; };
  const dayShape = (t) => 0.2 + 0.9 * Math.exp(-((t - 0.4) ** 2) / 0.02) + 0.75 * Math.exp(-((t - 0.85) ** 2) / 0.015);
  const nightShare = (t) => 0.3 + 0.55 * Math.exp(-((t - 0.13) ** 2) / 0.004);
  const flat = (t) => 0.8 + 0.15 * Math.sin(t * 9);
  const hours = Array.from({ length: 24 }, (_, i) => `${String(i).padStart(2, '0')}:00`);
  const days = ['Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun', 'Today'];
  const month = Array.from({ length: 30 }, (_, i) => { const d = new Date(2026, 9, 4 + i); return i === 29 ? 'Today' : d.toLocaleDateString('en-GB', { day: 'numeric', month: 'short' }); });
  // Stopped is a share of all lookups at each point (higher overnight, when only trackers are awake), so it can never exceed it.
  const mk = (labels, shapeAll, shareShape, total, stopped, factor, ticks, seed) => {
    const all = fit(wave(labels.length, shapeAll, seed), total), n = labels.length;
    const stop = fit(all.map((v, i) => v * shareShape(n > 1 ? i / (n - 1) : 0)), stopped).map((v, i) => Math.min(v, Math.round(all[i] * 0.92)));
    return { labels, total, stopped, factor, ticks, all, stop };
  };
  const insights = {
    periods: [
      mk(hours, dayShape, nightShare, 3424, 1284, 1, [[0, '12am'], [6, '6am'], [12, '12pm'], [18, '6pm'], [23, 'Now']], 1),
      mk(days, flat, () => 0.37, 21570, 8090, 6.3, days.map((d, i) => [i, d]), 3),
      mk(month, flat, () => 0.37, 91760, 34410, 26.8, [[0, month[0]], [10, month[10]], [20, month[20]], [29, 'Today']], 5),
    ],
    topStopped: [['app-measurement.com', 214], ['graph.facebook.com', 188], ['log.tiktokv.com', 166], ['firebase-settings.crashlytics.com', 121], ['ads.truecaller.com', 97], ['googleads.g.doubleclick.net', 84], ['app.adjust.com', 52]],
    companies: [['Google', 1290], ['Meta', 742], ['Apple', 410], ['ByteDance', 388], ['Careem', 214], ['Others', 380]],
    countries: [['US', 41], ['IE', 14], ['AE', 13], ['SG', 11], ['DE', 7], ['IN', 6]],
    reasons: [['Tracker list', 702, 'Known tracking domains'], ['Ad networks', 347, 'Ad servers and install attribution'], ['Analytics SDKs', 235, 'Analytics and crash reporting']],
  };

  const catalogCountry = 'UAE';
  window.TL = { grade, apps, pending, catalogue, lookups, destinations, domainInfo, countries, appTrackers, insights, catalogCountry };
})();

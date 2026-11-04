# iPhone capture baseline (2026-11-04)

First real-traffic check, from one iPhone's App Privacy Report export, scored **before** any domains from that capture were added to the map
(map = `v0_map.csv` + `seed_extra.csv` + the SDK list as it stood in the Phase 1 merge; only the iOS bundle IDs in `apps.json` were added).
Re-scoring the same capture after importing it would be circular, so this file is a fixed baseline. A fresh capture is the real test.

Regenerate against a new export with `python3 -m tracelight.cli eval --ios-report <file>` (the output includes this section).
The raw export is not in the repo: it contains browsing context and the phone's app list, so other apps' bundle IDs are shown as "unmapped app".

### iPhone capture (App Privacy Report)

761 (app, domain) records from 39 apps; 48 connected by raw IP and are invisible to DNS. Ground truth is Apple's own per-app attribution. Only apps with a verified bundle ID in `data/apps.json` are scored; everything else is 'unmapped'. This is a single phone, one session, so treat it as a first sanity check, not a benchmark.

**Recall, `min_unique=1`** (app detected from its own traffic): 13/14

| app | hostnames seen | detected |
|---|---|---|
| anthropic | 7 | yes |
| careem | 27 | yes |
| chatgpt | 9 | yes |
| github | 9 | yes |
| instagram | 13 | yes |
| linkedin | 5 | yes |
| perplexity | 16 | yes |
| reddit | 13 | yes |
| slack | 6 | yes |
| snapchat | 5 | yes |
| talabat | 27 | yes |
| telegram | 0 | **no** |
| twitter | 14 | yes |
| whatsapp | 6 | yes |

Window detections, `min_unique=1`: 17 correct, 15 wrong (precision 0.53 if every wrong one is a real error; the 'unmapped app' ones may not be). Wrong detections by cause: 4 from another mapped app (shared SDK or sibling domain), 5 from unmapped app (may be a true detection of an app we lack a bundle ID for), 6 from web page / browser

**Recall, `min_unique=2`** (app detected from its own traffic): 11/14

| app | hostnames seen | detected |
|---|---|---|
| anthropic | 7 | **no** |
| careem | 27 | yes |
| chatgpt | 9 | **no** |
| github | 9 | yes |
| instagram | 13 | yes |
| linkedin | 5 | yes |
| perplexity | 16 | yes |
| reddit | 13 | yes |
| slack | 6 | yes |
| snapchat | 5 | yes |
| talabat | 27 | yes |
| telegram | 0 | **no** |
| twitter | 14 | yes |
| whatsapp | 6 | yes |

Window detections, `min_unique=2`: 11 correct, 6 wrong (precision 0.65 if every wrong one is a real error; the 'unmapped app' ones may not be). Wrong detections by cause: 2 from unmapped app (may be a true detection of an app we lack a bundle ID for), 1 from web page / browser, 3 from another mapped app (shared SDK or sibling domain)

Detections in windows where the app was not running (`min_unique=1`):

| detected | cause | triggering domains | traffic came from |
|---|---|---|---|
| facebook | another mapped app (shared SDK or sibling domain) | ep2.facebook.com | com.6alabat.cuisineApp |
| facebook | unmapped app (may be a true detection of an app we lack a bundle ID for) | ep2.facebook.com | unmapped app |
| tiktok | unmapped app (may be a true detection of an app we lack a bundle ID for) | analytics-ipv6.tiktokw.us, analytics.tiktok.com, api16-access-ttp.tiktokpangle.us | browser / web view, unmapped app |
| facebook | unmapped app (may be a true detection of an app we lack a bundle ID for) | ep7.facebook.com, facebook.com, facebook.net | browser / web view, unmapped app |
| youtube | web page / browser | i.ytimg.com, www.youtube.com, youtube.com | browser / web view |
| bing | web page / browser | bing.com | browser / web view |
| yandex | web page / browser | yandex.ru | browser / web view |
| openai | web page / browser | bzrcdn.openai.com | browser / web view |
| openai | web page / browser | bzr.openai.com | browser / web view |
| yandex | web page / browser | mdd.yandex.net | browser / web view |
| openai | another mapped app (shared SDK or sibling domain) | ab.chatgpt.com, auth.openai.com, o33249.ingest.us.sentry.io | com.openai.chat |
| facebook | another mapped app (shared SDK or sibling domain) | b3131e06-0ea2-4d84-8ef5-ce5c61a02d9f-netseer-ipaddr-assoc.xz.fbcdn.net, www.facebook.com | com.burbn.instagram |
| facebook | unmapped app (may be a true detection of an app we lack a bundle ID for) | ep7.facebook.com | unmapped app |
| epicgames | unmapped app (may be a true detection of an app we lack a bundle ID for) | api.epicgames.dev | unmapped app |
| facebook | another mapped app (shared SDK or sibling domain) | 8135c3cd-1e17-412d-9d2a-af3e4982e6e0-netseer-ipaddr-assoc.xz.fbcdn.net, 99b0ef30-c3ff-45aa-9eb7-20f987778698-netseer-ipaddr-assoc.xz.fbcdn.net, api.facebook.com | com.burbn.instagram |

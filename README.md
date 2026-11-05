# Tracelight

A consumer privacy app: a free **on-device** ad and tracker blocker that works out which apps you actually use from the DNS lookups it sees, then gives each app an A–F privacy report card. *We never see your phone.* "Tracelight" is a working name.

This repo holds two things:

| Path | What |
|---|---|
| `prototype/` | Clickable iOS + Android UI mock (HTML/CSS/JS). See `prototype/README.md`. |
| everything else | **Phase 1 proof of concept**: do DNS lookups from a real phone identify the apps in use accurately enough? |

## Hard constraints

These come from the build brief and must not be broken.

- **No paid third-party APIs and no runtime dependency on outside services.** The filter, domain map, policy reader, scorer and crawlers are ours. Free public data may only *seed* our own database: copy it in, never call it live, and only where the licence allows.
- **No traffic through our servers.** No cloud resolver, no VPN we sell. Filtering and matching run on the device. (The self-hosted AdGuard Home in `harness/` is a Phase 1 test harness, not the product.)
- **DuckDuckGo tracker data (`ddg_android.json`) is CC BY-NC-SA: reference or evaluation only.** Never shipped, never used to derive the shipped map. CI enforces this (`make check-licenses`).
- v2fly/domain-list-community and NextDNS services lists are MIT: fine to use, with attribution kept in the `source`/`license` columns.
- **Never call an app "safe".** We rate risk; every score links to its evidence; the method is published (`tracelight/rubric.py`).
- Apps are matched on **store IDs** (iOS bundle ID, Android package), never on names.
- On iPhone we claim **"apps you actually use"**, not every installed app.
- Open question, not decided: Apple's iTunes Search API for iOS metadata. Nothing here calls it.

## iOS app

`ios/` is a SwiftUI app plus a packet-tunnel extension, and a pure-Swift core pinned to the Python reference by golden tests. It needs a Mac with Xcode to run. See [`docs/IOS.md`](docs/IOS.md): the screens ported from `prototype/`, demo mode (sample data in the simulator), what is verified and what is not, and the decisions it needs (Apple Developer organization account, name, upstream resolver, blocklist).

```bash
python3 scripts/make_ios_resources.py && brew install xcodegen
cd ios && xcodegen generate && open Tracelight.xcodeproj    # Run on an iPhone simulator: it starts in demo mode
```

## Blocklist and licences

`data/blocklist.csv` (18,586 domains) is a licence-filtered copy of the StevenBlack/hosts unified list; sources with share-alike, non-commercial or unstated licences are left out, the rest are credited in [`docs/NOTICES.md`](docs/NOTICES.md). Refresh with `python3 scripts/ingest_blocklist.py <snapshot>`. See [`docs/DECISIONS.md`](docs/DECISIONS.md).

## Run it

Python 3.10+ and the standard library only. No install step, no network, no API keys.

```bash
make test             # 97 unit tests
make demo             # match data/sample_queries.jsonl, build build/report.html
make check-licenses   # licence guard
make eval             # precision/recall -> eval/report.md
```

Detect apps in any query log:

```bash
python3 -m tracelight.cli match queries.jsonl --report build/report.html
```

## Pieces

- **Matcher** (`tracelight/matcher.py`, `mapdb.py`): per client, queries are cut into 60 s windows. A domain owned by exactly one app (a *unique* domain) identifies it. *Shared* domains (several owners) only raise the confidence of an app already identified in the same window. Platform domains (google/apple/microsoft/...), lookalike domains (`whatsapp-plus.info`) and shared SDK domains never identify an app; SDK domains are listed as tracker evidence. Weight is 1 / number of owners. An app is never reported from shared or platform domains alone.
- **Domain map** (`data/`): `v0_map.csv` (seed, 9,260 rows, MIT) + `seed_extra.csv` (hand-curated, unverified: Careem, Talabat, Truecaller) + `shared_sdk_domains.csv` + `apps.json` (service key to store IDs; `null` = not verified yet).
- **Rubric** (`tracelight/rubric.py`): start at 100 and subtract; A ≥ 85, B 70–84, C 55–69, D 40–54, F < 40. `data/fixtures.json` holds the 5 sample cards; tests check they reproduce the brief's grades exactly.
- **APK extractor**: `python3 -m tracelight.cli apk app.apk --app com.example --out rows.csv` writes `v0_map.csv`-format rows with `source=apk-static` and prints known SDKs. Merge with `match --extra-map rows.csv`. Static analysis does not prove a domain is contacted.
- **Report page** (`report/template.html`, `tracelight/report.py`): one static file, no backend, no network. Detected apps without a fixture show "Review not ready", never an invented grade.
- **Eval** (`tracelight/synth.py`, `evaluate.py`): seeded synthetic logs with noise and decoys, plus a slot for real captures in `eval/real/` (`queries.jsonl` + `labels.json`).

![Report page](docs/report-page.png)

## Real iPhone capture (no server needed)

iOS can export its own per-app domain log: Settings > Privacy & Security > App Privacy Report (turn on, use apps, then Save). It gives Apple's ground truth of *which app contacted which domain*, so no VPS, certificate or manual labelling is needed.

```bash
python3 -m tracelight.cli eval --ios-report AppPrivacyReport.ndjson      # score the matcher against it
python3 -m tracelight.cli import-privacy-report AppPrivacyReport.ndjson   # propose map rows (review first)
python3 -m tracelight.cli import-privacy-report AppPrivacyReport.ndjson --apply
```

`--apply` writes only first-party rows for apps with a bundle ID in `data/apps.json` (`data/device_capture_ios.csv`) and Apple-labelled ad/analytics hostnames (`data/shared_sdk_domains.csv`). Other hostnames land in a "review" list and are never applied automatically. **Keep raw exports out of git**: they contain browsing context and your app list (`.gitignore` blocks `*.ndjson`).

First result, from one phone (see `eval/ios_capture_baseline.md`): 13 of 14 mapped apps detected from their own traffic; Telegram is invisible because it connects by raw IP. Precision was only about 0.5 because browser traffic and shared SDKs trigger other apps' domains. Requiring two distinct unique domains cuts wrong detections from 15 to 6 but loses ChatGPT and Claude.

How to capture well: [`docs/CAPTURE.md`](docs/CAPTURE.md). Check an export with `check-capture`, and test on a *different* capture than the one you trained on with `holdout --train a.ndjson --test b.ndjson`.

### Self-learning and updates

The app can learn new hostnames for apps it already knows from its own DNS, on the device, with safeguards against reinforcing its own mistakes: `selftrain`, `selftrain-confirm`, `selftrain-reject`, `selftrain-sim`. Map updates are a versioned, hash-checked `bundle`. Learning from *other users* is not built and needs a decision. See [`docs/SELF_LEARNING.md`](docs/SELF_LEARNING.md) and `eval/selftrain.md` (synthetic results).

### Learning unknown apps

```bash
python3 -m tracelight.cli learn day1.ndjson day2.ndjson     # register unknown apps, learn their domains
python3 -m tracelight.cli publish-learned noon tabby        # explicitly copy chosen apps into the committed map
```

For every bundle ID not in the map, `learn` registers a *provisional* app (name guessed from the bundle ID, flagged for review) and keeps its non-web, app-initiated, non-tracker domains, minus raw IPs, generic infrastructure (cloud, CDN), anything the map already owns, and anything several apps contact. A domain is **confirmed** if its name matches the app, or if it appears in two separate captures; otherwise it is a **candidate** that waits for review and is never used for matching. Confirmed rows join the map automatically on your machine.

Learned data lives in `learned/state.json`, which is **git-ignored**: it is effectively your phone's app list, so nothing reaches the committed map until you publish named apps. `holdout` now learns from the train capture too, and reports how many learned apps also appear in the test capture.

Limits: DNS-only logs carry no app label, so this needs a labelled source (App Privacy Report; Android per-app attribution later). Apps that connect by raw IP, or only use shared infrastructure, yield no domains. Names such as Botim (bundle `im.thebot`, domains `botim.*`) don't match by name and wait in the candidate list for a human.

### Observed-usage weighting

The map says which app *lists* a domain; captures say who really contacts it. `data/usage_stats.csv` (counts only, no apps or sites) records domains that **two or more different apps** contact. The matcher demotes those from "identifies an app" to "corroborates only" (`soft` evidence in the report), because in practice they are SDK endpoints (Facebook, Sentry, Adjust...). `--no-usage` turns it off.

Cross-validated on the iPhone capture (usage learned from other apps, map excluding the capture; `eval/weighting_experiment.md`): wrong detections 16 to 11, precision 0.54 to 0.63, no app lost. One phone, small numbers. Not solved: a web page that embeds YouTube, Bing or OpenAI looks exactly like using that app at the DNS level, and "domain seen on many websites" could not be learned from five sites. A browsing-signature filter (`--crowd-k`) helps a little but also removes correct detections, so it is off by default.

```bash
python3 scripts/weighting_experiment.py AppPrivacyReport.ndjson > eval/weighting_experiment.md
python3 -m tracelight.cli import-privacy-report a.ndjson b.ndjson --apply   # pass all exports; counts are recomputed
```

## Phase 1 harness (test only; not run in CI)

1. `cp harness/conf-AdGuardHome.example.yaml harness/conf/AdGuardHome.yaml`, put a TLS cert for your DoH hostname in `harness/certs/`, then `docker compose -f harness/docker-compose.yml up -d`.
2. **iPhone:** `python3 -m tracelight.cli profile https://dns.example.com/dns-query --out tracelight-dns.mobileconfig`, AirDrop it to the phone, install it in Settings.
3. **Android:** Settings > Network & internet > Private DNS > "Private DNS provider hostname", enter your DoT hostname.
4. Use the phone, then `make export-logs` and `python3 -m tracelight.cli match harness/queries.jsonl --report build/report.html`.

## Status and honesty notes

- The compose file, `.mobileconfig` and AdGuard log exporter are written and unit-tested against sample input but **have not been run against a real AdGuard Home or a real phone**. The APK extractor is tested on a synthetic DEX, not a real APK.
- Synthetic eval is generated from the same map the matcher reads, so it is an upper bound. The only real numbers so far are one iPhone's capture (`eval/ios_capture_baseline.md`), one session, ~15 minutes: a sanity check, not a benchmark. Android has no real capture yet.
- Keys in `v0_map.csv` are service names; `apps.json` maps a handful to store IDs (iOS bundle IDs for 14 apps are confirmed from the iPhone capture; Android packages are not). The rest, and almost all Indian and Gulf apps, are still missing (Careem/Talabat/Truecaller have one unverified domain each).
- Apps with no unique domain (e.g. fortnite, hbomax, hulu in v0) can never be detected from DNS alone.

## Open questions (flagged, not decided)

iTunes Search API vs our own store crawler · Will Play approve `QUERY_ALL_PACKAGES`? · Do India's 2022 CERT-In VPN directions apply to an on-device filter? · iOS `NEDNSSettingsManager` vs a local packet tunnel for per-lookup visibility · final name.

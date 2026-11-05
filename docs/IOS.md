# iOS app

Status: the **prototype's screens are ported to SwiftUI** and run in a demo mode with sample data; the filter and tunnel are still a first skeleton. The pure-Swift core is tested against the Python reference on a macOS CI runner. The app and the tunnel extension are compile-checked in CI but **have never run on a device**, and the extension cannot run in the simulator at all.

## The screens (ported from `prototype/`)

Onboarding, Today (trace map, For you, phone grade, quick wins), Apps, report card (score breakdown, evidence, per-app tracker switches, fixes, sources), Insights (lookups chart you can drag, who your apps talk to, where it goes, why we stopped it), Every lookup, lookup detail, Security (checks, scam checker, deletion request, connected accounts, breach alerts), Updates, policy change, notifications, weekly digest story, share card, settings, how grades work.

**Demo mode.** The simulator cannot run the tunnel, so the app shows the prototype's sample data there (and wherever you turn on *Settings > Use sample data*). The sample data is exported from `prototype/data.js` by `node scripts/export_prototype_data.js`, so the numbers are the prototype's own. In **real mode** the same screens are built from the on-device lookup log and the shipped map: today's counts, the trace map (grouped by who runs each tracker), detected apps, the live lookup list and the Today chart. Parts that need data we do not have are hidden or labelled, not faked: the country breakdown, 7 and 30 day ranges (the log keeps 24 hours), phone security checks (iOS exposes almost none), policy-change updates, and per-domain allow/block rules.

**Review without a Mac.** CI boots a simulator, launches every screen in demo mode and uploads screenshots (artifact `screenshots`). Launch arguments: `-demo`, `-screen <name>`, `-theme light|dark`, `-still`.

**Deliberate changes from the prototype:** onboarding says Tracelight adds a *VPN configuration that runs only on this iPhone*, not a "private DNS setting" (that is what our tunnel actually is, and what iOS will show); no Android; the share card uses the system share sheet instead of a separate "Save image"; the in-app notification banner is not ported (real notifications come later); Liquid Glass is approximated with system materials (the native tab bar and navigation pick it up automatically on newer SDKs).

## How it works

```
 any app ──DNS lookup──▶ iOS ──▶ fake DNS server 10.255.0.1 (routed into our local tunnel)
                                      │
                         PacketTunnelProvider (extension)
                           ├─ parse the question            (TracelightCore.DNS)
                           ├─ in the blocklist? answer 0.0.0.0 locally   ──▶ log "blocked"
                           └─ else forward to the upstream resolver       ──▶ log "allowed"
                                      │
                          lookups.jsonl in the App Group (24 h, 5000 entries, never uploaded)
                                      │
                      app: Matcher (shipped map + usage weighting) ──▶ "apps we think you use" + grades
```

Only the fake DNS address is routed into the tunnel (`includedRoutes`), so the extension sees DNS and nothing else. Detection runs in the app, not the extension, because extensions have a small memory limit.

## What is verified, and how
| Piece | Verified by | Verdict |
|---|---|---|
| Map, matcher, usage weighting, rubric | Golden vectors from the Python reference: 549 lookups, 7 matcher scenarios, 5 report cards, on a macOS runner | Matches Python |
| DNS parsing, blocking answers, IPv4/UDP framing | Unit tests on hand-built packets | Passes |
| Per-packet filter decision, blocklist, lookup log | Unit tests | Passes |
| App screens and tunnel extension | `xcodebuild` compile only (no signing); simulator screenshots of each screen in demo mode | See CI |
| Tunnel on a real device, App Store review | **Nothing** | Unknown |

## Facts that shape the design (from Apple developer forums and press, not the current Apple documentation: verify before relying on them)
- **`NEDNSSettingsManager` cannot give per-lookup visibility.** It only points the phone at a resolver, so the brief's open question is answered: it cannot power app detection. This is my inference from its role; Apple does not state it in those words.
- **A local packet tunnel is the route that works** (the Lockdown and 1Blocker precedent in the brief). Apple engineers have said running a DNS answerer inside a packet tunnel is not the *intended* use, and that a DNS proxy provider is the supported way to see DNS. As far as I know a DNS proxy provider needs a supervised or managed device, so it is not an option for a consumer app. Unverified. Expect behaviour to vary by iOS version, and expect App Review to look at this.
- **It is a VPN API**, so App Store guideline 5.4 applies. As I read the reports: an *organization* developer account, a clear statement of what data is collected and how it is used, and no selling or sharing of that data. The text of 5.4 has changed over the years and I could not confirm the current wording.
- **Apps can bypass it** by using their own encrypted DNS (DoH/DoT) or raw IPs. Those lookups are invisible to us. Telegram, for example, connects by raw IP.
- **Network Extension needs a paid Apple Developer account** and the `packet-tunnel-provider` entitlement. It does not run in the simulator.

## Decisions
See [`DECISIONS.md`](DECISIONS.md): Apple account (organization, decided), resolver (network DNS by default, built), blocklist (licence-filtered, built, 18,586 domains), name and identifiers (open), the packet-tunnel-versus-Apple-guidance risk (open), log retention, IPv6/TCP DNS.

## First device test
Nothing below has been run. Do these in order on a real iPhone with a paid developer account; stop at the first failure and send me the Console log.
1. Install, turn protection on, accept the VPN prompt. Does Today show "Protected"?
2. Browse a page and open an app. Do lookups appear in *Every lookup*?
3. Visit a site with ads. Are ad/tracker hostnames "Stopped" and does the page still work?
4. With "Your network's DNS": does the tunnel start on Wi-Fi? On mobile data? If it refuses, the message should say the network's DNS could not be found.
5. Switch Wi-Fi to mobile data. Does the tunnel restart by itself and keep working? (Relies on the on-demand rule.)
6. Switch the resolver to Cloudflare, then Quad9. Does browsing still work? (DoH to IP addresses.)
7. Check the extension's memory in Instruments (the blocklist is ~18.6k domains held in memory).
8. Load a page that needs a large DNS record. Does anything fail (TCP DNS is not handled)?
9. Turn protection off. Does the phone resolve normally, and does the on-demand rule stay off?
10. Reboot with protection on. Does it come back?

## Run it
```bash
python3 scripts/make_ios_resources.py     # map bundle, blocklist, fixtures -> ios/App/Resources (git-ignored)
cd ios
swift test                                # core + golden parity (macOS)
brew install xcodegen && xcodegen generate
open Tracelight.xcodeproj                 # set your team, then run on a real device
```
`python3 scripts/make_golden.py` regenerates the golden vectors after any change to the Python matcher; `make test` fails if they are stale.

## Not built yet
Real notifications, per-domain allow/block rules that reach the filter, a real Security tab (links to the right Settings pages), the app-search fallback against a real catalogue (the Add sheet uses the prototype's sample list), on-device self-training, map updates, and IPv6/TCP DNS.

# iOS app

Status: a **first skeleton**. The pure-Swift core is tested against the Python reference on a macOS CI runner. The app and the tunnel extension are compile-checked in CI but **have never run on a device**, and the extension cannot run in the simulator at all.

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
| App and tunnel extension | `xcodebuild` compile only (no signing) | See CI |
| Tunnel on a real device, App Store review | **Nothing** | Unknown |

## Facts that shape the design (from Apple developer forums and press, not the current Apple documentation: verify before relying on them)
- **`NEDNSSettingsManager` cannot give per-lookup visibility.** It only points the phone at a resolver, so the brief's open question is answered: it cannot power app detection. This is my inference from its role; Apple does not state it in those words.
- **A local packet tunnel is the route that works** (the Lockdown and 1Blocker precedent in the brief). Apple engineers have said running a DNS answerer inside a packet tunnel is not the *intended* use, and that a DNS proxy provider is the supported way to see DNS. As far as I know a DNS proxy provider needs a supervised or managed device, so it is not an option for a consumer app. Unverified. Expect behaviour to vary by iOS version, and expect App Review to look at this.
- **It is a VPN API**, so App Store guideline 5.4 applies. As I read the reports: an *organization* developer account, a clear statement of what data is collected and how it is used, and no selling or sharing of that data. The text of 5.4 has changed over the years and I could not confirm the current wording.
- **Apps can bypass it** by using their own encrypted DNS (DoH/DoT) or raw IPs. Those lookups are invisible to us. Telegram, for example, connects by raw IP.
- **Network Extension needs a paid Apple Developer account** and the `packet-tunnel-provider` entitlement. It does not run in the simulator.

## Decisions needed from you
1. **Apple Developer account.** A paid **organization** account (and a company that can enrol: D-U-N-S number, etc.). An individual account is probably not enough for a VPN-API app. Until it exists nothing here can run on a phone.
2. **Name and identifiers.** `app.tracelight.ios`, `app.tracelight.ios.tunnel` and `group.app.tracelight.ios` are placeholders. Renaming later is painful once the App Group and tunnel configuration are installed on test phones.
3. **Upstream resolver.** Allowed lookups are forwarded to `1.1.1.1` over plain UDP. That is a placeholder and a **privacy decision**: whoever runs the upstream sees every hostname. Options: the network's own resolver (best for privacy, harder to read on iOS), a public resolver, or DoH/DoT to a chosen provider. "We never see your phone" stays true for us, but the user's choice must be explained.
4. **The blocklist (blocking quality, not just licensing).** It currently holds **38 domains** from our SDK list. That is a demo, not a blocker. A real one needs a maintained list of tens of thousands of domains. Candidates carry different licences (some GPL or CC BY-SA, some permissive); the brief says nothing runs live from outside services and licences must allow redistribution. Needs a decision and a licence check. Until then do not market this as an ad blocker.
5. **What the log may hold.** Hostnames are browsing history. Today: 24 hours, 5000 entries, on the device, with a "clear" button. Confirm this is acceptable and what the privacy policy and the 5.4 disclosure will say.
6. **iPhone only for IPv4.** IPv6-only DNS and TCP DNS are not handled yet (they will bypass the filter or fail). Needs doing before launch.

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
Onboarding, the Insights and Security screens from the prototype, the app-search fallback ("add an app by hand"), the weekly digest and the shareable report card, on-device self-training, map updates, and IPv6/TCP DNS.

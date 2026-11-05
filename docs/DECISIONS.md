# Decisions

Status as of 2026-11-05. "Verified" means checked against a primary source or by a test; anything else is said to be unverified.

| # | Decision | Status | Notes |
|---|---|---|---|
| 1 | Apple Developer account | **Decided: an organization account under a company of your own** | Needs action from you (below) |
| 2 | Resolver for allowed lookups | **Decided and built: the network's own DNS by default**, with Cloudflare or Quad9 (encrypted) as the user's choice | Unverified on a device |
| 3 | Blocklist | **Decided and built: StevenBlack unified list, licence-filtered, plus our own SDK list** | Corrected from the first plan: see below |
| 4 | Name and identifiers | **Open** | Checklist below |
| 5 | Packet tunnel vs Apple's guidance (TN3120) | **Open: a real risk** | Needs you to read the note |
| 6 | Lookup log retention | Proposed: 24 h, on device, clear button, plus an off switch | Not confirmed; off switch not built |
| 7 | IPv6 and TCP DNS | Known limitation | Plan below |

## 1. Apple Developer account (organization)
What the sources say: an organization needs a **D-U-N-S number**, must be a recognised **legal entity**, and the person enrolling must have **authority to bind it** (or name a reference who confirms it). Apple says to allow **up to 5 business days** for D&B to issue a number and **up to 2 more** for Apple to receive it. I could not find Apple's own review time for the enrollment itself.
Sources: [Apple, D-U-N-S](https://developer.apple.com/support/D-U-N-S/), [Apple, enroll](https://developer.apple.com/programs/enroll/?product=WM).

Your next steps (I cannot do these): 1. have a legal entity (form one if needed; tell me where and I will note the steps); 2. look up whether it already has a D-U-N-S number with Apple's lookup tool, else request one; 3. enroll; 4. once enrolled, request nothing special for the packet-tunnel entitlement: Apple support says there is no approval step for it, but see item 5.

## 2. Resolver
Default is **your network's own DNS**, so no new company sees the hostnames. Options in Settings: Cloudflare (1.1.1.1) or Quad9 (9.9.9.9), both over DNS-over-HTTPS using IP addresses (a hostname would loop through our own tunnel). If the network's DNS cannot be found, the tunnel **refuses to start and says so**: it never falls back silently to a third party.
Built: `Resolvers` in the core (tested), a picker in Settings, forwarding with failover in the tunnel.
**Unverified (device only):** that `res_ninit` returns the network's resolvers inside the extension before our settings apply; that stopping the tunnel on a network change and letting the on-demand rule restart it works and re-reads them; that DoH to the IP addresses validates.
Limits: IPv6 resolvers are not supported yet and are ignored.

## 3. Blocklist
**Correction to my first recommendation.** StevenBlack's own entries are MIT, but the unified list is a merge of 14 third-party sources, each with its own licence (recorded in StevenBlack's repo and re-read on 2026-11-05):

| Used (permissive, with credit where required) | Excluded |
|---|---|
| StevenBlack (MIT), add.2o7Net / add.Dead / add.Risk / add.Spam / UncheckyAds (MIT), Badd-Boyz-Hosts (MIT), hostsVN (MIT), minecraft-hosts (CC0), adaway.org (CC BY 3.0), tiuxo (CC BY 4.0) | KADhosts (CC BY-SA: share-alike), mvps.org (CC BY-NC-SA), someonewhocares.org (non-commercial), yoyo.org (no licence stated) |

Result: **18,586 domains** from 11 sources (the full list has 77,758), still including the big ones (`doubleclick.net`, `google-analytics.com`, `demdex.net`, `amazon-adsystem.com`). Credits are in `docs/NOTICES.md` and CI fails if a used source is not credited or has a banned licence. `data/never_block.txt` stops core platform domains being blocked as a whole.
Not done: HaGeZi and AdGuard lists are **GPLv3** (verified from their LICENSE files) and are not used. Whether a list of domains is covered by GPL in a closed-source app is a question for a lawyer. Coverage is smaller than the full list, and the excluded KADhosts alone is half of it: expect a weaker blocker than the headline number suggests until we add our own and learned domains. Refresh with `scripts/ingest_blocklist.py` on a fresh snapshot; new sources it has not seen are reported and excluded until a human records their licence.

## 4. Name and identifiers (open)
Candidates from the write-up: Tracelight (placeholder), Quietline, Ledger. Before choosing: a domain you control (identifiers are reverse-domain), a trademark search in the markets that matter (US, UAE, India; I cannot search these registries from here), and the name available in App Store Connect (you can reserve one after enrolling). Identifiers are painful to change once test phones have the tunnel installed, so decide before TestFlight. When decided, I will change: `ios/project.yml` (bundle IDs), `TracelightShared` (bundle IDs and App Group), both `.entitlements` files, the README and the prototype wordmark.

## 5. Packet tunnel and Apple's guidance (open, real risk)
Apple support engineers have said a packet tunnel provider should not be used for something other than a VPN, pointing to **TN3120** ([forum thread](https://developer.apple.com/forums/thread/819032)). Our design is a local packet tunnel because I know of no other consumer route that sees lookups (`NEDNSSettingsManager` only sets a resolver). **I could not read TN3120's body** (the page needs a browser), so I do not know exactly what it forbids or recommends, or what restrictions the alternatives carry (for example supervised devices). Please read it, or paste it here, before we spend more on the iOS filter. Plan for rejection: submit an early TestFlight build to find out cheaply, and keep the Android route and the App Privacy Report import as the detection paths that do not depend on a tunnel.

## 6. Lookup log
Hostnames are browsing history. Proposed: kept 24 hours, 5,000 entries, on the device only, a clear button (built), and an off switch (not built: with it off, app detection cannot work, which the UI must say). Also needs to be in the privacy policy and Apple's data disclosure.

## 7. IPv6 and TCP DNS
The tunnel handles IPv4 UDP DNS only. A response too large for UDP makes the client retry over TCP to our address, which we drop. This is rare for ordinary lookups but real for large records. Fixing it needs a small TCP DNS responder in the extension (a TCP state machine) or a way to avoid truncation; neither is built.

# Self-learning and updates

"The app improves itself" is three different mechanisms with different risks. Only the first two are built.

| Layer | What changes | Where it lives | Built |
|---|---|---|---|
| **1. On-device learning** | New hostnames for apps we already know, learned from this phone's own DNS | A local overlay (`learned/selftrain.json`), never leaves the device | Yes: `selftrain.py` |
| **1b. Learning unknown apps** | New apps and their domains, from a *labelled* source (iOS App Privacy Report; Android per-app attribution later) | Local state, publish per app | Yes: `learn.py` |
| **2. Map updates** | The shipped map, by us, as a versioned bundle | Downloaded, verified, replaces the shipped map | Format and verification: `mapbundle.py`. No signing, no hosting |
| **3. Learning from other users** | The shared map, from many phones | A server we would run | **No. Needs your decision, see below** |

## Layer 1: how the on-device learner works

An **anchor window** is a window in which the *shipped* map identifies an app with two or more distinct unique domains. Unknown domains in that window get credit for that app. A domain is learned only if it:
- appears in at least 5 windows on at least 2 different days with one app,
- is that app's domain in at least 90% of the windows where it appears, and the runner-up app is under 50%,
- shows up in at least 15% of the app's windows **and in at most 2% of windows without the app**.

The last test matters: for an app that is used all the time, any noise domain looks associated with it. In simulation, with that test off and one app at 90% of sessions, 4 wrong domains were learned (3 shared SDKs, 1 noise). With it on, none (`eval/selftrain.md`).

### Safeguards (each has a test)
- **No feedback loop.** Anchors come only from the shipped map. A learned domain never creates evidence for itself, and it **never identifies an app alone**: it only raises confidence in an app that is already identified. A wrong lesson cannot turn into a false detection by itself.
- **Self-correcting.** Every run re-checks learned domains and drops one whose share falls. Stale candidates expire after 30 days.
- **The user has the last word.** `selftrain-reject` forgets a domain for good; `selftrain-confirm` turns it into a normal map row that can identify the app.
- **Never touches grades.** Nothing learned here feeds a report card or any claim about an app. It only affects "is this app in use".
- **Local only.** The state file is git-ignored and nothing is uploaded.

### What it cannot do
- It cannot find an app it has no shipped anchor for. For a brand-new app on a plain DNS log, the app can say only "an unknown app seems to be in use"; naming it needs the user (search-and-select) or a labelled source.
- On **iPhone** there is no per-app label at runtime (the App Privacy Report is a manual export, not an API), so iOS learns by anchor co-occurrence and user confirmation. **Android** can attribute each connection to an app, so it can learn far more, with labels.
- A web page embedding an app's widgets still looks like using the app at the DNS level. Learning does not fix that.
- Evidence so far is **synthetic**. The rules are tested on failure modes (shared SDKs, noise, browsing, overlapping apps, a dominant app), not on real phones for weeks.

## Layer 2: map updates

`python3 -m tracelight.cli bundle build --version 2026.11.05` writes one JSON file: apps, rows, SDK domains, cross-app counts, a version and a SHA-256 over the canonical content. A client must:
1. Refuse a version that is not newer than the installed one.
2. Refuse a bundle whose hash does not match, or with any licence outside `MIT` / `own`, or with DuckDuckGo-derived data.
3. Keep working offline from the bundle it already has. An update is optional and never required to run.
4. Never let a bundle overwrite on-device learned data.

**Not built:** a detached signature verified with a key pinned in the app (use the platform's own crypto: CryptoKit on iOS, `java.security` on Android), and hosting. Without a signature, a hash only detects corruption, not a malicious host. Hosting is also a runtime dependency on a service we run: the brief says nothing runs on our servers for *traffic*, so a static file is probably fine, but it needs a decision.

## Layer 3: learning from other users (your decision)

This is where the moat would grow fastest, and where the risks are highest. Open questions, **not decided here**:
- **Is it allowed at all?** The brief lists "anonymous user confirmations and corrections (later)". That means a server we run receiving data from phones, which has to square with "we never see your phone". If yes: opt-in only, and what is sent must be minimal (a domain and an app ID, no timestamps, no device ID).
- **Aggregation rule.** Nothing should enter the shared map from one phone. A sensible floor: a domain needs reports from at least N independent devices (say 20+) and a high agreement rate, then still passes human review before it is in a bundle.
- **Poisoning.** Anyone can fake reports to get a domain wrongly tied to an app, or to hide a tracker. Needs rate limits and anomaly checks. It also matters for the brief's defamation risk: a wrong mapping could produce a wrong grade.
- **Privacy of the contribution itself.** Even a domain-to-app report reveals that this person uses that app. Without noise or batching, that is sensitive (a dating or health app, say).

I would not build layer 3 until those are answered. Layers 1 and 2 do not depend on it.

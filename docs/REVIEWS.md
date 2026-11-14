# Policy reviews: the 50 most used apps in the US

**Status (2026-11-05): 0 of 50 reviewed. Blocked on network access, not on code.** This session cannot reach any company's privacy policy (every host is outside its allowed network domains), and reviews are not written from memory: see "Why not from memory".

## What exists
- `data/top_us_apps.csv`: the 50 apps, with the policy page to read for each. **The list is my assembly, not an official ranking.** I could not find one free, current, authoritative US top-50: Similarweb, Udonis and comScore give partial rankings from different years, and two of those pages are also outside the network allowlist. The list follows the apps those sources and the app stores repeatedly name. Edit the CSV to change it. Policy URLs are from memory and **unverified until fetched**; the fetch script reports any that fail.
- `scripts/fetch_policies.py`: downloads each policy into `policies_cache/` (git-ignored) with date and SHA-256.
- `scripts/find_evidence.py`: lists candidate sentences per topic (cross-app tracking and selling, precise location, contacts, messages and calls, biometric and typing data, AI training, retention and deletion, transfers) so a reviewer reads the right paragraphs. It decides nothing.
- `data/reviews/<id>.json` (format in `tracelight/reviews.py`) and `scripts/build_reviews.py`: validate, score with the rubric, write `data/reviews_built.json`.
- 9 tests for the review rules (`tests/test_reviews.py`).

## How a review is made
1. Fetch the policy. 2. Find the relevant passages. 3. Pick **exact quotes** for each signal that applies. 4. For regulator fines and breaches, fetch the decision or notice itself and quote it. 5. `build_reviews.py` checks every quote is word for word in the cached page and refuses the review otherwise.

## What a review can and cannot say
A policy review can check four of the rubric's six signals: cross-app tracking or sale of data (policy language), sensitive data collected, regulator fines and breaches (public decisions), and transfers to a jurisdiction a regulator found inadequate. It **cannot** check **ad SDKs in the app** (needs the app binary: Exodus-style analysis) or **what the app does against what it says** (needs behaviour data). Those two are listed as *not checked* and the grade is marked **provisional** ("4 of 6 signals checked"). A provisional grade can only be too kind, never too harsh, and the page says so. The five existing fixtures were researched with tracker data and are the only full grades.

## Why not from memory
Policies change, and I would be attributing sentences to named companies that I cannot show they wrote. That is inaccurate-by-default and a legal risk (the brief already flags developers contesting low scores). The rule is: no quote without a fetched page it appears in.

## Unblocking it
In the environment's network settings, either choose a broader access level (simplest: Full, temporarily) or add these hosts under Allowed domains:

`cash.app, discord.com, explore.zoom.us, help.doordash.com, help.instagram.com, help.netflix.com, openai.com, policies.google.com, policies.tinder.com, policy.pinterest.com, privacy.microsoft.com, privacy.thewaltdisneycompany.com, privacycenter.instagram.com, robinhood.com, telegram.org, us.shein.com, values.snap.com, venmo.com, www.amazon.com, www.bankofamerica.com, www.chase.com, www.duolingo.com, www.ebay.com, www.etsy.com, www.facebook.com, www.google.com, www.instacart.com, www.linkedin.com, www.lyft.com, www.mcdonalds.com, www.nbcuniversal.com, www.paypal.com, www.reddit.com, www.spotify.com, www.starbucks.com, www.target.com, www.temu.com, www.tiktok.com, www.twitch.tv, www.uber.com, www.walmart.com, www.wbd.com, www.whatsapp.com, x.com`

Regulator decisions and breach notices need more hosts (for example ftc.gov, edpb.europa.eu, dataprotection.ie, and state attorney general sites); I will list the exact ones once the policies are in. Steps: https://code.claude.com/docs/en/cloud-environments#network-access (a new session may be needed for the change to apply).

## Scale and time
Reading 50 policies properly is hours of work however it is done. With network access: fetching and finding candidate passages takes minutes; choosing and checking quotes for 50 apps is the long part. A faster, honest first release is the 10 biggest policy groups (Google, Meta, Amazon, TikTok, Snap, X, Reddit, Microsoft, Netflix, Spotify) which cover about 25 of the 50 apps because the apps within a group share one policy.

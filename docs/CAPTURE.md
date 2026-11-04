# How to take a useful iPhone capture

The App Privacy Report records, per app, which domains it contacted, with Apple's own attribution. That is our ground truth. It has **no per-lookup timing** (one record per app and domain), so how you capture decides how useful it is.

## Setup (once)
1. Settings > Privacy & Security > **App Privacy Report** > turn on. It logs from now on, for 7 days.
2. Optional but better: note the time you start and stop each app.

## Capture (about 30–45 minutes)
- **Use each app by itself, one at a time, for 3–5 minutes**, doing what a normal user does: sign in, scroll, search, open a few screens, play something. Open it fresh from the app switcher.
- **Avoid the browser.** Websites embed other companies' widgets, which look like those apps to a DNS filter. Browsing is the main source of false detections. If you must browse, say so in a note and keep it short.
- **Cover apps we are missing**: Indian apps (Swiggy, Zomato, PhonePe, Paytm), Gulf apps, banking, games. Apps with no unique domain only show up this way.
- **Include a few apps twice, on different days**, to see what is stable.
- Don't connect through a VPN or a custom DNS profile.

## Export and check
Settings > Privacy & Security > App Privacy Report > **Save App Activity** (top-right share icon). Then:

```bash
python3 -m tracelight.cli check-capture AppPrivacyReport.ndjson     # is it useful?
python3 -m tracelight.cli holdout --train day1.ndjson --test day2.ndjson   # the fair test
```

`learn` registers apps the map has never seen and learns their domains (kept local in `learned/`, git-ignored). `holdout` learns from the train capture(s) and scores on a different one. Never score a capture on a map that was built from the same capture.

## Privacy
The export contains the sites you visited and every app on your phone. **Do not commit it** (`*.ndjson` is git-ignored). Imported data is reduced to domains and counts; other apps are never named in the repo.

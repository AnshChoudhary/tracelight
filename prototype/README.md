# Tracelight UI prototype

A clickable web prototype of the Tracelight app, shown as an iPhone (Liquid Glass) and an Android phone (Material 3) side by side. Plain HTML, CSS and JavaScript: no build step, no dependencies, no network calls.

## Run it

```bash
python3 -m http.server 5180 --directory prototype
```

Then open http://localhost:5180. Below 620px wide it drops the device frame and shows one phone full screen, so it also works on a real phone.

## What's in it

- **Onboarding**: the promise ("we never see your phone"), turning on the filter, finding your apps.
- **Today**: trackers stopped, the trace map (phone → on-device filter → companies), "For you" insight cards, the phone's grade, quick wins.
- **Apps** and **report cards**: A–F grades, how the score adds up, evidence, trackers the app contacted (with per-app block switches), fixes, sources, deletion request.
- **Insights**: lookups over time (drag to explore), most stopped domains, which companies and countries your data goes to, why lookups were stopped, and a searchable live log with per-lookup detail and block/allow.
- **Security**: phone health checks, scam message checker, deletion and access requests, connected accounts, breach alerts.
- **Engagement**: Updates inbox, notification banners and settings, a weekly digest story, and a shareable report card (app names hidden by default).

## Design rules

- Type is the system font (SF) only.
- Colour is monochrome. Green only means "you're protected"; red only means "act on this".
- Grades are badges whose fill deepens with risk; only D and F are red.

## Review helpers

The bar above the phones switches platform and theme and jumps to any screen. URL parameters do the same:

```
?view=ios|android|both  &theme=light|dark  &go=today|apps|report|activity|log|domain|security|updates|notification|digest|share|policy|deletion|onboarding  &still=1
```

`still=1` turns off motion (useful for screenshots).

## Data

All data is sample data. The five report cards (Careem, Talabat, WhatsApp, Truecaller, TikTok) are the fixtures from the product write-up; anything not checked in that research is shown as "Not checked yet". Tracker counts, insights and notifications are illustrative.

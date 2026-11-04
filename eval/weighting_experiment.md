# Observed-usage weighting: cross-validated on a real iPhone capture

761 (app, domain) records. Records are grouped by app or by website and split into 5 folds; usage counts are learned from the other folds and the matcher runs on the held-out fold. The map excludes anything imported from the capture. Detections are judged at family level (WhatsApp ~ WhatsApp Business, ChatGPT ~ OpenAI). One phone, one session: small numbers.

| variant | correct | wrong | precision | recall (own traffic) | missed | wrong by cause |
|---|---|---|---|---|---|---|
| baseline (no weighting) | 19 | 16 | 0.543 | 14/15 | telegram | 6 unmapped app, 3 another mapped app, 7 web page / browser |
| cross-app: domain used by >=2 apps | 19 | 11 | 0.633 | 14/15 | telegram | 2 unmapped app, 2 another mapped app, 7 web page / browser |
| web-facing: domain on >=2 websites | 19 | 16 | 0.543 | 14/15 | telegram | 6 unmapped app, 3 another mapped app, 7 web page / browser |
| cross-app + web-facing | 19 | 11 | 0.633 | 14/15 | telegram | 2 unmapped app, 2 another mapped app, 7 web page / browser |
| cross-app + crowd_k=3 (window with >=3 apps) | 19 | 9 | 0.679 | 14/15 | telegram | 2 unmapped app, 2 another mapped app, 5 web page / browser |


**Reading it.** Cross-app weighting removes wrong detections (SDK endpoints that several apps contact, such as Facebook's)
without losing any app. Web-facing weighting did nothing here: each browser-triggered domain appeared on only one website in this
capture, so it cannot be learned from five sites. The crowd rule (many one-hit apps in a window) helps a little in combination but also
removes correct detections on its own, so it is off by default. What remains are browser pages that embed YouTube, Bing or OpenAI:
at the DNS level they look exactly like using those apps. Telegram is never detected because it connects by raw IP.


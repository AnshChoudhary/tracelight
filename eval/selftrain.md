# Self-training simulation

Synthetic: this tests the learning RULES (does it learn real new hostnames, and refuse shared SDKs, noise and web browsing?), not real phones. Regenerate with `python3 -m tracelight.cli selftrain-sim`.

30 apps, 60 new hostnames that truly belong to them, 3 new shared SDKs, 20 noise domains, 300 websites, 60 sessions a day, 10% of sessions with two apps at once, 20% browsing. Seed 11.

## Normal use

| day | hidden domains learned (correct) | wrong promotions | wrong, by kind |
|---|---|---|---|
| 1 | 0 / 60 | 0 | - |
| 3 | 18 / 60 | 0 | - |
| 7 | 58 / 60 | 0 | - |
| 14 | 60 / 60 | 0 | - |

## One app takes 60% of sessions

| day | hidden domains learned (correct) | wrong promotions | wrong, by kind |
|---|---|---|---|
| 1 | 0 / 60 | 0 | - |
| 3 | 4 / 60 | 0 | - |
| 7 | 22 / 60 | 0 | - |
| 14 | 59 / 60 | 0 | - |

## One app takes 90% of sessions

| day | hidden domains learned (correct) | wrong promotions | wrong, by kind |
|---|---|---|---|
| 1 | 0 / 60 | 0 | - |
| 3 | 2 / 60 | 0 | - |
| 7 | 5 / 60 | 0 | - |
| 14 | 39 / 60 | 0 | - |

## Why the "appears when the app is absent" test exists

With one app at 90% of sessions and that test switched off, day 14 shows **4 wrong promotions** (sdk 3, noise 1): a dominant app makes any domain look associated with it. With the test on, there are none.

Looser settings (3 windows, 1 day, 70% share) promoted a noise domain on day 1, so the thresholds are not decoration.

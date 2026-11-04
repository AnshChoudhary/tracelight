import tempfile
import unittest
from pathlib import Path

from tracelight import evaluate, selftrain_sim
from tracelight.matcher import Matcher
from tracelight.selftrain import DAY, SelfTrainer
from tests.helpers import q, tiny_db

T0 = 1_790_000_000.0 - (1_790_000_000.0 % DAY)


def db():
    d = tiny_db()
    d.add("beta", "beta-cdn.net", "t", "MIT")       # beta needs two unique domains to be an anchor
    return d


def session(i, day, app, extra=()):
    """One window: two unique shipped-map domains of `app` plus `extra` unknown hosts."""
    t = T0 + day * DAY + i * 300
    uniq = {"alpha": ["alpha.com", "alpha-cdn.net"], "beta": ["beta.com", "beta-cdn.net"]}[app]
    return [q(h, t + k, "c") for k, h in enumerate(list(uniq) + list(extra))]


def feed(tr, plan):
    out = None
    for i, (day, app, extra) in enumerate(plan):
        out = tr.observe(session(i, day, app, extra))
    return out


class Promotion(unittest.TestCase):
    def test_promotes_domain_that_keeps_appearing_with_one_app_across_days(self):
        tr = SelfTrainer(db())
        feed(tr, [(0, "alpha", ["new.alpha-svc.net"])] * 3 + [(1, "alpha", ["new.alpha-svc.net"])] * 3)
        self.assertEqual(tr.state["learned"], {"alpha-svc.net": "alpha"})
        self.assertEqual(tr.db.learned, {"alpha-svc.net": "alpha"})

    def test_needs_several_days_and_several_windows(self):
        one_day = SelfTrainer(db())
        feed(one_day, [(0, "alpha", ["new.svc.net"])] * 8)
        self.assertEqual(one_day.state["learned"], {})
        few = SelfTrainer(db())
        feed(few, [(0, "alpha", ["new.svc.net"])] * 2 + [(1, "alpha", ["new.svc.net"])] * 2)
        self.assertEqual(few.state["learned"], {})

    def test_shared_domain_across_apps_is_not_learned(self):
        tr = SelfTrainer(db())
        feed(tr, [(d, a, ["sdk.vendor.io"]) for d in (0, 1) for a in ("alpha", "beta") for _ in range(3)])
        self.assertEqual(tr.state["learned"], {})

    def test_domain_that_also_appears_without_the_app_is_not_learned(self):
        tr = SelfTrainer(db())
        plan = [(d, "alpha", ["x.noise.net"]) for d in (0, 1) for _ in range(3)]
        feed(tr, plan)
        self.assertEqual(tr.state["learned"], {"noise.net": "alpha"})        # looks perfect so far...
        tr2 = SelfTrainer(db())
        plan2 = plan + [(d, "beta", ["x.noise.net"]) for d in (0, 1) for _ in range(2)]
        feed(tr2, plan2)
        self.assertEqual(tr2.state["learned"], {})                            # ...until it also shows up with beta

    def test_heavy_app_does_not_make_noise_look_associated(self):
        # alpha runs in 40 windows, beta in 2; noise appears in 30% of all windows incl. the ones without alpha
        tr = SelfTrainer(db())
        plan = []
        for i in range(60):
            plan.append((i % 3, "alpha", ["x.noise.net"] if i % 3 == 0 else []))
        plan += [(0, "beta", ["x.noise.net"])] * 3 + [(1, "beta", ["x.noise.net"])] * 3 + [(0, "beta", [])] * 6
        feed(tr, plan)
        self.assertEqual(tr.state["learned"], {})

    def test_windows_with_no_anchor_never_teach(self):
        tr = SelfTrainer(db())
        for i in range(12):
            tr.observe([q("web.example.org", T0 + (i % 2) * DAY + i * 300, "c"), q("other.example.net", T0 + i * 300 + 1, "c")])
        self.assertEqual(tr.state["learned"], {})

    def test_skips_ips_and_infrastructure(self):
        tr = SelfTrainer(db())
        feed(tr, [(d, "alpha", ["1.2.3.4", "x.cloudfront.net", "y.amazonaws.com"]) for d in (0, 1) for _ in range(4)])
        self.assertEqual(tr.state["learned"], {})
        self.assertNotIn("1.2.3.4", tr.state["stats"])

    def test_known_domains_are_not_candidates(self):
        tr = SelfTrainer(db())
        feed(tr, [(0, "alpha", ["x.google.com", "t.tracker.io", "pair.com"])] * 2)
        self.assertEqual(tr.state["stats"], {})


class SafeguardsInMatching(unittest.TestCase):
    def learned_db(self):
        tr = SelfTrainer(db())
        feed(tr, [(0, "alpha", ["new.alpha-svc.net"])] * 3 + [(1, "alpha", ["new.alpha-svc.net"])] * 3)
        return tr

    def test_learned_domain_never_identifies_an_app_alone(self):
        tr = self.learned_db()
        self.assertEqual(Matcher(tr.db).match([q("api.alpha-svc.net", 0)]), [])

    def test_learned_domain_corroborates_an_identified_app(self):
        tr = self.learned_db()
        alone = Matcher(tr.db).match([q("alpha.com", 0)])[0].confidence
        det = Matcher(tr.db).match([q("alpha.com", 0), q("api.alpha-svc.net", 1)])
        self.assertGreater(det[0].confidence, alone)
        self.assertIn("learned", {e["kind"] for e in det[0].evidence})

    def test_learned_domains_cannot_create_anchors(self):
        tr = self.learned_db()
        tr.state["learned"]["other-svc.net"] = "alpha"
        tr.sync()
        for i in range(8):                       # windows with only learned domains: no anchor, so nothing to learn from
            tr.observe([q("a.alpha-svc.net", T0 + (i % 2) * DAY + i * 300, "c"), q("b.other-svc.net", T0 + i * 300 + 1, "c"),
                        q("c.fresh-svc.net", T0 + i * 300 + 2, "c")])
        self.assertNotIn("fresh-svc.net", tr.state["learned"])
        self.assertEqual(tr.state["stats"]["fresh-svc.net"]["by_app"], {})     # credited to no app
        self.assertNotIn("other-svc.net", tr.state["learned"])                  # a planted lesson also fails the checks

    def test_demotes_when_the_domain_turns_out_to_be_shared(self):
        tr = self.learned_db()
        for i in range(10, 40):                  # now it keeps showing up with beta too
            tr.observe(session(i, 2, "beta", ["new.alpha-svc.net"]))
        self.assertNotIn("alpha-svc.net", tr.state["learned"])
        self.assertNotIn("alpha-svc.net", tr.db.learned)

    def test_reject_is_permanent_and_confirm_identifies(self):
        tr = self.learned_db()
        tr.reject("x.alpha-svc.net")
        self.assertEqual(tr.state["learned"], {})
        feed(tr, [(d, "alpha", ["new.alpha-svc.net"]) for d in (3, 4) for _ in range(4)])
        self.assertEqual(tr.state["learned"], {})                              # never relearned
        tr.confirm("api.mine.example", "alpha")
        self.assertEqual([d.key for d in Matcher(tr.db).match([q("api.mine.example", 0)])], ["alpha"])

    def test_expiry_and_roundtrip(self):
        tr = SelfTrainer(db(), expire_days=10)
        tr.observe(session(0, 0, "alpha", ["x.stale.net"]))
        self.assertIn("stale.net", tr.state["stats"])
        r = tr.observe(session(1, 20, "alpha", []))
        tr.observe(session(2, 40, "alpha", []))
        self.assertNotIn("stale.net", tr.state["stats"])
        feed(tr, [(50, "alpha", ["n.keep.net"])] * 3 + [(51, "alpha", ["n.keep.net"])] * 3)
        with tempfile.TemporaryDirectory() as d:
            tr.save(Path(d) / "s" / "st.json")
            again = SelfTrainer.load(db(), Path(d) / "s" / "st.json")
        self.assertEqual(again.db.learned, tr.db.learned)


class Simulation(unittest.TestCase):
    def test_learns_hidden_domains_without_learning_shared_sdks_or_noise(self):
        d = evaluate.base_db(Path(__file__).resolve().parent.parent / "data")
        # a dominant app starves the others of data, so learning is slower there (but still never wrong)
        for kw, floor in (({}, 0.8), ({"heavy": 0.9}, 0.4)):
            res = selftrain_sim.simulate(d, days=14, seed=5, **kw)
            last = res["curve"][-1]
            self.assertEqual(last["wrong"], 0, last)
            self.assertGreater(last["learned_correct"], floor * last["hidden_total"], last)
            for dom in res["trainer"].state["learned"]:
                self.assertFalse(dom.startswith("new-sdk-") or dom.startswith("tp-noise") or dom.startswith("site"), dom)


if __name__ == "__main__":
    unittest.main()

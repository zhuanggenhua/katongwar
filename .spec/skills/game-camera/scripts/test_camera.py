import copy
import math
from pathlib import Path
import unittest
from camera import evaluate, from_report, intersects, read


class RigTest(unittest.TestCase):
    def setUp(self):
        self.cfg = read(Path(__file__).resolve().parents[1]/"references"/"meadow.json")

    def test_offcenter_and_endpoints(self):
        self.cfg["target"] = [2, 0, -1]
        result = evaluate(self.cfg)
        self.assertGreater(result["anchor_px"][0],800)
        self.assertLess(result["max_drift_px"],1e-5)
        self.assertEqual(result["samples"][0]["origin"],[0,10,22])
        self.assertEqual(result["samples"][-1]["pitch"],75.0)
        self.assertAlmostEqual(result["samples"][-1]["span_at_target"]/result["samples"][0]["span_at_target"],1.65,places=5)

    def test_hand_projection(self):
        self.cfg["camera"] = dict(origin=[0,10,10],pitch=45,fov=90,size=[1000,1000])
        self.cfg["units"] = [dict(id="p",foot=[0,0,0],width=1,height=2)]
        result = evaluate(self.cfg)
        self.assertAlmostEqual(result["anchor_px"][1],500)
        unit = result["samples"][0]["units"][0]
        self.assertAlmostEqual(unit["height_px"],500/9,places=3)
        self.assertAlmostEqual(unit["camera_parallel_px"],500*2/math.sqrt(200),places=3)

    def test_ground_fallback_and_heading(self):
        del self.cfg["target"]
        self.cfg["camera"]["yaw"] = 30
        result = evaluate(self.cfg)
        self.assertAlmostEqual(result["anchor_px"][0],800)
        self.assertAlmostEqual(result["anchor_px"][1],500)
        self.assertAlmostEqual(result["target"][1],0)
        self.assertTrue(all(s["yaw"] == 30 for s in result["samples"]))

    def test_reference_readability(self):
        result = evaluate(self.cfg)
        self.assertFalse(result["samples"][0]["units"][1]["risks"])
        self.assertIn("small",result["samples"][-1]["units"][1]["risks"])

    def test_frustum_and_obstacle(self):
        self.cfg["units"].extend([dict(id="outside",foot=[100,0,0],width=1,height=1),
                                  dict(id="behind",foot=[0,0,30],width=1,height=1)])
        self.cfg["obstacles"] = [dict(id="block", min=[-2,0,10], max=[2,7,12])]
        first = evaluate(self.cfg)["samples"][0]
        self.assertIn("target_blocked",first["risks"])
        self.assertEqual(first["units"][1]["hits"]["head"],["block"])
        self.assertIn("out_of_frame",first["units"][-2]["risks"])
        self.assertIn("near_or_behind",first["units"][-1]["risks"])

    def test_segment(self):
        self.assertFalse(intersects([0,0,1],[0,0,0],[-1,-1,-3],[1,1,-1]))
        self.assertTrue(intersects([0,0,1],[0,0,-5],[-1,-1,-3],[1,1,-1]))
        self.assertFalse(intersects([0,0,1],[0,0,-5],[1,-1,-3],[3,1,-1]))

    def test_report(self):
        src = {"views":[dict(camera="[X: (1,0,0), Y: (0,0.8,-0.6), Z: (0,0.6,0.8), O: (4,10,22)]",size=[1600,1000],fov=52)]}
        self.assertAlmostEqual(from_report(src,0)["pitch"],math.degrees(math.asin(.6)))
        with self.assertRaises(ValueError):
            from_report(src,-1)
        src["views"][0]["camera"] = src["views"][0]["camera"].replace("1,0,0","2,0,0")
        with self.assertRaises(ValueError):
            from_report(src,0)

    def test_reject_invalid(self):
        for patch in [dict(samples=1),dict(target=[0,0,50]),dict(seconds=0),dict(min_px=-1),
                      dict(end=dict(pitch=90,fov=0,span_scale=1)),dict(near=float("inf"))]:
            with self.subTest(patch=patch), self.assertRaises(ValueError):
                evaluate({**copy.deepcopy(self.cfg),**patch})


if __name__ == "__main__":
    unittest.main()


"""运行 python -B tests/test_trail_strip.py。"""
import math
from pathlib import Path
import sys
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "scripts"))
from trail_strip import samples, strip


def track(xs):
    return samples({"samples": [
        {"t": i, "a": [x, 0, 0], "b": [x, 1, 0]} for i, x in enumerate(xs)
    ]})


class TrailTest(unittest.TestCase):
    def test_nonuniform_motion(self):
        mesh = strip(track([0, 1, 4]), 2, 2)
        self.assertEqual(mesh["vertices"][2], [1, 0, 0, .75, 0, .5])
        self.assertEqual(mesh["length"], 4)
        self.assertEqual(len(mesh["indices"]), 12)

    def test_subframe_seek(self):
        rows = track([0, 2, 4])
        first = strip(rows, 1.5, 1)
        strip(rows, .5, 1)
        self.assertEqual(first, strip(rows, 1.5, 1))
        self.assertEqual(first["vertices"][0], [3, 0, 0, 0, 0, 0])
        self.assertEqual(first["vertices"][-1], [1, 1, 0, 1, 1, 1])

    def test_gap_and_hold(self):
        rows = track([0, 1, 100, 101])
        rows[2] = (*rows[2][:3], True)
        self.assertEqual(strip(rows, 2, 3)["vertices"], [])
        self.assertEqual(strip(rows, 3, 3)["length"], 1)
        self.assertEqual(strip(track([4, 4, 4]), 2, 1)["indices"], [])

    def test_mirror(self):
        a = strip(track([0, 1, 4]), 2, 2)
        b = strip(track([0, -1, -4]), 2, 2)
        for x, y in zip(a["vertices"], b["vertices"]):
            self.assertEqual(x[0], -y[0])
            self.assertEqual(x[1:], y[1:])

    def test_emission_window_and_stop(self):
        rows = track([0, 2, 2, 2])
        self.assertEqual(strip(rows, .5, 2, .6)["vertices"], [])
        self.assertEqual(strip(rows, 1, 2, .75)["length"], .5)
        self.assertEqual(strip(rows, 2, 2)["vertices"][0][-1], .5)
        self.assertEqual(strip(rows, 3, 2)["vertices"], [])

    def test_tracks_and_bad_input(self):
        doc = {"rate": 60, "tracks": {"A": {"pos": [0,0,0,1,0,0]},
                                      "B": {"pos": [0,1,0,1,1,0]}}}
        rows = samples(doc, "A", "B")
        self.assertEqual(strip(rows, 1/60, .1)["length"], 1)
        for t, duration in ((-.5, .1), (.3, 1), (0, 0), (0, math.nan)):
            with self.assertRaises(ValueError):
                strip(rows, t, duration)
        doc["tracks"]["A"]["pos"].pop()
        with self.assertRaises(ValueError):
            samples(doc, "A", "B")


if __name__ == "__main__":
    unittest.main()

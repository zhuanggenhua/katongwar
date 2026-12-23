"""Regression cases for a measured assembly. No project or engine required."""
import json
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

from check_assembly import check

SCRIPTS = Path(__file__).resolve().parent


class Assembly(unittest.TestCase):
    def setUp(self):
        self.doc = json.loads((SCRIPTS.parent / "assets/assembly.json").read_text("utf-8"))
        self.data = self.doc["assembly"]
        self.hinge = self.data["actual"][2]

    def test_order_and_normalization(self):
        self.doc["section"] = {}
        out = check(self.doc)
        self.assertTrue(out["ok"])
        self.assertEqual(len(out["matches"]), 3)
        self.assertEqual(out["matches"][1]["angle_degrees"], 0.0)

    def test_boundary_and_half_turn(self):
        self.hinge["position"][0] += 0.01
        self.assertTrue(check(self.doc)["ok"])
        self.hinge["forward"] = [0, 0, -1]
        out = check(self.doc)
        self.assertFalse(out["ok"])
        self.assertEqual(out["matches"][1]["angle_degrees"], 180.0)

    def test_multiple_failures(self):
        self.hinge.update({"position": [1.02, 0.5, 3], "collider": "frame", "role": "trim"})
        del self.hinge["forward"]
        errors = check(self.doc)["errors"]
        self.assertEqual(len(errors), 4)
        for field in ("position", "collider", "role", "forward"):
            self.assertTrue(any(field in e for e in errors))

    def test_vertical_offset_and_disappearing_contact(self):
        self.hinge["position"][1] += 0.2
        self.data["actual"][0]["id"] = "spare"
        errors = check(self.doc)["errors"]
        self.assertIn("counter.light: missing", errors)
        self.assertIn("spare: unexpected", errors)
        self.assertEqual(len(errors), 3)

    def test_empty_actual_is_not_a_pass(self):
        self.data["actual"] = []
        self.assertEqual(len(check(self.doc)["errors"]), 3)

    def test_bad_measurements(self):
        for patch in ({"forward": [0, 0, 0]}, {"id": "counter.light"}, {"position": [1, 2]},
                      {"position": [0, True, 0]}, {"position": [0, float("nan"), 0]},
                      {"postion": [0, 0, 0]}, {"role": ""}):
            with self.subTest(patch=patch), self.assertRaises(ValueError):
                check({"assembly": dict(self.data, actual=self.data["actual"][:2] + [dict(self.hinge, **patch)])})
        for patch in ({"expected": []}, {"angle_degrees": -1}, {"tolerance": float("inf")}):
            with self.subTest(patch=patch), self.assertRaises(ValueError):
                check({"assembly": dict(self.data, **patch)})

    def test_exit_codes(self):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "test.json"
            for status, offset in [(0, 3), (1, 4), (2, None)]:
                self.hinge["position"][2] = offset
                path.write_text(json.dumps(self.doc), encoding="utf-8-sig")
                result = subprocess.run([sys.executable, "-B", str(SCRIPTS / "check_assembly.py"), str(path)],
                                        capture_output=True, text=True)
                self.assertEqual(result.returncode, status, result.stderr)
                self.assertEqual(json.loads(result.stdout)["ok"], status == 0)


if __name__ == "__main__":
    unittest.main()

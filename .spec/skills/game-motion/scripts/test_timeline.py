"""Exercise frame timing, evidence checks, retiming and CLI file safety."""
import csv
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

from timeline import compile_timeline, rows

EXAMPLE = Path(__file__).resolve().parents[1] / "assets/feedback.json"


class Timeline(unittest.TestCase):
    def setUp(self):
        self.spec = json.loads(EXAMPLE.read_text("utf-8"))
        self.keys = self.spec["tracks"]["跳字"]

    def test_native(self):
        r, _ = compile_timeline(self.spec)
        self.assertEqual(r["issues"], [])
        self.assertEqual(r["duration_s"], 0.8)
        self.assertEqual(r["shots"][1]["duration_frames"], 18)
        frames = list(rows(self.spec))
        self.assertEqual(len(frames), 48)
        self.assertEqual(frames[0]["source_s"], 2)
        self.assertEqual([f["frame"] for f in frames if f["cut"]], [30])
        self.assertEqual(frames[30]["source_frame"], 150)
        self.assertEqual(frames[30]["track"], "面板")
        self.assertEqual([f["scale"] for f in frames[4:6]], [1.18] * 2)
        self.assertEqual([f["held"] for f in frames[4:6]], [0, 1])
        self.assertAlmostEqual(frames[2]["y_px"], -10.5)
        self.assertEqual([f["y_px"] for f in frames[10:20]], [-18] * 10)
        self.assertGreater(frames[20]["alpha"], 0)
        self.assertLess(frames[20]["alpha"], 1)

    def test_target_rate(self):
        r, _ = compile_timeline(self.spec, "30")
        self.assertEqual(r["issues"], [])
        self.assertEqual(r["poses"][2]["sampled_frames"], 5)
        frames = list(rows(self.spec, "30"))
        self.assertEqual([x["source_frame"] for x in frames], list(range(120,168,2)))
        self.assertEqual(frames[15]["cut"], 1)
        r, _ = compile_timeline(self.spec, "15")
        self.assertEqual(r["issues"], ["面板/入场: skipped at 15 fps"])

    def test_fractional(self):
        data = {"fps": "30000/1001", "frames": 30000,
                "shots": [{"name": "a", "frame": 0}, {"name": "b", "frame": 29999}]}
        r, _ = compile_timeline(data, 30)
        self.assertEqual(r["samples"], 30030)
        self.assertEqual(r["duration_s"], 1001)
        self.assertEqual(r["shots"][1]["first_sample"], 30029)

    def test_missed_beat_and_short_shot(self):
        self.spec["shots"][1].update(beat_s="8/15", min_frames=19)
        r, _ = compile_timeline(self.spec)
        self.assertEqual(len(r["issues"]), 2)
        self.assertAlmostEqual(r["shots"][1]["error_ms"], -100/3)

    def test_bad_input(self):
        for bad in ({"frame": 1.1}, {"hold": 7}, {"hold": 0},
                    {"ease": "illegal"}, {"values": {"x": 2}}, {"frames": 1}):
            with self.subTest(bad=bad), self.assertRaises(ValueError):
                self.keys[1] = dict(frame=4, name="mid", values=self.keys[0]["values"]) | bad
                compile_timeline(self.spec)

    def test_cli(self):
        with tempfile.TemporaryDirectory(prefix="motion-check-") as tmp:
            path = Path(tmp) / "sample.csv"
            report = Path(tmp) / "report.json"
            cmd = [sys.executable, "-X", "utf8", str(Path(__file__).with_name("timeline.py")),
                   str(EXAMPLE), "--sample-fps", "15", "--csv", str(path), "--report", str(report)]
            self.assertEqual(subprocess.run(cmd, capture_output=True).returncode, 2)
            self.assertEqual(len(json.loads(report.read_text("utf-8"))["issues"]), 1)
            with path.open(encoding="utf-8-sig", newline="") as f:
                self.assertEqual(len(list(csv.DictReader(f))), 12)
            original = path.read_bytes()
            self.assertEqual(subprocess.run(cmd, capture_output=True).returncode, 1)
            self.assertEqual(path.read_bytes(), original)


if __name__ == "__main__":
    unittest.main()

import json
from pathlib import Path
import sys
import tempfile
import unittest
from PIL import Image

sys.path.insert(0,str(Path(__file__).resolve().parents[1]/"scripts"))
from pixelfx import check_id, compare, perf_rows


class PixelTest(unittest.TestCase):
    def test_perf(self):
        sample=dict(frames=60,frame_ms=dict(mean=3,p95=5),gpu_ms=dict(mean=2),
                    draw_calls=dict(mean=4),video_mem_mb=50)
        report=dict(port="pixel-baked",stress=8,machine=dict(gpu="test"),
                    effects={"x":dict(single=sample,crowd=sample,bake=sample)})
        self.assertEqual(len(list(perf_rows(report,"baked",["x"],8))),3)
        with self.assertRaises(ValueError):
            list(perf_rows(report,"live",["x"],8))
        sample["frames"]=0
        with self.assertRaises(ValueError):
            list(perf_rows(report,"baked",["x"],8))

    def test_id(self):
        self.assertEqual(check_id("melee/spin-slash"), "melee/spin-slash")
        for s in ("../demo","test/*","--out","a/b/c"):
            with self.assertRaises(ValueError):
                check_id(s)

    def test_alpha_and_rounding(self):
        with tempfile.TemporaryDirectory() as tmp:
            p=Path(tmp)/"test.png"
            Image.new("RGBA",(1,1),(200,2,3,127)).save(p)
            info=dict(frameSize=[1,1],frames=1,fps=30,loop=False,pivot=[0,0])
            frame=dict(x=0,y=0,w=1,h=1)
            p.with_suffix(".json").write_text(json.dumps(dict(
                meta=dict(pixelfx=info),frames=[dict(frame=frame)])))
            m=[1,1,1,30,False,0,0]
            def check(r,a):
                return compare(p,bytes([r,2,3,a]),m)
            self.assertTrue(check(200,127)["exact"])
            self.assertFalse(check(201,127)["exact"])
            self.assertTrue(check(201,127)["within_tolerance"])
            self.assertFalse(check(200,126)["within_tolerance"])
            self.assertFalse(check(100,127)["within_tolerance"])
            with self.assertRaises(ValueError):
                compare(p,b"",m)
            m[-1]=1
            with self.assertRaises(ValueError):
                check(200,127)


if __name__=="__main__":
    unittest.main()

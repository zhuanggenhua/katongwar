import unittest
from pathlib import Path
from tempfile import TemporaryDirectory
from PIL import Image
from dual_matte import recover,run


def samples():
    colors=[(0,0,0),(255,255,255),(8,126,231),(243,90,15)]
    image=Image.new('RGBA',(256,4))
    image.putdata([(*rgb,a) for rgb in colors for a in range(256)])
    result=[]
    for val in (0,255):
        base=Image.new('RGB',image.size,(val,)*3)
        base.paste(image,(0,0),image.getchannel('A'))
        result.append(base)
    return image,*result


class DualMatte(unittest.TestCase):
    def test_full_ramp(self):
        ref,a,b=samples()
        result,stats=recover(a,b)
        self.assertEqual(result.getchannel('A').tobytes(),ref.getchannel('A').tobytes())
        self.assertLessEqual(max(stats['max_error']),1)
        self.assertEqual(result.getpixel((255,2)),ref.getpixel((255,2)))
        self.assertEqual(result.getpixel((0,2)),(0,0,0,0))

    def test_bad_pairs(self):
        _,a,b=samples()
        for x,y in [(b,a),(a,a),(a,b.crop((0,0,20,4)))]:
            with self.assertRaises(ValueError):
                recover(x,y)
        b.putpixel((62,1),(40,210,250))
        with self.assertRaisesRegex(ValueError,'reconstruction'):
            recover(a,b)

    def test_file_contract(self):
        ref,a,b=samples()
        with TemporaryDirectory() as tmp:
            x,y,out=[Path(tmp)/s for s in ('黑.png','白.png','成品.png')]
            a.save(x)
            b.save(y)
            original=x.read_bytes()
            with self.assertRaises(FileExistsError):
                run(x,y,x)
            self.assertEqual(original,x.read_bytes())
            ref.save(x)
            with self.assertRaises(ValueError):
                run(x,y,out)
            self.assertFalse(out.exists())
            a.save(x)
            run(x,y,out)
            with Image.open(out) as image:
                self.assertEqual(image.size,ref.size)
                self.assertEqual(image.mode,'RGBA')


if __name__=='__main__':
    unittest.main()

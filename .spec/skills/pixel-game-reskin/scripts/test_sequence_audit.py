import json
from pathlib import Path
from tempfile import TemporaryDirectory
import unittest

from PIL import Image
from sequence_audit import scan, compare, select, load


class Audit(unittest.TestCase):
    def setUp(self):
        temp = TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)
        self.src = self.root/'角色.png'
        self.src_report = self.sheet(self.src,[1,1,2,None],3)

    def sheet(self, path, values, n=4):
        im = Image.new('RGBA',(4*80,4))
        for i,v in enumerate(values):
            if v is not None:
                im.putpixel((80*i+1,2),(v,2,3,255))
            im.putpixel((80*i,0),(i,3,2,0))
        im.save(path)
        return scan(path,[4,1],n)

    def test_duplicates(self):
        a = self.src_report
        self.assertEqual(a['repeats'],[[1,2]])
        for v in ([3,3,5,None],[1,3,3,None],[1,1,None,None]):
            b = self.sheet(self.root/'after.png',v,3)
            self.assertEqual(bool(compare(a,b)), v[1]==v[2] or v[2] is None)
        self.assertEqual(len(compare(a,self.sheet(self.root/'after.png',[1,3,3,None],3))),2)

    def test_input(self):
        with self.assertRaises(ValueError):
            scan(self.src,[3,1])
        with self.assertRaises(ValueError):
            scan(self.src,[4,1],2)
        with self.assertRaises(ValueError):
            self.sheet(self.root/'empty.png',[None]*4)
        self.assertEqual(scan(self.src,[4,1])['empty'],[4])

    def test_identity(self):
        r = self.src_report
        labels = ['L','R']
        opts = {'sha256':r['sha256'],'picks':{'L':{'frame':1,'reason':'left'},
                                             'R':{'frame':3,'reason':'right'}}}
        self.assertEqual(select(r,labels,opts)['R']['frame'],3)
        for i in (1,2,0,4,True):
            opts['picks']['R']['frame'] = i
            with self.assertRaises(ValueError):
                select(r,labels,opts)
        opts['picks']['R']['frame'] = 3
        with self.assertRaises(ValueError):
            select(r,labels+['N'],opts)
        with self.assertRaises(ValueError):
            select(self.sheet(self.src,[1,1,3,None],3),labels,opts)
        doc=self.root/'bad.json'
        doc.write_text('{"a":1,"a":2}',encoding='utf8')
        with self.assertRaises(ValueError):
            load(doc)

    def test_precision_and_overflow(self):
        from struct import pack
        from zlib import compress, crc32
        def chunk(key, data):
            return pack('>I',len(data))+key+data+pack('>I',crc32(key+data))
        # Distinct 16-bit red values collapse on conversion to 8-bit.
        raw = b'\x89PNG\r\n\x1a\n'+chunk(b'IHDR',pack('>IIBBBBB',2,1,16,6,0,0,0))
        payload = pack('>B8H',0,65535,0,0,65535,65534,0,0,65535)
        self.src.write_bytes(raw+chunk(b'IDAT',compress(payload))+chunk(b'IEND',b''))
        with self.assertRaisesRegex(ValueError,'16-bit'):
            scan(self.src,[2,1])
        path=self.root/'bad.gif'
        first,second=[Image.new('RGB',(4,4),c) for c in ('red','blue')]
        first.save(path,save_all=True,append_images=[second],duration=100)
        raw=bytearray(path.read_bytes())
        offset=raw.rindex(b'\x2c\x00\x00\x00\x00\x04\x00\x04\x00')
        raw[offset+1]=3
        path.write_bytes(raw)
        with self.assertRaisesRegex(ValueError,'canvas'):
            scan(path)

    def test_gif(self):
        def sample(times):
            frames=[Image.new('RGB',(8,8),c) for c in ['red','blue','green']]
            path=self.root/'sample.gif'
            frames[0].save(path,save_all=True,append_images=frames[1:],loop=2,duration=times)
            return scan(path)
        a=sample([60,80,120])
        self.assertEqual(a['loop'],2)
        self.assertEqual([t['ms'] for t in a['frames']],[60,80,120])
        self.assertEqual(compare(a,sample([80,60,120])),['frame timing changed'])


if __name__=='__main__':
    unittest.main()

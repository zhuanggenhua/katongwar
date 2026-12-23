import math
import random
import unittest
from sites import search

BASE=dict(origin=[-3,-2],cell=1,size=[2,2],pad=0,focus=[0,0],
          map=['......','......','......','......'])


class Siting(unittest.TestCase):
    def test_flat_and_edge(self):
        self.assertEqual(search(BASE)['placement']['footprint'],[-1,-1,1,1])
        self.assertEqual(search(dict(BASE,pad=1))['placement']['reserved'],[-2,-2,2,2])
        self.assertIsNone(search(dict(BASE,pad=2))['placement'])
        self.assertEqual(search(dict(BASE,focus=[100,100]))['placement']['origin_cell'],[4,2])

    def test_fail_closed(self):
        cfg=dict(BASE,map=['..==..','..~...','...^..','..##..'],pad=1)
        r=search(cfg)
        self.assertIsNone(r['placement'])
        self.assertEqual(r['nearest_rejected']['conflicts'],{'=':2,'~':1,'^':1,'#':2})
        for patch in [dict(map=['...','..']),dict(map=['?']),dict(pad=-1),
                      dict(size=[0,1]),dict(cell=float('nan'))]:
            with self.assertRaises(ValueError):
                search(dict(BASE,**patch))

    def test_against_brute_force(self):
        rng=random.Random(6)
        for _ in range(250):
            grid=[''.join(rng.choices('......#',k=12)) for _ in range(9)]
            w,h=rng.randint(1,5),rng.randint(1,4)
            pad=rng.randint(0,2)
            a,b=rng.uniform(-5,5),rng.uniform(-5,5)
            out=search(dict(BASE,map=grid,size=[w,h],pad=pad,focus=[a,b],cell=0.75))
            options=[]
            for j in range(pad,10-h-pad):
                for i in range(pad,13-w-pad):
                    if all(grid[z][x]=='.' for z in range(j-pad,j+h+pad)
                           for x in range(i-pad,i+w+pad)):
                        options.append((math.hypot(-3+(i+w/2)*.75-a,-2+(j+h/2)*.75-b),j,i))
            self.assertEqual(out['valid'],len(options))
            if options:
                _,j,i=min(options)
                self.assertEqual(out['placement']['origin_cell'],[i,j])
            else:
                self.assertIsNone(out['placement'])


if __name__=='__main__':
    unittest.main()

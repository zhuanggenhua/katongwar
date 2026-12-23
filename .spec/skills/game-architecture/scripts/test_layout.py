import copy
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
BASE = json.loads((ROOT/'assets/example.json').read_text(encoding='utf-8'))
TOOL = ROOT/'scripts/check_layout.py'

class LayoutTests(unittest.TestCase):
    def run_plan(self, plan):
        with tempfile.TemporaryDirectory(prefix='layout-test-') as d:
            path = Path(d)/'plan.json'
            path.write_text(json.dumps(plan), encoding='utf-8')
            result = subprocess.run([sys.executable, str(TOOL), str(path)], capture_output=True, text=True, encoding='utf-8')
            return result.returncode, json.loads(result.stdout)
    def test_valid(self):
        code, result = self.run_plan(BASE)
        self.assertEqual(code, 0); self.assertTrue(result['routes'][0]['reachable'])
    def test_overlap(self):
        p=copy.deepcopy(BASE); p['obstacles'].append({'id':'overlap','rect':[8.5,1,9,1.5]})
        code,r=self.run_plan(p); self.assertEqual(code,1); self.assertTrue(any('intersects' in e for e in r['errors']))
    def test_clearance(self):
        p=copy.deepcopy(BASE); p['obstacles'].append({'id':'intruder','rect':[7.5,2.2,8,2.8]})
        code,r=self.run_plan(p); self.assertEqual(code,1); self.assertTrue(any('intrudes' in e for e in r['errors']))
    def test_blocked_route(self):
        p=copy.deepcopy(BASE); p['obstacles'].append({'id':'block','rect':[5,3,5.5,5]})
        code,r=self.run_plan(p); self.assertEqual(code,1); self.assertFalse(r['routes'][0]['reachable'])
    def test_width(self):
        p=copy.deepcopy(BASE); p['passages'][0]['net_width']=1
        code,r=self.run_plan(p); self.assertEqual(code,1); self.assertFalse(r['passages'][0]['ok'])
    def test_invalid(self):
        p=copy.deepcopy(BASE); p['cell_size']=0
        code,r=self.run_plan(p); self.assertEqual(code,2); self.assertIn('input_error',r)
    def test_outside(self):
        p=copy.deepcopy(BASE); p['obstacles'].append({'id':'outside','rect':[-1,0,1,1]})
        code,r=self.run_plan(p); self.assertEqual(code,1); self.assertTrue(any('outside bounds' in e for e in r['errors']))

if __name__ == '__main__': unittest.main(verbosity=2)

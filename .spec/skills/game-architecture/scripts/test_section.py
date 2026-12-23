"""Run with python -B scripts/test_section.py."""
import copy
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from xml.etree import ElementTree

from check_layout import check
from draw_section import diagram

ROOT = Path(__file__).resolve().parents[1]
EXAMPLE = ROOT / 'assets' / 'section.json'


class SectionTests(unittest.TestCase):
    def setUp(self):
        self.plan = json.loads(EXAMPLE.read_text(encoding='utf-8'))
        self.section = self.plan['section']
        self.portal = self.section['portals'][0]

    def violation(self, message):
        report = check(self.plan)
        self.assertFalse(report['ok'])
        self.assertIn(message, ' '.join(report['errors']))

    def test_two_lanes_and_touching_beam(self):
        original = copy.deepcopy(self.plan)
        report = check(self.plan)
        self.assertTrue(report['ok'])
        door = report['section']['portals'][0]
        self.assertAlmostEqual(door['clear_width'], 1.5)
        self.assertEqual(door['obstructions'], ['post'])
        self.assertTrue(report['routes'][0]['reachable'])
        self.assertEqual(original, self.plan)

    def test_portal_specs(self):
        self.portal['top'] = 2
        self.violation('headroom')
        self.portal['top'] = 2.4
        self.portal['floors'] = [0.25, 0]
        self.violation('step')
        self.portal['floors'] = [0, 0]
        self.portal['rect'] = [3.5, 2, 4.3, 2.4]
        self.violation('clear width')

    def test_transverse_axis(self):
        self.portal.update(axis='x', rect=[2, 3, 2.5, 6])
        self.section['solids'] = [{'id': 'screen', 'rect': [2, 3, 2.5, 5.4], 'y': [1, 2]}]
        self.violation('clear width')

    def test_nested_and_touching_blockers(self):
        self.section['solids'].extend([
            {'id': 'left', 'rect': [3, 1.8, 4.5, 2], 'y': [0, 1]},
            {'id': 'inset', 'rect': [3.8, 1.8, 4.1, 2], 'y': [0, 1]},
            {'id': 'right', 'rect': [5.1, 2.4, 8, 2.6], 'y': [1, 1.5]}])
        self.violation('clear width')
        self.assertAlmostEqual(check(self.plan)['section']['portals'][0]['clear_width'], 0.4)

    def test_lower_beam_does_not_change_floor_route(self):
        beam = next(v for v in self.section['solids'] if v['id'] == 'beam')
        beam['y'] = [2, 2.4]
        self.violation('beam intrudes on protected volume landing')
        self.assertTrue(check(self.plan)['routes'][0]['reachable'])

    def test_shared_footprint(self):
        self.plan['obstacles'][-1]['rect'] = [7, 3, 9, 4.8]
        self.violation('bench intrudes on protected volume landing')
        self.violation('bench intrudes on clearance landing')
        self.violation('no conservative grid route')

    def test_bad_inputs(self):
        for change in [{'axis': 'y'}, {'top': float('inf')}, {'floors': [0, True]},
                       {'id': 'beam'}, {'floors': [0]}, {'rect': [1, 2, 3, 2]}]:
            changed = copy.deepcopy(self.plan)
            changed['section']['portals'][0].update(change)
            with self.subTest(change=change), self.assertRaises(ValueError):
                check(changed)
        self.section['solids'][0]['rect'] = [1, 2, 3, 4]
        with self.assertRaisesRegex(ValueError, 'conflicts'):
            check(self.plan)
        self.section['solids'] = []
        with self.assertRaisesRegex(ValueError, 'measured solids'):
            check(self.plan)

    def test_svg_cut_and_escaping(self):
        self.portal['id'] = 'entry & <cut>'
        report = check(self.plan)
        def titles(axis, at):
            root = ElementTree.fromstring(diagram(self.plan, report, axis, at))
            return [item.text for item in root.iter('{http://www.w3.org/2000/svg}title')]
        self.assertIn('tread-a', titles('x', 8))
        self.assertNotIn('tread-a', titles('x', 4))
        self.assertEqual(titles('z', 2.1).count('entry & <cut>'), 2)
        with self.assertRaisesRegex(ValueError, 'outside'):
            titles('z', 12)

    def test_cli(self):
        with tempfile.TemporaryDirectory(prefix='section-test-') as tmp:
            output = Path(tmp) / 'view.svg'
            path = Path(tmp) / 'case.json'
            self.portal['top'] = 2
            path.write_text(json.dumps(self.plan), encoding='utf-8')
            def run(script, *args):
                return subprocess.run([sys.executable, '-B', ROOT/'scripts'/script, path, *args],
                                      capture_output=True, encoding='utf-8')
            result = run('check_layout.py')
            self.assertEqual(result.returncode, 1)
            self.assertFalse(json.loads(result.stdout)['section']['portals'][0]['ok'])
            args = ['draw_section.py', output, '--axis', 'x', '--at', '8']
            self.assertEqual(run(*args).returncode, 1)
            ElementTree.parse(output)
            self.assertEqual(run(*args).returncode, 2)


if __name__ == '__main__':
    unittest.main(verbosity=2)

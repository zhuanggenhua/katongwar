"""Offline regression checks for the paired skill updater."""
import runpy
import tempfile
import unittest
from pathlib import Path

sync = runpy.run_path(str(Path(__file__).with_name('sync-skill-change.py')))
prepare, apply = sync['prepare'], sync['apply']
compare = runpy.run_path(str(Path(__file__).with_name('check-project-skills.py')))['compare_peer']


class SkillSyncTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.roots = [Path(temp.name)/str(i) for i in range(3)]
        self.files = [r/'art'/'SKILL.md' for r in self.roots]
        self.edit = {'SKILL.md': {'before': 'rule\n', 'after': 'rule\nadded\n'}}
        for i, file in enumerate(self.files):
            file.parent.mkdir(parents=True)
            file.write_bytes(f'\ufefflocal {i}\r\nrule\r\n'.encode())

    def test_round_trip_with_alias_and_existing_changes(self):
        roots = self.roots + [self.roots[0]]
        original = [p.read_bytes() for p in self.files]
        plan = prepare(roots, 'art', self.edit)
        self.assertEqual(len(plan), 3)
        self.assertEqual(original, [p.read_bytes() for p in self.files])
        apply(plan)
        self.assertEqual([raw+b'added\r\n' for raw in original], [p.read_bytes() for p in self.files])
        self.assertTrue(all(a == b for a, b in prepare(roots, 'art', self.edit).values()))
        apply(prepare(roots, 'art', {'SKILL.md': {'before': 'rule\nadded\n', 'after': 'rule\n'}}))
        self.assertEqual(original, [p.read_bytes() for p in self.files])

    def test_conflict_and_concurrent_change(self):
        plan = prepare(self.roots, 'art', self.edit)
        self.files[2].write_bytes(b'rule\nrule\n')
        for check in [lambda: prepare(self.roots, 'art', self.edit), lambda: apply(plan)]:
            with self.assertRaises(ValueError):
                check()
        self.assertNotIn(b'added', self.files[0].read_bytes())

    def test_missing_skill_and_missing_dependency(self):
        other = self.roots[0].parent/'empty'
        other.mkdir()
        plan = prepare(self.roots+[other], 'art', self.edit)
        self.assertEqual(len(plan), 3)
        self.assertFalse((other/'art').exists())
        with self.assertRaises(FileNotFoundError):
            prepare(self.roots, 'art', {**self.edit, 'scripts/check.py': self.edit['SKILL.md']})
        with self.assertRaises(ValueError):
            prepare(self.roots, 'art', {'../outside': self.edit['SKILL.md']})

    def test_peer_checks_dependencies_and_reports_uninstalled(self):
        a, b = self.roots[:2]
        self.files[1].write_bytes(b'local 0\nrule\n')
        (a/'exclusive').mkdir()
        (a/'exclusive/SKILL.md').write_bytes(b'local')
        report = compare(a, b)
        self.assertEqual(report['entries'], {'art': 'equal'})
        self.assertEqual(report['localOnly'], ['exclusive'])
        (a/'art/tool.py').write_bytes(b'v1')
        self.assertEqual(compare(a, b)['entries']['art'], {'tool.py': 'local-only'})
        (b/'art/tool.py').write_bytes(b'v2')
        self.assertEqual(compare(a, b)['entries']['art'], {'tool.py': 'changed'})

    def test_user_guide_preserves_vendor_entry(self):
        for i, root in enumerate(self.roots):
            base = root/'godot-gdscript'
            base.mkdir()
            if i:
                (base/'SKILL.md').write_bytes(b'upstream')
            (base/('project-guide.md' if i else 'SKILL.md')).write_bytes(b'rule\n')
        apply(prepare(self.roots, 'godot-gdscript', self.edit))
        self.assertEqual((self.roots[1]/'godot-gdscript/SKILL.md').read_bytes(), b'upstream')
        self.assertEqual((self.roots[2]/'godot-gdscript/project-guide.md').read_bytes(),
                         (self.roots[0]/'godot-gdscript/SKILL.md').read_bytes())


if __name__ == '__main__':
    unittest.main()

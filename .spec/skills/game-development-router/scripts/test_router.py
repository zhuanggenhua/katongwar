import unittest
from pathlib import Path
from tempfile import TemporaryDirectory
from zipfile import ZipFile
from route import resolve
from guides import ROOT,select

class Tests(unittest.TestCase):
    def test_building(self):
        root=Path(__file__).resolve().parents[2]
        result=resolve(['building'],root)
        self.assertEqual(list(result),['game-architecture','godot-scene-production'])
        self.assertTrue(all(result.values()))

    def test_doc_sources(self):
        for pack,n in [('bevy',31),('blender',28),('threejs',3)]:
            with ZipFile(ROOT/(pack+'.zip')) as z:
                self.assertIsNone(z.testzip())
                self.assertIn('UPSTREAM.md',z.namelist())
                self.assertIn('LICENSE',z.namelist())
                self.assertEqual(len([p for p in select(z,'skill.md') if p.endswith('/SKILL.md')]),n)
                self.assertTrue(all(p.endswith('.md') or p in ('LICENSE','NOTICE') for p in z.namelist()))
    def test_sources_and_missing(self):
        with TemporaryDirectory() as folder:
            tmp=Path(folder)
            for base in [tmp/'user',tmp/'.spec/skills']:
                p=base/'game-camera/SKILL.md'
                p.parent.mkdir(parents=True)
                p.write_text('fixture')
            result=resolve(['camera','review','camera'],tmp/'user',tmp)
            self.assertEqual(len(result),2)
            self.assertEqual(result['game-camera'],str(p.resolve()))
            self.assertIsNone(result['godot-visual-validation'])
            alt=tmp/'.agents/skills/game-camera/SKILL.md'
            alt.parent.mkdir(parents=True)
            alt.write_text('adapter')
            self.assertEqual(resolve(['camera'],tmp/'user',tmp)['game-camera'],str(p.resolve()))
            missing=tmp/'user/pixel-game-reskin/SKILL.md'
            missing.parent.mkdir()
            missing.write_text('global-only')
            self.assertIsNone(resolve(['reskin'],tmp/'user',tmp,True)['pixel-game-reskin'])

if __name__=='__main__':
    unittest.main()

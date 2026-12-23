import base64, copy, json, math, struct, subprocess, sys, tempfile, unittest
from pathlib import Path
TOOL=Path(__file__).with_name('preflight.py')

def fixture():
    return {'asset':{'version':'2.0'}, 'scene':0, 'scenes':[{'nodes':[0]}],
      'nodes':[{'translation':[2,0,0], 'children':[1]}, {'mesh':0, 'rotation':[0,0,math.sin(math.pi/4),math.cos(math.pi/4)], 'scale':[2,1,1]}],
      'meshes':[{'primitives':[{'attributes':{'POSITION':0}}]}],
      'accessors':[{'type':'VEC3','componentType':5126,'count':2,'min':[0,0,0],'max':[1,2,1]}],
      'buffers':[{'uri':'data:application/octet-stream;base64,AAAAAA==','byteLength':4}],
      'images':[{'uri':'texture.png'}], 'animations':[{'name':'Idle','channels':[]}], 'skins':[{'joints':[0]}]}

class Tests(unittest.TestCase):
    def invoke(self, path):
        r=subprocess.run([sys.executable,str(TOOL),str(path)],capture_output=True,text=True,encoding='utf-8')
        return r.returncode,json.loads(r.stdout)
    def test_gltf_transformed_and_dependencies(self):
        with tempfile.TemporaryDirectory() as d:
            p=Path(d); (p/'texture.png').write_bytes(b'fixture'); (p/'model.gltf').write_text(json.dumps(fixture()))
            code,r=self.invoke(p/'model.gltf'); self.assertEqual(code,0)
            self.assertTrue(all(x['available'] for x in r['dependencies']))
            for a,b in zip(r['static_bounds']['min'],[0,0,0]): self.assertAlmostEqual(a,b)
            for a,b in zip(r['static_bounds']['max'],[2,2,1]): self.assertAlmostEqual(a,b)
            self.assertEqual(r['animations'][0]['name'],'Idle'); self.assertEqual(r['skins'][0]['joints'],1)
            self.assertTrue(any('skin deformation' in w for w in r['warnings']))
    def test_uris(self):
        with tempfile.TemporaryDirectory() as d:
            p=Path(d)/'paths.gltf'
            model=fixture()
            model['images']=[{'uri':u} for u in ['https://invalid.example/a', '%2F%2Fserver/asset', 'data:image/png,%FF%AA']]
            p.write_text(json.dumps(model))
            code,r=self.invoke(p)
            self.assertEqual(code,0)
            self.assertEqual([x['available'] for x in r['dependencies']], [True,None,None,True])
            self.assertEqual(r['dependencies'][-1]['bytes'],2)

    def test_missing_and_unknown_bounds(self):
        with tempfile.TemporaryDirectory() as d:
            p=Path(d)/'model.gltf'; obj=fixture(); del obj['accessors'][0]['min']; obj['extensionsUsed']=['KHR_draco_mesh_compression']; p.write_text(json.dumps(obj))
            code,r=self.invoke(p); self.assertEqual(code,1); self.assertIsNone(r['static_bounds'])
            self.assertTrue(any('Draco' in x or 'draco' in x for x in r['warnings']))
            self.assertFalse(r['dependencies'][1]['available'])
    def test_glb_bin_image(self):
        with tempfile.TemporaryDirectory() as d:
            obj=fixture(); obj['buffers']=[{'byteLength':4}]; obj['images']=[{'bufferView':0,'mimeType':'image/png'}]; obj['bufferViews']=[{'buffer':0,'byteOffset':0,'byteLength':4}]
            j=json.dumps(obj).encode(); j+=b' '*((-len(j))%4); bin=b'1234'; total=12+8+len(j)+8+len(bin)
            payload=struct.pack('<4sII',b'glTF',2,total)+struct.pack('<II',len(j),0x4e4f534a)+j+struct.pack('<II',len(bin),0x004e4942)+bin
            p=Path(d)/'x.glb'; p.write_bytes(payload); code,r=self.invoke(p)
            self.assertEqual(code,0); self.assertTrue(all(x['available'] for x in r['dependencies']))
            p.write_bytes(payload[:-1]); code,r=self.invoke(p); self.assertEqual(code,2); self.assertIn('error',r)
    def test_cycle(self):
        with tempfile.TemporaryDirectory() as d:
            p=Path(d)/'x.gltf'; obj=fixture(); obj['nodes'][1]['children']=[0]; p.write_text(json.dumps(obj))
            code,r=self.invoke(p); self.assertEqual(code,2); self.assertIn('cycle',r['error'])

if __name__=='__main__': unittest.main(verbosity=2)

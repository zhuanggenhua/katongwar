#!/usr/bin/env python3
"""Read-only glTF 2 preflight, no external packages or network access."""
import argparse, base64, itertools, json, math, struct, sys
from pathlib import Path, PureWindowsPath
from urllib.parse import unquote, unquote_to_bytes, urlsplit


def identity(): return [[float(i == j) for j in range(4)] for i in range(4)]
def multiply(a,b): return [[sum(a[i][k]*b[k][j] for k in range(4)) for j in range(4)] for i in range(4)]
def transform(m,p): return [sum(m[i][j]*p[j] for j in range(3))+m[i][3] for i in range(3)]

def local(node):
    if 'matrix' in node:
        a=node['matrix']
        if len(a)!=16: raise ValueError('invalid matrix')
        m=[[float(a[c*4+r]) for c in range(4)] for r in range(4)]
        if not all(math.isfinite(v) for row in m for v in row): raise ValueError('non-finite matrix')
        return m
    t=node.get('translation',[0,0,0]); s=node.get('scale',[1,1,1]); q=node.get('rotation',[0,0,0,1])
    if len(t)!=3 or len(s)!=3 or len(q)!=4: raise ValueError('invalid node TRS')
    x,y,z,w=map(float,q); length=math.sqrt(x*x+y*y+z*z+w*w)
    if abs(length-1)>1e-3: raise ValueError('invalid non-unit quaternion')
    m=identity()
    rot=[[1-2*(y*y+z*z),2*(x*y-z*w),2*(x*z+y*w)], [2*(x*y+z*w),1-2*(x*x+z*z),2*(y*z-x*w)], [2*(x*z-y*w),2*(y*z+x*w),1-2*(x*x+y*y)]]
    for i in range(3):
        for j in range(3): m[i][j]=rot[i][j]*float(s[j])
        m[i][3]=float(t[i])
    if not all(math.isfinite(v) for row in m for v in row): raise ValueError('non-finite transform')
    return m

def read_container(path):
    data=path.read_bytes(); binary=None
    if data[:4]==b'glTF':
        if len(data)<12: raise ValueError('truncated GLB header')
        _,version,total=struct.unpack_from('<4sII',data)
        if version!=2 or total!=len(data): raise ValueError('invalid GLB version or length')
        offset=12; chunks=[]
        while offset<total:
            if offset+8>total: raise ValueError('truncated chunk header')
            n,kind=struct.unpack_from('<II',data,offset); offset+=8
            if n%4 or offset+n>total: raise ValueError('invalid chunk length')
            chunks.append((kind,data[offset:offset+n])); offset+=n
        if not chunks or chunks[0][0]!=0x4e4f534a: raise ValueError('missing GLB JSON chunk')
        obj=json.loads(chunks[0][1].decode('utf-8').rstrip(' \x00'))
        bins=[b for kind,b in chunks if kind==0x004e4942]
        if len(bins)>1: raise ValueError('multiple BIN chunks')
        binary=bins[0] if bins else None
    else: obj=json.loads(data.decode('utf-8-sig'))
    if not str(obj.get('asset',{}).get('version','')).startswith('2.'): raise ValueError('not glTF 2.x')
    return obj,binary

def inspect(path):
    obj,binary=read_container(path); warnings=[]; dependencies=[]
    def dep(uri, kind, index):
        result={'kind':kind,'index':index}
        if uri is None:
            result.update(storage='bufferView' if kind=='image' else 'GLB BIN',available=(kind=='image' or binary is not None))
        elif uri.startswith('data:'):
            result['storage']='data URI'
            try:
                meta, encoded=uri.split(',',1)
                payload=base64.b64decode(encoded,validate=True) if ';base64' in meta else unquote_to_bytes(encoded)
                result.update(available=True, bytes=len(payload))
            except (ValueError, UnicodeError): result.update(available=False, error='invalid data URI')
        else:
            u=urlsplit(uri)
            decoded = unquote(u.path)
            if u.scheme or u.netloc or u.query or u.fragment or PureWindowsPath(decoded).anchor or chr(92) in decoded:
                result.update(storage='external URL',available=None,uri=uri); warnings.append('Remote or non-file URI not fetched: '+uri)
            else:
                target=(path.parent / decoded).resolve()
                result.update(storage='external file',uri=uri,path=str(target),available=target.is_file())
                if target.is_file(): result['bytes']=target.stat().st_size
        if result.get('available') is False: warnings.append('Missing or invalid '+kind+' '+str(index))
        dependencies.append(result)
    for i,b in enumerate(obj.get('buffers',[])):
        dep(b.get('uri'),'buffer',i)
        d=dependencies[-1]
        if d.get('storage')=='GLB BIN' and binary is not None: d['bytes']=len(binary)
        if d.get('available') and d.get('bytes',0)<b.get('byteLength',0):
            d['available']=False; warnings.append('Buffer shorter than declared: '+str(i))
    views=obj.get('bufferViews',[])
    for i,im in enumerate(obj.get('images',[])):
        dep(im.get('uri'),'image',i)
        if 'uri' not in im:
            vi=im.get('bufferView'); d=dependencies[-1]
            if not isinstance(vi,int) or not 0<=vi<len(views): d['available']=False; warnings.append('Invalid image bufferView '+str(i))
            else:
                view=views[vi]; bi=view.get('buffer',-1)
                ok=isinstance(bi,int) and 0<=bi<len(obj.get('buffers',[])) and dependencies[bi].get('available') is True and view.get('byteOffset',0)>=0 and view.get('byteLength',0)>0 and view.get('byteOffset',0)+view.get('byteLength',0)<=obj['buffers'][bi].get('byteLength',0)
                d.update(available=ok,bufferView=vi)
                if not ok: warnings.append('Unavailable image bufferView '+str(i))
    extensions=obj.get('extensionsUsed',[]); required=obj.get('extensionsRequired',[])
    compression=[x for x in set(extensions+required) if any(y in x.lower() for y in ('draco','meshopt','basisu','webp','texture_avif'))]
    if compression: warnings.append('Compression extensions need target loader support: '+', '.join(sorted(compression)))
    for ext in required: warnings.append('Required extension not validated: '+str(ext))
    nodes=obj.get('nodes',[]); meshes=obj.get('meshes',[]); accessors=obj.get('accessors',[])
    scenes=obj.get('scenes',[]); selected=obj.get('scene',0)
    if not scenes or not isinstance(selected,int) or selected<0 or selected>=len(scenes):
        roots=[]; warnings.append('No valid default scene; static bounds unavailable')
    else: roots=scenes[selected].get('nodes',[])
    lo=[math.inf]*3; hi=[-math.inf]*3; primitive_count=0; missing=0; active=set()
    def visit(index,parent):
        nonlocal primitive_count,missing,lo,hi
        if not isinstance(index,int) or index<0 or index>=len(nodes): raise ValueError('invalid node index')
        if index in active: raise ValueError('node cycle')
        active.add(index); n=nodes[index]; matrix=multiply(parent,local(n))
        if 'mesh' in n:
            mi=n['mesh']
            if not isinstance(mi,int) or mi<0 or mi>=len(meshes): raise ValueError('invalid mesh index')
            for prim in meshes[mi].get('primitives',[]):
                primitive_count+=1; ai=prim.get('attributes',{}).get('POSITION')
                if not isinstance(ai,int) or ai<0 or ai>=len(accessors): missing+=1; continue
                ac=accessors[ai]; mn=ac.get('min'); mx=ac.get('max')
                if not isinstance(mn,list) or not isinstance(mx,list) or len(mn)!=3 or len(mx)!=3 or not all(isinstance(v,(int,float)) and math.isfinite(v) for v in mn+mx) or any(mn[k]>mx[k] for k in range(3)):
                    missing+=1; continue
                for point in itertools.product(*zip(mn,mx)):
                    p=transform(matrix,point)
                    for k in range(3): lo[k]=min(lo[k],p[k]); hi[k]=max(hi[k],p[k])
        for child in n.get('children',[]): visit(child,matrix)
        active.remove(index)
    for root in roots: visit(root,identity())
    if missing: warnings.append(f'{missing} primitives lack valid POSITION accessor min/max; complete bounds unavailable')
    if obj.get('skins'): warnings.append('Static bounds exclude skin deformation; may not represent bind or animated pose')
    if obj.get('animations'): warnings.append('Static bounds exclude all animation')
    if any(p.get('targets') for m in meshes for p in m.get('primitives',[])): warnings.append('Static bounds exclude morph target deformation')
    if compression: warnings.append('Compressed geometry was not decoded or validated; accessor bounds are unverified')
    if any(d.get('available') is not True for d in dependencies): warnings.append('Unavailable or unchecked dependency: geometry bounds not independently verified')
    bounds=None
    if primitive_count and not missing:
        bounds={'min':lo,'max':hi,'size':[hi[k]-lo[k] for k in range(3)],'kind':'conservative transformed accessor AABBs, static only', 'verified_geometry':False}
    else: warnings.append('Complete static bounds unavailable')
    return {'file':str(path),'asset':obj.get('asset',{}),'dependencies':dependencies,'extensionsUsed':extensions,'extensionsRequired':required,'compression':sorted(compression),'animations':[{'name':a.get('name',f'animation_{i}'),'channels':len(a.get('channels',[]))} for i,a in enumerate(obj.get('animations',[]))],'skins':[{'name':s.get('name',f'skin_{i}'),'joints':len(s.get('joints',[]))} for i,s in enumerate(obj.get('skins',[]))],'default_scene':selected,'mesh_instances_primitives':primitive_count,'static_bounds':bounds,'warnings':warnings}

def main():
    p=argparse.ArgumentParser(description=__doc__); p.add_argument('file'); a=p.parse_args()
    try: result=inspect(Path(a.file).resolve())
    except (OSError,ValueError,TypeError,KeyError,IndexError,struct.error,UnicodeError,AttributeError,OverflowError,RecursionError) as e:
        print(json.dumps({'error':str(e)},ensure_ascii=False,indent=2)); return 2
    print(json.dumps(result,ensure_ascii=False,indent=2,allow_nan=False))
    return 1 if any(x.get('available') is False for x in result['dependencies']) else 0
if __name__=='__main__': sys.exit(main())

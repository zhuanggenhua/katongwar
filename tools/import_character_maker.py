"""Read-only Unity art importer. Rebuilds native Godot cutout rigs and source curves.

Usage: python tools/import_character_maker.py path/to/CharacterMaker.unitypackage
Requires PyYAML. Vendor C# is neither imported nor modified.
"""
from pathlib import Path
import sys, tarfile, re, json, math, shutil, hashlib, bisect, gzip, io, struct
import yaml

ROOT = Path(__file__).resolve().parents[1]
PACKAGE = Path(sys.argv[1])
raw = {}
with tarfile.open(fileobj=io.BytesIO(gzip.decompress(PACKAGE.read_bytes())),mode='r:') as tar:
    for member in tar:
        if member.isfile():
            raw[member.name] = tar.extractfile(member).read()
files = {}
guids = {}
for key, value in raw.items():
    if key.endswith('/pathname'):
        name = value.decode('utf-8').splitlines()[0].strip('\x00')
        prefix = key[:-8]
        if prefix+'asset' in raw:
            files[name] = {'bytes': raw[prefix+'asset'], 'meta': raw.get(prefix+'asset.meta',b''), 'guid': key.split('/')[0]}
            guids[key.split('/')[0]] = name

def documents(blob):
    text = blob.decode('utf-8')
    text = re.sub(r'%TAG[^\n]*\n', '', text)
    text = re.sub(r'--- !u!(\d+) &(-?\d+)', lambda m: '---\n__type: '+m[1]+'\n__id: '+m[2], text)
    return list(yaml.safe_load_all(text))

prefab_name = next(n for n in files if n.endswith('/Character.prefab'))
docs = documents(files[prefab_name]['bytes'])
gameobjects = {d['__id']:d['GameObject'] for d in docs if 'GameObject' in d}
transforms = {d['__id']:d['Transform'] for d in docs if 'Transform' in d}
renderers = {d['SpriteRenderer']['m_GameObject']['fileID']:d['SpriteRenderer'] for d in docs if 'SpriteRenderer' in d}
def full_path(id):
    t = transforms[id]
    parent = t['m_Father']['fileID']
    return (full_path(parent)+'/' if parent else '') + gameobjects[t['m_GameObject']['fileID']]['m_Name']
nodes = {}
for id,t in transforms.items():
    name = full_path(id)
    if name == 'Character':continue
    short = name.removeprefix('Character/Rider').lstrip('/')
    go = gameobjects[t['m_GameObject']['fileID']]
    q=t['m_LocalRotation'];p=t['m_LocalPosition'];s=t['m_LocalScale']
    sr=renderers.get(t['m_GameObject']['fileID'])
    nodes[short]={'position':[p['x']*100,-p['y']*100], 'rotation':-2*math.atan2(q['z'],q['w']), 'scale':[s['x'],s['y']], 'visible':bool(go['m_IsActive']), 'sprite':guids.get(sr['m_Sprite'].get('guid')) if sr else None, 'color':sr['m_Color'] if sr else dict(r=1,g=1,b=1,a=1), 'order':sr['m_SortingOrder'] if sr else 0,'renderer':bool(sr)}
clips={}
for name,f in files.items():
    if name.endswith('.anim'):
        d=documents(f['bytes'])[0]['AnimationClip'];clips[d['m_Name']]=d

def components(v):return [v[k] for k in ['x','y','z']] if isinstance(v,dict) else [v]
def sample(keys,t):
    if t<=keys[0]['time']:return components(keys[0]['value'])
    if t>=keys[-1]['time']:return components(keys[-1]['value'])
    i=bisect.bisect_right([k['time'] for k in keys],t)-1
    a,b=keys[i:i+2];dt=b['time']-a['time'];u=(t-a['time'])/dt
    va,vb=components(a['value']),components(b['value']);sa,sb=components(a['outSlope']),components(b['inSlope'])
    return [x if not math.isfinite(m) or not math.isfinite(n) else (2*u**3-3*u*u+1)*x+(u**3-2*u*u+u)*dt*m+(-2*u**3+3*u*u)*y+(u**3-u*u)*dt*n for x,y,m,n in zip(va,vb,sa,sb)]

def resample(keys,length,eps):
    samples={0.0:sample(keys,0),length:sample(keys,length)}
    def segment(a,b,depth=0):
        va,vb=sample(keys,a),sample(keys,b)
        points=[a+(b-a)*u for u in [.25,.5,.75]]
        errors=[max(abs(x-(v+(w-v)*((t-a)/(b-a)))) for x,v,w in zip(sample(keys,t),va,vb)) for t in points]
        if max(errors,default=0)>eps and depth<14:
            mid=(a+b)/2;segment(a,mid,depth+1);segment(mid,b,depth+1)
        else:samples[a]=va;samples[b]=vb
    times=sorted(set([0.0,length]+[k['time'] for k in keys if 0<=k['time']<=length]))
    for a,b in zip(times,times[1:]):segment(a,b)
    return sorted(samples.items())

def number(x):
    value=f'{x:.9g}'
    return value if '.' in value or 'e' in value.lower() else value+'.0'
def vec(v):return 'Vector2('+','.join(number(x) for x in v)+')'
def color(v):return 'Color('+','.join(number(v[k]) for k in ['r','g','b','a'])+')'
def nodepath(p):return 'Visual'+('/'+p if p else '')
def track(lines,index,path,times,values,discrete=False):
    lines.extend([f'tracks/{index}/type = "value"',f'tracks/{index}/path = NodePath("{path}")',f'tracks/{index}/interp = {0 if discrete else 1}',f'tracks/{index}/keys = {{"times": PackedFloat32Array({", ".join(number(t) for t in times)}), "transitions": PackedFloat32Array({", ".join("1" for _ in times)}), "update": {1 if discrete else 0}, "values": [{", ".join(values)}]}}'])

report={'package':PACKAGE.name,'sha256':hashlib.sha256(PACKAGE.read_bytes()).hexdigest(),'rig':prefab_name,'unit_scale':100,'conversion':'Unity x/y -> Godot x/-y; Euler z -> -radians(z); source cubic Hermite adaptively sampled; original hierarchy and sprite pivots retained.','clips':{},'ignored_noncombat_script_curves':[]}
native=ROOT/'assets/character_maker';native.mkdir(parents=True,exist_ok=True)
(native/'animations').mkdir(exist_ok=True)
library=['[gd_resource type="AnimationLibrary" load_steps=22 format=3]']
reset=[]
for p,n in nodes.items():
    if not p:continue
    reset.extend([(nodepath(p)+':position',vec(n['position'])),(nodepath(p)+':rotation',number(n['rotation'])),(nodepath(p)+':scale',vec(n['scale'])),(nodepath(p)+':visible','true' if n['visible'] else 'false'),(nodepath(p)+':self_modulate',color(n['color']))])
library.extend(['[sub_resource type="Animation" id="reset"]','resource_name = "RESET"','length = 0.001'])
for i,(path,value) in enumerate(reset):track(library,i,path,[0],[value],path.endswith(':visible'))
ids={}
for ci,(name,d) in enumerate(sorted(clips.items())):
    id=f'clip{ci}';ids[name]=id;length=d['m_AnimationClipSettings']['m_StopTime'];ntrack=0
    library.extend([f'[sub_resource type="Animation" id="{id}"]',f'resource_name = "{name}"',f'length = {number(length)}',f'loop_mode = {int(d["m_AnimationClipSettings"]["m_LoopTime"])}'])
    stats={'duration':length,'source_loop':d['m_AnimationClipSettings']['m_LoopTime'],'events':d.get('m_Events',[]),'tracks':[]}
    for kind,prop in [('m_PositionCurves','position'),('m_EulerCurves','rotation'),('m_ScaleCurves','scale'),('m_FloatCurves','')]:
        for curve in d.get(kind,[]):
            p=curve['path'];keys=curve['curve']['m_Curve']
            if p not in nodes:raise ValueError((name,p))
            discrete=False
            if kind=='m_FloatCurves':
                attr=curve['attribute']
                if attr=='m_Color.a':prop='self_modulate:a'
                elif attr=='m_IsActive':prop='visible';discrete=True
                else:report['ignored_noncombat_script_curves'].append({'clip':name,'path':p,'attribute':attr});continue
            eps=.00012 if kind=='m_PositionCurves' else (.025 if kind=='m_EulerCurves' else .0005)
            samples=[(k['time'],components(k['value'])) for k in keys] if discrete else resample(keys,length,eps)
            values=[]
            for t,v in samples:
                if kind=='m_PositionCurves':value=vec([v[0]*100,-v[1]*100])
                elif kind=='m_EulerCurves':value=number(-math.radians(v[2]))
                elif kind=='m_ScaleCurves':value=vec(v[:2])
                else:value=('true' if v[0]>=.5 else 'false') if discrete else number(v[0])
                values.append(value)
            track(library,ntrack,nodepath(p)+':'+prop,[x[0] for x in samples],values,discrete);ntrack+=1
            stats['tracks'].append({'source_kind':kind,'path':p,'property':prop,'source_keys':keys,'samples':[[t,v] for t,v in samples]})
    events=d.get('m_Events',[])
    if events:
        library.extend([f'tracks/{ntrack}/type = "method"',f'tracks/{ntrack}/path = NodePath(".")',f'tracks/{ntrack}/keys = {{"times": PackedFloat32Array({", ".join(number(e["time"]) for e in events)}), "transitions": PackedFloat32Array({", ".join("1" for _ in events)}), "values": ['+', '.join('{"method": &"on_native_event", "args": ["'+e['functionName']+'"]}' for e in events)+']}'])
    report['clips'][name]=stats
library.extend(['[resource]','_data = {&"RESET": SubResource("reset"), '+', '.join('&"'+name+'": SubResource("'+id+'")' for name,id in ids.items())+'}'])
(native/'animations/native_library.tres').write_text('\n'.join(library)+'\n','utf-8')

def asset(stem):
    return next(n for n in files if n.endswith('/'+stem+'.png') and '/Thumbnail/' not in n)
arrow=next(n for n in files if '/Parts/HandRight/Arrow/' in n and n.endswith('.png'))
looks={
 3:{'Body/Chest':'FA_Chest_013_Navy','Body/Head/Helmet':'FA_Helmet_040_Gold','HandRight/Sword':'FA_WP_Main_Sword_001_Silver','HandLeft/Shield':'FA_WP_Sub_Shield_006_Gold'},
 5:{'Body/Chest':'FA_Chest_013_Orange','Body/Head/Helmet':'FA_Helmet_033_GoldRed','HandRight/Spear':'FA_WP_Main_Spear_005_BrownRed','HandLeft/Shield':'FA_WP_Sub_Shield_005_Gold'},
 6:{'Body/Chest':'FA_Chest_013_Green','Body/Head/Helmet':'FA_Helmet_036_WhiteGold','HandRight/Bow/Bow':'FA_WP_Main_Bow_002_Wood'},
 1:{'Body/Chest':'FA_Chest_013_Orange','Body/Head/Hair':'Body_Hair_009','HandRight/Axe':'FA_WP_Main_Axe_005_WoodGray'},
}
source_manifest=[]
def render_rank(path):
    n=nodes[path]
    if n['renderer']:return n['order']
    return min([render_rank(p) for p in nodes if p and p.rsplit('/',1)[0]==path and '/' in p] or [0])
def hierarchy_order(parent=''):
    if not parent:yield ''
    children=[p for p in nodes if p and (p.rsplit('/',1)[0] if '/' in p else '')==parent]
    for p in sorted(children,key=lambda p:(render_rank(p),p)):
        yield p
        yield from hierarchy_order(p)
for kind,equip in looks.items():
    selected={p:asset(name) for p,name in equip.items()}
    selected.update({p:n['sprite'] for p,n in nodes.items() if n['sprite'] and p in ['Body','Body/Head','Body/Head/Eye','Shadow'] or n['sprite'] and (p.startswith('Dead/') or '/Ani_Eye/' in p)})
    if kind==6:
        selected['HandRight/Bow/Arrow']=arrow
        for p in ['HandRight/Bow/Bow_Line_Up','HandRight/Bow/Bow_Line_Down']:selected[p]=nodes[p]['sprite']
    refs={};lines=['[gd_scene load_steps=31 format=3]','[ext_resource type="Script" path="res://scripts/legion_soldier.gd" id="script"]','[ext_resource type="AnimationLibrary" path="res://assets/character_maker/animations/native_library.tres" id="library"]','[ext_resource type="AnimationLibrary" path="res://data/animations/humanoid_reactions.tres" id="reactions"]']
    for p,name in selected.items():
        if name is None:continue
        relative=name.split('2D Minimal-CharacterMaker/')[-1];dest=native/'sprites'/relative
        dest.parent.mkdir(parents=True,exist_ok=True);dest.write_bytes(files[name]['bytes']);refs[p]='tex'+str(len(refs))
        lines.append(f'[ext_resource type="Texture2D" path="res://{dest.relative_to(ROOT).as_posix()}" id="{refs[p]}"]')
        source_manifest.append({'role_scene':kind,'node':p,'source':name,'sha256':hashlib.sha256(files[name]['bytes']).hexdigest()})
    lines.extend(['[node name="Soldier" type="Node2D"]','script = ExtResource("script")',f'metadata/native_role = {kind}'])
    for p in hierarchy_order():
        n=nodes[p]
        full=nodepath(p);parent=full.rsplit('/',1)[0] if p else '.';leaf=full.rsplit('/',1)[-1];typ='Sprite2D' if n['renderer'] else 'Node2D'
        lines.extend([f'[node name="{leaf}" type="{typ}" parent="{parent}"]',f'position = {vec(n["position"])}',f'rotation = {number(n["rotation"])}',f'scale = {vec(n["scale"] if p else [.60,.60])}'])
        if n['renderer']:
            enabled=p in refs
            lines.extend([f'visible = {str(enabled).lower()}',f'metadata/unity_sorting_order = {n["order"]}',f'self_modulate = {color(n["color"])}'])
            if enabled:lines.append(f'texture = ExtResource("{refs[p]}")')
            if enabled:
                meta=yaml.safe_load(files[selected[p]]['meta'])['TextureImporter']
                alignment=meta.get('alignment',0)
                pivots={0:(.5,.5),1:(0,1),2:(.5,1),3:(1,1),4:(0,.5),5:(1,.5),6:(0,0),7:(.5,0),8:(1,0)}
                pivot=pivots.get(alignment,(meta['spritePivot']['x'],meta['spritePivot']['y']))
                width,height=struct.unpack('>II',files[selected[p]]['bytes'][16:24])
                lines.append('offset = '+vec([(0.5-pivot[0])*width,(pivot[1]-.5)*height]))
                if meta['spritePixelsToUnits']!=100:raise ValueError('Unexpected PPU: '+selected[p])
            if p in ['Body','Body/Head']:lines.append('self_modulate = Color(1,0.81,0.61,1)')
            if p=='Body/Head/Hair':lines.append('self_modulate = Color(0.46,0.24,0.09,1)')
        elif p=='Mount' or p=='Tool_Fishing_Point':lines.append('visible = false')
    lines.extend(['[node name="AnimationPlayer" type="AnimationPlayer" parent="."]','callback_mode_process = 2','callback_mode_method = 1','libraries = {&"": ExtResource("library"), &"reactions": ExtResource("reactions")}'])
    (ROOT/f'scenes/units/character_{kind}.tscn').write_text('\n'.join(lines)+'\n','utf-8')
report['appearance']=source_manifest
(native/'conversion_report.json').write_text(json.dumps(report,ensure_ascii=False,indent=2),'utf-8')
print('Imported',len(clips),'source clips,',len(nodes),'native rig nodes; source events preserved.')
print('Noncombat custom script curves:',report['ignored_noncombat_script_curves'])

# Keep the lossless shared atlas in the same reproducible import pipeline.
import os, subprocess
engine = os.environ.get("GODOT_PATH", "D:/GodotEngine/Godot_v4.7.2-stable_win64_console.exe")
subprocess.run([engine, "--headless", "--path", str(ROOT), "--script", "res://tools/build_unit_atlas.gd", "--", "--no-mcp"], check=True)
subprocess.run([engine, "--headless", "--path", str(ROOT), "--editor", "--import", "--quit", "--", "--no-mcp"], check=True)

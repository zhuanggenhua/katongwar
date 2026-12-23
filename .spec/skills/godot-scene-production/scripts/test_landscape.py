import json,math,sys
from pathlib import Path
from landscape import plan,terrain,distance,woodland
root=Path(sys.argv[1])
cfg=json.loads((Path(__file__).resolve().parents[1]/'assets/landscape.json').read_text('utf8'))
doc,summary=plan(cfg,root)
assert doc==plan(cfg,root)[0] and doc!=plan(dict(cfg,seed=0),root)[0]
assert len(doc['layers'])==44 and all(s['actual']==s['requested'] for s in summary.values())
seen=[]
for layer in doc['layers']:
    x,z,x2,z2=layer['bounds']
    r=next(t['radius'] for t in cfg['groups'] if layer['id'].startswith(t['id']+'_'))
    assert x==x2 and z==z2 and layer['ground_y']==0 and layer['count']==1
    assert abs(x)>=6+r or z<=-13-r or math.hypot(max(abs(x)-6,0),max(-13-z,0))>=r
    for a,b in zip(cfg['roads'][0]['path'],cfg['roads'][0]['path'][1:]):
        assert distance((x,z),a,b)>=2.5+r
    assert all(math.hypot(x-u,z-v)>=r+s for u,v,s in seen)
    seen.append((x,z,r))
assert distance((0,3),(-1,0),(1,0))==3
assert distance((4,4),(1,0),(1,0))==5
assert terrain([[0,2],[0,2]],[0,0,2,2])(1,1)==(1,45)
assert not plan(dict(cfg,elevations=[[0,100],[0,100]]),root)[0]['layers']
assert not plan(dict(cfg,blocked=[cfg['bounds']]),root)[0]['layers']
try:
    plan(dict(cfg,scene='res://../outside'),root)
except (ValueError,OSError):
    pass
else:
    raise AssertionError('unsafe resource path')
print('PASS deterministic variants, footprint/road clearance, sample height, slope rejection, blocked placement, project resource boundary')


# Editing one small plot must preserve the surviving plants' appearance and coordinates.
trees=dict(cfg['groups'][0], stable_cell=3.6)
fixed=dict(cfg,groups=[trees])
items=plan(fixed,root)[0]['layers']
assert len(items)==trees['count']
x,z=items[0]['bounds'][:2]
blocked=fixed['blocked']+[[x-.05,z-.05,x+.05,z+.05]]
edited=plan(dict(fixed,blocked=blocked),root)[0]['layers']
assert len(edited)==len(items) and items[0] not in edited
assert all(item in edited for item in items[1:])
assert items==plan(fixed,root)[0]['layers']
assert items!=plan(dict(fixed,seed=474),root)[0]['layers']
assert all('flip_h' in item for item in items)
for bad in (0,1,True,'3'):
    try:
        plan(dict(cfg,groups=[dict(trees,stable_cell=bad)]),root)
    except ValueError:
        pass
    else:
        raise AssertionError('invalid cell size')
print('PASS stable local edits, seed variation and cell limits')


# Tapered shoulders, a second belt and a reserved clearing on the bend.
belt=[[-16,0,3],[0,0,7],[10,11,4]]
params=dict(trees, count=16, radius=.55, stable_cell=2.1, clusters=[],
            belts=[belt,[[12,-15,4],[12,-7,3]]], glades=[[0,0,3]], feather=1.7)
plot=dict(cfg, bounds=[-20,-20,20,20],blocked=[],roads=[dict(path=[[-6,-20],[-6,20]],width=3)])
def populate(**changes):
    return plan(dict(plot,groups=[dict(params,**changes)]),root)
mask=woodland(dict(params,feather=0))
assert mask(-8,5,.55,None) is None and mask(-8,5.01,.55,None)=='belt'
assert mask(0,3.54,.55,None)=='glade' and mask(0,3.56,.55,None) is None
assert mask(12,-10,.55,None) is None and mask(-20,0,.55,None)=='belt'
doc,report=populate()
assert len(doc['layers'])==16 and (doc,report)==populate()
for layer in doc['layers']:
    x,z=layer['bounds'][:2]
    assert abs(x+6)>=2.05 and math.hypot(x,z)>=3.55 and mask(x,z,.55,None) is None
x,z=doc['layers'][0]['bounds'][:2]
edited=populate(glades=[[0,0,3],[x,z,.2]])[0]['layers']
assert doc['layers'][0] not in edited and all(l in edited for l in doc['layers'][1:])
empty,report=populate(glades=[[0,0,40]])
assert not empty['layers'] and report[trees['id']]['rejects']['glade']>0
assert len(populate(count=2000,feather=0)[0]['layers'])>len(populate(count=2000)[0]['layers'])
for bad in (dict(belts=[]),dict(belts=[[]]),dict(belts=[[[0,0,1],[0,0,2]]]),
            dict(feather=-1),dict(glades=[[1,2,0]]),dict(belts=[[[1,2,0],[3,4,1]]])):
    try:
        populate(**bad)
    except ValueError:
        continue
    raise AssertionError(bad)
print('PASS tapered woodland, edge thinning, road and glade exclusion, local edits, insufficient capacity')

"""Compile an XZ landscape plan to the input format of build_scene.gd. Python 3.10+."""
import argparse
import hashlib
import json
import math
import random
from pathlib import Path


def check(ok, reason):
    if not ok:
        raise ValueError(reason)


def nums(a, n):
    check(isinstance(a, list) and len(a) == n and
          all(type(x) in (int, float) and math.isfinite(x) for x in a), f'expected {n} finite coordinates')
    return a


def rect(a):
    x, z, xx, zz = nums(a, 4)
    check(x < xx and z < zz, 'inverted or empty rectangle')
    return a


def project(p, a, b):
    dx, dz = b[0]-a[0], b[1]-a[1]
    x, z = p[0]-a[0], p[1]-a[1]
    t = max(0, min(1, (x*dx+z*dz)/(dx*dx+dz*dz or 1)))
    return t, math.hypot(x-t*dx, z-t*dz)


def distance(p, a, b):
    return project(p, a, b)[1]


def woodland(group):
    """Union of variable-width strokes, minus footprint-safe clearings."""
    segments = []
    belts, glades = group.get('belts', []), group.get('glades', [])
    check(isinstance(belts, list) and isinstance(glades, list), 'expected belts and glades lists')
    for stroke in belts:
        check(isinstance(stroke, list) and len(stroke)>=2, 'belt needs 2+ control points')
        pts = [nums(p, 3) for p in stroke]
        check(all(p[2]>0 for p in pts), 'belt half-width must be positive')
        for a,b in zip(pts,pts[1:]):
            check(a[:2]!=b[:2], 'zero length belt segment')
            segments.append((a,b))
    holes = [nums(p,3) for p in glades]
    check(all(p[2]>0 for p in holes), 'glade radius must be positive')
    feather, = nums([group.get('feather',0)],1)
    check(feather>=0 and (not feather or segments), 'feather requires belts and nonnegative width')

    def reject(x,z,radius,look):
        if any(math.hypot(x-u,z-v)<r+radius for u,v,r in holes):
            return 'glade'
        if segments:
            depth = -math.inf
            for a,b in segments:
                t,d = project((x,z),a,b)
                depth = max(depth, a[2]+(b[2]-a[2])*t-d)
            if depth<0 or (feather and look.random()*feather>depth):
                return 'belt'
        return None
    return reject


def terrain(grid, bounds):
    # Rows run toward positive Z. Interpolate the same cell used for its gradient.
    nz, nx = len(grid)-1, len(grid[0])-1
    check(nz >= 1 and nx >= 1, 'elevations must be at least 2x2')
    for row in grid:
        nums(row, nx+1)
    x0, z0, x1, z1 = bounds
    dx, dz = (x1-x0)/nx, (z1-z0)/nz

    def sample(x, z):
        u, v = (x-x0)/dx, (z-z0)/dz
        i, j = min(int(u), nx-1), min(int(v), nz-1)
        a,b = grid[j][i:i+2]
        c,d = grid[j+1][i:i+2]
        fx, fz = u-i, v-j
        h = ((1-fx)*a+fx*b)*(1-fz)+((1-fx)*c+fx*d)*fz
        gx = ((b-a)*(1-fz)+(d-c)*fz)/dx
        gz = ((c-a)*(1-fx)+(d-b)*fx)/dz
        return h, math.degrees(math.atan(math.hypot(gx,gz)))
    return sample


def ranked_cells(seed, name, bounds, cell, radius, centers):
    """One candidate per world cell, prioritized by coarse patch and local noise."""
    x0,z0,x1,z1 = bounds
    check(type(cell) in (int,float) and math.isfinite(cell) and cell>=2*radius,
          'stable_cell must be at least the diameter')
    a,b,c,d = math.floor(x0/cell),math.floor(z0/cell),math.ceil(x1/cell),math.ceil(z1/cell)
    check((c-a)*(d-b) <= 200000, 'too many cells; restrict bounds or increase stable_cell')
    def unit(layer,i,j):
        key=f'{seed}:{name}:{layer}:{i}:{j}'.encode()
        return int.from_bytes(hashlib.blake2b(key,digest_size=8).digest(),'big')/2**64
    ranked=[]
    for j in range(b,d):
        for i in range(a,c):
            x=i*cell+radius+(cell-2*radius)*unit('x',i,j)
            z=j*cell+radius+(cell-2*radius)*unit('z',i,j)
            patch=unit('grove',i//4,j//4)
            proximity=max((math.exp(-0.5*((x-u)**2+(z-v)**2)/(s*s))
                           for u,v,s in centers),default=0)
            score=unit('local',i,j)+0.55*patch+0.85*proximity
            ranked.append((-score,i,j,x,z))
    for _,i,j,x,z in sorted(ranked):
        yield x,z,f'{name}_cell_{i}_{j}',random.Random(f'{seed}:{name}:look:{i}:{j}')


def plan(cfg, root):
    root = Path(root).resolve(strict=True)
    def resource(name):
        check(name.startswith('res://'), 'expected res:// path')
        path = (root / name[6:]).resolve(strict=True)
        check(path.is_relative_to(root) and path.is_file(), 'resource outside project')
    resource(cfg['scene'])
    check(type(cfg['seed']) is int, 'expected integer seed')
    rng = random.Random(cfg['seed'])
    x0,z0,x1,z1 = rect(cfg['bounds'])
    surface = terrain(cfg.get('elevations', [[0,0],[0,0]]), cfg['bounds'])
    blocked = [rect(r) for r in cfg.get('blocked',[])]
    roads = []
    for route in cfg.get('roads',[]):
        pts = [nums(p,2) for p in route['path']]
        width, = nums([route['width']],1)
        check(len(pts)>1 and width>0, 'road needs 2+ points and positive width')
        roads.extend((a,b,width/2) for a,b in zip(pts,pts[1:]))
    occupied = []
    layers, summary = [], {}
    for group in cfg['groups']:
        name,count = group['id'],group['count']
        check(name.isidentifier() and name not in summary, 'invalid or repeated group id')
        check(type(count) is int and 0 < count <= 2000, 'invalid count')
        lo,hi = nums(group['height'],2)
        radius, slope = nums([group['radius'],group.get('max_slope',90)],2)
        check(0<lo<=hi and radius>0 and 0<=slope<=90, 'invalid size or slope')
        variants = group['textures']
        check(isinstance(variants,list) and variants,'missing texture variants')
        for path in variants:
            resource(path)
        centers = [nums(p,3) for p in group.get('clusters',[])]
        check(all(p[2]>0 for p in centers),'cluster spread must be positive')
        achieved = 0
        rejects = dict(edge=0, slope=0, occupied=0, road=0, blocked=0)
        mask = woodland(group)
        if group.get('belts') or group.get('glades'):
            rejects.update(belt=0, glade=0)
        cells = ranked_cells(cfg['seed'],name,cfg['bounds'],group['stable_cell'],radius,centers) if 'stable_cell' in group else None
        for candidate in (cells if cells is not None else range(count*100)):
            if achieved == count:
                break
            if cells is not None:
                x,z,identity,look=candidate
            elif centers and rng.random()<0.82:
                cx,cz,sigma = rng.choice(centers)
                x,z = rng.gauss(cx,sigma),rng.gauss(cz,sigma)
            else:
                x,z = rng.uniform(x0,x1),rng.uniform(z0,z1)
            y,angle = (0,0)
            if min(x-x0,x1-x,z-z0,z1-z)<radius:
                rejects['edge']+=1
                continue
            y,angle=surface(x,z)
            if angle>slope:
                rejects['slope']+=1
                continue
            if any(math.hypot(max(l-x,0,x-r),max(t-z,0,z-b))<radius for l,t,r,b in blocked):
                rejects['blocked']+=1
                continue
            if any(distance((x,z),a,b)<half+radius for a,b,half in roads):
                rejects['road']+=1
                continue
            reason = mask(x,z,radius,look if cells is not None else rng)
            if reason:
                rejects[reason]+=1
                continue
            if any(math.hypot(x-u,z-v)<radius+r for u,v,r in occupied):
                rejects['occupied']+=1
                continue
            occupied.append((x,z,radius))
            if cells is None:
                identity,look=f'{name}_{achieved:04d}',rng
            layer=dict(id=identity,count=1,bounds=[x,z,x,z],
                       ground_y=y,texture=look.choice(variants),height=look.uniform(lo,hi))
            if cells is not None:
                layer['flip_h']=look.random()<0.5
            layers.append(layer)
            achieved+=1
        summary[name]=dict(requested=count,actual=achieved,rejects=rejects)
    check(bool(summary),'missing groups')
    doc={key:cfg[key] for key in ('scene','parent','seed','camera','environment','light') if key in cfg}
    return dict(doc,layers=layers),summary


if __name__ == '__main__':
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('config',type=Path)
    p.add_argument('--project',type=Path,required=True)
    p.add_argument('--output',type=Path,required=True)
    a=p.parse_args()
    try:
        dest=a.output.resolve()
        check(dest.suffix=='.json' and not dest.is_relative_to(a.project.resolve()), 'choose an external JSON')
        doc,summary=plan(json.loads(a.config.read_text('utf-8-sig')),a.project)
        print(json.dumps(summary,ensure_ascii=False))
        if any(s['requested']!=s['actual'] for s in summary.values()):
            raise SystemExit(2)
        with dest.open('x',encoding='utf8') as f:
            json.dump(doc,f,ensure_ascii=False,indent=2,allow_nan=False)
    except (OSError,ValueError,IndexError,KeyError,TypeError,AttributeError,OverflowError) as e:
        p.exit(1,f'Invalid landscape: {e}\n')

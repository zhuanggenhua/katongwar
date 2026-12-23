"""Compare controlled runs of benchmark.gd, keeping repeated samples distinct."""
import argparse,json,math
from pathlib import Path
from statistics import median


def summarize(rows,cap):
    if type(cap) not in (int,float) or not math.isfinite(cap) or cap<0:
        raise ValueError('invalid cap')
    params=('scene','duration','warmup','still-camera','still-units','capture-time')
    atlas=('atlas','columns','rows','fps','frames','foot-y','height','count')
    groups={k:[] for k in ('empty','static','animated')}
    ref=None
    model=None
    for r in rows:
        p=r['parameters']
        if r['rendering'] is not True or p['mode'] not in groups:
            raise ValueError('requires real renderer and known mode')
        key=([r[k] for k in ('scene','backend','adapter','engine','viewport')],[p[k] for k in params],
             bool(p.get('capture')),p.get('sequence',0))
        if ref is not None and ref!=key:
            raise ValueError('incompatible scene, machine, viewport or timing')
        ref=key
        if p['mode']=='empty':
            if r['instances']!=0:
                raise ValueError('nonempty baseline')
        else:
            sample=[p[k] for k in atlas]
            if not r['instances'] or r['instances']!=p['count'] or (model and sample!=model):
                raise ValueError('incompatible unit sample')
            model=sample
        for name in ('fps','frame_p50_ms','frame_p99_ms','elapsed_s','frames','draw_calls_last'):
            if not math.isfinite(r[name]) or r[name]<=0:
                raise ValueError('empty or invalid metric')
        if r['frame_p99_ms']<r['frame_p50_ms'] or r['elapsed_s']<p['duration']-.001:
            raise ValueError('invalid percentiles or incomplete capture')
        groups[p['mode']].append(r)
    if not all(groups.values()):
        raise ValueError('expected empty, static, animated')
    baseline=median(r['draw_calls_last'] for r in groups['empty'])
    return {k:dict(runs=len(g),draw_delta=median(r['draw_calls_last'] for r in g)-baseline,
                   near_cap=any(r['fps']>=cap*.99 for r in g) if cap else None,
                   p99_ms_by_run=[r['frame_p99_ms'] for r in g],
                   median_fps=round(median(r['fps'] for r in g),2)) for k,g in groups.items()}


if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('reports',nargs='+',type=Path)
    parser.add_argument('--cap',type=float,required=True,help='declared FPS cap, 0 for uncapped')
    args=parser.parse_args()
    try:
        if len({p.resolve() for p in args.reports})!=len(args.reports):
            raise ValueError('duplicate input')
        result=summarize([json.loads(p.read_text('utf-8-sig')) for p in args.reports],args.cap)
        print(json.dumps(result,indent=2))
    except (KeyError,ValueError,TypeError,OSError) as e:
        parser.exit(1,str(e)+'\n')

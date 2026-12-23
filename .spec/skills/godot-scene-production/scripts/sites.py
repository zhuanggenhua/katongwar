"""Find a whole buildable rectangle on a classified XZ grid. No fallback placement."""
import argparse
import json
import math
from collections import Counter
from pathlib import Path


def pair(value, integer=False):
    if not isinstance(value,list) or len(value)!=2 or not all(
            (type(n) is int and n>0) if integer else
            (type(n) in (float,int) and math.isfinite(n)) for n in value):
        raise ValueError('expected a positive integer size or a finite XZ pair')
    return value


def search(config):
    rows=config['map']
    if (not isinstance(rows,list) or not rows or not rows[0] or
        not all(isinstance(r,str) and len(r)==len(rows[0]) and
                set(r)<=set('.#~^=') for r in rows)):
        raise ValueError('expected rectangular map of . # ~ ^ =')
    nx, nz = len(rows[0]), len(rows)
    x0,z0=pair(config['origin'])
    fx,fz=pair(config['focus'])
    w,h=pair(config['size'],True)
    pad=config['pad']
    step=config['cell']
    if (type(pad) is not int or pad<0 or type(step) not in (int,float)
        or not math.isfinite(step) or step<=0):
        raise ValueError('invalid clearance or grid spacing')
    # Rows describe complete cells. Count all disallowed cells in each padded rectangle.
    sums=[[0]*(nx+1)]
    for row in rows:
        prev=sums[-1]
        line=[0]
        blocked=0
        for i,cell in enumerate(row):
            blocked += cell!='.'
            line.append(prev[i+1]+blocked)
        sums.append(line)
    valid=0
    best=None
    closest_failure=None
    total=max(0,nx-w-2*pad+1)*max(0,nz-h-2*pad+1)
    for j in range(pad,nz-h-pad+1):
        for i in range(pad,nx-w-pad+1):
            left,top,right,bottom=i-pad,j-pad,i+w+pad,j+h+pad
            count=sums[bottom][right]-sums[bottom][left]-sums[top][right]+sums[top][left]
            cx,cz=x0+(i+w/2)*step,z0+(j+h/2)*step
            key=(math.hypot(cx-fx,cz-fz),j,i)
            if count:
                if closest_failure is None or key<closest_failure:
                    closest_failure=key
                continue
            valid+=1
            if best is None or key<best:
                best=key
    def box(i,j,p):
        return [x0+(i-p)*step,z0+(j-p)*step,x0+(i+w+p)*step,z0+(j+h+p)*step]
    out=dict(evaluated=total,valid=valid,placement=None)
    if not total:
        out['reason']='footprint plus clearance exceeds map'
    elif best is not None:
        dist,j,i=best
        out['placement']=dict(origin_cell=[i,j],distance=dist,footprint=box(i,j,0),reserved=box(i,j,pad))
    else:
        out['reason']='no clear rectangle'
    if closest_failure:
        _,j,i=closest_failure
        conflicts=Counter(rows[z][x] for z in range(j-pad,j+h+pad)
                          for x in range(i-pad,i+w+pad) if rows[z][x]!='.')
        out['nearest_rejected']=dict(origin_cell=[i,j],conflicts=dict(conflicts))
    return out


if __name__=='__main__':
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('config',type=Path)
    a=p.parse_args()
    try:
        result=search(json.loads(a.config.read_text(encoding='utf-8-sig')))
        print(json.dumps(result,allow_nan=False))
        raise SystemExit(0 if result['placement'] else 2)
    except (OSError,KeyError,IndexError,TypeError,ValueError,OverflowError) as e:
        p.exit(1,f'Invalid grid: {e}\n')

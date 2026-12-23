"""Read opaque sRGB game captures. Compare exposure of fixed regions without saving images."""
import argparse, json, math
from PIL import Image

def linear(v):
    x=v/255
    return x/12.92 if x<=.04045 else ((x+.055)/1.055)**2.4
LUT=tuple(linear(i) for i in range(256))

def stats(image,rect):
    left,top,right,bottom=rect
    if not 0<=left<right<=image.width or not 0<=top<bottom<=image.height:
        raise ValueError(f'out-of-bounds region {rect}')
    values=image.load()
    hist=[0]*4096
    dark=light=limit=0
    n=(right-left)*(bottom-top)
    for y in range(top,bottom):
        for x in range(left,right):
            r,g,b=values[x,y]
            lum=.2126*LUT[r]+.7152*LUT[g]+.0722*LUT[b]
            hist[round(lum*4095)]+=1
            dark+=max(r,g,b)<=3
            light+=min(r,g,b)>=252
            limit+=max(r,g,b)==255
    def pct(p):
        needed=math.ceil(n*p)
        for i,c in enumerate(hist):
            needed-=c
            if needed<=0:
                return round(i/4095,5)
    return dict(samples=n,p05=pct(.05),p50=pct(.5),p95=pct(.95),
                near_black=dark/n,near_white=light/n,channel_at_255=limit/n)

def inspect(path,regions):
    with Image.open(path) as im:
        if im.mode not in ('RGB','RGBA') or (im.mode=='RGBA' and im.getextrema()[3]!=(255,255)) or 'transparency' in im.info:
            raise ValueError('use an opaque RGB or RGBA viewport')
        rgb=im.convert('RGB')
        if not regions:
            regions={'viewport':[0,0,*im.size]}
        return {'size':im.size,'areas':{k:stats(rgb,r) for k,r in regions.items()}}

def compare(a,b):
    if a['size']!=b['size']:
        raise ValueError('viewport mismatch')
    return {k:{metric:round(b['areas'][k][metric]-v,6) for metric,v in area.items() if metric!='samples'}
            for k,area in a['areas'].items()}

if __name__=='__main__':
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('image')
    p.add_argument('--after')
    p.add_argument('--region',action='append',nargs=5,metavar=('NAME','X0','Y0','X1','Y1'),default=[])
    args=p.parse_args()
    try:
        regions={k:list(map(int,box)) for k,*box in args.region}
        if len(regions)!=len(args.region):
            raise ValueError('duplicate region name')
        result={'before':inspect(args.image,regions)}
        if args.after:
            result['after']=inspect(args.after,regions)
            result['delta']=compare(result['before'],result['after'])
        print(json.dumps(result,ensure_ascii=False,indent=2))
    except (ValueError,OSError) as e:
        p.exit(1,str(e)+'\n')

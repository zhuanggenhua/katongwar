"""Recover straight alpha from two matched 8-bit black/white PNG composites."""
import argparse
import json
from pathlib import Path
from PIL import Image, ImageChops


def read_opaque(path):
    with path.open('rb') as f:
        header=f.read(26)
    if len(header)!=26 or header[:8]!=b'\x89PNG\r\n\x1a\n' or header[24]!=8 or header[25] not in (2,6):
        raise ValueError('expected an 8-bit RGB or opaque RGBA PNG')
    with Image.open(path) as im:
        if getattr(im,'is_animated',False) or im.convert('RGBA').getchannel('A').getextrema()!=(255,255):
            raise ValueError('requires opaque still composites')
        profile=tuple(im.info.get(k) for k in ('icc_profile','gamma','srgb','chromaticity'))
        return im.convert('RGB'),profile


def recover(dark,light):
    if dark.size!=light.size or dark.mode!='RGB' or light.mode!='RGB':
        raise ValueError('expected matching RGB frames')
    # Per-channel transmission is the difference between the two observations.
    # Use the median to tolerate a one-code-value rounding difference.
    delta=ImageChops.subtract(light,dark).split()
    low=ImageChops.darker(delta[0],delta[1])
    high=ImageChops.lighter(delta[0],delta[1])
    median=ImageChops.lighter(low,ImageChops.darker(high,delta[2]))
    alpha=ImageChops.invert(median)
    if not alpha.getbbox():
        raise ValueError('no visible foreground')
    if alpha.getextrema()==(255,255):
        raise ValueError('no measured background change; check source pair')
    # RGBa is Pillow's premultiplied representation. Check by recompositing.
    result=Image.merge('RGBa',(*dark.split(),alpha)).convert('RGBA')
    result.paste((0,0,0,0),mask=alpha.point([255]+[0]*255))
    errors=[]
    for value,reference in ((0,dark),(255,light)):
        check=Image.new('RGB',dark.size,(value,)*3)
        check.paste(result,(0,0),alpha)
        errors.append(max(h for l,h in ImageChops.difference(check,reference).getextrema()))
    if max(errors)>2:
        raise ValueError(f'black/white reconstruction error {errors} exceeds 2; check alignment, lighting or color space')
    return result,dict(size=list(result.size),max_error=errors,alpha_range=list(alpha.getextrema()))


def run(black,white,out):
    if out.suffix.lower()!='.png':
        raise ValueError('output must be a new .png')
    a,profile=read_opaque(black)
    b,other=read_opaque(white)
    if profile!=other:
        raise ValueError('color metadata differs')
    image,stats=recover(a,b)
    options={'icc_profile':profile[0]} if profile[0] else {}
    with out.open('xb') as f:
        image.save(f,format='PNG',**options)
    return stats


if __name__=='__main__':
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('black',type=Path)
    parser.add_argument('white',type=Path)
    parser.add_argument('out',type=Path)
    args=parser.parse_args()
    try:
        print(json.dumps(run(args.black,args.white,args.out)))
    except (OSError,ValueError,Image.DecompressionBombError) as exc:
        parser.exit(2,f'Invalid matte: {exc}\n')

"""Read two equal-size images and report differences. Never resamples or writes images."""
from argparse import ArgumentParser
import json
from PIL import Image, ImageChops, ImageStat

def measure(path_a, path_b, tolerance):
    with Image.open(path_a) as a, Image.open(path_b) as b:
        if a.size != b.size:
            raise ValueError(f'Viewport mismatch: {a.size} / {b.size}')
        diff = ImageChops.difference(a.convert('RGBA'), b.convert('RGBA'))
        channels = diff.split()
        maximum = channels[0]
        for channel in channels[1:]:
            maximum = ImageChops.lighter(maximum, channel)
        changed = maximum.point(lambda n: 255 if n > tolerance else 0)
        n = changed.histogram()[255]
        return dict(size=a.size, tolerance=tolerance, changed=n,
                    fraction=n/(a.width*a.height), bounds=changed.getbbox(),
                    mean_abs_rgba=ImageStat.Stat(diff).mean)

if __name__ == '__main__':
    p = ArgumentParser(description=__doc__)
    p.add_argument('before')
    p.add_argument('after')
    p.add_argument('--tolerance', type=int, default=0)
    p.add_argument('--max-fraction', type=float, default=1.0)
    args = p.parse_args()
    if not (0 <= args.tolerance <= 255 and 0 <= args.max_fraction <= 1):
        p.error('Expected tolerance 0..255 and fraction 0..1')
    try:
        stats = measure(args.before, args.after, args.tolerance)
    except (ValueError, OSError) as e:
        p.error(str(e))
    print(json.dumps(stats))
    raise SystemExit(2 if stats['fraction'] > args.max_fraction else 0)

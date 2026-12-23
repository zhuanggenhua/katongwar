"""Offline checks for a regular static PNG sheet or a decoded GIF. No image writes."""
import argparse
import hashlib
import io
import json
from pathlib import Path

from PIL import Image


def require(ok, message):
    if not ok:
        raise ValueError(message)


def scan(path, grid=None, count=None):
    raw = Path(path).read_bytes()
    seen, frames = {}, []
    with Image.open(io.BytesIO(raw)) as im:
        fmt = im.format
        loop = None
        if fmt == 'GIF':
            require(grid is None and count is None, 'GIF uses its own decoded timeline')
            loop = im.info.get('loop')
            n = total = im.n_frames
            w, h = im.size
        else:
            require(fmt == 'PNG' and not getattr(im, 'is_animated', False), 'expected static PNG or GIF')
            require(raw[24] != 16, '16-bit PNG requires a lossless high-depth check')
            require(isinstance(grid, (tuple, list)) and len(grid) == 2 and
                    all(type(i) is int and i > 0 for i in grid), 'PNG requires --grid COLS ROWS')
            cols, rows = grid
            require(im.width % cols == im.height % rows == 0, 'grid does not divide the sheet')
            w, h = im.width // cols, im.height // rows
            total = cols * rows
            n = total if count is None else count
            require(type(n) is int and 1 <= n <= total, 'invalid frame count')
            sheet = im.convert('RGBA')
        for i in range(total):
            ms = None
            if fmt == 'GIF':
                im.seek(i)
                ms = im.info.get('duration')
                tile = im.convert('RGBA')
                require(tile.size == (w,h), 'GIF frame exceeds initial canvas')
            else:
                x, y = i % cols * w, i // cols * h
                tile = sheet.crop((x, y, x+w, y+h))
            alpha = tile.getchannel('A')
            bounds = alpha.getbbox()
            if i >= n:
                require(bounds is None, f'nonempty trailing cell {i+1}')
                continue
            # Ignore hidden RGB only. Keep every nonzero alpha and its original RGB.
            tile.paste((0, 0, 0, 0), mask=alpha.point([255]+[0]*255))
            digest = hashlib.sha256(tile.tobytes()).hexdigest()
            if bounds:
                seen.setdefault(digest, []).append(i+1)
            frames.append(dict(number=i+1, ms=ms, peak_alpha=alpha.getextrema()[1], box=list(bounds) if bounds else None, visible_sha256=digest))
    require(seen, 'all frames are empty')
    return dict(version=1, sha256=hashlib.sha256(raw).hexdigest(), format=fmt, cell=[w,h],
                grid=list(grid) if grid else None, count=n, loop=loop, frames=frames,
                empty=[f['number'] for f in frames if not f['box']],
                repeats=[g for g in seen.values() if len(g)>1])


def compare(before, after):
    errors = [k+' changed' for k in ('format','cell','grid','count','loop','empty')
              if before[k] != after[k]]
    if [f['ms'] for f in before['frames']] != [f['ms'] for f in after['frames']]:
        errors.append('frame timing changed')
    # Report a partition change once per group, without deleting intended holds.
    for original, other, label in ((before,after,'split repeat'), (after,before,'merged poses')):
        for group in original['repeats']:
            if max(group) <= other['count'] and len({
                    other['frames'][i-1]['visible_sha256'] for i in group}) > 1:
                errors.append(f'{label}: {group}')
    return errors


def select(report, labels, choices):
    require(isinstance(choices, dict) and choices.get('sha256') == report['sha256'], 'stale source')
    picks = choices.get('picks')
    require(labels and len(set(labels)) == len(labels) and all(v.strip() for v in labels)
            and isinstance(picks,dict) and set(picks) == set(labels), 'direction set differs')
    used, result = set(), {}
    for name in labels:
        item = picks[name]
        require(isinstance(item, dict), 'expected frame and reason')
        i, why = item.get('frame'), item.get('reason')
        require(type(i) is int and 1 <= i <= report['count'] and
                isinstance(why, str) and why.strip(), f'invalid frame or reason: {name}')
        frame = report['frames'][i-1]
        key = frame['visible_sha256']
        require(frame['box'] and key not in used, f'empty or identical direction: {name}')
        used.add(key)
        result[name] = dict(frame=i, reason=why, visible_sha256=key)
    return result


def load(path):
    def unique(pairs):
        data = {}
        for k,v in pairs:
            require(k not in data, f'duplicate key: {k}')
            data[k] = v
        return data
    return json.loads(path.read_text(encoding='utf-8-sig'), object_pairs_hook=unique)


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('source',type=Path)
    p.add_argument('--grid',nargs=2,type=int)
    p.add_argument('--count',type=int)
    p.add_argument('--baseline',type=Path,help='previous scan of this source')
    p.add_argument('--candidate',type=Path)
    p.add_argument('--directions',nargs='+')
    p.add_argument('--choices',type=Path)
    p.add_argument('--out',type=Path,help='new report, never overwritten')
    a = p.parse_args()
    try:
        before = scan(a.source,a.grid,a.count)
        if a.baseline:
            require(load(a.baseline)['source'] == before,'source or grid changed since inspection')
        report = dict(source=before, errors=[])
        if a.candidate:
            after = scan(a.candidate,a.grid,a.count)
            report.update(candidate=after,errors=compare(before,after))
        if a.directions is not None or a.choices:
            require(a.directions and a.choices,'use --directions and --choices together')
            report['selection'] = select(before,a.directions,load(a.choices))
        text = json.dumps(report,ensure_ascii=False,indent=2)
        if a.out:
            require(a.out.suffix.lower()=='.json','choose a new JSON')
            with a.out.open('x',encoding='utf8') as f:
                f.write(text+'\n')
            print(json.dumps({'frames':before['count'],'empty':before['empty'],
                              'repeats':before['repeats'],'errors':report['errors']}))
        else:
            print(text)
        return int(bool(report['errors']))
    except (OSError,ValueError,TypeError,KeyError,EOFError,Image.DecompressionBombError) as e:
        p.exit(2, f'Invalid sequence or selection: {e}\n')


if __name__ == '__main__':
    raise SystemExit(main())

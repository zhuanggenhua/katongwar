"""Inspect/verify/preview existing atlases; install only a hash-verified PNG."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import shutil
import sys
import tempfile
from PIL import Image, ImageChops, ImageDraw


def digest(path):
    return hashlib.sha256(Path(path).read_bytes()).hexdigest()


def read_json(path):
    return json.loads(Path(path).read_text(encoding='utf-8-sig'))


def output(path, overwrite=False):
    path = Path(path)
    if path.exists() and not overwrite:
        raise ValueError(f'Output already exists: {path}; choose a new output or --overwrite')
    path.parent.mkdir(parents=True, exist_ok=True)
    return path


def write_json(path, data, overwrite=False):
    output(path, overwrite).write_text(json.dumps(data, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')


def box(rect, bounds):
    if len(rect) != 4 or any(type(v) is not int for v in rect):
        raise ValueError('Rect must be integer [x,y,width,height]')
    x, y, w, h = rect
    if x < 0 or y < 0 or w <= 0 or h <= 0 or x+w > bounds[0] or y+h > bounds[1]:
        raise ValueError(f'Rect {rect} exceeds {bounds}')
    return x, y, x+w, y+h


def layout(size, spec):
    if 'frames' in spec:
        entries = [(str(f['id']), f['rect']) for f in spec['frames']]
    elif 'grid' in spec:
        grid = spec['grid']
        w, h = grid['cell']
        cols, rows = grid['columns'], grid['rows']
        if any(type(v) is not int or v <= 0 for v in (w, h, cols, rows)) or (w*cols, h*rows) != size:
            raise ValueError('Grid must match the actual atlas dimensions exactly')
        entries = [(str(i), [i % cols*w, i//cols*h, w, h]) for i in range(cols*rows)]
    else:
        entries = [('0', [0, 0, *size])]
    result = {}
    for key, rect in entries:
        if key in result:
            raise ValueError(f'Duplicate frame id: {key}')
        result[key] = box(rect, size)
    if not result:
        raise ValueError('Frame layout is empty')
    return result


def rgba(path):
    with Image.open(path) as im:
        return im.convert('RGBA')


def colors(image):
    return {p[:3] for p in pixels(image) if p[3] > 0}


def pixels(image):
    return getattr(image, 'get_flattened_data', image.getdata)()


def bbox(image):
    return image.getchannel('A').getbbox()


def changed_mask(a, b):
    # RGBA.getbbox() defaults to alpha-only in recent Pillow. Reduce ALL four
    # difference channels so equal alpha cannot hide changed RGB pixels.
    result = Image.new('L', a.size)
    for channel in ImageChops.difference(a, b).split():
        result = ImageChops.lighter(result, channel)
    return result.point(lambda v: 255 if v else 0)


def count(mask):
    return mask.histogram()[255]


def inspect(args):
    image = rgba(args.image)
    spec = read_json(args.spec) if args.spec else {}
    frames = layout(image.size, spec)
    hidden = sum(p[3] == 0 and any(p[:3]) for p in pixels(image))
    data = bytearray(image.tobytes())
    for i in range(0, len(data), 4):
        if data[i+3] == 0:
            data[i:i+3] = b'\0\0\0'
    clean = Image.frombytes('RGBA', image.size, bytes(data))
    report = {'image': str(args.image.resolve()), 'sha256': digest(args.image), 'size': image.size, 'alpha_extrema': image.getchannel('A').getextrema(), 'alpha_values': len(set(pixels(image.getchannel('A')))), 'hidden_rgb_pixels': hidden, 'visible_colors': len(colors(image)), 'frames': [], 'protected_files': [{'path': str(p.resolve()), 'sha256': digest(p)} for p in args.protect]}
    for key, rect in frames.items():
        tile = image.crop(rect)
        report['frames'].append({'id': key, 'rect': [rect[0], rect[1], rect[2]-rect[0], rect[3]-rect[1]], 'occupied': bool(bbox(tile)), 'visible_bbox': bbox(tile)})
    args.out.mkdir(parents=True, exist_ok=True)
    if any((args.out/name).resolve() == args.image.resolve() for name in ('alpha-clean.png', 'dark.png', 'light.png', 'inspection.json')):
        raise ValueError('Inspection output would overwrite the input')
    for name, im in [('alpha-clean.png', clean)]:
        dest = args.out/name
        if dest.resolve() == args.image.resolve():
            raise ValueError('Inspection output would overwrite the input')
        im.save(output(dest, args.overwrite))
    for name, background in [('dark.png', (45, 45, 45, 255)), ('light.png', (225, 225, 225, 255))]:
        canvas = Image.new('RGBA', image.size, background)
        canvas.alpha_composite(clean)
        canvas.convert('RGB').resize((image.width*args.scale, image.height*args.scale), Image.Resampling.NEAREST).save(output(args.out/name, args.overwrite))
    write_json(args.out/'inspection.json', report, args.overwrite)
    print(json.dumps(report, ensure_ascii=False))


def verify(args):
    spec = read_json(args.spec)
    a, b = rgba(args.before), rgba(args.after)
    errors = []
    report = {'success': False, 'before_sha256': digest(args.before), 'after_sha256': digest(args.after), 'before_size': a.size, 'after_size': b.size, 'errors': errors}
    if a.size != b.size:
        errors.append('Canvas dimensions changed')
    else:
        frames = layout(a.size, spec)
        allowed_ids = {str(v) for v in spec.get('allowed_frames', frames.keys())}
        if not allowed_ids <= frames.keys():
            raise ValueError('Unknown id in allowed_frames')
        mask = changed_mask(a, b)
        allowed = Image.new('L', a.size)
        if 'allowed_regions' in spec:
            for region in spec['allowed_regions']:
                key = str(region['frame'])
                if key not in allowed_ids:
                    raise ValueError('allowed_regions contains a frozen frame')
                frame = frames[key]
                x0, y0, x1, y1 = box(region['rect'], (frame[2]-frame[0], frame[3]-frame[1]))
                allowed.paste(255, (frame[0]+x0, frame[1]+y0, frame[0]+x1, frame[1]+y1))
        else:
            for key in allowed_ids:
                allowed.paste(255, frames[key])
        forbidden = ImageChops.subtract(mask, allowed)
        if count(forbidden):
            errors.append('Pixels changed outside authorized frames/regions')
        report.update(changed_pixels=count(mask), outside_allowed_pixels=count(forbidden), changed_frames=[], blank_frames=[])
        preserve_boxes = spec.get('preserve_bboxes', [])
        bbox_ids = {str(v) for v in preserve_boxes} if isinstance(preserve_boxes, list) else set()
        for key, rect in frames.items():
            old_box, new_box = bbox(a.crop(rect)), bbox(b.crop(rect))
            if count(mask.crop(rect)):
                report['changed_frames'].append(key)
            if not old_box:
                report['blank_frames'].append(key)
            if spec.get('preserve_occupancy', True) and bool(old_box) != bool(new_box):
                errors.append(f'Frame {key}: occupied/empty slot changed')
            if (preserve_boxes is True or key in bbox_ids) and old_box != new_box:
                errors.append(f'Frame {key}: visible footprint changed')
        alphas = set(pixels(b.getchannel('A')))
        if spec.get('binary_alpha') and not alphas <= {0, 255}:
            errors.append('Alpha is not binary')
        hidden = sum(p[3] == 0 and any(p[:3]) for p in pixels(b))
        if spec.get('clean_transparent_rgb') and hidden:
            errors.append('Hidden RGB remains under fully transparent pixels')
        palette = colors(b)
        report.update(visible_colors=len(palette), hidden_rgb_pixels=hidden)
        if spec.get('max_colors') is not None and len(palette) > spec['max_colors']:
            errors.append('Color budget exceeded')
        if spec.get('palette_subset') and not palette <= colors(a):
            errors.append('Local repair introduced colors outside the source palette')
    if spec.get('before_sha256') and report['before_sha256'] != spec['before_sha256']:
        errors.append('Source hash differs from the recorded baseline')
    report['protected_files'] = []
    for record in spec.get('protected_files', []):
        path = Path(record['path'])
        if not path.is_absolute():
            path = args.spec.resolve().parent/path
        if not path.is_file() or digest(path) != record['sha256']:
            errors.append(f'Protected file changed or missing: {path}')
        report['protected_files'].append({'path': str(path.resolve()), 'sha256': record['sha256']})
    report['success'] = not errors
    write_json(args.out, report, args.overwrite)
    print(json.dumps(report, ensure_ascii=False))
    if errors:
        raise SystemExit(1)


def preview(args):
    spec = read_json(args.spec)
    a, b = rgba(args.before), rgba(args.after)
    if a.size != b.size:
        raise ValueError('Preview canvases differ')
    frames = layout(a.size, spec)
    timeline = spec['timeline']
    ids = [str(v) for v in timeline['frames']]
    times = timeline['durations_ms']
    if not ids or len(ids) != len(times) or any(v <= 0 for v in times):
        raise ValueError('Timeline needs matching non-empty ids and positive durations')
    width = max(frames[key][2]-frames[key][0] for key in ids)
    height = max(frames[key][3]-frames[key][1] for key in ids)
    bg = (75, 75, 75, 255)
    pool = Image.new('RGBA', (a.width+b.width+2, max(a.height, b.height)+1), bg)
    pool.alpha_composite(a); pool.alpha_composite(b, (a.width, 0))
    pool.putpixel((pool.width-1, 0), (255, 255, 255, 255))
    palette = pool.convert('RGB').quantize(colors=256, dither=Image.Dither.NONE)
    panels, durations = [], []
    total = 0
    for key, duration in zip(ids, times):
        next_total = total+duration
        rounded = round(next_total/10)*10-round(total/10)*10
        if rounded < 10:
            raise ValueError('Timeline contains a frame too short for GIF; use another preview format or explicitly resample the timeline')
        total = next_total; durations.append(rounded)
        panel = Image.new('RGBA', ((width*2+2)*args.scale, height*args.scale+20), bg)
        for j, image in enumerate([a, b]):
            tile = image.crop(frames[key])
            panel.alpha_composite(tile.resize((tile.width*args.scale, tile.height*args.scale), Image.Resampling.NEAREST), (j*(width+2)*args.scale, 20))
        draw = ImageDraw.Draw(panel)
        draw.text((3, 3), 'Before', fill='white')
        draw.text(((width+2)*args.scale+3, 3), 'After', fill='white')
        panels.append(panel.convert('RGB'))
    args.out.mkdir(parents=True, exist_ok=True)
    first = output(args.out/'comparison.png', args.overwrite)
    panels[0].save(first)
    for suffix, factor in [('', 1), ('-slow', args.slow)]:
        target = output(args.out/f'comparison{suffix}.gif', args.overwrite)
        gif_frames = [p.quantize(palette=palette, dither=Image.Dither.NONE) for p in panels]
        gif_frames[0].save(target, save_all=True, append_images=gif_frames[1:], duration=[v*factor for v in durations], loop=0, disposal=2, optimize=False)
        with Image.open(target) as check:
            decoded = 0
            for i in range(check.n_frames):
                check.seek(i); check.load(); decoded += check.info['duration']
            if decoded != sum(durations)*factor:
                raise ValueError('Decoded GIF duration differs')
    report = {'source_frames': ids, 'source_durations_ms': times, 'gif_durations_ms': durations, 'total_duration_ms': sum(durations), 'slow_factor': args.slow, 'transparent_pngs_modified': False, 'engine_transform_curves_simulated': False}
    write_json(args.out/'preview.json', report, args.overwrite)
    print(json.dumps(report))


def onion(args):
    spec = read_json(args.spec)
    image = rgba(args.image)
    frames = layout(image.size, spec)
    timeline = spec['timeline']
    sequence = [str(frame_id) for frame_id in timeline['frames']]
    loop = timeline.get('loop', False)
    if len(sequence) < 2 or any(key not in frames for key in sequence):
        raise ValueError('Onion skin needs at least two valid timeline entries')
    if type(loop) is not bool:
        raise ValueError('Timeline loop must be a boolean')

    cells = [image.crop(frames[key]) for key in sequence]
    width, height = cells[0].size
    if any(cell.size != (width, height) for cell in cells):
        raise ValueError('Onion skin needs shared cell dimensions and anchor')
    scale = args.scale
    panel_width = max(120, width * scale)
    row_height = height * scale + 24
    bg = (75, 75, 75, 255)
    sheet = Image.new('RGBA', (3 * panel_width + 16, row_height * len(cells) + 24), bg)
    draw = ImageDraw.Draw(sheet)
    draw.text((4, 5), 'Current', fill='white')
    draw.text((panel_width + 8, 5), 'Previous in red', fill='#ff9a9a')
    draw.text((2 * panel_width + 12, 5), 'Next in blue', fill='#9abbff')

    for index, current in enumerate(cells):
        previous = index - 1 if index > 0 or loop else None
        following = (index + 1) % len(cells) if index + 1 < len(cells) or loop else None
        row = 24 + index * row_height
        draw.text((4, row + 3), f'{index + 1}: slot {sequence[index]}', fill='white')
        neighbors = ((previous, '#ff4444', .30), (following, '#4488ff', .20))
        for column, (neighbor, color, opacity) in enumerate(neighbors, start=1):
            if neighbor is None:
                draw.text((column * panel_width + 4, row + 3), '-', fill='white')
                continue
            draw.text((column * panel_width + 4, row + 3), f'slot {sequence[neighbor]}', fill='white')
            ghost = Image.new('RGBA', current.size, color)
            ghost.putalpha(cells[neighbor].getchannel('A').point(lambda value: round(value * opacity)))
            ghost.alpha_composite(current)
            sheet.alpha_composite(ghost.resize((width * scale, height * scale), Image.Resampling.NEAREST),
                                  (column * panel_width + 4, row + 20))
        sheet.alpha_composite(current.resize((width * scale, height * scale), Image.Resampling.NEAREST),
                              (4, row + 20))

    sheet.convert('RGB').save(output(args.out, args.overwrite))


def install(args):
    report = read_json(args.report)
    if args.target.suffix.lower() != '.png' or args.candidate.suffix.lower() != '.png':
        raise ValueError('Installer only accepts PNG targets; never .meta or engine resources')
    if args.candidate.resolve() == args.target.resolve():
        raise ValueError('Candidate and target must be distinct')
    data = args.candidate.read_bytes()
    if not report.get('success') or hashlib.sha256(data).hexdigest() != report.get('after_sha256'):
        raise ValueError('Candidate does not match a successful verification report')
    if args.expected_sha != report.get('before_sha256') or digest(args.target) != args.expected_sha:
        raise ValueError('Target changed since verification; installation refused')
    for item in report.get('protected_files', []):
        if Path(item['path']).resolve() == args.target.resolve():
            raise ValueError('Installation target is also listed as a frozen protected file')
        if not Path(item['path']).is_file() or digest(item['path']) != item['sha256']:
            raise ValueError(f'Protected file changed since verification: {item["path"]}')
    fd, temporary = tempfile.mkstemp(prefix='.reskin-', suffix='.tmp', dir=args.target.parent)
    temp = Path(temporary)
    try:
        with os.fdopen(fd, 'wb') as handle:
            handle.write(data)
        shutil.copymode(args.target, temp)
        if digest(args.target) != args.expected_sha:
            raise ValueError('Concurrent target update detected; installation refused')
        os.replace(temp, args.target)
    finally:
        if temp.exists():
            temp.unlink()
    if digest(args.target) != report['after_sha256']:
        raise ValueError('Post-install readback failed')
    for item in report.get('protected_files', []):
        if digest(item['path']) != item['sha256']:
            raise ValueError(f'Protected file changed during installation: {item["path"]}')
    print(json.dumps({'installed': str(args.target.resolve()), 'sha256': digest(args.target), 'metadata_written': False}))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    sub = parser.add_subparsers(dest='command', required=True)
    p = sub.add_parser('inspect'); p.add_argument('--image', type=Path, required=True); p.add_argument('--spec', type=Path); p.add_argument('--out', type=Path, required=True); p.add_argument('--protect', type=Path, nargs='*', default=[]); p.add_argument('--scale', type=int, default=2); p.add_argument('--overwrite', action='store_true'); p.set_defaults(func=inspect)
    for name, func in [('verify', verify), ('preview', preview)]:
        p = sub.add_parser(name); p.add_argument('--before', type=Path, required=True); p.add_argument('--after', type=Path, required=True); p.add_argument('--spec', type=Path, required=True); p.add_argument('--out', type=Path, required=True); p.add_argument('--overwrite', action='store_true'); p.set_defaults(func=func)
        if name == 'preview':
            p.add_argument('--scale', type=int, default=4); p.add_argument('--slow', type=int, default=3)
    p = sub.add_parser('onion', help='Compare timeline neighbors at a shared origin')
    p.add_argument('--image', type=Path, required=True)
    p.add_argument('--spec', type=Path, required=True)
    p.add_argument('--out', type=Path, required=True, help='Path to the comparison PNG')
    p.add_argument('--scale', type=int, default=4)
    p.add_argument('--overwrite', action='store_true')
    p.set_defaults(func=onion)
    p = sub.add_parser('install'); p.add_argument('--candidate', type=Path, required=True); p.add_argument('--target', type=Path, required=True); p.add_argument('--expected-sha', required=True); p.add_argument('--report', type=Path, required=True); p.set_defaults(func=install)
    args = parser.parse_args()
    if hasattr(args, 'scale') and not 1 <= args.scale <= 32:
        parser.error('--scale must be between 1 and 32')
    if hasattr(args, 'slow') and not 1 <= args.slow <= 20:
        parser.error('--slow must be between 1 and 20')
    inputs = [getattr(args, name).resolve() for name in ('image', 'before', 'after', 'spec') if getattr(args, name, None)]
    if hasattr(args, 'out'):
        outputs = [args.out.resolve()] if args.command in ('verify', 'onion') else [(args.out/name).resolve() for name in (('alpha-clean.png', 'dark.png', 'light.png', 'inspection.json') if args.command == 'inspect' else ('comparison.png', 'comparison.gif', 'comparison-slow.gif', 'preview.json'))]
        if any(p in inputs for p in outputs):
            parser.error('An output would overwrite an input file')
    args.func(args)


if __name__ == '__main__':
    sys.stdout.reconfigure(encoding='utf-8')
    sys.stderr.reconfigure(encoding='utf-8')
    main()

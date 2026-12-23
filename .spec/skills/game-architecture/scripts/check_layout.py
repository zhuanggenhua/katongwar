#!/usr/bin/env python3
"""Check axis-aligned plan rectangles and conservative grid reachability."""
import argparse
from collections import deque
import json
import math
import sys


def rect(value, label):
    if not isinstance(value, list) or len(value) != 4 or any(isinstance(x, bool) or not isinstance(x, (int, float)) or not math.isfinite(x) for x in value):
        raise ValueError(label + ': expected four finite numbers')
    x0, y0, x1, y1 = value
    if x0 >= x1 or y0 >= y1:
        raise ValueError(label + ': rectangle must have positive area')
    return value


def overlap(a, b):
    return a[0] < b[2] and b[0] < a[2] and a[1] < b[3] and b[1] < a[3]


def inside(a, b):
    return a[0] >= b[0] and a[1] >= b[1] and a[2] <= b[2] and a[3] <= b[3]


# Optional section data lives in the plan's XZ frame. No elevation is inferred
# for a 2D obstacle: a stair undercroft, for example, may be clear at eye level.
EPS = 1e-7


def number(v, label):
    if isinstance(v, bool) or not isinstance(v, (int, float)) or not math.isfinite(v):
        raise ValueError(label + ': expected a finite number')
    return v


def pair(values, label):
    if not isinstance(values, list) or len(values) != 2:
        raise ValueError(label + ': expected two elevations')
    return [number(v, label) for v in values]


def lane_width(lo, hi, spans):
    """Largest continuous straight lane, allowing an off-centre crossing."""
    cursor, widest = lo, 0.0
    for left, right in sorted(spans):
        widest = max(widest, left - cursor)
        cursor = max(cursor, right)
    return max(widest, hi - cursor)


def check_section(section, width, objects, clear, errors):
    fields = {'agent_height', 'max_step', 'solids', 'protected', 'portals'}
    if not isinstance(section, dict) or set(section) - fields:
        raise ValueError('invalid section or unknown section fields')
    height = number(section['agent_height'], 'agent_height')
    max_step = number(section['max_step'], 'max_step')
    if height <= 0 or max_step < 0:
        raise ValueError('agent_height must be positive and max_step nonnegative')

    seen = set()

    def entries(key):
        rows = section.get(key, [])
        if not isinstance(rows, list):
            raise ValueError(key + ': expected an array')
        for item in rows:
            if not isinstance(item, dict):
                raise ValueError(key + ': expected an object')
            name = item['id']
            if not isinstance(name, str) or not name.strip() or name in seen:
                raise ValueError('section IDs must be unique nonempty strings')
            seen.add(name)
            yield name, item

    def volumes(key, footprints):
        lookup = dict(footprints)
        for name, item in entries(key):
            floor_box = rect(item.get('rect', lookup.get(name)), name)
            if name in lookup and floor_box != lookup[name]:
                raise ValueError(name + ': section conflicts with plan footprint')
            y = pair(item['y'], name)
            if y[0] >= y[1]:
                raise ValueError(name + ': volume must have positive height')
            yield {'id': name, 'rect': floor_box, 'y': y}

    solids = list(volumes('solids', objects))
    protected = list(volumes('protected', clear))
    if protected and not solids:
        raise ValueError('protected volumes require explicitly measured solids')
    for zone in protected:
        for solid in solids:
            if (overlap(zone['rect'], solid['rect'])
                    and min(zone['y'][1], solid['y'][1]) - max(zone['y'][0], solid['y'][0]) > EPS):
                errors.append(f"{solid['id']} intrudes on protected volume {zone['id']}")

    portals = []
    for name, item in entries('portals'):
        axis = item['axis']
        if axis not in ('x', 'z'):
            raise ValueError(name + ': expected x or z travel axis')
        box = rect(item['rect'], name)
        floors = pair(item['floors'], name)
        top = number(item['top'], name)
        if top <= max(floors):
            raise ValueError(name + ': top must be above both floors')
        rise, headroom = abs(floors[1] - floors[0]), top - max(floors)
        along = 0 if axis == 'x' else 1
        across = 1 - along
        sweep = box[:]
        sweep[along] -= width / 2
        sweep[along+2] += width / 2
        blocks = []
        for s in solids:
            if (overlap(s['rect'], sweep) and s['y'][1] > min(floors) + EPS
                    and s['y'][0] < max(floors) + height - EPS):
                blocks.append(s)
        opening = lane_width(box[across], box[across+2],
                             [(s['rect'][across], s['rect'][across+2]) for s in blocks])
        issues = []
        if rise > max_step + EPS:
            issues.append(f'step {rise:g} > {max_step:g}')
        if headroom + EPS < height:
            issues.append(f'headroom {headroom:g} < {height:g}')
        if opening + EPS < width:
            issues.append(f'clear width {opening:g} < {width:g}')
        if issues:
            errors.append(name + ': ' + ', '.join(issues))
        portals.append({'id': name, 'axis': axis, 'rect': box, 'floors': floors,
                        'y': [max(floors), top], 'step': rise, 'headroom': headroom,
                        'clear_width': opening, 'obstructions': [b['id'] for b in blocks],
                        'ok': not issues})
    if not protected and not portals:
        raise ValueError('section requires protected volumes or portals')
    return {'solids': solids, 'protected': protected, 'portals': portals}


def check(plan):
    if not isinstance(plan, dict):
        raise ValueError('expected a plan object')
    bounds = rect(plan['bounds'], 'bounds')
    cell = float(plan['cell_size'])
    width = float(plan['agent_width'])
    if not math.isfinite(cell) or not math.isfinite(width) or cell <= 0 or width <= 0:
        raise ValueError('cell_size and agent_width must be finite and positive')
    objects = [(str(o['id']), rect(o['rect'], 'object')) for o in plan.get('obstacles', [])]
    clear = [(str(o['id']), rect(o['rect'], 'clearance')) for o in plan.get('clearances', [])]
    ids = [a for a, _ in objects + clear]
    if len(ids) != len(set(ids)): raise ValueError('IDs must be unique')
    errors = []
    for name, box in objects + clear:
        if not inside(box, bounds): errors.append(f'{name}: outside bounds')
    for i, (name, box) in enumerate(objects):
        for other, b in objects[i+1:]:
            if overlap(box, b): errors.append(f'{name} intersects {other}')
        for other, b in clear:
            if overlap(box, b): errors.append(f'{name} intrudes on clearance {other}')
    gates = []
    for passage in plan.get('passages', []):
        name = str(passage['id'])
        measured, required = float(passage['net_width']), float(passage['required_width'])
        if not all(math.isfinite(x) and x > 0 for x in (measured, required)):
            raise ValueError('passage widths must be finite and positive')
        ok = measured >= required
        gates.append({'id':name, 'net_width':measured, 'required_width':required, 'ok':ok})
        if not ok: errors.append(f'{name}: net width {measured} < {required}')
    nx = math.floor((bounds[2]-bounds[0])/cell)
    ny = math.floor((bounds[3]-bounds[1])/cell)
    if not nx or not ny or nx*ny > 1000000: raise ValueError('grid must contain 1 to 1000000 cells')
    # A square enclosing the agent and the entire candidate cell: conservative, four-neighbour movement.
    radius = width/2
    free = set()
    for i in range(nx):
        for j in range(ny):
            x = bounds[0] + i*cell; y = bounds[1] + j*cell
            swept = [x-radius, y-radius, x+cell+radius, y+cell+radius]
            if inside(swept, bounds) and not any(overlap(swept, box) for _, box in objects): free.add((i,j))
    routes = []
    for route in plan.get('routes', []):
        name = str(route['id'])
        def index(point):
            if not isinstance(point, list) or len(point) != 2 or not all(isinstance(v, (int,float)) and not isinstance(v,bool) and math.isfinite(v) for v in point): raise ValueError('route endpoint must be two finite numbers')
            return (math.floor((point[0]-bounds[0])/cell), math.floor((point[1]-bounds[1])/cell))
        start, end = index(route['start']), index(route['end'])
        seen = set()
        if start in free:
            seen.add(start); todo = deque([start])
            while todo:
                i,j = todo.popleft()
                for n in ((i+1,j),(i-1,j),(i,j+1),(i,j-1)):
                    if n in free and n not in seen: seen.add(n); todo.append(n)
        ok = end in seen
        routes.append({'id':name, 'reachable':ok, 'start_cell_free':start in free, 'end_cell_free':end in free})
        if not ok: errors.append(f'{name}: no conservative grid route')
    extra = {}
    if 'section' in plan:
        number(plan['agent_width'], 'agent_width')
        extra['section'] = check_section(plan['section'], width, objects, clear, errors)
    return {'ok':not errors, 'errors':errors, 'passages':gates, 'routes':routes, 'grid':{'columns':nx,'rows':ny,'cell_size':cell,'agent_width':width}, **extra}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('plan')
    args = parser.parse_args()
    try:
        with open(args.plan, encoding='utf-8') as f: result = check(json.load(f))
    except (OSError, ValueError, KeyError, TypeError, OverflowError) as exc:
        print(json.dumps({'ok':False,'input_error':str(exc)}, ensure_ascii=False, indent=2)); return 2
    print(json.dumps(result, ensure_ascii=False, indent=2))
    return 0 if result['ok'] else 1

if __name__ == '__main__': sys.exit(main())

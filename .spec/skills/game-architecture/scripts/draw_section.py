#!/usr/bin/env python3
"""Draw a registered XZ plan and one Y section from a validated layout."""
import argparse
from html import escape
import json
import math
from pathlib import Path
import sys

from check_layout import check


def diagram(plan, report, axis, at):
    if 'section' not in report or not math.isfinite(at):
        raise ValueError('expected section data and a finite cutting coordinate')
    cut = 'xz'.index(axis)
    along = 1 - cut
    direction = 'XZ'[along]
    section = report['section']
    volumes = section['solids'] + section['protected'] + section['portals']
    footprints = [plan['bounds']] + [v['rect'] for v in volumes]
    left = min(r[along] for r in footprints)
    right = max(r[along + 2] for r in footprints)
    front = min(r[cut] for r in footprints)
    back = max(r[cut + 2] for r in footprints)
    if not front <= at <= back:
        raise ValueError('cut is outside the layout')
    # A cut on a shared face belongs to the volume on the positive side.
    def sliced(v):
        a, b = v['rect'][cut], v['rect'][cut + 2]
        return a <= at < b or a < at == b == back

    crossing = [v for v in volumes if sliced(v)]
    if not crossing:
        raise ValueError('cut misses all declared section volumes')
    ymin = min(min(v.get('floors', v['y'])) for v in crossing)
    ymax = max(v['y'][1] for v in crossing)
    scale = min(700 / (right - left), 850 / (back - front + ymax - ymin))
    px, pz = 105, 140
    plan_end = pz + scale * (back - front)
    section_top = plan_end + 128
    section_end = section_top + scale * (ymax - ymin)
    edge = px + scale * (right - left)
    height = max(section_end + 85, 195 + 31*len(crossing))
    data = [f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1240 {height:.1f}" '
            f'width="1240" height="{height:.1f}" font-family="Microsoft YaHei, sans-serif">',
            '<rect width="100%" height="100%" fill="#f8f7f2"/>']

    def label(x, y, text, size=15, color='#25414c', anchor='start'):
        data.append(f'<text x="{x:.2f}" y="{y:.2f}" font-size="{size}" fill="{color}" '
                    f'text-anchor="{anchor}">{escape(text)}</text>')

    def box(x0, y0, x1, y1, fill, stroke, name):
        data.append(f'<rect x="{x0:.2f}" y="{y0:.2f}" width="{x1-x0:.2f}" height="{y1-y0:.2f}" '
                    f'fill="{fill}" stroke="{stroke}" fill-opacity=".68"><title>{escape(name)}</title></rect>')
        ty = (y0+y1)/2
        if abs(ty - z(at)) < 10:
            ty += 13
        if len(name) * 12 + 10 < x1-x0 and y0+9 < ty < y1-9:
            label((x0+x1)/2, ty + 4, name, 12, anchor='middle')

    def x(u):
        return px + (u - left) * scale

    def z(u):
        return pz + (u - front) * scale

    def y(h):
        return section_top + (ymax - h) * scale

    label(px, 40, '建筑净空核对图', 25)
    status = '检查通过' if report['ok'] else f"发现 {len(report['errors'])} 项问题，详见检查报告"
    label(1160, 40, status, 17, '#11775e' if report['ok'] else '#b84026', 'end')
    label(px, 72, '灰色 · 占地或实体　　 绿色 · 保护区　　 金色 · 门洞　　 红色虚线 · 剖切位置')
    label(px, 114, f'平面　{direction} →　{axis.upper()} ↓', 19)
    label(px - 12, pz + 6, f'{front:g}', anchor='end')
    label(px - 12, plan_end, f'{back:g}', anchor='end')
    label(px, plan_end + 94, f'剖面　{axis.upper()} = {at:g}　　 {direction} →　Y ↑', 19)
    label(px - 12, section_top + 6, f'{ymax:g}', anchor='end')
    label(px - 12, section_end, f'{ymin:g}', anchor='end')
    for top, bottom in [(pz, plan_end), (section_top, section_end)]:
        data.append(f'<rect x="{px}" y="{top}" width="{edge-px}" height="{bottom-top}" '
                    'fill="#fff" stroke="#aac0c5"/>')
        for i in range(6):
            u = left + (right - left) * i / 5
            label(x(u), bottom + 24, f'{u:.4g}', 13, anchor='middle')
            data.append(f'<path d="M{x(u)} {top} V{bottom}" stroke="#e4e8e8"/>')

    colors = {'solid': ('#98a9b7', '#576c7e'), 'zone': ('#9ae0be', '#197655'),
              'door': ('#ffda87', '#b4821c')}
    for key, rows in [('zone', plan.get('clearances', [])), ('door', section['portals']),
                      ('solid', plan.get('obstacles', []))]:
        for v in rows:
            r = v['rect']
            box(x(r[along]), z(r[cut]), x(r[along+2]), z(r[cut+2]), *colors[key], str(v['id']))
    data.append(f'<path d="M{px-8} {z(at)} H{edge+8}" stroke="#c3432f" '
                'stroke-width="2.5" stroke-dasharray="10 6"/>')
    for key, rows in [('zone', section['protected']), ('door', section['portals']),
                      ('solid', section['solids'])]:
        for v in rows:
            if sliced(v):
                r, h = v['rect'], v['y']
                box(x(r[along]), y(h[1]), x(r[along+2]), y(h[0]), *colors[key], v['id'])
    label(860, 114, '切面相交项', 19)
    label(860, 147, '编号')
    label(1084, 147, '底标高', anchor='end')
    label(1180, 147, '顶标高', anchor='end')
    for i, v in enumerate(sorted(crossing, key=lambda item: item['rect'][along])):
        row = 178 + 31*i
        name = v['id']
        if len(name) > 13:
            name = name[:8] + '…' + name[-4:]
        kind = 'door' if 'axis' in v else 'zone' if v in section['protected'] else 'solid'
        label(860, row, name, 12, colors[kind][1])
        label(1084, row, f"{v['y'][0]:.5g}", 14, anchor='end')
        label(1180, row, f"{v['y'][1]:.5g}", 14, anchor='end')
    label(px, section_end + 60, '同一比例尺。平面取占地与留空区，剖面仅绘出明确声明标高的体积。悬停可查构件编号。', 14)
    return '\n'.join(data + ['</svg>'])


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('plan', type=Path)
    parser.add_argument('output', type=Path)
    parser.add_argument('--axis', choices=('x', 'z'), required=True)
    parser.add_argument('--at', type=float, required=True)
    args = parser.parse_args()
    try:
        plan = json.loads(args.plan.read_text(encoding='utf-8'))
        report = check(plan)
        svg = diagram(plan, report, args.axis, args.at)
        with args.output.open('x', encoding='utf-8') as output:
            output.write(svg)
    except (ValueError, TypeError, KeyError, OverflowError, OSError) as exc:
        print(str(exc), file=sys.stderr)
        return 2
    return 0 if report['ok'] else 1


if __name__ == '__main__':
    sys.exit(main())

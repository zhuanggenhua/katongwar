"""连续长阵的实测指标。输入 field_line_tests.gd 的普通 5 Hz trace.csv，不使用军令或预设交锋线。"""
import argparse
import json
from pathlib import Path

import numpy as np
from scipy.spatial import cKDTree
from scipy.sparse.csgraph import connected_components

import measure_field_pockets as pockets


def formation(frames):
    initial = frames[0]
    if len(initial.ids) != 720:
        raise ValueError("仅接受双方各 360 人的连续长阵")
    for side in (0, 1):
        own = initial.p[initial.team == side]
        if len(own) != 360:
            raise ValueError("布阵人数不符")
        for group, count, rows in [(side, 60, 4), (side+2, 40, 3)]:
            x = own[:, 0] * (1 - 2 * side)
            block = own[x > x.max() - 5] if rows == 4 else own[x <= x.max() - 5]
            z = block[:, 1]
            for row in np.sort(z).reshape(count, rows):
                if np.ptp(row) > .5:
                    raise ValueError("初始阵内有缺排")
            if np.diff(np.sort(z)).max() > 1.2:
                raise ValueError("初始阵内有缺口")


def spanning(own, active):
    # 联系距离取三肩，后排也能把两处交战连起来。只统计正在交锋的脚点归属。
    tree = cKDTree(own)
    graph = tree.sparse_distance_matrix(tree, 3., output_type="coo_matrix")
    labels = connected_components(graph, directed=False)[1]
    sizes = np.bincount(labels[active])
    return int(sizes.max()), int(sizes.sum())


def through(frame, previous, side, own, guards):
    sign = 1 - 2 * side
    for company in np.unique(frame.company[own]):
        group = own[frame.company[own] == company]
        if len(group) < 6:
            continue
        points = frame.p[group]
        center = np.median(points, axis=0)
        delta = guards - center
        u = -delta[:, 0] * sign
        between = (u >= 1.) & (u <= 8.)
        wings = []
        for flank in (-1, 1):
            z = delta[:, 1] * flank
            near = u[between & (z >= 1.) & (z <= 9.)]
            if len(near) < 2:
                break
            wings.extend(np.partition(near, 1)[:2])
        if len(wings) != 4:
            continue
        # 同批人在四秒前位于两肩前，当前已越过两侧各至少两个交战脚点。
        ids = frame.ids[group]
        before = np.array([previous[i] for i in ids])
        depth = sign * center[0]
        chosen = ((points[:, 0] * sign > depth - min(wings))
                  & (before[:, 0] * sign < depth - max(wings) - .5)
                  & ((points[:, 0] - before[:, 0]) * sign >= 2.)
                  & (np.linalg.norm(points - center, axis=1) <= 3.5))
        if chosen.sum() >= 6:
            yield int(company), set(ids[chosen].tolist()), center


def measure(frames):
    formation(frames)
    contact = [0, 0]
    detached = [0, 0]
    tracks = {}
    events = []
    for i, f in enumerate(frames):
        if i < 4 * pockets.HZ:
            continue
        prev = frames[i - 4 * pockets.HZ]
        past = dict(zip(prev.ids, prev.p))
        idx = [np.flatnonzero(f.team == k) for k in range(2)]
        trees = [cKDTree(f.p[j]) for j in idx]
        active = [trees[1-k].query(f.p[idx[k]])[0] <= 1.5 for k in range(2)]
        for side in (0, 1):
            if 30 <= f.t <= 70 and active[side].sum() >= 6:
                core, total = spanning(f.p[idx[side]], active[side])
                contact[side] += total
                detached[side] += total - core
            guards = f.p[idx[1-side][active[1-side]]]
            if len(guards) < 4:
                continue
            for company, ids, pos in through(f, past, side, idx[side], guards):
                key = side, company
                trail = tracks.setdefault(key, [])
                if trail and trail[-1][0] != i - 1:
                    trail.clear()
                trail.append((i, ids))
                if len(trail) >= pockets.HZ + 1:
                    core = set.intersection(*(q[1] for q in trail[-pockets.HZ-1:]))
                    if len(core) >= 6 and not any(e["company"] == company for e in events):
                        events.append(dict(side=side, company=company, time=f.t,
                                           center_p=pos.tolist(), ids=sorted(core)))
    return dict(contact=contact, detached=detached, crossings=events)


if __name__ == "__main__":
    args = argparse.ArgumentParser(description=__doc__)
    args.add_argument("trace", type=Path)
    print(json.dumps(measure(pockets.read(args.parse_args().trace)[0]), indent=2))

"""实测整支分队是否被截断。python -B tests/measure_field_pockets.py trace.csv

依赖 NumPy / SciPy。按 5 Hz 或 --hz 60 实际脚点计算，不读取任务与目标。将敌方占位圆的
半径扩大到移动者和守军各自半径之和，按脚距回归下界 0.975P 保守检测。
Delaunay 相邻脚点间隙不足时，连线整段都不可通行。宽边连通的三角形从无穷远
洪泛，剩余的各个封闭分量分别计数。忽略地形、友军及地图边界。只证明各采样时刻
的静态封闭，不能证明两次采样之间也封闭、不能通过击杀守军再次打开出口。

至少 6 名相同原编制士兵被困 1 秒才算持续包围。另列 8 人口径、突破回溯及援军。
windows 是可能重叠的观察窗口，不能累加当次数。all_survivors 允许持续期间有阵亡，
但每次采样都必须有该分队所有生还者在同一个环内。all_alive 还要求全程无阵亡。
回溯要求同一批人的队心在闭合前 12 秒内从敌方两肩前推进到后方至少 1 个身位，
且跨越前后有未封闭的采样。后援须是位于环外、在后缘更靠后且横向邻近的同一活兵。
"""
import argparse
import json
from dataclasses import dataclass
from pathlib import Path

import numpy as np
from scipy.sparse import csr_matrix
from scipy.sparse.csgraph import connected_components
from scipy.spatial import Delaunay, QhullError

CLEAR = .975
MIN_SIZE = 6
HZ = 5


@dataclass
class Ring:
    ids: set
    boundary: list
    rear: set
    center: list


def regions(guards, attackers):
    """返回每名进攻者所在分量，0 代表外界，以及实际封闭边界的守军下标。"""
    outside = np.zeros(len(attackers), dtype=int)
    if len(guards) < 3 or not len(attackers):
        return outside, {}
    if np.any(attackers.min(axis=0) > guards.max(axis=0)) or np.any(
            attackers.max(axis=0) < guards.min(axis=0)):
        return outside, {}
    try:
        mesh = Delaunay(guards)
    except QhullError:
        if np.linalg.matrix_rank(guards - guards[0]) < 2:
            return outside, {}
        raise
    cells = mesh.find_simplex(attackers)
    if np.all(cells < 0):
        return outside, {}
    # 第 j 个邻接项穿过三角形顶点 j 对面的边。-1 即凸包外部。
    index = mesh.simplices
    end = np.roll(index, 1, axis=1)
    start = np.roll(index, -1, axis=1)
    lengths2 = np.sum((guards[start] - guards[end])**2, axis=2)
    i, j = np.where(lengths2 >= (2 * CLEAR)**2)
    side = mesh.neighbors[i, j]
    size = len(index) + 1
    graph = csr_matrix((np.ones(len(i)), (i + 1, side + 1)), shape=(size, size))
    _, labels = connected_components(graph, directed=False)
    # 稀疏图顶点 0 是无穷远点，重映射使其标签始终为 0。
    labels = np.where(labels == labels[0], 0, labels + 1)
    located = labels[cells + 1]
    edges = {}
    for k in set(located) - {0}:
        a, b = np.where((labels[1:, None] == k) & (labels[mesh.neighbors + 1] != k))
        edges[k] = np.unique(np.r_[start[a, b], end[a, b]])
    return located, edges


@dataclass
class Frame:
    t: float
    ids: np.ndarray
    team: np.ndarray
    company: np.ndarray
    p: np.ndarray
    exterior: set

    def measure(self):
        rings = {}
        for team in (0, 1):
            own = np.flatnonzero(self.team == team)
            foe = np.flatnonzero(self.team != team)
            labels, walls = regions(self.p[foe], self.p[own])
            self.exterior.update(self.ids[own[labels == 0]].tolist())
            sign = 1 - 2 * team
            for k, wall in walls.items():
                enclosed = own[labels == k]
                guard = foe[wall]
                back = min(self.p[guard, 0] * sign)
                for company in np.unique(self.company[enclosed]):
                    members = enclosed[self.company[enclosed] == company]
                    center = self.p[members].mean(axis=0)
                    support = own[(labels == 0) & (self.p[own, 0] * sign < back)
                                  & (abs(self.p[own, 1] - center[1]) <= 8)]
                    ring = Ring(set(self.ids[members].tolist()), self.ids[guard].tolist(),
                                set(self.ids[support].tolist()), center.tolist())
                    rings.setdefault((team, int(company)), []).append(ring)
        return rings


def read(path):
    with path.open(encoding="utf-8-sig") as src:
        header = src.readline().strip().split(",")
        names = ["t", "id", "team", "group", "x", "z"]
        names.extend(k for k in ("company", "pitch") if k in header)
        values = np.loadtxt(src, delimiter=",", usecols=[header.index(k) for k in names], ndmin=2)
    if not len(values) or not np.isfinite(values).all():
        raise ValueError("脚点为空或值无效")
    offsets = np.r_[0, np.flatnonzero(np.diff(values[:, 0])) + 1, len(values)]
    if np.any(abs(np.diff(values[offsets[:-1], 0]) - 1 / HZ) > .001):
        raise ValueError(f"要求连续 {HZ} Hz 采样")
    if "pitch" in names:
        pitches = values[:, names.index("pitch")]
        pitch = pitches[0]
        if pitch <= 0 or np.any(pitches != pitch):
            raise ValueError("脚距必须一致且为正数")
    else:
        from measure_field_line import P
        pitch = P
    if "company" not in names:
        # 仅兼容上一版 60x4、40x3 以及可选 18x4 的原始基线。
        sizes = np.repeat(np.arange(40), [20]*24 + [15]*16)
        if offsets[1] == 792:
            sizes = np.r_[sizes, np.repeat([40, 41, 42], 24)]
        if not np.array_equal(values[:offsets[1], 1], np.arange(len(sizes))):
            raise ValueError("新编制需要 company 列")
        companies = sizes[values[:, 1].astype(int)]
    else:
        companies = values[:, names.index("company")].astype(int)
    frames = []
    identity = {}
    for a, b in zip(offsets, offsets[1:]):
        batch = values[a:b]
        ids, teams = batch[:, 1:3].astype(int).T
        units = companies[a:b]
        if len(set(ids)) != len(ids) or not set(teams) <= {0, 1}:
            raise ValueError("重复编号或非法阵营")
        for uid, team, unit in zip(ids, teams, units):
            if identity.setdefault(uid, (team, unit)) != (team, unit):
                raise ValueError("同一士兵更换了阵营或初始编制")
        frames.append(Frame(float(batch[0, 0]), ids, teams, units, batch[:, 4:6] / pitch, set()))
    return frames, float(pitch), "company" in names


def penetration(frames, at, team, core, rear):
    """在未闭口阶段找越过两翼的证据，再回看同一批人的真实推进。"""
    sign = 1 - 2 * team
    trail = []
    for frame in frames[max(0, at - 12*HZ):at]:
        if not core.issubset(frame.exterior):
            trail.clear()
            continue
        center = frame.p[np.isin(frame.ids, list(core))].mean(axis=0)
        x, z = center[0] * sign, center[1]
        trail.append((frame.t, x, z))
        if len(trail) < 2:
            continue
        d = frame.p[frame.team != team] - center
        behind = -d[:, 0] * sign
        shoulders = []
        for flank in (-1, 1):
            dz = d[:, 1] * flank
            near = behind[(dz >= 1) & (dz <= 9) & (behind >= 1) & (behind <= 9)]
            if len(near) >= 2:
                shoulders.append(float(np.partition(near, 1)[1]))
        if len(shoulders) < 2:
            continue
        threshold = x - max(shoulders)
        for t, start, lateral in reversed(trail[:-1]):
            if start <= threshold - .5 and abs(lateral - z) <= 6:
                # 同一后援在突破时就应在队心后方并与突进者同处外界。
                behind_ids = frame.ids[(frame.team == team) & (frame.p[:, 0] * sign < x - 1)]
                reachable = rear.intersection(frame.exterior, behind_ids.tolist())
                return dict(before=t, through=frame.t, advance_p=round(float(x-start), 2),
                            behind_shoulders_p=[round(v, 2) for v in shoulders],
                            exterior_rear=sorted(reachable))
    return None


def follow(measurements, start, key, ring, minimum):
    shared = ring.ids.copy()
    rear = ring.rear.copy()
    rows = []
    for at in range(start, len(measurements)):
        if at != start:
            options = measurements[at].get(key, [])
            if not options:
                break
            ring = max(options, key=lambda r: len(shared & r.ids))
        if len(shared & ring.ids) < minimum:
            break
        shared &= ring.ids
        rear &= ring.rear
        rows.append(ring)
    return rows, shared, rear


def witnesses(frame, ids):
    """分清未被包住的队尾与另一支在外跟进的部队。"""
    groups = {}
    for i in np.flatnonzero(np.isin(frame.ids, ids)):
        groups.setdefault(int(frame.company[i]), []).append(int(frame.ids[i]))
    return groups


def strength(frame, key):
    return int(np.sum((frame.team == key[0]) & (frame.company == key[1])))


def report(frames):
    observations = [f.measure() for f in frames]
    peak = {"count": 0}
    candidates = []
    for i, measured in enumerate(observations):
        for key, rings in measured.items():
            team, company = key
            for ring in rings:
                if len(ring.ids) > peak["count"]:
                    peak = dict(t=frames[i].t, count=len(ring.ids), team=team, company=company,
                                ids=sorted(ring.ids), boundary=ring.boundary, rear=sorted(ring.rear),
                                initial_size=strength(frames[0], key), alive=strength(frames[i], key))
                if len(ring.ids) >= MIN_SIZE:
                    candidates.append((i, key, ring))
    result = {"peak": peak, "sample_hz": HZ}
    for minimum in (MIN_SIZE, 8):
        episodes = []
        best = None
        for start, key, ring in candidates:
            if len(ring.ids) < minimum:
                continue
            track, ids, rear = follow(observations, start, key, ring, minimum)
            end = start + len(track) - 1
            if best is None or len(track) > best["samples"]:
                best = dict(team=key[0], company=key[1], start=frames[start].t, end=frames[end].t,
                            samples=len(track), duration=(end-start)/HZ, ids=sorted(ids))
            if end - start < HZ:
                continue
            if any(e["team"] == key[0] and e["company"] == key[1] and e["end"] >= frames[end].t
                   and len(set(e["ids"]) & ids) >= minimum for e in episodes):
                continue
            passed = penetration(frames, start, key[0], ids, rear)
            alive = strength(frames[start], key)
            sizes = [strength(frames[start+j], key) for j in range(len(track))]
            support = witnesses(frames[start], passed["exterior_rear"]) if passed else {}
            support.pop(key[1], None)  # 同队尾兵不作后援
            episode = dict(team=key[0], company=key[1], start=frames[start].t, end=frames[end].t,
                           duration=(end-start)/HZ, ids=sorted(ids), rear=sorted(rear),
                           initial_size=strength(frames[0], key), alive=alive,
                           fraction_alive=round(len(ids)/alive, 3), all_alive=len(ids) == alive,
                           all_survivors=all(len(r.ids) == n for r, n in zip(track, sizes)),
                           breakthrough=passed, rear_by_company=support, cutoff=bool(support),
                           min_boundary=min(len(r.boundary) for r in track),
                           max_boundary=max(len(r.boundary) for r in track),
                           samples=[dict(t=frames[start+j].t, boundary=r.boundary,
                                         ids=sorted(r.ids), alive=sizes[j],
                                         center_p=[round(v, 3) for v in r.center])
                                    for j, r in enumerate(track)])
            episodes.append(episode)
        result[f"at_least_{minimum}"] = dict(longest=best, windows=episodes)
    return result


def self_test():
    """十二人近圆阵，八人穿行后由后方封口，圈外另一分队一人。"""
    angle = np.arange(12)*np.pi/6
    guards = 3.6 * np.c_[np.cos(angle), np.sin(angle)]
    guests = np.array([(x, y) for x in (-1.65, -.55, .55, 1.65) for y in (-.55, .55)])
    assert np.all(regions(guards, guests)[0] != 0)
    assert not regions(guards[1:], guests)[0].any()  # 缺一个人就能通行
    assert not regions(guards[:2], guests)[0].any()
    assert not regions(np.c_[np.arange(4), np.zeros(4)], guests)[0].any()
    two = regions(np.vstack((guards, guards+10)), np.vstack((guests, guests+10)))[0]
    assert len(set(two)) == 2 and 0 not in two  # 两处同时闭环不能拼人数

    def scenario(count=8, opened=16, same=True, reserve=True, approach=True,
                 friendly=False, split=False, replace=False, mirror=False, tail=False):
        frames = []
        for i in range(22):
            ring = guards.copy()
            ring[6] += np.array([-.68, 1.8])*np.clip((opened-i)/4, 0, 1)
            if split and i == 19:
                ring[6] = [-4.28, 1.8]
            p = guests[:count] + ([min(0, i-12)*.56, 0] if approach else [0, 0])
            if reserve:
                p = np.vstack((p, [-10., 0.]))
            team = np.r_[np.zeros(len(p), int), np.ones(len(ring), int)]
            if friendly:
                team[len(p)+6] = 0
            company = np.r_[np.zeros(len(p), int), np.ones(len(ring), int)]
            if not same:
                company[count//2:count] = 2
            if reserve:
                company[count] = 0 if tail else 3
            ids = np.arange(len(team))
            if replace and i >= 19:
                ids[:4] += 40
            points = np.vstack((p, ring))
            if mirror:
                points[:, 0] *= -1
                team = 1 - team
            frames.append(Frame(i / HZ, ids, team, company, points, set()))
        return report(frames)["at_least_6"]["windows"]

    event, = scenario()
    assert event["cutoff"] and len(event["ids"]) == 8 and event["duration"] == 1
    assert event["rear"] == [8] and event["min_boundary"] == 12
    assert event["all_alive"] and event["fraction_alive"] == 1
    assert event["all_survivors"] and event["rear_by_company"] == {3: [8]}
    assert scenario(mirror=True)[0]["cutoff"]
    assert not scenario(tail=True)[0]["cutoff"]
    assert not scenario(count=1)
    assert not scenario(friendly=True)
    assert not scenario(same=False)
    assert not scenario(split=True)
    assert not scenario(opened=17)
    assert not scenario(replace=True)
    assert not scenario(reserve=False)[0]["cutoff"]
    assert not scenario(approach=False)[0]["breakthrough"]
    assert not scenario(opened=0, approach=False)[0]["breakthrough"]
    print("field_pockets PASS")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("trace", nargs="?", type=Path)
    parser.add_argument("--hz", type=int, choices=[5, 60], default=5)
    parser.add_argument("--self-test", action="store_true")
    args = parser.parse_args()
    if args.self_test:
        self_test()
    elif args.trace:
        HZ = args.hz
        samples, p, direct = read(args.trace)
        print(json.dumps(dict(pitch=p, explicit_company=direct, **report(samples)), indent=2))
    else:
        parser.error("请指定 trace.csv 或 --self-test")

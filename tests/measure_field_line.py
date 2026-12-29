"""从 5 Hz 存活脚点量取开阔地接触面、穿透及其后局部回包。

python -B tests/measure_field_line.py trace.csv
输入 t,id,team,group,x,z。时间为战斗秒，坐标为米。0 队向 +X，1 队向 -X。
只判断采样时的几何关系，不能据此认定造成了伤害、触发了溃逃或存在战术意图。

距离用步兵脚距 P。接敌取异军相距 ≤1.5P，沿 Z 每 3P 取接触中点中位数。
连续 ≥5 段减去线性倾斜，剩余峰谷差 ≥P 计弯曲。穿透者须从前 12 秒内、
横移 ≤4P 的接敌位置推进 ≥P，Z 向两侧 1~5P 内最近的交战敌兵均在身后
2~7P，且尚未被围、向前再走 P 无阻。回包只追踪穿透后 12 秒且在穿透点
8P 内的先头兵。3P 内分四个 90° 方向检查三侧受敌，6P 内有敌兵闭合链
时单独记录包围及持续同环的同伴。闭合要求敌兵链每条边短于 2P − 5 毫米。
各事件均须维持至少 0.6 秒。
"""

import argparse
import csv
import json
from collections import defaultdict, deque
from itertools import groupby, pairwise
from math import floor, hypot, isfinite
from statistics import median
from typing import NamedTuple


P = 31.5 / 21.5  # 与当前两种步兵的 2 * march_radius / PX 一致
CONTACT = 1.5 * P
BAND = 3 * P
HOLD = 0.6
WINDOW = 12.0


class Soldier(NamedTuple):
    id: int
    team: int
    group: int
    x: float
    z: float
    company: int = -1

    @property
    def direction(self):
        return 1 - self.team * 2


def frames(stream):
    rows = csv.reader(stream)
    header = next(rows, [])
    if header[:6] != ["t", "id", "team", "group", "x", "z"]:
        raise ValueError("列顺序应为 t,id,team,group,x,z")
    prior, identities = None, {}
    for t, batch in groupby(rows, lambda r: float(r[0])):
        if not isfinite(t) or (prior is not None and abs(t - prior - 0.2) > 0.005):
            raise ValueError(f"{t} 秒处不符合 5 Hz 连续采样")
        units = {}
        for _, uid, team, group, x, z, *extra in batch:
            p = Soldier(int(uid), int(team), int(group), float(x), float(z),
                        int(extra[0]) if header[6:7] == ["company"] else -1)
            if p.id in units or p.team not in (0, 1) or not all(map(isfinite, (p.x, p.z))):
                raise ValueError(f"{t} 秒处编号重复或脚点无效 {p}")
            if identities.setdefault(p.id, (p.team, p.group, p.company)) != (p.team, p.group, p.company):
                raise ValueError(f"{t} 秒处士兵 {uid} 更换了队伍")
            units[p.id] = p
        yield t, units
        prior = t
    if prior is None:
        raise ValueError("没有脚点记录")


def contacts(units):
    buckets, strips, engaged = defaultdict(list), defaultdict(list), {}
    for p in units.values():
        if p.team == 1:
            buckets[floor(p.x / CONTACT), floor(p.z / CONTACT)].append(p)
    for p in units.values():
        if p.team:
            continue
        i, j = floor(p.x / CONTACT), floor(p.z / CONTACT)
        for a in range(i - 1, i + 2):
            for b in range(j - 1, j + 2):
                for q in buckets.get((a, b), ()):
                    if hypot(p.x - q.x, p.z - q.z) <= CONTACT:
                        x, z = (p.x + q.x) / 2, (p.z + q.z) / 2
                        strips[floor(z / BAND)].append((z, x))
                        engaged[p.id], engaged[q.id] = p, q
    return strips, engaged


def shape(strips):
    # 在连续的接触区拟合 x = a*z+b，整条直线斜推时残差仍应接近零。
    peak, spans, last = 0.0, [], None
    for k, pairs in sorted(strips.items()):
        z, x = map(median, zip(*pairs))
        if last is None or k != last + 1 or abs(x - spans[-1][-1][1]) > 3 * P:
            spans.append([])
        spans[-1].append((z, x))
        last = k
    best = None
    for points in spans:
        if len(points) < 5:
            continue
        mean_z = sum(z for z, _ in points) / len(points)
        slope = sum((z - mean_z) * x for z, x in points) / sum((z - mean_z)**2 for z, _ in points)
        residual = [x - slope * z for z, x in points]
        amplitude = max(residual) - min(residual)
        if amplitude > peak:
            peak = amplitude
            best = dict(range_m=round(peak, 3), slope=round(slope, 4),
                        line_xz=[[round(x, 3), round(z, 3)] for z, x in points])
    return peak, best


def penetration(p, flanks, enemies):
    # 只看近侧仍在接敌的敌兵。两翼须同时落在身后，排除绕过阵线外端。
    wings = []
    for sign in (-1, 1):
        flank = min((e for e in flanks if P <= (e.z - p.z) * sign <= 5 * P),
                    key=lambda e: hypot(e.x - p.x, e.z - p.z), default=None)
        if not flank or not 2 * P <= (p.x - flank.x) * p.direction <= 7 * P:
            return None
        wings.append(flank)
    # 前方再走一个兵距的整段都必须放得下自己。
    for e in enemies:
        x = (e.x - p.x) * p.direction
        if x > 0 and hypot(max(0, x - P), e.z - p.z) < P:
            return None
    return wings


def crosses_ray(p, a, b):
    return ((a.z > p.z) != (b.z > p.z)
            and p.x < a.x + (b.x - a.x) * (p.z - a.z) / (b.z - a.z))


def enclosing_chain(p, nearby):
    # 相邻敌兵阻挡圆严格相交才连边。若同一点可由两条射线交点奇偶性
    # 不同的路径到达，则两条路径组成一个包住 p 的闭环。保留实际敌兵编号。
    paths = {}
    for start in nearby:
        if start in paths:
            continue
        paths[start] = (False, [start])
        todo = deque([start])
        while todo:
            a = todo.popleft()
            parity, path = paths[a]
            for b in nearby:
                if hypot(a.x - b.x, a.z - b.z) >= 2 * P - 0.005:
                    continue
                odd = parity ^ crosses_ray(p, a, b)
                if b not in paths:
                    paths[b] = odd, path + [b]
                    todo.append(b)
                elif paths[b][0] != odd:
                    other = paths[b][1]
                    i = 0
                    while i + 1 < min(len(path), len(other)) and path[i + 1] == other[i + 1]:
                        i += 1
                    return path[i:] + other[:i:-1]
    return []


def wrapping(p, enemies, allies):
    nearby = [e for e in enemies if hypot(e.x - p.x, e.z - p.z) <= 6 * P]
    sides = {}
    for e in nearby:
        x, z = e.x - p.x, e.z - p.z
        if hypot(x, z) <= 3 * P:
            side = ("+x" if x > 0 else "-x") if abs(x) >= abs(z) else ("+z" if z > 0 else "-z")
            sides[side] = e.id
    chain = enclosing_chain(p, nearby)
    if not chain:
        return sides, [], []
    edges = list(pairwise(chain + [chain[0]]))
    inside = [u.id for u in allies if sum(crosses_ray(u, a, b) for a, b in edges) % 2]
    return sides, [u.id for u in chain], inside


def observe(p, t, samples, sides, active, passed, seen):
    uid = p.id
    enemies = sides[1 - p.team]
    if uid in passed:
        when, point = passed[uid]
        if t - when > WINDOW or hypot(p.x - point.x, p.z - point.z) > 8 * P:
            del passed[uid]
    if uid in passed:
        sectors, chain, inside = wrapping(p, enemies, sides[p.team])
        if len(sectors) >= 3 and not chain:
            seen["three_sides", uid] = (len(sectors), dict(unit=p, sectors=sectors))
        if chain:
            proof = dict(unit=p, ring=chain, inside=inside)
            seen["closed", uid] = (len(inside), proof)
            for mate in inside:
                if mate != uid:
                    seen["closed_together", uid, mate] = (len(inside), dict(proof, mate=mate))
            return
    start = next(((s, a) for s, a in samples if abs(a.z - p.z) <= 4 * P
                  and (p.x - a.x) * p.direction >= P), None)
    if not start:
        return
    wings = penetration(p, active[1 - p.team], enemies)
    if wings and (uid in passed or not wrapping(p, enemies, sides[p.team])[1]):
        depth = min(abs(p.x - e.x) for e in wings)
        proof = dict(unit=p, contact=start, flank_enemies=wings, depth_m=round(depth, 3))
        seen["through", uid] = (depth, proof)


def measure(stream):
    # 同一现象至少跨四次 5 Hz 观测，单帧乱序、倒地和换位不算。
    runs, events, history, passed = {}, defaultdict(list), defaultdict(deque), {}
    arrivals, peak, initial = {}, 0.0, None
    for t, units in frames(stream):
        if initial is None:
            initial = t
        strips, engaged = contacts(units)
        sides = [[p for p in units.values() if p.team == k] for k in (0, 1)]
        active = [[p for p in engaged.values() if p.team == k] for k in (0, 1)]
        seen = {}
        amp, line = shape(strips)
        peak = max(peak, amp)
        if amp >= P:
            seen["bend", -1] = (amp, line)
        for p in engaged.values():
            arrivals.setdefault(p.group, t)
            history[p.id].append((t, p))
        for uid, samples in history.items():
            p = units.get(uid)
            if p:
                while samples and samples[0][0] < t - WINDOW:
                    samples.popleft()
                observe(p, t, samples, sides, active, passed, seen)
        runs = {k: v for k, v in runs.items() if k in seen}
        for key, (score, evidence) in seen.items():
            run = runs.setdefault(key, dict(start=t, score=-1))
            run["end"] = t
            if score > run["score"]:
                run.update(score=score, sample=t, evidence=evidence)
            if t - run["start"] >= HOLD - 1e-6 and "confirmed" not in run:
                run["confirmed"] = t
                events[key[0]].append(run)
                if key[0] == "through":
                    passed[key[1]] = (t, evidence["unit"])
    report = dict(start=initial, end=t, first_contacts=arrivals, peak_range_m=round(peak, 3),
                  unit_columns="id,team,group,x,z", pitch_m=P, contact_m=CONTACT, hold_s=HOLD)
    for kind in ("bend", "through", "three_sides", "closed", "closed_together"):
        hits = events[kind]
        best = max(hits, key=lambda h: (h["score"], h["end"] - h["start"]), default=None)
        ids = sorted({h["evidence"]["unit"].id for h in hits if kind != "bend"})
        report[kind] = dict(intervals=len(hits), ids=ids, best=best)
        if kind != "bend":
            report[kind]["other_samples"] = [
                dict(start=h["start"], end=h["end"], sample=h["sample"], unit=h["evidence"]["unit"])
                for h in hits if h is not best]
    return report


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("trace", type=argparse.FileType("r", encoding="utf-8-sig"))
    with parser.parse_args().trace as trace:
        print(json.dumps(measure(trace), indent=2))

"""测量开阔地会战的局部机动，输入与 measure_field_line.py 相同。

python -B tests/measure_field_recovery.py trace.csv [--orders orders.csv]
按每 5 列（近翼增援 6 列）初始邻兵分段。接敌前后各 2 秒看近翼的横移量。
接敌转向比较接敌前 2 秒与随后 8 秒内的各 2 秒窗，后续机动比较相邻的两个 2 秒窗。
至少三分之二同向，横移至少一个身位且方向改变至少 30 度。每段只给最显著的一次。
只量运动方向，追击也可能出现相同几何变化，不推断角色面向或命令。
局部封口须先有可过一人的直路，再有横贯原缺口 6 个身位的阻挡链，
突破者和同一后援均须在世，持续至少 0.6 秒。外侧仍可能绕行。
另核对先头兵实际越线的时刻。越线前后沿同一直路四个采样均可通行才单列，
与穿透被两肩确认时的直路检查有重合，不可相加。
同一批生还者接敌后先散开至少 0.6 秒，再靠拢并共同移动至少一秒，
分别量分队集结、同排重新成线。此法可能漏掉跨队补位。
可选命令日志只补充独立的重排名单和封口归因，不改变上述脚点判定。
动态重排要求同批人实际移近最终阵位，恢复至少两排连续 0.6 秒，每排至少四人。
一人可经历多次穿透，多人也可能通过同一缺口，报告的封口样本不能直接当作缺口数。
"""
import argparse
import csv
import json
from collections import defaultdict, deque
from contextlib import nullcontext
from itertools import combinations, groupby, pairwise
from math import atan2, cos, degrees, hypot, isfinite, sin

import measure_field_line as line
from measure_field_line import HOLD, P, WINDOW


HZ = 5
KEEP = round(HOLD * HZ) + 1
CLEARANCE = P - 0.005
WIDTH = 3 * P  # 缺口两侧的半宽


def sections(initial):
    # 由初始脚点重建分队和排，不把编号当作运动顺序。
    for group, unit in groupby(sorted(initial.values(), key=lambda p: p.group), lambda p: p.group):
        ranks = 3 if group in (2, 3) else 4
        size = ranks * (6 if group == 4 else 5)
        # 同一通路的先头和后援可共用横坐标，优先按正式编制分开。
        unit = sorted(unit, key=lambda p: (p.company, p.z))
        if len(unit) % size:
            raise ValueError(f"组 {group} 缺少初始脚点或编制已变")
        for offset in range(0, len(unit), size):
            part = unit[offset:offset + size]
            files = [sorted(part[i:i + ranks], key=lambda p: -p.direction * p.x)
                     for i in range(0, size, ranks)]
            rows = [tuple(p.id for p in row) for row in zip(*files)]
            yield group, offset // size, rows


def displacement(start, end, ids):
    steps = [(end[k].x - start[k].x, end[k].z - start[k].z) for k in ids]
    x, z = (sum(v) / len(ids) for v in zip(*steps))
    # 慢走、站定和反向移动者不计入多数。平均方向两侧各容许 45 度。
    count = sum(hypot(dx, dz) >= .5 * P and dx*x + dz*z > abs(dx*z - dz*x)
                for dx, dz in steps)
    return x, z, count


def turns(seq, ids, at):
    # 第一次接敌时要求原分队至少半数在世。后段可观察到缩编后至少四人的残队。
    span = 2 * HZ
    contact = seq[at][0]
    result = {}
    for phase, first, last in [("turns", at, at + 3*span + 1),
                                ("later_turns", at + span, len(seq))]:
        for i in range(first, min(last, len(seq) - span)):
            j = at if phase == "turns" else i
            if j < span:
                continue
            stamp, a = seq[j - span]
            _, b = seq[j]
            begin, c = seq[i]
            finish, d = seq[i + span]
            alive = [k for k in ids if k in d]
            if len(alive) < 4 or (phase == "turns" and len(alive)*2 < len(ids)):
                break
            x, z, before = displacement(a, b, alive)
            u, v, after = displacement(c, d, alive)
            raw = dict(contact=contact, pre_start=stamp, start=begin, end=finish,
                       pre_xz=[round(x, 3), round(z, 3)], post_xz=[round(u, 3), round(v, 3)],
                       alive=len(alive), pre_aligned=before, aligned=after)
            if i == at:
                result["wing_contact"] = raw
            if min(before, after)*3 < len(alive)*2 or min(hypot(x, z), abs(v)) < P:
                continue
            angle = degrees(atan2(x*v - z*u, x*u + z*v))
            peak = result.get(phase)
            if abs(angle) < 30 or peak and abs(angle) <= abs(peak["degrees"]):
                continue
            # 同一批邻兵都要有转向，排除前后两批人分别在走的情况。
            moving = []
            for k in alive:
                dx, dz = b[k].x - a[k].x, b[k].z - a[k].z
                du, dv = d[k].x - c[k].x, d[k].z - c[k].z
                if (min(hypot(dx, dz), hypot(du, dv)) >= .5*P
                        and dx*x + dz*z > abs(dx*z - dz*x) and du*u + dv*v > abs(du*v - dv*u)
                        and abs(degrees(atan2(dx*dv - dz*du, dx*du + dz*dv))) >= 30):
                    moving.append(k)
            if len(moving) >= 4 and len(moving)*3 >= len(alive)*2:
                result[phase] = dict(raw, degrees=round(angle, 2), turned_ids=moving)
    return result


def barrier(enemies):
    # 局部坐标为沿穿透方向的 x 与横向 z。敌兵阻挡圆半径为单兵脚距。
    # 左右边界都要被实际覆盖，链上的点限制在同一个固定窗口内。
    points = [(x, z, k) for x, z, k in enemies if abs(x) <= 2*P and abs(z) <= WIDTH]
    queue = deque([[p] for p in points if p[1] <= -WIDTH + CLEARANCE])
    seen = {path[0] for path in queue}
    while queue:
        path = queue.popleft()
        x, z, _ = path[-1]
        if z >= WIDTH - CLEARANCE:
            return path
        for p in points:
            if p not in seen and hypot(x - p[0], z - p[1]) < 2 * CLEARANCE:
                seen.add(p)
                queue.append(path + [p])
    return []


def crossing_lane(seq, at, p, cx, cz, clear):
    # 两肩仍在交战的证据可能晚于先头兵越线。只能回溯同一名兵最近的连续穿越。
    for j in range(at-1, max(0, at-round(WINDOW*HZ)), -1):
        q = seq[j][1][p.id]
        if abs(q.z - cz) > WIDTH or (q.x - cx)*p.direction > 8*P:
            break
        if (q.x - cx)*p.direction > 0:
            continue
        if j + 2 > at:
            break
        window = seq[j-1:j+3]
        x = [(units[p.id].x - cx)*p.direction for _, units in window]
        if x[-1] - x[0] < P or not all(a < b for a, b in pairwise(x)):
            break
        # 同一条可通行直线必须经过穿越者身位，四次均能放下他的脚印。
        for offset in (0., .5*P, -.5*P, P, -P):
            if all(abs(units[p.id].z-cz-offset) <= .5*P and clear(units, offset)
                   for _, units in window):
                return j, offset
        break
    return None


def chain_after_pass(seq, at, uid, crossing=False):
    _, start = seq[at]
    p = start[uid]
    active = line.contacts(start)[1]
    flanks = line.penetration(p, [q for q in active.values() if q.team != p.team],
                              [q for q in start.values() if q.team != p.team])
    if not flanks:
        return None
    cx, cz = (flanks[0].x + flanks[1].x)/2, p.z

    # 锁定缺口中心，不随先头兵移动。先证明原处确有一条无阻直路。
    def relative(units, team):
        return [((q.x - cx) * p.direction, q.z - cz, q.id)
                for q in units.values() if q.team == team and abs(q.z - cz) <= WIDTH + P]

    def clear(units, lane):
        return all(hypot(max(0., abs(x) - 2*P), z - lane) >= P + .005
                   for x, z, _ in relative(units, 1 - p.team))

    if crossing:
        route = crossing_lane(seq, at, p, cx, cz, clear)
        if route is None:
            return None
        opened, lane = route
    else:
        opened = at
        lane = next((dz * P for dz in (0, .5, -.5, 1, -1) if clear(start, dz*P)), None)
        if lane is None:
            return None
    found = dict(lead=uid, team=p.team, open=seq[opened][0], xz=[round(cx, 3), round(cz, 3)],
                 lane_z=round(cz + lane, 3), sealed=None)
    if crossing:
        found.update(open_window=[seq[opened-1][0], seq[opened+2][0]],
                     crossed_by=seq[opened+1][0], penetration=seq[at][0])
    witnesses = {}
    for t, units in seq[at+1:opened + 1 + round(WINDOW*HZ)]:
        q = units.get(uid)
        if not q or abs(q.z - cz) > WIDTH or not P < (q.x - cx) * p.direction < 8*P:
            break
        path = barrier([v for v in relative(units, 1 - p.team) if v[0] < (q.x - cx) * p.direction])
        if not path:
            witnesses.clear()
            continue
        rear = min(x for x, _, _ in path)
        witnesses = {k: witnesses.get(k, t) for x, z, k in relative(units, p.team)
                     if -8*P <= x < min(-P, rear) and abs(z) < WIDTH}
        for k, since in witnesses.items():
            if t - since >= HOLD - 1e-6:
                found["sealed"] = dict(start=since, confirmed=t, rear=k,
                                       blocking_chain=[v[2] for v in path])
                return found
    return found


def patches(seq, through):
    samples = list(through["other_samples"])
    if best := through["best"]:
        samples.append(dict(unit=best["evidence"]["unit"], start=best["start"]))
    index = {t: i for i, (t, _) in enumerate(seq)}
    passes = [(index[s["start"]], s["unit"][0]) for s in sorted(samples, key=lambda a: a["start"])]
    opened = [event for at, uid in passes if (event := chain_after_pass(seq, at, uid))]
    crossed = [event for at, uid in passes if (event := chain_after_pass(seq, at, uid, True))]
    return dict(verified_open=len(opened), sealed=[s for s in opened if s["sealed"]],
                verified_crossings=len(crossed), crossed_then_sealed=[s for s in crossed if s["sealed"]])


def spread(points):
    # 最大连通分量，按相距至多 1.8 个身位的同队邻兵连边。
    left, largest = set(points), 0
    while left:
        pending = [left.pop()]
        n = 0
        while pending:
            p = pending.pop()
            n += 1
            links = [q for q in left if hypot(q.x - p.x, q.z - p.z) <= 1.8*P]
            left.difference_update(links)
            pending.extend(links)
        largest = max(largest, n)
    ratio = largest / len(points)
    return ratio <= .7, ratio >= .9


def ranks(points):
    # 最小二乘主轴允许整排转弯，最大横向残差与相邻间距防止把挤成团算作成排。
    x, z = (sum(v) / len(points) for v in zip(*[(p.x, p.z) for p in points]))
    offsets = [(p.x - x, p.z - z) for p in points]
    angle = .5 * atan2(sum(2*a*b for a, b in offsets), sum(a*a - b*b for a, b in offsets))
    c, s = cos(angle), sin(angle)
    width = max(abs(a*s - b*c) for a, b in offsets)
    along = sorted(a*c + b*s for a, b in offsets)
    gap = max(b - a for a, b in pairwise(along))
    return width >= .8*P or gap >= 2.2*P, width <= .45*P and gap <= 1.7*P


def recovery(seq, contact, ids, test):
    # 伤亡使比较对象改变，必须重新积累离散和聚合证据。
    previous, scattered, compact, split_at = None, 0, 0, None
    minimum = 4 if test is ranks else 6
    for i in range(contact, len(seq)):
        t, units = seq[i]
        current = tuple(k for k in ids if k in units)
        if len(current) < minimum:
            break
        if previous != current:
            previous, scattered, compact, split_at = current, 0, 0, None
        loose, tight = test([units[k] for k in current])
        scattered = scattered + 1 if loose else 0
        compact = compact + 1 if tight else 0
        if scattered >= KEEP:
            split_at = t
        if split_at is None or t - split_at > WINDOW or compact < HZ + 1:
            continue
        start, prior = seq[i-HZ]
        x, z, aligned = displacement(prior, units, current)
        if aligned * 3 >= 2*len(current) and hypot(x, z) >= .65*P:
            return dict(scattered=split_at, start=start, end=t, ids=current, aligned=aligned,
                        shift_m=round(hypot(x, z), 3))
    return None


def parallel_rows(slots, stable):
    # 现有席位沿排比跨排更紧。取最短间隔相连的各排，实际脚点还须另验。
    edges = [(hypot(a.x - b.x, a.z - b.z), a.id, b.id)
             for a, b in combinations(slots.values(), 2)]
    shortest = min(d for d, _, _ in edges)
    if not .99*P <= shortest <= 1.3*P:
        return []
    rows = [{k} for k in stable]
    for d, i, j in edges:
        if d > shortest * 1.02 or i not in stable or j not in stable:
            continue
        a, b = (next(row for row in rows if k in row) for k in (i, j))
        if a is not b:
            a.update(b)
            rows.remove(b)
    return [sorted(row) for row in rows if len(row) >= 4 and ranks([slots[k] for k in row])[1]]


def reassembly(window, samples, positions):
    # 以最终席位反查同一批人的早期位置，避免把目标点移到站定的人脚下当成集结。
    end = window[-1]
    goals = samples[end]
    if len(goals) < 8 or len(window) < HZ + 1:
        return None
    stable = set(goals)

    def error(t, k):
        p, seat = positions[t][k], goals[k]
        return hypot(p.x - seat.x, p.z - seat.z) / P

    held = window[-KEEP:]
    for t in held:
        stable &= samples[t].keys()
        stable = {k for k in stable if error(t, k) <= .6}
    if len(stable)*3 < len(goals)*2:
        return None
    rows = [row for row in parallel_rows(goals, stable)
            if all(ranks([positions[t][k] for k in row])[1] for t in held)]
    start = window[0]
    if len(rows) < 2 or all(ranks([positions[start][k] for k in row])[1] for row in rows):
        return None
    moved = [k for k in sorted(stable) if error(start, k) - error(end, k) >= .5]
    if len(moved)*3 < len(stable):
        return None
    return dict(start=start, formed=held[0], end=end, assigned=len(goals), stable=len(stable),
                moved_ids=moved, rows=rows)


def ordered_evidence(seq, stream, seals, companies):
    positions = dict(seq)
    rallies, guards = defaultdict(lambda: defaultdict(dict)), defaultdict(list)
    csv_rows = csv.reader(stream)
    if next(csv_rows, []) != "t,id,team,company,job,target,goal_x,goal_z".split(","):
        raise ValueError("命令列顺序与 field_line_tests.gd 不符")
    prior, seen = None, set()
    for t, uid, team, company, job, target, x, z in csv_rows:
        t, k = float(t), int(uid)
        p = positions.get(t, {}).get(k)
        if prior is not None and t < prior:
            raise ValueError("命令未按时间排列")
        if t != prior:
            seen.clear()
        if (k in seen or not p or p.team != int(team) or companies[k] != int(company)
                or job not in ("0", "1", "2", "3") or not all(map(isfinite, (float(x), float(z))))):
            raise ValueError(f"命令与存活脚点不符 {t} 秒，编号 {k}")
        prior = t
        seen.add(k)
        if job == "3":
            rallies[int(company)][t][k] = p._replace(x=float(x), z=float(z))
        elif job == "1":
            guards[int(target)].append((t, k))
    # 只对真实封口给出曾执行该目标封口令的阻挡者，不把下令当作到达。
    for event in seals:
        proof = event["sealed"]
        target = companies[event["lead"]] if next(iter(seq[0][1].values())).company >= 0 else event["lead"]
        proof["assigned_in_chain"] = sorted({k for t, k in guards[target]
                                             if event["open"] <= t <= proof["confirmed"]
                                             and k in proof["blocking_chain"]})
    assembled = []
    for company, samples in rallies.items():
        window = []
        for t in sorted(samples):
            if window and t - window[-1] > .205:
                window.clear()
            window.append(t)
            if result := reassembly(window, samples, positions):
                assembled.append(dict(result, company=company))
                window.clear()
    return assembled


def measure(stream, orders=None):
    front = line.measure(stream)
    stream.seek(0)
    seq = list(line.frames(stream))
    first = {}
    for i, (_, units) in enumerate(seq):
        if i and not units.keys() <= seq[i-1][1].keys():
            raise ValueError("存活脚点中出现新编号或已阵亡编号")
        for k in line.contacts(units)[1]:
            first.setdefault(k, i)
    report = dict(wing_contact=[], turns=[], later_turns=[], gap=patches(seq, front["through"]),
                  gathered=[], reformed=[],
                  closed_ids=front["closed"]["ids"], closed_together_ids=front["closed_together"]["ids"])
    companies = {}
    for company, (group, part, rows) in enumerate(sections(seq[0][1])):
        ids = tuple(k for row in rows for k in row)
        assigned = {seq[0][1][k].company for k in ids}
        if len(assigned) != 1:
            raise ValueError("初始编制和排数不符")
        if -1 not in assigned:
            company = assigned.pop()
        companies.update(dict.fromkeys(ids, company))
        at = min((first[k] for k in ids if k in first), default=len(seq))
        if at == len(seq):
            continue
        label = dict(group=group, part=part, company=company)
        for kind, shift in turns(seq, ids, at).items():
            if kind != "wing_contact" or group == 4:
                report[kind].append(label | shift)
        if meeting := recovery(seq, at, ids, spread):
            report["gathered"].append(label | meeting)
        for row in rows:
            if joined := recovery(seq, at, row, ranks):
                report["reformed"].append(label | joined)
    if orders is not None:
        seals = report["gap"]["sealed"] + report["gap"]["crossed_then_sealed"]
        report["new_ranks"] = ordered_evidence(seq, orders, seals, companies)
    return report


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("trace", type=argparse.FileType("r", encoding="utf-8-sig"))
    parser.add_argument("--orders", type=argparse.FileType("r", encoding="utf-8-sig"))
    args = parser.parse_args()
    with args.trace as stream, args.orders or nullcontext() as orders:
        print(json.dumps(measure(stream, orders), indent=2))

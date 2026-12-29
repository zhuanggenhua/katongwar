"""python -B tests/measure_field_coordination.py 记录目录

读取 field_line_tests.gd 普通采样，按盾剑（0）、战斧（1）分报。
4 Hz 换防沿用 field_resolve_tests.gd 的严格条件，只计掩护，分别按接应队和
同一对队伍的连续任务去重。两次采样之间解除又重派同一对无法区分。
追击令按同拍目标坐标归并，至少两队同点记一次，无法识别同一敌群的不同目标。
坐标仅存两位小数，极靠近阈值的结果以引擎内检查为准。
追深只观察曾有两人接战、当前未接战、在列至少 8 人且主群占比至少 2/3 的队伍。
沿推进方向超出邻段接战队心中位数 4 肩距，再按最近在列友队距离区分孤进。
按分队秒累计，1 队持续 1 秒和 2 队各持续半秒等价。空隙按 5 Hz
统计同侧至少 6 人、2 队接战时有空位的采样占比，同一拍多处只计一次。
这里接战按脚距计算，含后撤时近敌的士兵。两项空间统计只量位置和接触，
不能推断追击动机、缺口能否贯穿整阵或调令是否造成了这些现象。
"""
import argparse
import csv
import json
from collections import Counter, defaultdict
from itertools import groupby, pairwise
from math import hypot, isclose
from pathlib import Path
from statistics import median
from types import SimpleNamespace

from measure_field_line import P, contacts, frames


LINE, COVER, PURSUE = 0, 5, 5  # resolve.Phase / field_duty.Kind / branch.Kind
SPAN = 12.54 * P  # front_report.gd 的一段正面宽度


def read_commands(stream):
    fields = "side company living contact duty covering escort phase main action".split()
    samples = {}
    for t, rows in groupby(csv.DictReader(stream), lambda row: float(row["time"])):
        if t != len(samples) / 4:
            raise ValueError(f"{t} 秒处军令不是连续 4 Hz 记录")
        frame = samples[t] = {}
        for row in rows:
            s = SimpleNamespace(**{key: int(row[key]) for key in fields},
                                **{key: float(row[key]) for key in ("cx", "cz", "goal_x", "goal_z")})
            if s.company in frame or s.side not in (0, 1) or not 0 <= s.contact <= s.living:
                raise ValueError(f"{t} 秒处分队数据无效 {s}")
            s.merged_from = int(row.get("merged_from", -1))
            frame[s.company] = s
    if not samples:
        raise ValueError("缺少军令")
    return samples


def orders(samples, side):
    assigned, relieved, ongoing = set(), set(), {}
    distances = []
    joint = 0
    peak = same_goal = repeated = simultaneous = 0
    for t, frame in samples.items():
        own = [s for s in frame.values() if s.side == side]
        joint += {0, 2}.issubset({s.action for s in own})  # 同军团驰援与集中突击同时执行
        goals = Counter((s.goal_x, s.goal_z) for s in own if s.action == PURSUE)
        peak = max(peak, sum(goals.values()))
        same_goal = max(same_goal, max(goals.values(), default=0))
        shared = sum(n > 1 for n in goals.values())
        repeated += shared
        simultaneous = max(simultaneous, shared)
        current = {}
        for s in own:
            if s.duty != COVER:
                continue
            ward = frame[s.covering]
            if ward.side != side or ward.escort != s.company or ward is s:
                raise ValueError(f"{t} 秒处接应关系不符 {s.company}")
            pair = (s.company, s.covering)
            if pair not in ongoing:
                distances.append(round(hypot(s.cx - s.goal_x, s.cz - s.goal_z) / P, 5))
            current[pair] = ongoing.get(pair, t)
            episode = (*pair, current[pair])
            assigned.add(episode)
            if (s.contact and not ward.contact and (s.cx - ward.cx) * (1 - 2*side) > P
                    and hypot(s.cx - s.goal_x, s.cz - s.goal_z) < 4 * P):
                relieved.add(episode)
        ongoing = current
    return dict(cover=len({e[0] for e in assigned}), intercepted=len({e[0] for e in relieved}),
                cover_assignments=len(assigned), intercepted_assignments=len(relieved),
                cover_distance_p=distances, joint_attack_relief_s=joint/4,
                peak_pursuers=peak, peak_per_goal=same_goal, peak_shared_goals=simultaneous,
                shared_goal_samples=repeated)


def advances(samples, side):
    direction = 1 - 2 * side
    observed = advanced = isolated = pursuing = 0
    fought, peak = set(), None
    for t, frame in samples.items():
        own = [s for s in frame.values() if s.side == side]
        fought.update(s.company for s in own if s.contact >= 2)
        # 前线接战人数下限与 command.gd 的六人门槛一致。
        line = [s for s in own if s.phase == LINE]
        front = [s for s in line if s.contact]
        if t < 1 or sum(s.contact for s in front) < 6:
            continue
        for s in line:
            if s.contact or s.company not in fought or s.living < 8 or 3*s.main < 2*s.living:
                continue
            nearby = [a.cx for a in front if abs(a.cz - s.cz) <= SPAN]
            prior = samples[t - 1][s.company]
            if not nearby or prior.living != s.living:
                continue
            observed += 1
            # 一秒无减员且队心前进至少一肩距，排除只因邻队后撤产生的超前。
            lead = (s.cx - median(nearby)) * direction / P
            if lead <= 4 or (s.cx - prior.cx) * direction < P:
                continue
            advanced += 1
            nearest = min(hypot(s.cx - a.cx, s.cz - a.cz) for a in line if a is not s) / P
            if nearest > 6:  # 略大于五列分队的正常中心间距
                isolated += 1
                pursuing += s.action == PURSUE
                if not peak or lead > peak["lead_p"]:
                    peak = dict(t=t, company=s.company, lead_p=lead, nearest_p=round(nearest, 3))
    if peak:
        peak["lead_p"] = round(peak["lead_p"], 3)
    return dict(observed_company_s=observed/4, advanced_company_s=advanced/4,
                isolated_company_s=isolated/4, isolated_pursuit_order_s=pursuing/4, peak_isolated=peak)


def has_gap(front, feet, side):
    # 横向相邻的异队接战脚点界定两肩。斜线前后各三肩距内，所有友军都可填空。
    for a, b in pairwise(sorted(front, key=lambda p: p.z)):
        dz = b.z - a.z
        if a.company == b.company or not 3*P < dz <= SPAN or abs(a.x - b.x) > 4*P:
            continue
        slope = (b.x - a.x) / dz
        inside = sorted(p.z for p in feet.values() if p.team == side and a.z < p.z < b.z
                        and abs(p.x - a.x - slope*(p.z - a.z)) <= 3*P)
        if any(z - prev > 3*P for prev, z in pairwise([a.z, *inside, b.z])):
            return True
    return False


def match_centres(t, feet, frame):
    # 两个采样时钟只在整秒重合，由实际脚点核对输入来自同一场。
    groups = defaultdict(list)
    # 整秒脚点在同一时刻的军令前采集，合编当拍按接收队重新归组。
    owners = {s.merged_from: s.company for s in frame.values() if s.merged_from >= 0}
    for p in feet.values():
        groups[owners.get(p.company, p.company)].append(p)
    if groups.keys() != frame.keys():
        raise ValueError(f"{t} 秒处编制不匹配")
    for i, group in groups.items():
        s = frame[i]
        if (s.living != len(group) or s.side != group[0].team
                or abs(sum(p.x for p in group)/len(group) - s.cx) > .0051
                or abs(sum(p.z for p in group)/len(group) - s.cz) > .0051):
            raise ValueError(f"{t} 秒处分队 {i} 的人数、阵营或位置与军令记录不符")


def measure(directory):
    with (directory / "commands.csv").open(encoding="utf-8-sig", newline="") as stream:
        samples = read_commands(stream)
    teams = [dict(side=i, **orders(samples, i), **advances(samples, i)) for i in (0, 1)]
    with (directory / "trace.csv").open(encoding="utf-8-sig", newline="") as stream:
        first = next(csv.DictReader(stream))
        if not isclose(float(first["pitch"]), P, abs_tol=1e-6) or float(first["t"]) != .2:
            raise ValueError("脚距或起始时间与普通 5 Hz 记录不符")
        stream.seek(0)
        active, gaps = [0, 0], [0, 0]
        runs = [[], []]
        streak = [0, 0]
        for t, feet in frames(stream):
            if t.is_integer() and t in samples:
                match_centres(t, feet, samples[t])
            engaged = contacts(feet)[1].values()  # 异军脚点距离不超过 1.5 肩距
            for side in (0, 1):
                front = [p for p in engaged if p.team == side]
                if len(front) >= 6 and len({p.company for p in front}) >= 2:
                    active[side] += 1
                    if has_gap(front, feet, side):
                        gaps[side] += 1
                        streak[side] += 1
                        continue
                if streak[side]:
                    runs[side].append(streak[side])
                    streak[side] = 0
    if not -.2 <= round(t - max(samples), 2) <= .25:
        raise ValueError("军令与脚点结束时间不符")
    for i, team in enumerate(teams):
        # 5 Hz 下整条阵线连续存在空档的时间。空档允许换位，不能当作同一位置的贯穿时间。
        spans = runs[i] + [streak[i]]
        team.update(long_gap_s=sum(n for n in spans if n >= 10)/5, longest_gap_s=max(spans)/5,
                    front_samples=active[i], gap_samples=gaps[i],
                    gap_fraction=round(gaps[i]/active[i], 4) if active[i] else None)
    return dict(last_command_s=max(samples), teams=teams)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directory", type=Path)
    print(json.dumps(measure(parser.parse_args().directory), indent=2))

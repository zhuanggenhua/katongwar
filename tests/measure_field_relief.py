"""从普通长阵线 4 Hz 军令复核战线协同。与 measure_field_coordination.py 的 5 Hz 脚点配套使用。

python -B tests/measure_field_relief.py 记录目录 [...]
每个编制每拍只计一次。护翼和收缩只统计在执行期间向起点目标实际靠近的距离。
后侧压力沿用士气感知，身后三肩距内且落后至少 0.8 肩距的在场近敌至少三名。
轮换成功需要同一接替队在撤离队前方接敌、原队脱战，随后原队完整返回在列状态。
"""
import argparse
import csv
import json
from collections import defaultdict
from math import hypot
from pathlib import Path
from types import SimpleNamespace

from measure_field_line import P


def read_orders(path):
    frames = defaultdict(dict)
    with (path / "commands.csv").open(encoding="utf-8-sig", newline="") as source:
        for row in csv.DictReader(source):
            t = round(float(row["time"]) * 4)
            squad = SimpleNamespace(**{k: int(row[k]) for k in
                "side company phase contact rear escort covering rallied living".split()},
                **{k: float(row[k]) for k in ("cx", "cz", "goal_x", "goal_z")}, order=row["decision"])
            if squad.company in frames[t] or squad.side not in (0, 1):
                raise ValueError(f"{t/4} 秒记录无效")
            frames[t][squad.company] = squad
    if not frames or list(frames) != list(range(len(frames))):
        raise ValueError("需要从开场开始的连续四分之一秒记录")
    return frames


def measure(path):
    frames = read_orders(path)
    stats = [dict(side=i, at_risk=0, active=0, shifts=0, guards=0, shifts_moved=0, guards_moved=0,
                  rotated=0, relieved=0, returned=0, reengaged=0, details=[]) for i in (0, 1)]
    for t, frame in frames.items():
        for i, s in frame.items():
            result = stats[s.side]
            old = frames.get(t-1, {}).get(i)
            if s.phase != 4 and (s.contact or s.rear):
                result["active"] += 1
                result["at_risk"] += int(s.rear >= 3)
            if old and old.order == s.order:
                continue
            if s.order in ("缩线", "护翼"):
                key = "shifts" if s.order == "缩线" else "guards"
                result[key] += 1
                initial = hypot(s.cx - s.goal_x, s.cz - s.goal_z)
                for k in range(t + 1, len(frames)):
                    new = frames[k].get(i)
                    if not new:
                        break
                    if initial - hypot(new.cx - s.goal_x, new.cz - s.goal_z) >= P:
                        result[key + "_moved"] += 1
                        break
                    if new.order != s.order:
                        break
            if s.order != "轮休":
                continue
            if s.escort < 0 or s.escort not in frame or frame[s.escort].covering != i:
                raise ValueError(f"{t/4} 秒 #{i} 轮换时无接替队")
            event = dict(start=t/4, front=i, relief=s.escort)
            result["details"].append(event)
            result["rotated"] += 1
            for k in range(t, len(frames)):
                current = frames[k].get(i)
                helper = frames[k].get(s.escort)
                if not current or current.phase == 4:
                    break
                if "intercept" not in event:
                    if not helper or helper.covering != i or current.escort != s.escort:
                        break
                    if (helper.contact and not current.contact and
                            (helper.cx - current.cx) * (1 - 2*s.side) > P and
                            hypot(helper.cx - helper.goal_x, helper.cz - helper.goal_z) < 4*P):
                        result["relieved"] += 1
                        event["intercept"] = k/4
                if current.phase == 0 and current.rallied > s.rallied:
                    if "intercept" not in event:
                        break
                    if "return" not in event:
                        result["returned"] += 1
                        event["return"] = k/4
                    if current.contact:
                        result["reengaged"] += 1
                        event["reengage"] = k/4
                        break
                elif "return" in event:
                    break
    return stats


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directories", type=Path, nargs="+")
    print(json.dumps([measure(path) for path in parser.parse_args().directories], indent=2))

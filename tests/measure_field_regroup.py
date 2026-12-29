"""python -B tests/measure_field_regroup.py 记录目录 [...]

按存活人数加权的在列队心横向跨度与接战脚点空隙是两种不同的观测。
前者剔除少于四人的残部，每军至少二十人才取中间约 80%，单位为肩距。
后者沿用原始队号，不随合编减少。内切后触敌只证明接近目标，不代表包围。
"""
import csv
import json
import sys
from itertools import groupby
from pathlib import Path
from statistics import mean

from measure_field_coordination import P, contacts, frames, has_gap, match_centres, read_commands


def measure(path):
    with (path / "commands.csv").open(encoding="utf-8-sig", newline="") as stream:
        samples = read_commands(stream)
        stream.seek(0)
        records = csv.DictReader(stream)
        merged, turns, prior = {}, [], set()
        span = [[], [], []]
        for t, batch in groupby(records, lambda row: float(row["time"])):
            turning = set()
            for row in batch:
                i = int(row["company"])
                donor = int(row.get("merged_from", -1))
                if donor >= 0:
                    if donor in samples[t] or (donor in merged and merged[donor]["to"] != i):
                        raise ValueError(f"{t} 秒处重复指挥 #{donor}")
                    merged.setdefault(donor, dict(t=t, to=i, team=int(row["side"]), size=int(row["living"])))
                if row["action"] == "1" and row["stage"] in ("2", "3"):
                    key = (i, row.get("revision"))
                    turning.add(key)
                    if key not in prior:
                        turns.append(dict(t=t, company=i, team=int(row["side"]), mark=int(row.get("flank_mark", -1))))
            prior = turning
            for side in (0, 1):
                z = sorted(s.cz for s in samples[t].values() if s.side == side and s.phase == 0
                           and s.living >= 4 for _ in range(s.living))
                if len(z) >= 20:
                    cut = len(z) // 10
                    span[0 if t < 30 else 1 if t < 50 else 2].append((z[-1-cut]-z[cut])/P)
    windows = [dict(gaps=0, samples=0, width_sum_p=sum(seq), width_samples=len(seq),
                    width_p=mean(seq) if seq else None) for seq in span]
    with (path / "trace.csv").open(encoding="utf-8-sig", newline="") as stream:
        for t, feet in frames(stream):
            if t.is_integer() and t in samples:
                match_centres(t, feet, samples[t])
            if t < 5:
                continue
            current = windows[0 if t < 30 else 1 if t < 50 else 2]
            engaged = contacts(feet)[1].values()
            for side in (0, 1):
                front = [p for p in engaged if p.team == side]
                if len(front) >= 6 and len({p.company for p in front}) >= 2:
                    current["samples"] += 1
                    current["gaps"] += int(has_gap(front, feet, side))
            for turn in turns:
                if not turn["t"] <= t < turn["t"] + 4:
                    continue
                def owner(p):
                    entry = merged.get(p.company)
                    return entry["to"] if entry and entry["t"] <= t else p.company
                reaching = sum(owner(p) == turn["company"] for p in engaged)
                turn["peak_contact_4s"] = max(turn.get("peak_contact_4s", 0), reaching)
    return dict(windows=windows, merged=merged, turns=turns)


if __name__ == "__main__":
    print(json.dumps({path: measure(Path(path)) for path in sys.argv[1:]}, indent=2))

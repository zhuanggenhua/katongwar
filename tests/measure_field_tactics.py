"""六类战例的独立观察器。python -B tests/measure_field_tactics.py --godot Godot.exe
或 --read 已完成的目录。两种模式均可加 --extended 检查另外三场长阵与两场突进。依赖现有脚点测量脚本、NumPy 和 SciPy。不改兵种与战术。
"""
import argparse
import csv
import json
from collections import defaultdict
from itertools import groupby
from math import dist
from pathlib import Path
from statistics import median
import subprocess
import tempfile
import sys

import measure_field_line as line
import measure_field_pockets as pockets
from measure_field_coordination import measure as coordination
from measure_field_relief import measure as relief

ROOT = Path(__file__).resolve().parents[1]
SCENARIOS = {
    "line1": ("--no-wing", "--seed=7349"),
    "line2": ("--no-wing", "--seed=7350"),
    "line3": ("--no-wing", "--seed=7351"),
    "reinforce1": ("--seed=7349",),
    "thrust1": ("--no-wing", "--breach", "--seed=7349"),
}

EXTRA = {**{f"checkl{i}": ("--no-wing", f"--seed={7351+i}") for i in (1, 2, 3)},
         **{f"thrust{i}": ("--no-wing", "--breach", f"--seed={7348+i}") for i in (2, 3)}}


def require(ok, reason):
    if not ok:
        raise ValueError(reason)


def run(engine, root, extended=False):
    for name, args in (SCENARIOS | EXTRA if extended else SCENARIOS).items():
        target = root / name
        target.mkdir()
        launch(engine, "field_line_tests", target / "run.log", str(target), *args)
    for name in ("field_seams_tests", "field_command_tests", "field_resolve_tests",
                 "march_breach_tests", "march_frontage_tests", "march_gate_flow_tests"):
        launch(engine, name, root / (name + ".log"))


def launch(engine, name, log, *args):
    subprocess.run([engine, "--headless", "--path", str(ROOT), "--log-file", str(log),
                    "--script", f"res://tests/{name}.gd", "--", *args, "--no-mcp"],
                   check=True, timeout=360, stdout=subprocess.DEVNULL)
    require("ERROR:" not in log.read_text(encoding="utf8"), str(log))


def observe(path):
    log = (path / "run.log").read_text(encoding="utf8").splitlines()
    require(not any("ERROR:" in x for x in log), str(path))
    summary = next(x for x in log if x.startswith("field_line PASS"))
    require(("initial=792 " if path.name == "reinforce1" else "initial=720 ") in summary, summary)
    ranks = json.loads(next(x[6:] for x in log if x.startswith("ranks ")))
    previous, wheels, routs, pairs, recovery, wall = {}, {}, [], [], [], defaultdict(dict)
    samples = 0
    with (path / "commands.csv").open(encoding="utf8") as source:
        for t, batch in groupby(csv.DictReader(source), key=lambda row: float(row["time"])):
            frame = {int(r["company"]): r for r in batch}
            samples += len(frame)
            for i, r in frame.items():
                team, phase, action, order = map(int, (r["side"], r["phase"], r["action"], r["request"]))
                require(order < 0 or order == action, f"{path} {t} #{i} order")
                if action == 1:
                    stage, mark = int(r["stage"]), int(r["flank_mark"])
                    if stage >= 2:
                        require(mark in frame and frame[mark]["phase"] == "0", f"{path} {t} withdrawal")
                    key = i, int(r["revision"])
                    w = wheels.setdefault(key, dict(company=i, start=t, stage=0, side_peak=0))
                    w["stage"] = max(w["stage"], stage)
                    if stage >= 2 and int(r["flank_contacts"]) > w["side_peak"]:
                        w.update(side_peak=int(r["flank_contacts"]), target=mark, t=t,
                                 target_contacts=int(r["target_contacts"]))
                if phase == 2 and previous.get(i) != 2:
                    point = float(r["cx"]), float(r["cz"])
                    for when, side, j, pos in routs:
                        if side == team and j != i and 0 < t-when <= 5 and dist(point, pos) < 11*line.P:
                            pairs.append(dict(side=side, first=j, second=i, start=when, end=t))
                    routs.append((t, team, i, point))
                previous[i] = phase
                if int(r["covering"]) >= 0 and r["decision"] in ("掩护", "接防", "解围"):
                    recovery.append(dict(side=team, helper=i, t=t, ward=int(r["covering"]),
                                         order=r["decision"], contact=int(r["contact"])))
                if r["stance"] == "1" and int(r["contact"]) >= 2 and t in (5, 15):
                    wall[t][i] = float(r["cx"])
    for event in pairs:
        support = [v for v in recovery if v["side"] == event["side"]
                   and v["ward"] in (event["first"], event["second"])
                   and event["end"] <= v["t"] <= event["end"]+5]
        event["response"] = support[0] if support else None
        event["cover_contact"] = next((v for v in support if v["contact"] > 0), None)
    advance = [wall[15][i]-wall[5][i] for i in wall[5].keys() & wall[15].keys()]
    with (path / "trace.csv").open(encoding="utf8") as trace:
        measured = line.measure(trace)
    return dict(args=(SCENARIOS | EXTRA)[path.name], result=summary, command_rows=samples,
                wheels=list(wheels.values()), consecutive_routs=pairs, routs=len(routs),
                wall_companies=len(advance), wall_advance_m=round(median(advance), 2) if advance else None,
                replacements=ranks["fills"], coordination=coordination(path)["teams"], relief=relief(path),
                intervals={k: measured[k]["intervals"] for k in ("bend","through","closed_together")})


def report(root, extended=False):
    cases = {name: observe(root / name) for name in SCENARIOS}
    normal = [cases[f"line{i}"] for i in range(1, 4)]
    formations = [w for case in normal for w in case["wheels"]]
    stats = [t for case in normal for t in case["coordination"]]
    rear = [t for case in normal for t in case["relief"]]
    aggregate = dict(wheels=len(formations), multi_side=sum(w["side_peak"] >= 2 for w in formations),
                     rear_risk=sum(t["at_risk"] for t in rear), active=sum(t["active"] for t in rear),
                     longest_gap_s=max(t["longest_gap_s"] for t in stats),
                     **{key: round(sum(t[key] for t in stats), 2)
                        for key in ("gap_samples", "front_samples", "long_gap_s", "isolated_company_s")})
    frames, _, explicit = pockets.read(root / "thrust1" / "trace.csv")
    require(explicit, "需要原编制编号")
    ring = pockets.report(frames)
    tests = {}
    for name in ("field_seams", "field_command", "field_resolve", "march_breach", "march_frontage", "march_gate_flow"):
        lines = (root / f"{name}_tests.log").read_text(encoding="utf8").splitlines()
        require(not any("ERROR:" in x for x in lines) and
                any(name in x and ("PASS" in x or "errors=0" in x) for x in lines), name)
        tests[name] = [x for x in lines if x.startswith((name, "team=", "corner=", "北翼 first=", "南翼 first="))]
    require(any(cases[k]["intervals"]["through"] for k in ("line1", "line2", "line3")), "无预留缺口时未见自然穿透")
    require(any(w["side_peak"] >= 2 for case in cases.values() for w in case["wheels"]), "未观测到多人侧击")
    require(any(e["cover_contact"] for case in cases.values() for e in case["consecutive_routs"]), "连续溃退后未观测到明确指定接应对象且实际接敌的分队")
    require(all(cases[k]["wall_advance_m"] and cases[k]["wall_advance_m"] > 0 and
                cases[k]["replacements"][0] > 0 for k in ("line1", "line2", "line3")), "缺少并盾推进或接替")
    logs = (root / "thrust1" / "run.log").read_text(encoding="utf8").splitlines()
    events = [s for s in logs if " #35 " in s]
    require(any("正面拦截" in s for s in events), "中央突进没有触发拦截")
    require(any(w["company"] == 35 and w["cutoff"] and 36 in w["rear_by_company"]
                for w in ring["at_least_8"]["windows"]), "未截断突进队与后援，或同队八人未持续封闭一秒")
    require(aggregate["multi_side"] >= 3, "三次常规长阵没有形成至少三次分队多人侧击")
    result = dict(normal=aggregate, cases=cases, regression=tests, drill=events, containment=ring)
    if extended:
        result["extra"] = {name: observe(root / name) for name in EXTRA}
        for name in ("thrust2", "thrust3"):
            frames, _, explicit = pockets.read(root / name / "trace.csv")
            require(explicit, f"{name} 需要原编制编号")
            result["extra"][name]["containment"] = pockets.report(frames)
    return result


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    mode = parser.add_mutually_exclusive_group(required=True)
    mode.add_argument("--godot")
    mode.add_argument("--read", type=Path)
    parser.add_argument("--extended", action="store_true")
    args = parser.parse_args()
    if args.godot:
        folder = Path(tempfile.mkdtemp(prefix="FL-Tactics-"))
        print(folder, file=sys.stderr, flush=True)
        run(args.godot, folder, args.extended)
    else:
        folder = args.read.resolve()
    print(json.dumps(report(folder, args.extended), ensure_ascii=False, indent=2))

"""同种子连续长阵线的接敌复查。每个目录由 field_line_tests.gd 生成，放在工程外。
python -B tests/measure_field_contact.py 目录1 目录2 目录3
"""
import argparse
import csv
import json
from collections import Counter
from pathlib import Path

from measure_field_coordination import measure as check_gaps
from measure_field_relief import measure as check_relief


def measure(path):
    front = check_gaps(path)["teams"]
    orders = check_relief(path)
    totals = {}
    for field in ("gap_samples", "front_samples", "isolated_company_s"):
        totals[field] = sum(side[field] for side in front)
    for field in ("at_risk", "active", "rotated", "relieved", "reengaged"):
        totals[field] = sum(side[field] for side in orders)
    totals.update(engaged_samples=0, together=0)
    with (path / "commands.csv").open(encoding="utf-8-sig", newline="") as stream:
        for row in csv.DictReader(stream):
            if not 5 <= float(row["time"]) < 30 or int(row["phase"]) != 0:
                continue
            living = int(row["living"])
            if living >= 5 and int(row["contact"]) > 0:
                totals["engaged_samples"] += 1
                totals["together"] += int(5 * int(row["main"]) >= 4 * living)
    return {"metrics": totals, "relief": orders}


def combine(paths):
    total = Counter()
    runs = []
    for path in paths:
        record = measure(path)
        record["directory"] = path.name
        runs.append(record)
        total.update(record["metrics"])
    return {"totals": dict(total), "runs": runs}


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directories", nargs="+", type=Path)
    print(json.dumps(combine(parser.parse_args().directories), indent=2, ensure_ascii=False))

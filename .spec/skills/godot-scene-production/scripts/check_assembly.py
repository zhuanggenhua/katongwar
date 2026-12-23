"""Compare design anchors to measured positions in the same Godot coordinate frame."""
import argparse
import json
import math
from pathlib import Path


def number(value, label):
    if type(value) not in (float, int) or not math.isfinite(value):
        raise ValueError(f"{label} must be a finite number")
    return value


def vector(value, label):
    if not isinstance(value, list) or len(value) != 3:
        raise ValueError(f"{label} requires XYZ")
    return [number(v, label) for v in value]


def index(rows, label):
    if not isinstance(rows, list):
        raise ValueError(f"{label} must be an array")
    anchors = {}
    for i, row in enumerate(rows):
        if not isinstance(row, dict) or set(row) - {"id", "position", "forward", "role", "collider"}:
            raise ValueError(f"invalid {label}[{i}] anchor or unrecognized field")
        for key in ("id", "role", "collider"):
            if key in row and (not isinstance(row[key], str) or not row[key].strip()):
                raise ValueError(f"invalid {label}[{i}].{key}")
        name = row["id"]
        if name in anchors:
            raise ValueError(f"duplicate {label} anchor {name}")
        item = dict(row, position=vector(row["position"], f"{name}.position"))
        if "forward" in row:
            direction = vector(row["forward"], f"{name}.forward")
            length = math.hypot(*direction)
            if not math.isfinite(length) or length == 0:
                raise ValueError(f"{name} requires a nonzero finite forward vector")
            item["forward"] = [v / length for v in direction]
        anchors[name] = item
    return anchors


def check(document):
    assembly = document["assembly"]
    if not isinstance(assembly, dict) or set(assembly) - {
            "expected", "actual", "tolerance", "angle_degrees"}:
        raise ValueError("invalid assembly or unrecognized field")
    tolerance = number(assembly.get("tolerance", 0.01), "tolerance")
    angle_limit = number(assembly.get("angle_degrees", 1.0), "angle_degrees")
    if tolerance < 0 or not 0 <= angle_limit <= 180:
        raise ValueError("negative tolerance or angle_degrees outside [0, 180]")
    expected = index(assembly["expected"], "expected")
    actual = index(assembly["actual"], "actual")
    if not expected:
        raise ValueError("at least one expected anchor is required")
    errors = []
    matches = []
    for name in sorted(expected.keys() | actual.keys()):
        if name not in actual:
            errors.append(f"{name}: missing")
            continue
        if name not in expected:
            errors.append(f"{name}: unexpected")
            continue
        a, b = expected[name], actual[name]
        gap = number(math.dist(a["position"], b["position"]), f"{name} gap")
        result = {"id": name, "distance": gap}
        if gap > tolerance and not math.isclose(gap, tolerance, rel_tol=1e-10):
            errors.append(f"{name}: position drift {gap:.6g} > {tolerance}")
        for key in ("role", "collider"):
            if a.get(key) != b.get(key):
                errors.append(f"{name}: {key} changed from {a.get(key)!r} to {b.get(key)!r}")
        if ("forward" in a) != ("forward" in b):
            errors.append(f"{name}: forward must be provided on both sides")
        elif "forward" in a:
            # Chord length preserves small rotations, including exact zero.
            angle = math.degrees(2 * math.asin(min(1.0, math.dist(a["forward"], b["forward"]) / 2)))
            result["angle_degrees"] = angle
            if angle > angle_limit and not math.isclose(angle, angle_limit, rel_tol=1e-10):
                errors.append(f"{name}: rotation {angle:.6g} > {angle_limit} degrees")
        matches.append(result)
    return {"ok": not errors, "errors": errors, "matches": matches}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("report", type=Path)
    args = parser.parse_args()
    try:
        result = check(json.loads(args.report.read_text(encoding="utf-8-sig")))
    except (OSError, ValueError, KeyError, TypeError, OverflowError) as exc:
        print(json.dumps({"ok": False, "input_error": str(exc)}))
        return 2
    print(json.dumps(result, allow_nan=False))
    return 0 if result["ok"] else 1


if __name__ == "__main__":
    raise SystemExit(main())

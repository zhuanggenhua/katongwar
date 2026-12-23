"""Offline fixed-heading perspective rig and screen-space checks. Python 3.9+."""
import argparse
import json
import math
from pathlib import Path
import re
from collections import Counter


def require(ok, message):
    if not ok:
        raise ValueError(message)


def num(x):
    require(type(x) in (int, float) and math.isfinite(x), "expected finite number")
    return float(x)


def vec(p, n=3):
    require(isinstance(p, (tuple, list)) and len(p) == n, f"expected {n} coordinates")
    return tuple(map(num, p))


def dot(a, b):
    return sum(x * y for x, y in zip(a, b))


def offset(p, v, scale):
    return tuple(x + scale * y for x, y in zip(p, v))


def basis(pitch, yaw):
    a, b = map(math.radians, (pitch, yaw))
    c, s, h, k = math.cos(a), math.sin(a), math.cos(b), math.sin(b)
    return (h, 0., -k), (-s*k, c, -s*h), (-c*k, -s, -c*h)


def from_report(data, index):
    views = data["views"]
    require(isinstance(views, list) and 0 <= index < len(views), "view index out of range")
    view = views[index]
    raw = view["camera"]
    if isinstance(raw, str):
        raw = {name: [float(n) for n in s.split(",")]
               for name, s in re.findall(r"([XYZO]):\s*\(([^)]+)\)", raw)}
    right, up, back, eye = [vec(raw[k]) for k in "XYZO"]
    yaw = math.degrees(math.atan2(-right[2], right[0]))
    pitch = math.degrees(math.atan2(back[1], math.hypot(back[0], back[2])))
    expected = basis(pitch, yaw)
    for measured, ref in zip((right, up, tuple(-x for x in back)), expected):
        require(math.dist(measured, ref) < 0.0001, "unsupported roll, skew or non-unit basis")
    return {"origin": eye, "yaw": yaw, "pitch": pitch, "fov": view["fov"], "size": view["size"]}


def intersects(eye, end, lo, hi):
    """Open segment vs. closed axis-aligned box. Ignore hits beyond the target."""
    enter, leave = 1e-7, 1 - 1e-7
    for x, y, a, b in zip(eye, end, lo, hi):
        if abs(y - x) < 1e-10:
            if not a <= x <= b:
                return False
            continue
        first, last = sorted(((a-x)/(y-x), (b-x)/(y-x)))
        enter, leave = max(enter, first), min(leave, last)
        if leave < enter:
            return False
    return True


def evaluate(cfg, cam=None):
    cam = cfg["camera"] if cam is None else cam
    w, h = vec(cam["size"], 2)
    require(min(w, h) > 0 and w.is_integer() and h.is_integer(), "invalid viewport")
    pos = vec(cam["origin"])
    yaw, pitch, fov = num(cam.get("yaw", 0)), num(cam["pitch"]), num(cam["fov"])
    end = cfg["end"]
    pitch2, fov2, zoom = num(end["pitch"]), num(end["fov"]), num(end["span_scale"])
    require(0 < pitch <= 90 and 0 < pitch2 <= 90, "pitch must be in (0,90]")
    require(0 < fov < 179 and 0 < fov2 < 179 and zoom > 0, "invalid FOV or span")
    near = num(cfg.get("near", .05))
    steps = cfg.get("samples", 9)
    seconds = num(cfg.get("seconds", 1))
    require(type(steps) is int and 2 <= steps <= 10001 and seconds > 0 and near > 0, "invalid sampling")
    minimum = num(cfg.get("min_px", 24))
    margin = num(cfg.get("margin_px", 0))
    require(minimum > 0 and 0 <= margin < min(w,h)/2, "invalid readability limits")
    right, up, fwd = basis(pitch, yaw)
    if "target" in cfg:
        target = vec(cfg["target"])
    else:
        target = offset(pos, fwd, (num(cfg.get("floor", 0)) - pos[1])/fwd[1])
    delta = offset(target, pos, -1)
    depth = dot(delta, fwd)
    require(depth > near, "target behind camera or too close")
    half = depth * math.tan(math.radians(fov/2))
    ax, ay = dot(delta, right) / half, dot(delta, up) / half
    anchor = (w/2 + ax*h/2, h/2 - ay*h/2)
    require(0 <= anchor[0] < w and 0 <= anchor[1] < h, "target outside initial viewport")
    boxes = []
    for box in cfg.get("obstacles", []):
        lo, hi = vec(box["min"]), vec(box["max"])
        require(all(a < b for a,b in zip(lo,hi)), "box min must be strictly below max")
        boxes.append((box["id"], lo, hi))
    units = []
    for obj in cfg.get("units", []):
        height, width = num(obj["height"]), num(obj["width"])
        require(min(height, width) > 0, "unit dimensions must be positive")
        units.append((obj["id"], vec(obj["foot"]), height, width))
    labels = [x[0] for x in units + boxes]
    require(all(isinstance(k, str) and k for k in labels) and len(set(labels)) == len(labels), "unique names required")

    rows, totals = [], Counter()
    for j in range(steps):
        t = j/(steps-1)
        s = t*t*(3 - 2*t)
        tilt, vfov = pitch + s*(pitch2-pitch), fov + s*(fov2-fov)
        right, up, fwd = basis(tilt, yaw)
        span = half * (1 + (zoom-1)*s)
        tan = math.tan(math.radians(vfov/2))
        distance = span/tan
        require(distance > near, "target crosses near plane")
        # Solve the eye position from the target's original image-plane coordinates.
        eye = offset(offset(offset(target, fwd, -distance), right, -ax*span), up, -ay*span)

        def pixel(point):
            direction = offset(point, eye, -1)
            z = dot(direction, fwd)
            if z <= near:
                return None
            scale = h / (2 * z * tan)
            return (w/2 + scale * dot(direction, right), h/2 - scale * dot(direction, up))

        def blockers(pt):
            return [name for name, lo, hi in boxes if intersects(eye, pt, lo, hi)]

        risks, projected = [], []
        if blockers(target):
            risks.append("target_blocked")
        if any(all(a <= x <= b for x,a,b in zip(eye,lo,hi)) for _,lo,hi in boxes):
            risks.append("camera_inside")
        for name, foot, height, width in units:
            head = offset(foot, (0,1,0), height)
            corners = [pixel(offset(point, right, d)) for point in (head, foot)
                       for d in (-width/2, width/2)]
            record = {"id":name, "risks":[]}
            projected.append(record)
            flags = record["risks"]
            if None in corners:
                flags.append("near_or_behind")
                continue
            xs, ys = zip(*corners)
            b = [min(xs), min(ys), max(xs), max(ys)]
            signed = ys[2] - ys[0]
            record.update(height_px=round(abs(signed), 3), rect=[round(v,3) for v in b])
            # A camera-parallel card with the same foot and height is a separate comparison.
            record["camera_parallel_px"] = round(height*h/(2*tan*dot(offset(foot,eye,-1),fwd)),3)
            if signed <= 0:
                flags.append("inverted")
            if abs(signed) < minimum:
                flags.append("small")
            if min(b[0], b[1], w-b[2], h-b[3]) < 0:
                flags.append("out_of_frame")
            elif min(b[0], b[1], w-b[2], h-b[3]) < margin:
                flags.append("margin")
            hits = {"foot":blockers(foot), "head":blockers(head),
                    "middle":blockers(offset(foot,(0,1,0),height/2))}
            if any(hits.values()):
                record["hits"] = hits
                flags.append("obstacle")
        drift = math.dist(pixel(target), anchor)
        if drift > .25:
            risks.append("drift")
        totals.update(risks)
        for record in projected:
            totals.update(record["risks"])
        rows.append({"at":round(seconds*t,6), "origin":[round(v,8) for v in eye],
                     "yaw":yaw, "pitch":round(tilt,6), "fov":round(vfov,6),
                     "span_at_target":round(2*span,5), "drift_px":round(drift,7),
                     "risks":risks,"units":projected})
    return {"source":cam, "target":target, "anchor_px":anchor,
            "max_drift_px":max(r["drift_px"] for r in rows),
            "risk_counts":dict(totals), "samples":rows}


def read(path):
    return json.loads(path.read_text(encoding="utf-8-sig"))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("design", type=Path)
    parser.add_argument("--report", type=Path)
    parser.add_argument("--view", type=int, default=0)
    parser.add_argument("--out", type=Path, help="new JSON path")
    parser.add_argument("--strict", action="store_true", help="exit 1 on any risk")
    args = parser.parse_args()
    try:
        cfg = read(args.design)
        require(isinstance(cfg, dict), "expected JSON object")
        if args.report:
            cfg["camera"] = from_report(read(args.report), args.view)
        elif args.view != 0:
            raise ValueError("--view requires --report")
        result = evaluate(cfg)
        data = json.dumps(result, ensure_ascii=False, indent=2, allow_nan=False)
        if args.out:
            with args.out.open("x", encoding="utf-8") as f:
                f.write(data + "\n")
            print(json.dumps({k:v for k,v in result.items() if k != "samples"},ensure_ascii=False))
        else:
            print(data)
        return int(args.strict and bool(result["risk_counts"]))
    except (ValueError, TypeError, KeyError, OSError, AttributeError, ArithmeticError) as exc:
        parser.error(str(exc))


if __name__ == "__main__":
    raise SystemExit(main())


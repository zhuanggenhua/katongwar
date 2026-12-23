"""Sample a manually annotated game timeline at a constant presentation rate."""
import argparse
import csv
import json
import math
import sys
from fractions import Fraction
from pathlib import Path

CURVES = {"linear": lambda x: x, "out": lambda x: 1 - (1-x)**3,
          "in": lambda x: x**3, "smooth": lambda x: x*x*(3-2*x)}
FIELDS = ("frame", "time_s", "source_frame", "source_s", "shot", "cut", "track", "key", "held")


def require(condition, message):
    if not condition:
        raise ValueError(message)


def integer(x, field, minimum=0):
    require(type(x) is int and x >= minimum, f"{field} must be an integer >= {minimum}")
    return x


def number(x, field):
    require(type(x) in (str, int, float), f"expected number for {field}")
    try:
        return Fraction(str(x))
    except (ValueError, ZeroDivisionError):
        raise ValueError(f"invalid number for {field}") from None


def check_fields(item, allowed, field):
    require(isinstance(item, dict), f"{field} must be an object")
    unknown = item.keys() - set(allowed.split())
    require(not unknown, f"{field}: unknown fields {sorted(unknown)}")


def named(value):
    require(isinstance(value, str) and value.strip() and value[0] not in '=-+@\r\n\t',
            f"invalid label {value!r}")
    return value


def clocks(spec, target=None):
    check_fields(spec, "fps frames start_frame tracks shots beat_tolerance_frames", "timeline")
    fps = number(spec.get("fps"), "fps")
    rate = fps if target is None else number(target, "sample fps")
    require(fps > 0 and rate > 0, "fps must be positive")
    frames = integer(spec.get("frames"), "frames", 1)
    origin = integer(spec.get("start_frame", 0), "start_frame")
    tol = number(spec.get("beat_tolerance_frames", "1/2"), "beat_tolerance_frames")
    require(tol >= 0, "negative tolerance")
    count = math.ceil(frames * rate / fps)
    return fps, rate, frames, origin, tol, count


def compile_timeline(spec, target=None):
    fps, rate, frames, origin, tol, count = clocks(spec, target)
    report = dict(fps=str(fps), frames=frames, start_frame=origin, sample_fps=str(rate),
                  samples=count, duration_s=float(frames/fps), shots=[], poses=[], issues=[])

    def event(item, end, label, minimum=1):
        start = item["frame"]
        duration = end - start
        first = math.ceil(start * rate / fps)
        visible = math.ceil(end * rate / fps) - first
        event_data = dict(name=label, frame=start, source_frame=start+origin,
                          time_s=float(start/fps), duration_frames=duration,
                          duration_s=float(duration/fps), sampled_frames=visible,
                          first_sample=first if visible else None)
        if duration < minimum:
            report["issues"].append(f"{label}: duration {duration} < {minimum}")
        if not visible:
            report["issues"].append(f"{label}: skipped at {rate} fps")
        if "beat_s" in item:
            beat = number(item["beat_s"], "beat_s")
            require(0 <= beat < frames / fps, f"{label}: beat outside clip")
            error = start - beat * fps
            event_data.update(beat_s=float(beat), error_frames=float(error),
                              error_ms=float(1000 * error / fps))
            if abs(error) > tol:
                report["issues"].append(f"{label}: beat offset {float(error):+.5g} frames")
        return event_data

    shots = spec.get("shots", [{"name": "main", "frame": 0}])
    tracks = spec.get("tracks", {})
    require(isinstance(shots, list) and shots, "expected shots")
    require(isinstance(tracks, dict), "tracks must be an object")
    require("shots" in spec or tracks, "missing tracks or shots")
    names = set()
    for i, shot in enumerate(shots):
        check_fields(shot, "name frame min_frames beat_s", "shot")
        name = named(shot.get("name"))
        require(name not in names, f"duplicate shot {name}")
        names.add(name)
        start = integer(shot.get("frame"), name)
        require((start == 0 if i == 0 else start > shots[i-1]["frame"]) and start < frames,
                f"{name}: shots must start at 0 and increase inside the clip")
    for i, shot in enumerate(shots):
        end = shots[i+1]["frame"] if i+1 < len(shots) else frames
        report["shots"].append(event(shot, end, shot["name"], integer(shot.get("min_frames", 1), "min_frames", 1)))

    channels = set()
    for track, keys in tracks.items():
        named(track)
        require(isinstance(keys, list) and keys, f"{track}: missing keys")
        end = 0
        for i, k in enumerate(keys):
            check_fields(k, "frame name values hold ease beat_s", track)
            label = track + "/" + named(k.get("name"))
            start = integer(k.get("frame"), label)
            hold = integer(k.get("hold", 1), "hold", 1)
            require(end <= start and start + hold <= frames, f"{label}: overlapping or outside clip")
            end = start + hold
            values = k.get("values")
            require(isinstance(values, dict) and values and values.keys() == keys[0]["values"].keys(),
                    f"{label}: inconsistent channels")
            for channel, value in values.items():
                require(named(channel) not in FIELDS and type(value) in (int, float) and math.isfinite(value),
                        f"{label}: invalid channel {channel}")
                if channel == "alpha":
                    require(0 <= value <= 1, f"{label}: alpha outside [0,1]")
                channels.add(channel)
            require(k.get("ease", "linear") in CURVES, f"{label}: unknown easing")
            report["poses"].append(event(k, end, label))
    return report, FIELDS + tuple(sorted(channels))


def rows(spec, target=None):
    """Use the native frame showing at each sample time. Track keys remain on the global clip timeline."""
    fps, rate, frames, origin, _, count = clocks(spec, target)
    shots = spec.get("shots", [{"name": "main", "frame": 0}])
    tracks = spec.get("tracks", {})
    cursors = dict.fromkeys(tracks, 0)
    idx, previous = 0, 0
    for n in range(count):
        f = math.floor(n * fps / rate)
        while idx+1 < len(shots) and shots[idx+1]["frame"] <= f:
            idx += 1
        base = dict(frame=n, time_s=float(n/rate), source_frame=origin+f,
                    source_s=float((origin+f)/fps), shot=shots[idx]["name"], cut=int(idx != previous))
        previous = idx
        any_active = False
        for track, keys in tracks.items():
            j = cursors[track]
            while j+1 < len(keys) and keys[j+1]["frame"] <= f:
                j += 1
            cursors[track] = j
            k = keys[j]
            last = k["frame"] + k.get("hold", 1) - 1
            if f < k["frame"] or (j+1 == len(keys) and f > last):
                continue
            any_active = True
            values = k["values"]
            if f > last:
                nxt = keys[j+1]
                u = CURVES[k.get("ease", "linear")]((f-last)/(nxt["frame"]-last))
                values = {c: v*(1-u) + nxt["values"][c]*u for c, v in values.items()}
            yield dict(base, track=track, key=k["name"] if f <= last else "",
                       held=int(k["frame"] < f <= last), **values)
        if not any_active:
            yield dict(base, track="", key="", held=0)


def unique(pairs):
    out = {}
    for key, value in pairs:
        require(key not in out, f"duplicate field {key}")
        out[key] = value
    return out


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("input", type=Path)
    p.add_argument("--sample-fps")
    p.add_argument("--csv", type=Path)
    p.add_argument("--report", type=Path)
    args = p.parse_args()
    try:
        data = json.loads(args.input.read_text("utf-8-sig"), object_pairs_hook=unique)
        report, fields = compile_timeline(data, args.sample_fps)
        result = json.dumps(report, indent=2, ensure_ascii=False, allow_nan=False)
        outputs = [f.resolve() for f in (args.csv, args.report) if f]
        require(len(set(outputs)) == len(outputs), "use distinct outputs")
        for f in outputs:
            require(f.parent.is_dir() and not f.exists(), f"use a fresh path in an existing directory: {f}")
        if args.csv:
            with args.csv.open("x", encoding="utf-8-sig", newline="") as out:
                writer = csv.DictWriter(out, fieldnames=fields)
                writer.writeheader()
                writer.writerows(rows(data, args.sample_fps))
        if args.report:
            with args.report.open("x", encoding="utf-8") as out:
                out.write(result + "\n")
            print(f"{report['samples']} samples, {len(report['issues'])} issues")
            for item in report["issues"]:
                print(item)
        else:
            print(result)
        return 2 if report["issues"] else 0
    except (TypeError, OverflowError, OSError, ValueError) as err:
        print(err, file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main())

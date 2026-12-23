"""从同一坐标系的双挂点采样构造可回放的拖尾网格。仅用 Python 标准库。"""
import argparse
import json
import math
from pathlib import Path
import sys


def finite(value):
    if type(value) not in (int, float) or not math.isfinite(value):
        raise ValueError("时间和坐标必须是有限数值")
    return value


def samples(doc, inner="blade_base", outer="blade_tip"):
    """支持等间隔三维 tracks，或显式时间的 samples。时间单位为秒。"""
    if "samples" in doc:
        rows = doc["samples"]
    else:
        rate = finite(doc["rate"])
        a, b = (doc["tracks"][key]["pos"] for key in (inner, outer))
        if rate <= 0 or len(a) != len(b) or len(a) % 3:
            raise ValueError("需要正采样率和等长 xyz 轨道")
        rows = [{"t": i / (3 * rate), "a": a[i:i+3], "b": b[i:i+3]}
                for i in range(0, len(a), 3)]
    result = []
    for row in rows:
        t = finite(row["t"])
        if result and t <= result[-1][0]:
            raise ValueError("采样时间必须严格递增")
        a, b = (tuple(map(finite, row[key])) for key in ("a", "b"))
        if len(a) != 3 or len(b) != 3:
            raise ValueError("每个挂点需要 xyz 三个坐标")
        cut = row.get("cut", False)
        if not isinstance(cut, bool):
            raise ValueError("cut 必须是布尔值")
        result.append((t, a, b, cut))
    if len(result) < 2:
        raise ValueError("至少需要两次采样")
    return result


def strip(rows, time, duration, start_time=None):
    """向过去取样。遇到 cut 截断，端点插值，不在区间以外补姿态。"""
    if finite(duration) <= 0 or not rows[0][0] <= finite(time) <= rows[-1][0]:
        raise ValueError("拖尾时长需大于零，求值时间需在轨道范围内")
    oldest = max(time-duration, rows[0][0])
    if start_time is not None:
        oldest = max(oldest, finite(start_time))
    points = []
    distance = 0.0
    # 从新到旧遍历，U 按两边平均弧长，age 仅由时间决定。
    for i in range(len(rows)-1, 0, -1):
        t1, a1, b1, cut = rows[i]
        t0, a0, b0, _ = rows[i-1]
        if t0 >= time:
            continue
        if t1 <= oldest or time <= oldest or cut:
            break
        start = max(t0, oldest)
        end = min(t1, time)
        for t in ([start] if points else [end, start]):
            f = (t-t0)/(t1-t0)
            a, b = ([x+(y-x)*f for x, y in zip(lo, hi)]
                    for lo, hi in ((a0, a1), (b0, b1)))
            if points:
                prev = points[-1]
                step = (math.dist(prev[1], a) + math.dist(prev[2], b)) * .5
                if step == 0:
                    # 停住后让最后一次运动继续变旧，避免亮头原地常驻。
                    if len(points) == 1:
                        points[0] = (t, a, b, distance)
                    continue
                distance += step
            points.append((t, a, b, distance))
    vertices, indices = [], []
    if distance:
        for t, a, b, d in points:
            k = len(vertices)
            for v, xyz in enumerate((a, b)):
                vertices.append([*xyz, d/distance, v, min(1., (time-t)/duration)])
            if k:
                indices.extend([k-2, k-1, k, k, k-1, k+1])
    return {"time": time, "length": distance, "vertices": vertices, "indices": indices}


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("source", help="轨道 JSON 路径，- 表示标准输入")
    p.add_argument("--time", type=float, required=True, help="动作本地时钟，秒")
    p.add_argument("--duration", type=float, required=True, help="保留的运动历史，秒")
    p.add_argument("--start", type=float, help="最早发射的动作时刻，秒")
    p.add_argument("--inner", default="blade_base")
    p.add_argument("--outer", default="blade_tip")
    args = p.parse_args()
    try:
        raw = sys.stdin.buffer.read() if args.source == "-" else Path(args.source).read_bytes()
        rows = samples(json.loads(raw), args.inner, args.outer)
        print(json.dumps(strip(rows, args.time, args.duration, args.start), allow_nan=False))
    except (ValueError, TypeError, KeyError, OSError, OverflowError) as err:
        p.error(str(err))


if __name__ == "__main__":
    main()

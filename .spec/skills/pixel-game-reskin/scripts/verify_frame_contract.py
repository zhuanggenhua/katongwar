"""Check one-to-one animation manifests exported from actual consumers.

Each JSON file has an "animations" object mapping direction/action names to
{"fps": number, "loop": bool, "frames": [{"image": path, "rect": [x,y,w,h],
"duration": number, "anchor": [x,y], "source_index": integer}, ...]}.
Paths are resolved relative to the respective JSON file.
"""
import argparse
import json
from pathlib import Path

from PIL import Image


def load_manifest(path):
    data = json.loads(path.read_text(encoding="utf-8-sig"))
    return data["animations"]


def check(reference_path, candidate_path, anchor_tolerance=3):
    reference = load_manifest(reference_path)
    candidate = load_manifest(candidate_path)
    errors = []
    if set(reference) != set(candidate):
        errors.append(f"animation names differ: original={sorted(reference)} candidate={sorted(candidate)}")
    for name in reference.keys() & candidate.keys():
        old, new = reference[name], candidate[name]
        for key in ("fps", "loop"):
            if old[key] != new[key]:
                errors.append(f"{name}: {key} differs: {old[key]} vs {new[key]}")
        if len(old["frames"]) != len(new["frames"]):
            errors.append(f"{name}: frame count differs: {len(old['frames'])} vs {len(new['frames'])}")
        for index, (a, b) in enumerate(zip(old["frames"], new["frames"])):
            label = f"{name} frame {index + 1}"
            for field in ("duration", "anchor", "source_index"):
                if a[field] != b[field]:
                    errors.append(f"{label}: {field} differs: {a[field]} vs {b[field]}")
            if a["rect"][2:] != b["rect"][2:]:
                errors.append(f"{label}: cell size differs: {a['rect'][2:]} vs {b['rect'][2:]}")
            bounds = {}
            for frame, base, kind in ((a, reference_path.parent, "original"), (b, candidate_path.parent, "candidate")):
                path = base / frame["image"]
                try:
                    with Image.open(path) as image:
                        x, y, w, h = frame["rect"]
                        if min(x, y) < 0 or min(w, h) <= 0 or x + w > image.width or y + h > image.height:
                            errors.append(f"{label}: {kind} rect outside image")
                        else:
                            alpha = image.convert("RGBA").crop((x, y, x + w, y + h)).getchannel("A")
                            box = alpha.point(lambda value: 255 if value >= 128 else 0).getbbox()
                            if box is None:
                                errors.append(f"{label}: {kind} frame is transparent")
                            else:
                                bounds[kind] = box
                except (OSError, ValueError) as exc:
                    errors.append(f"{label}: cannot read {kind} image: {exc}")
            if a["rect"][2:] == b["rect"][2:] and len(bounds) == 2:
                original, replacement = bounds["original"], bounds["candidate"]
                center_shift = abs((original[0] + original[2] - replacement[0] - replacement[2]) / 2)
                bottom_shift = abs(original[3] - replacement[3])
                if center_shift > anchor_tolerance or bottom_shift > anchor_tolerance:
                    errors.append(f"{label}: silhouette center/bottom shifts {center_shift:g}/{bottom_shift:g} pixels (limit {anchor_tolerance})")
    return errors


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("reference", type=Path)
    parser.add_argument("candidate", type=Path)
    parser.add_argument("--anchor-tolerance", type=float, default=3,
                        help="Maximum silhouette center and bottom difference in pixels")
    args = parser.parse_args()
    errors = check(args.reference, args.candidate, args.anchor_tolerance)
    print(json.dumps({"passed": not errors, "errors": errors}, ensure_ascii=False, indent=2))
    raise SystemExit(bool(errors))


if __name__ == "__main__":
    main()

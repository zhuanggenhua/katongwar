"""Split a generated transparent VFX sheet without moving pixels or altering alpha."""
import argparse
import json
from pathlib import Path

from PIL import Image


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path)
    parser.add_argument("output", type=Path, help="new output directory")
    parser.add_argument("--grid", nargs=2, type=int, required=True, metavar=("COLS", "ROWS"))
    parser.add_argument("--pivot", nargs=2, type=int, required=True, metavar=("X", "Y"))
    parser.add_argument("--durations", nargs="+", type=int, required=True, metavar="MS")
    args = parser.parse_args()
    cols, rows = args.grid
    with Image.open(args.source) as image:
        if image.format != "PNG":
            parser.error("expected a PNG sheet")
        if min(cols, rows) <= 0 or image.width % cols or image.height % rows:
            parser.error("grid must divide the image into equal cells")
        width, height = image.width // cols, image.height // rows
        x, y = args.pivot
        if not (0 <= x < width and 0 <= y < height):
            parser.error("pivot must be within the cell")
        if min(args.durations) <= 0 or len(args.durations) > rows * cols:
            parser.error("supply one positive duration per used cell")
        sheet = image.convert("RGBA")
    if sheet.getchannel("A").getextrema()[0] == 255:
        parser.error("sheet is opaque; check alpha before slicing")
    frames = []
    for index in range(cols * rows):
        left, top = index % cols * width, index // cols * height
        frame = sheet.crop((left, top, left + width, top + height))
        if index < len(args.durations):
            frames.append(frame)
        elif frame.getchannel("A").getbbox():
            parser.error("unused trailing cells must be transparent")
    if args.output.exists():
        parser.error("choose a new output directory")
    args.output.mkdir(parents=True)
    manifest = {"frameSize": [width, height], "pivotPx": args.pivot, "frames": []}
    for index, (frame, duration) in enumerate(zip(frames, args.durations)):
        filename = f"frame-{index:03}.png"
        frame.save(args.output / filename)
        manifest["frames"].append({"file": filename, "durationMs": duration})
    (args.output / "frames.json").write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")


if __name__ == "__main__":
    main()

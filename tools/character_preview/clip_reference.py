"""Import the Astral Finish sequence from a local copy of tj5VxtV-3aM."""
import argparse
import json
from pathlib import Path
import subprocess
from tempfile import TemporaryDirectory

CACHE = Path(__file__).resolve().parents[2] / ".cache/character_preview/dance"
START, LENGTH = 39.35, 9.80


def probe(path):
    data = json.loads(subprocess.check_output([
        "ffprobe", "-v", "error", "-select_streams", "v:0",
        "-show_entries", "stream=width,height:format=duration", "-of", "json", str(path)
    ]))
    track = data["streams"][0]
    return track["width"], track["height"], float(data["format"]["duration"])


def prepare(source, folder=CACHE):
    source = source.resolve(strict=True)
    width, height, duration = probe(source)
    if width < 1280 or height < 720 or duration < START + LENGTH:
        raise ValueError("请使用至少 1280×720、包含完整时间段的原片。")
    folder.mkdir(parents=True, exist_ok=True)
    target = folder / "red_reaper.webm"
    if target.resolve() == source:
        raise ValueError("输入文件与输出路径重复。")
    with TemporaryDirectory(dir=folder) as work:
        clip = Path(work) / target.name
        subprocess.run([
            "ffmpeg", "-nostdin", "-v", "error", "-xerror", "-ss", str(START),
            "-i", str(source), "-t", str(LENGTH), "-map", "0:v:0", "-an", "-sn",
            "-dn", "-map_metadata", "-1", "-fps_mode", "passthrough",
            "-c:v", "libvpx-vp9", "-row-mt", "1", "-threads", "4", "-cpu-used", "4",
            "-g", "1", "-crf", "14", "-b:v", "0", "-pix_fmt", "yuv420p", str(clip)
        ], check=True)
        w, h, length = probe(clip)
        if (width, height) != (w, h) or abs(length - LENGTH) > 0.06:
            raise ValueError("剪辑尺寸或时长异常，已保留旧片段。")
        clip.replace(target)
    return target


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path)
    print(prepare(parser.parse_args().source))

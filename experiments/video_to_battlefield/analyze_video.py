"""用固定版本的上游工具分析本地场景视频，缓存默认写在系统临时目录。"""

from __future__ import annotations

import argparse
from pathlib import Path
import subprocess
import sys
import tempfile


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("video", type=Path, help="已下载的原生视频路径")
    parser.add_argument("--out", type=Path, help="抽帧缓存目录；不放入正式资源")
    parser.add_argument("--every", type=float, default=0.25)
    args = parser.parse_args()
    if not args.video.is_file():
        parser.error(f"视频不存在：{args.video}")
    if args.every <= 0:
        parser.error("采样间隔必须大于零")
    output = args.out or Path(tempfile.gettempdir()) / "ForestLegions-video-to-battlefield" / args.video.stem
    upstream = Path(__file__).parent / "vendor" / "video-to-game" / "study_video.py"
    return subprocess.run(
        [sys.executable, str(upstream), str(args.video.resolve()), "-o", str(output), "--every", str(args.every)],
        check=False,
    ).returncode


if __name__ == "__main__":
    raise SystemExit(main())

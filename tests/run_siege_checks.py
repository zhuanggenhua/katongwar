"""在正式工程中依次运行东门攻城的局部与整场检查。日志只留在系统临时目录。"""
import argparse
import re
import subprocess
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SUITES = ("slots", "support", "elastic", "breakthrough", "gate_flow", "frontage",
          "ranks", "tactics", "siege", "breach", "motion")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", type=Path, help="缺省读取 Run3DPrototype.cmd 的 ENGINE")
    engine = parser.parse_args().godot
    if engine is None:
        launch = (ROOT / "Run3DPrototype.cmd").read_text("utf-8")
        setting = re.search(r'(?im)^set "ENGINE=([^"]+)"', launch)
        if not setting:
            parser.error("未找到工程引擎，请指定 --godot")
        engine = Path(setting[1])
        console = engine.with_name(engine.stem + "_console.exe")
        if console.is_file():
            engine = console
    if not engine.is_file():
        parser.error(f"找不到 {engine}")
    out = Path(tempfile.mkdtemp(prefix="ForestLegions-siege-"))
    print(f"{engine}\n{out}", flush=True)
    failed = []
    for name in SUITES:
        log = out / f"{name}.log"
        args = [str(engine.resolve()), "--headless", "--path", str(ROOT),
                "--log-file", str(log), "--script", f"res://tests/march_{name}_tests.gd",
                "--", "--no-mcp"]
        result = subprocess.run(args, cwd=ROOT, capture_output=True,
                                creationflags=getattr(subprocess, "CREATE_NO_WINDOW", 0))
        message = log.read_text("utf-8", errors="replace") if log.exists() else ""
        marker = {"support": "rear support errors=0",
                  "breakthrough": "march_breakthrough cases=26 errors=0"}.get(name, f"march_{name} PASS")
        if result.returncode or marker not in message or "ERROR:" in message:
            failed.append(name)
            print(name, "FAIL", message[-1200:], result.stderr.decode(errors="replace")[-500:], flush=True)
        else:
            print(message.strip().splitlines()[-1], flush=True)
    print(f"{len(SUITES) - len(failed)}/{len(SUITES)}", *failed)
    return int(bool(failed))


if __name__ == "__main__":
    raise SystemExit(main())

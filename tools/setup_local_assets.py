"""在当前工作区用本地素材包准备会战资源。"""

import argparse
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tarfile


ROOT = Path(__file__).resolve().parents[1]
WORLD_PACKAGE = "2D Minimal World - Forest Village.unitypackage"
CHARACTER_PACKAGE = "2D Minimal - Character Maker 1.1.0.unitypackage"
DEFAULT_GODOT = "D:/GodotEngine/Godot_v4.7.2-stable_win64_console.exe"
UNIT_SCENES = tuple(
    ROOT / "scenes/units" / f"character_{role}.tscn"
    for role in (1, 3, 5, 6)
)
NATIVE_ASSETS = ROOT / "assets/character_maker"
GENERATED_FILES = (
    *UNIT_SCENES,
    NATIVE_ASSETS / "animations/native_library.tres",
    NATIVE_ASSETS / "atlas/parts.png",
    NATIVE_ASSETS / "conversion_report.json",
)


def restore_world(package: Path) -> None:
    manifest = json.loads((ROOT / "assets/source_manifest.json").read_text(encoding="utf-8"))
    destinations = {
        row["original"]: ROOT / row["destination"]
        for row in manifest
        if row["source"] == WORLD_PACKAGE
    }
    missing = {name: path for name, path in destinations.items() if not path.is_file()}
    if not missing:
        return

    with tarfile.open(package, "r:gz") as archive:
        sources = {}
        for member in archive.getmembers():
            if member.isfile() and member.name.endswith("/pathname"):
                with archive.extractfile(member) as file:
                    name = file.read().decode("utf-8").splitlines()[0].strip("\x00")
                if name in missing:
                    sources[name] = archive.getmember(member.name.removesuffix("pathname") + "asset")
        unavailable = missing.keys() - sources.keys()
        if unavailable:
            raise ValueError("地图素材包缺少所需资源：" + ", ".join(sorted(unavailable)))
        for name, destination in missing.items():
            destination.parent.mkdir(parents=True, exist_ok=True)
            with archive.extractfile(sources[name]) as source, destination.open("wb") as output:
                shutil.copyfileobj(source, output)


def main() -> None:
    args = argparse.ArgumentParser(description=__doc__)
    args.add_argument("package_dir", type=Path, help="两个 .unitypackage 所在目录")
    args.add_argument("--godot", default=os.environ.get("GODOT_PATH", DEFAULT_GODOT), help="Godot 命令行程序")
    args.add_argument("--font", type=Path, default=Path(os.environ.get("WINDIR", "C:/Windows")) / "Fonts/msyh.ttc")
    options = args.parse_args()

    character_package = options.package_dir / CHARACTER_PACKAGE
    world_package = options.package_dir / WORLD_PACKAGE
    local_font = ROOT / "assets/fonts/ui.ttc"
    for path in (character_package, world_package, local_font if local_font.is_file() else options.font):
        if not path.is_file():
            args.error(f"找不到必需文件：{path}")

    restore_world(world_package)
    subprocess.run(
        [options.godot, "--headless", "--path", str(ROOT), "--script", "res://tools/build_road_surface.gd", "--", "--no-mcp"],
        check=True,
    )
    if not local_font.is_file():
        local_font.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(options.font, local_font)

    if not all(file.is_file() for file in GENERATED_FILES):
        if any(file.exists() for file in GENERATED_FILES):
            args.error("角色导入结果不完整，请从干净检出运行，以保留已有的本地角色资源。")
        UNIT_SCENES[0].parent.mkdir(parents=True, exist_ok=True)
        subprocess.run(
            [sys.executable, str(ROOT / "tools/import_character_maker.py"), str(character_package)],
            env={**os.environ, "GODOT_PATH": options.godot},
            check=True,
        )
    else:
        subprocess.run(
            [options.godot, "--headless", "--path", str(ROOT), "--editor", "--import", "--quit", "--", "--no-mcp"],
            check=True,
        )
    print("本地素材已准备。可通过 Run.cmd 启动正式会战。")


if __name__ == "__main__":
    main()

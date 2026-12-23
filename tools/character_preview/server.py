"""Loopback-only character preview, backed by the formal Godot project.

No Python packages are needed. Derived generations are published atomically;
clients can finish reading the preceding generation while a new one builds.
"""

from __future__ import annotations

import argparse
import copy
import hashlib
import json
import math
import mimetypes
import os
from pathlib import Path
from pathlib import PurePosixPath, PureWindowsPath
import re
import shutil
import subprocess
import sys
import tempfile
import threading
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.error import URLError
from urllib.parse import unquote, urlsplit
from urllib.request import urlopen


TOOL = Path(__file__).resolve().parent
PROJECT = TOOL.parents[1]
CACHE = PROJECT / ".cache" / "character_preview"
DEFAULT_GODOT = Path("D:/GodotEngine/Godot_v4.7.2-stable_win64_console.exe")
SOURCE_SUFFIXES = {
    ".gd", ".gdshader", ".tscn", ".tres", ".res", ".png", ".jpg", ".jpeg",
    ".webp", ".gif", ".svg", ".json", ".uid", ".wav", ".ogg", ".ttf", ".otf", ".ttc",
}
# Standalone terrain demo rewrites its three generated TileSets together.
# Track the whole group again if a preview input links to any of them.
TERRAIN_DEMO = (
    "scenes/fortress_terrain_demo.tscn",
    "assets/tilesets/fortress_forest_field.res",
    "assets/tilesets/fortress_forest_road.res",
    "assets/tilesets/fortress_cobblestone.res",
)
SCRIPT_ERRORS = ("SCRIPT ERROR:", "Parse Error:", "Failed to load script", "ERROR:")
BUILD_MODE = "headless-characters-verified-gpu-reuse-v1"
GPU_IDS = ("battle_arrow", "tower_arrow", "battle_hit", "battle_block", "shockwave")
GPU_PROOF_VERSION = 1
# Full character export now validates continuous models against all eight source
# directions at every phase; keep a separate bounded budget from resource import.
CHARACTER_EXPORT_TIMEOUT_SECONDS = 600


def _sha256(path: Path) -> str:
    with path.open("rb") as source:
        return hashlib.file_digest(source, "sha256").hexdigest() if hasattr(hashlib, "file_digest") else hashlib.sha256(source.read()).hexdigest()


def _json_hash(value: object) -> str:
    return hashlib.sha256(json.dumps(value, ensure_ascii=False, sort_keys=True,
                                     separators=(",", ":")).encode("utf-8")).hexdigest()


def _relative_path(relative: str) -> PurePosixPath:
    path = PurePosixPath(relative)
    if not relative or path.is_absolute() or any(p in (".", "..") for p in path.parts) or "\\" in relative or ":" in relative:
        raise ValueError(f"非法派生相对路径：{relative}")
    return path


def _under(root: Path, relative: str) -> Path:
    path = (root / _relative_path(relative)).resolve()
    if not path.is_relative_to(root.resolve()):
        raise ValueError(f"路径越界：{relative}")
    return path


def _hash_sequence(hashes: dict[str, str]) -> str:
    """The legacy Windows project fingerprint, including path-component ordering."""
    digest = hashlib.sha256()
    for relative in sorted(hashes, key=PureWindowsPath):
        _relative_path(relative)
        value = hashes[relative]
        if not re.fullmatch(r"[0-9a-f]{64}", value):
            raise ValueError(f"无效来源摘要：{relative}")
        digest.update(relative.encode("utf-8"))
        digest.update(bytes.fromhex(value))
    return digest.hexdigest()


def gpu_dependency_hashes() -> dict[str, str]:
    """Conservative scene/resource/class closure for the five fixed GPU samples.

    The renderer and project config are hashed in full. The renderer's optional
    Hit screenshot audit is not a catalog effect. Fonts/audio never enter these
    samples: all HUDs are hidden and the shockwave viewport is at (-10000,-10000).
    Their consumer scripts/scenes remain dependencies.
    """
    classes = {}
    for script in (PROJECT / "scripts").rglob("*.gd"):
        match = re.search(r"^class_name\s+(\w+)", script.read_text(encoding="utf-8"), re.M)
        if match:
            classes[match[1]] = script
    hashes = {p.relative_to(PROJECT).as_posix(): _sha256(p) for p in
              (PROJECT / "project.godot", TOOL / "render_effects.gd")}
    queue = [PROJECT / "scripts/tactical_overlay.gd", PROJECT / "scenes/battle.tscn"]
    nonvisual = {".ttc", ".ttf", ".otf", ".wav", ".ogg"}
    while queue:
        path = queue.pop().resolve()
        if not path.is_relative_to(PROJECT.resolve()):
            raise ValueError(f"GPU来源越出正式工程：{path}")
        relative = path.relative_to(PROJECT).as_posix()
        if relative in hashes or path.suffix.lower() in nonvisual:
            continue
        hashes[relative] = _sha256(path)
        if path.suffix.lower() not in {".gd", ".gdshader", ".tscn", ".tres", ".json"}:
            continue
        text = path.read_text(encoding="utf-8")
        for resource in re.findall(r'''["'](res://[^"'\r\n]+)["']''', text):
            name = resource[6:].split("#")[0]
            if "%" in name:
                pattern = re.sub(r"%[sdif]", "*", name)
                matches = list(PROJECT.glob(pattern))
                if not matches:
                    raise ValueError(f"无法核实GPU动态资源：{resource}")
                queue.extend(matches)
            else:
                queue.append(_under(PROJECT, name))
        if path.suffix.lower() == ".gd":
            queue.extend(script for name, script in classes.items()
                         if re.search(r"\b" + name + r"\b", text))
    return hashes


def _generation_location(manifest: dict) -> tuple[Path, str]:
    effects = {item["id"]: item for item in manifest.get("effects", [])}
    prefixes = set()
    for identity in GPU_IDS:
        if identity not in effects:
            raise ValueError(f"缺失已生成GPU样本：{identity}")
        for clip in effects[identity]["clips"]:
            match = re.fullmatch(r"(/data/generations/([^/]+))/clips/[^/]+/[^/]+\.json", clip["url"])
            if not match:
                raise ValueError(f"GPU样本不属于独立派生代：{clip['url']}")
            prefixes.add(match.group(1))
    if len(prefixes) != 1:
        raise ValueError("GPU样本混用多个派生代。")
    prefix = prefixes.pop()
    return _under(CACHE, prefix.removeprefix("/data/")), prefix


def _generation_resource(root: Path, prefix: str, url: str) -> tuple[str, Path]:
    if not url.startswith(prefix + "/"):
        raise ValueError(f"资源越出当前派生代：{url}")
    relative = unquote(url[len(prefix) + 1:])
    return relative, _under(root, relative)


def _gpu_payload(manifest: dict, root: Path, prefix: str) -> tuple[list[dict], dict, dict[str, str]]:
    effects = {item["id"]: item for item in manifest.get("effects", [])}
    selected, textures, artifacts = [], {}, {}
    for identity in GPU_IDS:
        item = effects.get(identity)
        if not item or len(item.get("clips", [])) != 1:
            raise ValueError(f"GPU样本目录缺失或不完整：{identity}")
        selected.append(copy.deepcopy(item))
        for clip in item["clips"]:
            relative, file = _generation_resource(root, prefix, clip["url"])
            data = _read_json(file)
            if not data.get("frames") or len(data["frames"]) != clip["frameCount"]:
                raise ValueError(f"GPU帧采样不完整：{identity}")
            for field in ("id", "fps", "duration", "loop"):
                if data.get(field) != clip.get(field):
                    raise ValueError(f"GPU目录与片段不符：{identity}/{field}")
            artifacts[relative] = _sha256(file)
            for frame in data["frames"]:
                for draw in frame["draws"]:
                    texture_id = draw.get("texture")
                    if not texture_id:
                        continue
                    if texture_id in textures:
                        continue
                    texture = manifest["textures"][texture_id]
                    tex_relative, tex_file = _generation_resource(root, prefix, texture["url"])
                    header = tex_file.read_bytes()[:24]
                    if header[:8] != b"\x89PNG\r\n\x1a\n" or (int.from_bytes(header[16:20], "big"), int.from_bytes(header[20:24], "big")) != (texture["width"], texture["height"]):
                        raise ValueError(f"GPU纹理尺寸或格式不符：{texture_id}")
                    textures[texture_id] = copy.deepcopy(texture)
                    artifacts[tex_relative] = _sha256(tex_file)
    return selected, textures, artifacts


def _rebase(value: object, old: str, new: str) -> object:
    if isinstance(value, dict):
        return {key: _rebase(item, old, new) for key, item in value.items()}
    if isinstance(value, list):
        return [_rebase(item, old, new) for item in value]
    if isinstance(value, str) and value.startswith(old + "/"):
        return new + value[len(old):]
    return value


def _gpu_catalog_hash(items: list[dict], textures: dict, prefix: str) -> str:
    return _json_hash(_rebase({"effects": items, "textures": textures}, prefix, ""))


def _windows_background() -> dict:
    if os.name != "nt":
        return {}
    startup = subprocess.STARTUPINFO()
    startup.dwFlags |= subprocess.STARTF_USESHOWWINDOW
    startup.wShowWindow = subprocess.SW_HIDE
    return {"startupinfo": startup, "creationflags": subprocess.CREATE_NO_WINDOW}


def _read_json(path: Path) -> dict:
    return json.loads(path.read_text(encoding="utf-8"))


class PreviewState:
    def __init__(self, godot: Path, gpu_bootstrap: Path | None = None):
        self.godot = godot.resolve()
        self.gpu_bootstrap = gpu_bootstrap.resolve() if gpu_bootstrap else None
        self.lock = threading.RLock()
        self.hash_lock = threading.Lock()
        self.building = False
        self.error: str | None = None
        self.log_directory: str | None = None
        self.stage = ""
        self._file_hashes: dict[str, tuple[int, int, str]] = {}
        self._demo_links: dict[str, tuple[str, bool]] = {}
        self._last_fingerprint: tuple[float, str] = (0, "")

    def _links_demo(self, path: Path, force: bool) -> bool:
        stat = path.stat()
        key = str(path)
        stamp = f"{stat.st_mtime_ns}:{stat.st_size}"
        cached = self._demo_links.get(key)
        if not force and cached and cached[0] == stamp:
            return cached[1]
        data = path.read_bytes()
        linked = any(Path(name).name.encode() in data for name in TERRAIN_DEMO)
        self._demo_links[key] = stamp, linked
        return linked

    def fingerprint(self, force: bool = False) -> str:
        with self.hash_lock:
            if not force and time.monotonic() - self._last_fingerprint[0] < 2:
                return self._last_fingerprint[1]
            sources = [PROJECT / "project.godot", TOOL / "export.gd", TOOL / "render_effects.gd", TOOL / "direction_model.gd", TOOL / "server.py"]
            for directory in ("scripts", "scenes", "data", "assets"):
                sources.extend(p for p in (PROJECT / directory).rglob("*")
                               if p.is_file() and p.suffix.lower() in SOURCE_SUFFIXES)
            for directory in ("fixtures", "references"):
                sources.extend(p for p in (TOOL / directory).rglob("*")
                               if p.is_file() and p.suffix.lower() in SOURCE_SUFFIXES)
            demo = {PROJECT / name for name in TERRAIN_DEMO}
            inputs = [path for path in sources if path not in demo]
            if not any(self._links_demo(path, force) for path in inputs
                       if path.suffix.lower() in {".gd", ".tscn", ".tres", ".json", ".godot", ".res"}):
                sources = inputs
            digest = hashlib.sha256()
            for path in sorted(sources):
                relative = path.relative_to(PROJECT).as_posix()
                stat = path.stat()
                previous = self._file_hashes.get(relative)
                signature = (stat.st_mtime_ns, stat.st_size)
                if not force and previous and previous[:2] == signature:
                    content_hash = previous[2]
                else:
                    content_hash = hashlib.sha256(path.read_bytes()).hexdigest()
                    self._file_hashes[relative] = (*signature, content_hash)
                digest.update(relative.encode("utf-8"))
                digest.update(bytes.fromhex(content_hash))
            result = digest.hexdigest()
            self._last_fingerprint = (time.monotonic(), result)
            return result

    def status(self) -> dict:
        try:
            manifest = _read_json(CACHE / "manifest.json")
        except (OSError, ValueError):
            manifest = {}
        try:
            stale = manifest.get("sourceFingerprint") != self.fingerprint()
        except OSError as error:
            stale = True
            with self.lock:
                self.error = f"无法读取正式工程素材：{error}"
        with self.lock:
            return {"building": self.building, "stale": stale, "error": self.error,
                    "generatedAt": manifest.get("generatedAt"), "stage": self.stage,
                    "portraitVersions": {p.stem: str(p.stat().st_mtime_ns)
                                         for p in (TOOL / "art").glob("ruby_*.png")},
                    "logDirectory": self.log_directory, "project": str(PROJECT),
                    "gpuEffectsStatus": manifest.get("gpuEffectsStatus"),
                    "pendingGpuEffects": manifest.get("gpuEffectsStatus", {}).get("pendingEffects", []),
                    "service": "forest-legions-character-preview-v1", "buildMode": BUILD_MODE}

    def start_build(self, only_if_stale: bool = False) -> bool:
        with self.lock:
            if self.building:
                return False
            if only_if_stale and not self.status()["stale"]:
                return False
            self.building, self.error = True, None
            threading.Thread(target=self._build, name="godot-preview-export", daemon=True).start()
            return True

    def _godot(self, arguments: list[str], log_path: Path, timeout: int = 180) -> None:
        if "--headless" not in arguments:
            raise RuntimeError("角色预览构建仅允许无窗口Godot；GPU渲染须走另行授权的入口。")
        with log_path.open("w", encoding="utf-8") as log:
            result = subprocess.run([str(self.godot), "--path", str(PROJECT), *arguments],
                                    cwd=PROJECT, stdin=subprocess.DEVNULL, stdout=log,
                                    stderr=subprocess.STDOUT, timeout=timeout,
                                    **_windows_background())
        output = log_path.read_text(encoding="utf-8", errors="replace")
        if result.returncode != 0 or any(marker in output for marker in SCRIPT_ERRORS):
            lines = output.splitlines()
            relevant = "\n".join(lines[-24:])
            raise RuntimeError(f"Godot阶段失败（退出码{result.returncode}），日志：{log_path}\n{relevant}")

    def _reuse_gpu(self, manifest: dict, output: Path, prefix: str, *, allow_historical: bool = False) -> None:
        cached = _read_json(CACHE / "manifest.json")
        prior_root, prior_prefix = _generation_location(cached)
        items, textures, artifacts = _gpu_payload(cached, prior_root, prior_prefix)
        catalog = _gpu_catalog_hash(items, textures, prior_prefix)
        dependencies = gpu_dependency_hashes()
        proof = cached.get("gpuEffectsProvenance")
        if not proof:
            if self.gpu_bootstrap is None:
                raise ValueError("旧GPU样本没有可验证的来源基线；请提供一次性--gpu-bootstrap审计记录。不会启动GPU回退渲染。")
            audit = _read_json(self.gpu_bootstrap)
            if (audit.get("schemaVersion") != GPU_PROOF_VERSION
                    or audit.get("sourceFingerprint") != cached.get("sourceFingerprint")
                    or _hash_sequence(audit["sourceHashes"]) != cached["sourceFingerprint"]
                    or audit.get("sourceManifestHash") != _json_hash(cached)
                    or audit.get("effectIds") != list(GPU_IDS)
                    or audit.get("artifactHashes") != artifacts
                    or audit.get("gpuCatalogHash") != catalog):
                raise ValueError("GPU首次迁移审计未能还原旧代来源/目录/产物。")
            proof = {"schemaVersion": GPU_PROOF_VERSION, "resolverVersion": 1,
                     "effectIds": list(GPU_IDS), "originSourceFingerprint": audit["sourceFingerprint"],
                     "originGeneratedAt": audit["sourceGeneratedAt"], "originGeneration": prior_root.name,
                     "originManifestHash": audit["sourceManifestHash"], "sourceHashes": audit["sourceHashes"],
                     "dependencyHashes": audit["dependencyHashes"], "artifactHashes": artifacts,
                     "dependencyFingerprint": _hash_sequence(audit["dependencyHashes"]),
                     "gpuCatalogHash": catalog}
        proof = copy.deepcopy(proof)
        if (proof.get("schemaVersion") != GPU_PROOF_VERSION or proof.get("resolverVersion") != 1
                or proof.get("effectIds") != list(GPU_IDS)
                or _hash_sequence(proof["sourceHashes"]) != proof.get("originSourceFingerprint")
                or not proof.get("dependencyHashes")
                or proof.get("artifactHashes") != artifacts or proof.get("gpuCatalogHash") != catalog):
            raise ValueError("GPU样本来源依赖或产物已变化，不能安全复用；保留旧代，不执行GPU渲染。")
        historical_dependencies = proof["dependencyHashes"]
        historical_fingerprint = _hash_sequence(historical_dependencies)
        if proof.get("dependencyFingerprint") != historical_fingerprint:
            raise ValueError("GPU历史依赖摘要不符，拒绝复用。")
        for relative, digest in historical_dependencies.items():
            if proof["sourceHashes"].get(relative) != digest:
                raise ValueError(f"GPU依赖不属于已证明的历史来源：{relative}")
        changed = sorted(relative for relative in set(historical_dependencies) | set(dependencies)
                         if historical_dependencies.get(relative) != dependencies.get(relative))
        if changed and not allow_historical:
            raise ValueError("GPU样本来源依赖或产物已变化，不能安全复用；保留旧代，不执行GPU渲染。")
        if set(GPU_IDS).intersection(item["id"] for item in manifest["effects"]):
            raise ValueError("无窗口导出与GPU目录重复，拒绝覆盖。")
        if set(textures).intersection(manifest["textures"]):
            raise ValueError("GPU纹理标识与新导出冲突，拒绝覆盖。")
        for relative, digest in artifacts.items():
            destination = _under(output, relative)
            if destination.exists():
                raise ValueError(f"GPU派生目标已存在：{relative}")
            destination.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(_under(prior_root, relative), destination)
            if _sha256(destination) != digest:
                raise ValueError(f"GPU样本复制校验失败：{relative}")
        manifest["effects"].extend(_rebase(items, prior_prefix, prefix))
        manifest["textures"].update(_rebase(textures, prior_prefix, prefix))
        manifest["counts"]["clips"] += sum(len(item["clips"]) for item in items)
        manifest["counts"]["frames"] += sum(int(c["frameCount"]) for item in items for c in item["clips"])
        manifest["counts"]["textures"] = len(manifest["textures"])
        # This remains a proof of the original pixels, never of the changed sources.
        proof["dependencyFingerprint"] = historical_fingerprint
        proof["reusedFromGeneration"] = prior_root.name
        manifest["gpuEffectsProvenance"] = proof
        historical = bool(changed)
        message = (f"角色预览已更新；{len(GPU_IDS)}项战场GPU特效为已核验的历史样本，待通过后台截图入口重新采样。"
                   if historical else "战场GPU样本来源与当前依赖一致。")
        manifest["gpuEffectsStatus"] = {
            "state": "historical" if historical else "current",
            "pendingEffects": list(GPU_IDS) if historical else [], "changedDependencies": changed,
            "sourceFingerprint": proof["originSourceFingerprint"],
            "sourceGeneratedAt": proof["originGeneratedAt"], "message": message,
        }
        if historical:
            manifest.setdefault("warnings", []).append(message)

    def _build(self) -> None:
        logs = Path(tempfile.mkdtemp(prefix="forest-character-preview-"))
        with self.lock:
            self.log_directory = str(logs)
        try:
            if not self.godot.is_file():
                raise FileNotFoundError(f"未找到Godot：{self.godot}。可用--godot指定实际引擎。")
            source = self.fingerprint(force=True)
            generation = f"{source[:16]}-{time.time_ns()}"
            output = CACHE / "generations" / generation
            output.mkdir(parents=True, exist_ok=False)
            prefix = f"/data/generations/{generation}"
            with self.lock:
                self.stage = "导入正式资源（无窗口）"
            # PNG updates must reach Godot's imported textures before scene sampling.
            self._godot(["--headless", "--editor", "--import"], logs / "01-import.log")
            with self.lock:
                self.stage = "采样正式角色、动画和试斩组合"
            self._godot(["--headless", "--script", "res://tools/character_preview/export.gd", "--",
                         "--output", str(output), "--url-prefix", prefix, "--fingerprint", source, "--no-mcp"],
                        logs / "02-characters.log", timeout=CHARACTER_EXPORT_TIMEOUT_SECONDS)
            with self.lock:
                self.stage = "校验并复用来源未变的战场GPU样本（不启动渲染）"
            manifest = _read_json(output / "manifest.json")
            self._reuse_gpu(manifest, output, prefix, allow_historical=True)
            self._validate(manifest, output, prefix)
            if self.fingerprint(force=True) != source:
                raise RuntimeError("源码或素材在采样期间发生变化；未发布混合版本，请修改结束后重新生成。")
            (output / "manifest.json").write_text(json.dumps(manifest, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")
            CACHE.mkdir(parents=True, exist_ok=True)
            pending = CACHE / "manifest.pending.json"
            pending.write_text(json.dumps(manifest, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")
            os.replace(pending, CACHE / "manifest.json")
            with self.lock:
                self.stage = (manifest["gpuEffectsStatus"]["message"]
                              if manifest["gpuEffectsStatus"]["state"] == "historical" else "预览已就绪")
            print(f"预览构建完成：{manifest.get('counts')}；日志 {logs}", flush=True)
        except Exception as error:
            with self.lock:
                self.error = str(error)
                self.stage = "生成失败，保留上一份可用预览"
            print(f"预览构建失败：{error}", file=sys.stderr, flush=True)
        finally:
            with self.lock:
                self.building = False

    @staticmethod
    def _validate(manifest: dict, output: Path, prefix: str) -> None:
        if len(manifest.get("characters", [])) < 8:
            raise ValueError("正式角色目录不完整。")
        if len(manifest.get("effects", [])) < 8 or len(manifest.get("combos", [])) < 2:
            raise ValueError("正式特效或组合目录不完整。")
        for texture in manifest.get("textures", {}).values():
            url = texture["url"]
            if not _generation_resource(output, prefix, url)[1].is_file():
                raise ValueError(f"缺失纹理：{url}")
        def validate_frames(frames: object, count: int, geometries: dict, label: str) -> None:
            if not isinstance(frames, list) or not frames or len(frames) != count:
                raise ValueError(f"动作采样不完整：{label}")
            for frame in frames:
                if not isinstance(frame, dict) or not isinstance(frame.get("draws"), list):
                    raise ValueError(f"动作绘制数据不完整：{label}")
                for draw in frame["draws"]:
                    if not isinstance(draw, dict):
                        raise ValueError(f"动作绘制项无效：{label}")
                    texture = draw.get("texture")
                    if texture and texture not in manifest["textures"]:
                        raise ValueError(f"动作使用未知纹理：{label} / {texture}")
                    if draw.get("geometryId") is not None and draw["geometryId"] not in geometries:
                        raise ValueError(f"动作使用未知网格：{label} / {draw['geometryId']}")

        def valid_bounds(bounds: object) -> bool:
            return (isinstance(bounds, list) and len(bounds) == 4
                    and all(isinstance(value, (int, float)) and math.isfinite(value) for value in bounds)
                    and bounds[0] <= bounds[2] and bounds[1] <= bounds[3])

        for item in manifest["characters"] + manifest["effects"] + manifest["combos"]:
            if not item.get("clips"):
                raise ValueError(f"空动作目录：{item['id']}")
            for clip in item["clips"]:
                url = clip["url"]
                if not url.startswith(prefix + "/"):
                    raise ValueError(f"动作越出当前派生版本：{url}")
                data = _read_json(_generation_resource(output, prefix, url)[1])
                validate_frames(data.get("frames"), clip["frameCount"], data.get("meshGeometries", {}), url)
                profile = data.get("attackDirections", {})
                if profile.get("mode") == "sampled":
                    directions = {"right", "up_right", "up", "up_left", "left", "down_left", "down", "down_right"}
                    variants = profile.get("variants")
                    if not isinstance(variants, dict) or set(variants) != directions or not valid_bounds(profile.get("bounds")):
                        raise ValueError(f"定向攻击目录或镜头不完整：{url}")
                    for direction, variant in variants.items():
                        if not isinstance(variant, dict) or not valid_bounds(variant.get("bounds")):
                            raise ValueError(f"定向攻击镜头不完整：{url} / {direction}")
                        validate_frames(variant.get("frames"), clip["frameCount"],
                                        variant.get("meshGeometries", data.get("meshGeometries", {})),
                                        f"{url} / {direction}")
        for reference in manifest.get("references", []):
            for frame in reference.get("frames", []):
                if not _generation_resource(output, prefix, frame["url"])[1].is_file():
                    raise ValueError(f"缺失原始参考：{frame['url']}")


class PreviewServer(ThreadingHTTPServer):
    daemon_threads = True

    def __init__(self, address: tuple[str, int], state: PreviewState):
        self.preview_state = state
        super().__init__(address, PreviewHandler)


class PreviewHandler(BaseHTTPRequestHandler):
    server: PreviewServer
    protocol_version = "HTTP/1.1"

    def log_message(self, format: str, *args: object) -> None:
        if len(args) > 1 and str(args[1]).startswith(("4", "5")):
            print(format % args, file=sys.stderr, flush=True)

    def _json(self, status: int, value: dict) -> None:
        content = json.dumps(value, ensure_ascii=False).encode("utf-8")
        self.send_response(status)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(content)))
        self.send_header("Cache-Control", "no-store")
        self.end_headers()
        if self.command != "HEAD":
            try:
                self.wfile.write(content)
            except (BrokenPipeError, ConnectionResetError, ConnectionAbortedError):
                pass

    def do_POST(self) -> None:
        # Loopback binding alone does not protect a local service from cross-origin writes.
        origin = self.headers.get("Origin")
        expected = f"http://127.0.0.1:{self.server.server_port}"
        if origin and origin != expected:
            self._json(403, {"error": "仅允许本预览页面发起重建。"})
            return
        if urlsplit(self.path).path != "/api/rebuild":
            self._json(404, {"error": "没有此接口。"})
            return
        length = int(self.headers.get("Content-Length", "0"))
        if length > 4096:
            self._json(413, {"error": "请求过大。"})
            return
        if length:
            self.rfile.read(length)
        started = self.server.preview_state.start_build()
        self._json(202, {"accepted": started, **self.server.preview_state.status()})

    def do_HEAD(self) -> None:
        self.do_GET()

    def do_GET(self) -> None:
        path = unquote(urlsplit(self.path).path)
        if path == "/api/status":
            self._json(200, self.server.preview_state.status())
            return
        if path in ("/", "/index.html", "/viewer.js", "/style.css",
                    "/reaper_material.js", "/reaper_petals.js",
                    "/art/reaper_sky.png", "/art/reaper_impact.png",
                    "/art/ruby_burst.png", "/art/ruby_dance.png", "/art/ruby_reaper.png"):
            file_path = TOOL / ("index.html" if path == "/" else path[1:])
            immutable = False
        elif path in ("/data/dance/intro.png", "/data/dance/cut.png", "/data/dance/spin.png"):
            file_path = TOOL / "art" / "dance_reference" / Path(path).name
            immutable = False
        elif path == "/data/ruby_spin.png":
            file_path = TOOL / "art" / "ruby_spin.png"
            immutable = False
        elif path.startswith("/data/"):
            relative = path[len("/data/"):]
            file_path = (CACHE / relative).resolve()
            if not file_path.is_relative_to(CACHE.resolve()):
                self._json(403, {"error": "路径越界。"})
                return
            immutable = path.startswith("/data/generations/")
        else:
            self._json(404, {"error": "没有此预览资源。"})
            return
        if not file_path.is_file():
            self._json(404, {"error": "资源尚未生成或不存在。", "path": path})
            return
        size = file_path.stat().st_size
        start, end, partial = 0, size - 1, False
        requested = self.headers.get("Range")
        if requested:
            try:
                if not requested.startswith("bytes=") or "," in requested:
                    raise ValueError()
                left, right = requested[6:].split("-", 1)
                if left:
                    start, end = int(left), min(int(right), size - 1) if right else size - 1
                else:
                    start, end = max(0, size - int(right)), size - 1
                if start < 0 or start >= size or end < start:
                    raise ValueError()
                partial = True
            except ValueError:
                self.send_response(416)
                self.send_header("Content-Range", f"bytes */{size}")
                self.send_header("Content-Length", "0")
                self.end_headers()
                return
        content_type = mimetypes.guess_type(file_path.name)[0] or "application/octet-stream"
        if file_path.suffix in (".html", ".js", ".css", ".json"):
            content_type += "; charset=utf-8"
        self.send_response(206 if partial else 200)
        self.send_header("Content-Type", content_type)
        self.send_header("Content-Length", str(end - start + 1))
        self.send_header("Accept-Ranges", "bytes")
        self.send_header("Cache-Control", "public, max-age=31536000, immutable" if immutable else "no-cache")
        self.send_header("X-Content-Type-Options", "nosniff")
        self.send_header("Content-Security-Policy", "default-src 'self'; img-src 'self' data:; style-src 'self'; script-src 'self'; connect-src 'self'; frame-src https://www.youtube.com; frame-ancestors 'none'")
        if partial:
            self.send_header("Content-Range", f"bytes {start}-{end}/{size}")
        self.end_headers()
        if self.command == "HEAD":
            return
        try:
            with file_path.open("rb") as source:
                source.seek(start)
                remaining = end - start + 1
                while remaining:
                    data = source.read(min(remaining, 256 * 1024))
                    if not data:
                        break
                    self.wfile.write(data)
                    remaining -= len(data)
        except (BrokenPipeError, ConnectionResetError, ConnectionAbortedError):
            pass


def ensure_running(port: int, godot: Path, gpu_bootstrap: Path | None = None) -> int:
    address = f"http://127.0.0.1:{port}"
    try:
        with urlopen(address + "/api/status", timeout=5) as response:
            status = json.load(response)
        if status.get("service") != "forest-legions-character-preview-v1" or Path(status.get("project", "")).resolve() != PROJECT:
            raise RuntimeError(f"{port}端口已被其他程序或工程占用。")
        if status.get("buildMode") != BUILD_MODE:
            raise RuntimeError("运行中的旧预览服务尚未启用安全GPU复用；请停止本工程旧服务后通过原启动器重启。")
    except URLError:
        log_path = Path(tempfile.gettempdir()) / f"forest-character-preview-server-{port}.log"
        with log_path.open("a", encoding="utf-8") as log:
            command = [sys.executable, "-X", "utf8", str(Path(__file__).resolve()),
                       "--port", str(port), "--godot", str(godot)]
            if gpu_bootstrap:
                command.extend(["--gpu-bootstrap", str(gpu_bootstrap)])
            subprocess.Popen(command, cwd=PROJECT,
                             stdin=subprocess.DEVNULL, stdout=log, stderr=subprocess.STDOUT,
                             **_windows_background())
        for _ in range(50):
            time.sleep(0.1)
            try:
                with urlopen(address + "/api/status", timeout=5) as response:
                    status = json.load(response)
                break
            except (URLError, TimeoutError):
                continue
        else:
            raise RuntimeError(f"预览服务未启动，详情见：{log_path}")
    print(f"角色、动画与特效预览：{address}\n后台生成素材；首次打开请等待。不会打开Godot编辑器或占用当前浏览器。")
    return 0


def main() -> int:
    parser = argparse.ArgumentParser(description="异世界生活：正式角色/动画/特效后台预览")
    parser.add_argument("--port", type=int, default=8767)
    parser.add_argument("--godot", type=Path, default=Path(os.environ.get("GODOT_PATH", str(DEFAULT_GODOT))))
    parser.add_argument("--ensure", action="store_true", help="在后台启动或复用本工程的预览服务")
    bootstrap = os.environ.get("FOREST_PREVIEW_GPU_BOOTSTRAP")
    parser.add_argument("--gpu-bootstrap", type=Path, default=Path(bootstrap) if bootstrap else None,
                        help="仅首次迁移使用的GPU样本来源审计JSON；发布后来源证明随派生代保存")
    arguments = parser.parse_args()
    if arguments.ensure:
        return ensure_running(arguments.port, arguments.godot, arguments.gpu_bootstrap)
    state = PreviewState(arguments.godot, arguments.gpu_bootstrap)
    server = PreviewServer(("127.0.0.1", arguments.port), state)
    state.start_build(only_if_stale=True)
    print(f"角色预览服务仅监听 http://127.0.0.1:{arguments.port}；正式工程 {PROJECT}", flush=True)
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        pass
    finally:
        server.server_close()
    return 0


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except Exception as exception:
        print(f"启动失败：{exception}", file=sys.stderr)
        raise SystemExit(1)

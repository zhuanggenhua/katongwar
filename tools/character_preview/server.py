"""Loopback-only character preview, backed by the formal Godot project.

No Python packages are needed. Derived generations are published atomically;
clients can finish reading the preceding generation while a new one builds.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import mimetypes
import os
from pathlib import Path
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
    ".webp", ".svg", ".json", ".uid", ".wav", ".ogg", ".ttf", ".otf",
}
SCRIPT_ERRORS = ("SCRIPT ERROR:", "Parse Error:", "Failed to load script", "ERROR:")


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
    def __init__(self, godot: Path):
        self.godot = godot.resolve()
        self.lock = threading.RLock()
        self.hash_lock = threading.Lock()
        self.building = False
        self.error: str | None = None
        self.log_directory: str | None = None
        self.stage = ""
        self._file_hashes: dict[str, tuple[int, int, str]] = {}
        self._last_fingerprint: tuple[float, str] = (0, "")

    def fingerprint(self, force: bool = False) -> str:
        with self.hash_lock:
            if not force and time.monotonic() - self._last_fingerprint[0] < 2:
                return self._last_fingerprint[1]
            sources = [PROJECT / "project.godot", TOOL / "export.gd", TOOL / "render_effects.gd"]
            for directory in ("scripts", "scenes", "data", "assets"):
                sources.extend(p for p in (PROJECT / directory).rglob("*")
                               if p.is_file() and p.suffix.lower() in SOURCE_SUFFIXES)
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
                    "logDirectory": self.log_directory, "project": str(PROJECT),
                    "service": "forest-legions-character-preview-v1"}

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
                         "--output", str(output), "--url-prefix", prefix, "--fingerprint", source],
                        logs / "02-characters.log")
            with self.lock:
                self.stage = "采样正式战场特效（后台透明渲染）"
            self._godot(["--script", "res://tools/character_preview/render_effects.gd",
                         "--rendering-method", "gl_compatibility", "--position", "-30000,-30000",
                         "--resolution", "32x32", "--no-focus", "--", "--output", str(output),
                         "--url-prefix", prefix], logs / "03-battle-effects.log")
            manifest = _read_json(output / "manifest.json")
            self._validate(manifest, output, prefix)
            if self.fingerprint(force=True) != source:
                raise RuntimeError("源码或素材在采样期间发生变化；未发布混合版本，请修改结束后重新生成。")
            CACHE.mkdir(parents=True, exist_ok=True)
            pending = CACHE / "manifest.pending.json"
            pending.write_text(json.dumps(manifest, ensure_ascii=False, separators=(",", ":")), encoding="utf-8")
            os.replace(pending, CACHE / "manifest.json")
            with self.lock:
                self.stage = "预览已就绪"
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
            if not url.startswith(prefix + "/") or not (output / unquote(url[len(prefix) + 1:])).is_file():
                raise ValueError(f"缺失纹理：{url}")
        for item in manifest["characters"] + manifest["effects"] + manifest["combos"]:
            if not item.get("clips"):
                raise ValueError(f"空动作目录：{item['id']}")
            for clip in item["clips"]:
                url = clip["url"]
                if not url.startswith(prefix + "/"):
                    raise ValueError(f"动作越出当前派生版本：{url}")
                data = _read_json(output / unquote(url[len(prefix) + 1:]))
                if not data.get("frames") or len(data["frames"]) != clip["frameCount"]:
                    raise ValueError(f"动作采样不完整：{url}")
                for frame in data["frames"]:
                    for draw in frame["draws"]:
                        texture = draw.get("texture")
                        if texture and texture not in manifest["textures"]:
                            raise ValueError(f"动作使用未知纹理：{url} / {texture}")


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
        if path in ("/", "/index.html", "/viewer.js", "/style.css"):
            file_path = TOOL / ("index.html" if path == "/" else path[1:])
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
        self.send_header("Content-Security-Policy", "default-src 'self'; img-src 'self' data:; style-src 'self'; script-src 'self'; connect-src 'self'; frame-ancestors 'none'")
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


def ensure_running(port: int, godot: Path) -> int:
    address = f"http://127.0.0.1:{port}"
    try:
        with urlopen(address + "/api/status", timeout=5) as response:
            status = json.load(response)
        if status.get("service") != "forest-legions-character-preview-v1" or Path(status.get("project", "")).resolve() != PROJECT:
            raise RuntimeError(f"{port}端口已被其他程序或工程占用。")
    except URLError:
        log_path = Path(tempfile.gettempdir()) / f"forest-character-preview-server-{port}.log"
        with log_path.open("a", encoding="utf-8") as log:
            subprocess.Popen([sys.executable, "-X", "utf8", str(Path(__file__).resolve()),
                              "--port", str(port), "--godot", str(godot)], cwd=PROJECT,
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
    arguments = parser.parse_args()
    if arguments.ensure:
        return ensure_running(arguments.port, arguments.godot)
    state = PreviewState(arguments.godot)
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

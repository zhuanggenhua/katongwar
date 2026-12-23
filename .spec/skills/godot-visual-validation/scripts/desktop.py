"""Run one Godot test script on a new, never activated Windows desktop."""
import argparse
import ctypes as c
from ctypes import wintypes as w
import os
from pathlib import Path
import subprocess
import uuid


class Startup(c.Structure):
    _fields_ = [('cb', w.DWORD), ('reserved', w.LPWSTR), ('desktop', w.LPWSTR),
                ('title', w.LPWSTR), ('params', w.DWORD*8), ('show', w.WORD),
                ('n', w.WORD), ('ptr', c.c_void_p), ('std', w.HANDLE*3)]


class Process(c.Structure):
    _fields_ = [('proc', w.HANDLE), ('thread', w.HANDLE),
                ('pid', w.DWORD), ('tid', w.DWORD)]


def run(a):
    if os.name != 'nt':
        raise SystemExit('Windows only. No visible fallback.')
    project = a.project.resolve(strict=True)
    exe = a.godot.resolve(strict=True)
    script = a.script.resolve(strict=True)
    if not (project/'project.godot').is_file() or script.suffix != '.gd':
        raise SystemExit('Expected a Godot project and a .gd test driver')
    if not 1 <= a.timeout <= 1800 or not 0 <= a.max_fps <= 1000:
        raise SystemExit('Invalid timeout or frame cap')
    log = a.log.resolve()
    if log.exists() or log.is_relative_to(project):
        raise SystemExit('Use a new log path outside the project')
    log.parent.mkdir(parents=True, exist_ok=True)
    cmd = [str(exe), '--path', str(project), '--log-file', str(log),
           '--max-fps', str(a.max_fps), '--script', str(script)]
    if a.disable_vsync:
        cmd.append('--disable-vsync')
    if a.size:
        import re
        if not re.fullmatch(r'[1-9]\d{1,4}x[1-9]\d{1,4}', a.size):
            raise SystemExit('Use WIDTHxHEIGHT')
        cmd.extend(['--resolution', a.size])
    args = a.args[1:] if a.args[:1] == ['--'] else a.args
    cmd.extend(['--', *args, '--no-mcp'])
    user = c.WinDLL('user32', use_last_error=True)
    kernel = c.WinDLL('kernel32', use_last_error=True)
    user.CreateDesktopW.restype = w.HANDLE
    name = 'GodotTest_' + uuid.uuid4().hex
    desktop = user.CreateDesktopW(name, None, None, 0, 0x1ff, None)
    if not desktop:
        raise c.WinError(c.get_last_error())
    si, pi = Startup(), Process()
    si.cb, si.desktop = c.sizeof(si), name
    try:
        ok = kernel.CreateProcessW(str(exe), c.create_unicode_buffer(subprocess.list2cmdline(cmd)),
                                   None, None, False, 0x08000000, None, str(project),
                                   c.byref(si), c.byref(pi))
        if not ok:
            raise c.WinError(c.get_last_error())
        print(f'{name} PID={pi.pid} {script.name} {log}', flush=True)
        child = w.HANDLE(pi.proc)
        result = kernel.WaitForSingleObject(child, a.timeout*1000)
        if result == 258:
            kernel.TerminateProcess(child, 124)
            kernel.WaitForSingleObject(child, 5000)
            raise SystemExit('Timed out. Inspect ' + str(log))
        code = w.DWORD()
        if result or not kernel.GetExitCodeProcess(child, c.byref(code)):
            raise c.WinError(c.get_last_error())
        text = log.read_text('utf8', errors='replace')
        errors = [line for line in text.splitlines() if 'ERROR:' in line or 'FATAL:' in line]
        if errors or code.value:
            print(text[-2400:])
            return code.value or 1
        print(text[-500:])
        return 0
    finally:
        for handle in [pi.thread, pi.proc]:
            if handle:
                kernel.CloseHandle(w.HANDLE(handle))
        user.CloseDesktop(w.HANDLE(desktop))


if __name__ == '__main__':
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('--godot', type=Path, required=True)
    p.add_argument('--project', type=Path, required=True)
    p.add_argument('--script', type=Path, default=Path(__file__).with_name('capture.gd'))
    p.add_argument('--log', type=Path, required=True)
    p.add_argument('--size')
    p.add_argument('--disable-vsync', action='store_true')
    p.add_argument('--max-fps', type=int, default=60)
    p.add_argument('--timeout', type=int, default=90)
    p.add_argument('args', nargs=argparse.REMAINDER)
    raise SystemExit(run(p.parse_args()))



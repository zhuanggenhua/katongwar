"""Install an isolated, pinned pixel MCP runtime; never edit a host MCP config."""
import argparse
import base64
import hashlib
import json
import os
from pathlib import Path
import subprocess
import sys
import urllib.request

MCP_URL = 'https://github.com/light-vp/pixelart-mcp.git'
MCP_COMMIT = '391c5d58465067d072180ca5c4416b278a3a304f'
REQUIREMENTS = ['mcp[cli]==1.30.0', 'Pillow==13.0.0']
PIXEL_BLOBS = {
    'perfectPixel.ts': '41a795ad702eeea85627280ce82c553ae86b3348',
    'fft.ts': '5f752ee6476a012413e8d429bc1a43fe3a440ae2',
}


def run(args, **kwargs):
    subprocess.run([str(x) for x in args], check=True, **kwargs)


def write_config(path, value):
    content = json.dumps(value, ensure_ascii=False, indent=2) + '\n'
    if path.exists() and path.read_text(encoding='utf-8') != content:
        raise ValueError(f'Existing config differs; choose a fresh tool root: {path}')
    path.write_text(content, encoding='utf-8')


def fetch_pixel_modules(folder):
    folder.mkdir(exist_ok=True)
    for name, sha in PIXEL_BLOBS.items():
        target = folder / name
        if target.exists():
            data = target.read_bytes()
        else:
            url = f'https://api.github.com/repos/systemchester/FrameRonin/git/blobs/{sha}'
            request = urllib.request.Request(url, headers={'User-Agent': 'pixel-game-reskin'})
            with urllib.request.urlopen(request, timeout=30) as response:
                blob = json.load(response)
            if blob.get('encoding') != 'base64':
                raise ValueError('Unexpected GitHub blob encoding')
            data = base64.b64decode(blob['content'])
        actual = hashlib.sha1(f'blob {len(data)}\0'.encode() + data).hexdigest()
        if actual != sha:
            raise ValueError(f'Upstream module differs: {target}')
        if not target.exists():
            target.write_bytes(data)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--root', type=Path, required=True)
    parser.add_argument('--perfect-pixel', action='store_true', help='Also fetch two verified upstream TS modules; Node/npx remain optional prerequisites')
    args = parser.parse_args()
    if sys.version_info < (3, 11):
        parser.error('Python >=3.11 is required')
    root = args.root.expanduser().resolve()
    root.mkdir(parents=True, exist_ok=True)
    repo = root / 'pixelart-mcp'
    if not repo.exists():
        # This checkout is a newly created dependency, not an existing worktree.
        run(['git', 'init', repo])
        run(['git', '-C', repo, 'remote', 'add', 'origin', MCP_URL])
        run(['git', '-C', repo, 'fetch', '--depth', '1', 'origin', MCP_COMMIT])
        run(['git', '-C', repo, 'checkout', '--detach', 'FETCH_HEAD'])
    head = subprocess.check_output(['git', '-C', str(repo), 'rev-parse', 'HEAD'], text=True).strip()
    dirty = subprocess.check_output(['git', '-C', str(repo), 'status', '--porcelain', '--untracked-files=no'], text=True).strip()
    if head != MCP_COMMIT or dirty:
        raise ValueError('Existing MCP checkout has a different revision or tracked modifications; it will not be reset')
    runtime = root / 'runtime'
    python = runtime / ('Scripts/python.exe' if os.name == 'nt' else 'bin/python')
    if not python.exists():
        run([sys.executable, '-m', 'venv', runtime])
    check = subprocess.run([str(python), '-c', 'import importlib.metadata as m; assert m.version("mcp")=="1.30.0"; assert m.version("Pillow")=="13.0.0"'], capture_output=True)
    if check.returncode:
        run([python, '-m', 'pip', 'install', *REQUIREMENTS])
    server = {'command': str(python), 'args': ['-m', 'pixelart_mcp'], 'cwd': str(repo), 'env': {'PYTHONPATH': str(repo)}}
    write_config(root / 'server.json', server)
    write_config(root / 'mcp-client.example.json', {'mcpServers': {'pixelart': server}})
    if args.perfect_pixel:
        fetch_pixel_modules(root / 'perfect-pixel')
    result = {'server_config': str(root / 'server.json'), 'mcp_client_example': str(root / 'mcp-client.example.json'), 'python': str(python), 'mcp_commit': head, 'host_config_changed': False, 'perfect_pixel_modules': bool(args.perfect_pixel)}
    print(json.dumps(result, ensure_ascii=False, indent=2))


if __name__ == '__main__':
    sys.stdout.reconfigure(encoding='utf-8')
    sys.stderr.reconfigure(encoding='utf-8')
    main()

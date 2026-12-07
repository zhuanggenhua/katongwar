"""Run auditable pixelart MCP calls over stdio, with candidate-only writes."""
import argparse
import asyncio
import base64
import json
import os
from pathlib import Path
import sys
from mcp import ClientSession, StdioServerParameters
from mcp.client.stdio import stdio_client

READ_ONLY = {'pixel_ascii_view', 'pixel_canvas_info', 'pixel_view_canvas'}
DRAW = {'pixel_create_canvas', 'pixel_draw_pixels', 'pixel_paint_grid', 'pixel_draw_line', 'pixel_draw_rect', 'pixel_draw_ellipse', 'pixel_flood_fill', 'pixel_replace_color'}
COPY = {'pixel_duplicate_canvas', 'pixel_copy_region'}


def within(path, roots):
    return any(path.is_relative_to(root) for root in roots)


def paths_for_call(tool, params, root, read_roots):
    params = dict(params)
    for key in ('path', 'dest_path'):
        if params.get(key):
            path = Path(params[key]).expanduser()
            params[key] = str((root / path).resolve() if not path.is_absolute() else path.resolve())
    path = Path(params['path'])
    if tool in READ_ONLY:
        reads, writes = [path], []
    elif tool in DRAW:
        reads, writes = [path], [path]
    elif tool == 'pixel_duplicate_canvas':
        reads, writes = [path], [Path(params['dest_path'])]
    elif tool == 'pixel_copy_region':
        reads, writes = [path], [Path(params.get('dest_path', params['path']))]
    else:
        raise ValueError(f'Unsupported operation {tool}; do not bypass the write guard with batch/nested commands')
    for p in reads:
        if not within(p, read_roots):
            raise ValueError(f'Read path outside allowed roots: {p}')
    for p in writes:
        if not within(p, [root]):
            raise ValueError(f'Write path outside candidate root: {p}')
    return params


async def execute(args):
    root = args.root.resolve()
    root.mkdir(parents=True, exist_ok=True)
    read_roots = [root, *(p.resolve() for p in args.read_root)]
    log = args.log.resolve()
    if not within(log, [root]) or log.suffix.lower() != '.json':
        raise ValueError('--log must be a JSON file inside --root')
    if args.calls and log == args.calls.resolve():
        raise ValueError('Log cannot overwrite the call specification')
    config = json.loads(args.server.read_text(encoding='utf-8-sig'))
    commands = json.loads(args.calls.read_text(encoding='utf-8-sig')) if args.calls else []
    checked = [(c['tool'], paths_for_call(c['tool'], c['params'], root, read_roots)) for c in commands]
    server = StdioServerParameters(command=config['command'], args=config.get('args', []), cwd=config.get('cwd'), env={**os.environ, **config.get('env', {})})
    record = {'transport': 'stdio', 'calls': [], 'success': False}
    try:
        async with stdio_client(server) as (reader, writer):
            async with ClientSession(reader, writer) as session:
                init = await asyncio.wait_for(session.initialize(), args.timeout)
                record['server'] = init.serverInfo.model_dump(mode='json')
                available = await session.list_tools()
                names = {t.name for t in available.tools}
                if args.list_tools:
                    dest = args.list_tools.resolve()
                    if not within(dest, [root]) or dest.suffix.lower() != '.json':
                        raise ValueError('--list-tools must be a JSON file inside --root')
                    dest.write_text(json.dumps([t.model_dump(mode='json') for t in available.tools], ensure_ascii=False, indent=2), encoding='utf-8')
                for i, (tool, params) in enumerate(checked):
                    if tool not in names:
                        raise ValueError(f'MCP tool unavailable: {tool}')
                    result = await asyncio.wait_for(session.call_tool(tool, {'params': params}), args.timeout)
                    texts = [c.text for c in result.content if c.type == 'text']
                    images = []
                    for j, block in enumerate(result.content):
                        if block.type == 'image':
                            preview = root / 'mcp-previews' / f'{i:03d}-{j}.png'
                            preview.parent.mkdir(exist_ok=True)
                            if block.mimeType != 'image/png':
                                raise ValueError(f'Unexpected preview format {block.mimeType}')
                            preview.write_bytes(base64.b64decode(block.data))
                            images.append(str(preview))
                    entry = {'tool': tool, 'params': params, 'text': texts, 'images': images, 'is_error': bool(result.isError)}
                    record['calls'].append(entry)
                    print(tool + ': ' + '\n'.join(texts)[:4000], flush=True)
                    if result.isError or any(t.startswith('Error:') for t in texts):
                        raise RuntimeError(f'MCP edit failed: {texts}')
        record['success'] = True
    finally:
        log.write_text(json.dumps(record, ensure_ascii=False, indent=2), encoding='utf-8')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--server', type=Path, required=True)
    parser.add_argument('--root', type=Path, required=True)
    parser.add_argument('--read-root', type=Path, action='append', default=[])
    parser.add_argument('--calls', type=Path)
    parser.add_argument('--list-tools', type=Path)
    parser.add_argument('--log', type=Path, required=True)
    parser.add_argument('--timeout', type=float, default=30)
    args = parser.parse_args()
    if not args.calls and not args.list_tools:
        parser.error('Supply --calls or --list-tools')
    if not 0 < args.timeout <= 60:
        parser.error('--timeout must be between 0 and 60 seconds')
    asyncio.run(execute(args))


if __name__ == '__main__':
    sys.stdout.reconfigure(encoding='utf-8')
    sys.stderr.reconfigure(encoding='utf-8')
    main()

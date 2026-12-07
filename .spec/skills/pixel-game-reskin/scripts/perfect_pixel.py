"""Optional manual-grid adapter. It does not fix drawing, identity or poses."""
import argparse
import json
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
from PIL import Image


def npm_script(node, explicit):
    if explicit:
        return explicit.resolve()
    command = shutil.which('npx')
    candidates = []
    if command:
        resolved = Path(command).resolve()
        if resolved.suffix == '.js':
            candidates.append(resolved)
        candidates.append(resolved.parent/'node_modules/npm/bin/npx-cli.js')
    candidates += [Path(node).resolve().parent/'node_modules/npm/bin/npx-cli.js', Path('/usr/share/nodejs/npm/bin/npx-cli.js')]
    return next((p for p in candidates if p.is_file()), None)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--input', type=Path, required=True)
    parser.add_argument('--output', type=Path, required=True)
    parser.add_argument('--tool-root', type=Path, required=True)
    parser.add_argument('--grid', type=int, nargs=2, required=True, metavar=('WIDTH', 'HEIGHT'))
    parser.add_argument('--working-scale', type=int, default=8)
    parser.add_argument('--padding', type=int, default=2)
    parser.add_argument('--alpha-threshold', type=int, default=128)
    parser.add_argument('--keep-alpha', action='store_true')
    parser.add_argument('--npx-cli', type=Path)
    args = parser.parse_args()
    width, height = args.grid
    if min(width, height, args.working_scale) < 1 or args.padding < 1 or not 0 <= args.alpha_threshold <= 255:
        parser.error('Invalid grid/scale/padding/alpha threshold')
    report_path = Path(str(args.output)+'.json')
    if args.output.exists() or report_path.exists():
        parser.error('Output exists; choose a fresh candidate path')
    if args.output.resolve() == args.input.resolve():
        parser.error('Cannot overwrite the reference')
    modules = args.tool_root.resolve()/'perfect-pixel'
    if not all((modules/n).is_file() for n in ('perfectPixel.ts', 'fft.ts')):
        parser.error('Run bootstrap_tools.py with --perfect-pixel first')
    node = shutil.which('node')
    npx = npm_script(node, args.npx_cli) if node else None
    if not node or npx is None:
        parser.error('Node/npm required; supply --npx-cli for nonstandard installations')
    source = Image.open(args.input).convert('RGBA')
    scale, pad = args.working_scale, args.padding
    resized = source.resize((width*scale, height*scale), Image.Resampling.NEAREST)
    work = Image.new('RGBA', ((width+2*pad)*scale, (height+2*pad)*scale))
    work.alpha_composite(resized, (pad*scale, pad*scale))
    raw = bytearray(work.tobytes())
    for i in range(0, len(raw), 4):
        if raw[i+3] == 0:
            raw[i:i+3] = b'\0\0\0'
    with tempfile.TemporaryDirectory(prefix='reskin-grid-') as scratch:
        scratch = Path(scratch)
        inp, out = scratch/'input.rgba', scratch/'output.rgba'
        inp.write_bytes(raw)
        options = {'sampleMethod': 'median', 'gridSize': {'cols': width+2*pad, 'rows': height+2*pad}, 'refineIntensity': 0, 'fixSquare': False}
        config = {'input': str(inp), 'output': str(out), 'width': work.width, 'height': work.height, 'options': options}
        (scratch/'config.json').write_text(json.dumps(config), encoding='utf-8')
        runner = Path(__file__).resolve().parents[1]/'assets/perfect_pixel_runner.mts'
        subprocess.run([node, str(npx), '--yes', '--package=tsx@4.20.6', 'tsx', str(runner), str(modules), str(scratch/'config.json')], check=True, timeout=120)
        meta = json.loads(Path(str(out)+'.json').read_text(encoding='utf-8'))
        native = Image.frombytes('RGBA', (meta['width'], meta['height']), out.read_bytes())
    data = bytearray(native.tobytes())
    for i in range(0, len(data), 4):
        if not args.keep_alpha:
            data[i+3] = 255 if data[i+3] >= args.alpha_threshold else 0
        if data[i+3] == 0:
            data[i:i+3] = b'\0\0\0'
    native = Image.frombytes('RGBA', native.size, bytes(data))
    dx, dy = (width-native.width)//2, (height-native.height)//2
    kept = native.crop((max(0, -dx), max(0, -dy), min(native.width, width-dx), min(native.height, height-dy)))
    alpha, kept_alpha = native.getchannel('A'), kept.getchannel('A')
    lost = sum(a > 0 for a in getattr(alpha, 'get_flattened_data', alpha.getdata)())-sum(a > 0 for a in getattr(kept_alpha, 'get_flattened_data', kept_alpha.getdata)())
    if lost:
        raise ValueError(f'Packing would cut {lost} visible pixels; correct the input framing/canvas first')
    result = Image.new('RGBA', (width, height))
    result.alpha_composite(native, (dx, dy))
    args.output.parent.mkdir(parents=True, exist_ok=True)
    result.save(args.output)
    report = {'input_size': source.size, 'working_size': work.size, 'sampled_size': native.size, 'output_size': result.size, 'offset': [dx, dy], 'trimmed_visible_pixels': lost, 'options': options, 'keep_alpha': args.keep_alpha, 'alpha_threshold': args.alpha_threshold, 'drawing_or_identity_validated': False}
    report_path.write_text(json.dumps(report, indent=2), encoding='utf-8')
    print(json.dumps(report))


if __name__ == '__main__':
    sys.stdout.reconfigure(encoding='utf-8')
    sys.stderr.reconfigure(encoding='utf-8')
    main()

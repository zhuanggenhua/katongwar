"""Behavior checks on disposable synthetic sprites; never reads a game project."""
import argparse
import hashlib
import json
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
from PIL import Image, ImageDraw

HERE = Path(__file__).resolve().parent


def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def run(script, *args, ok=True):
    command = [sys.executable, str(HERE/script), *map(str, args)]
    result = subprocess.run(command, capture_output=True, text=True, encoding='utf-8')
    if (result.returncode == 0) != ok:
        raise AssertionError(f'Unexpected exit status: {command}\n{result.stdout}\n{result.stderr}')
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--server', type=Path)
    parser.add_argument('--tool-root', type=Path)
    args = parser.parse_args()
    passed = []
    with tempfile.TemporaryDirectory(prefix='reskin smoke-') as scratch:
        root = Path(scratch)/'像素试点'
        root.mkdir()
        source = Image.new('RGBA', (16, 8))
        skin, blue, wood = (233, 184, 103, 255), (38, 57, 103, 255), (150, 91, 41, 255)
        for x in (0, 4):
            source.putpixel((x+1, 1), blue)
            source.putpixel((x+1, 2), wood)
        source.putpixel((2, 1), skin)
        source.putpixel((15, 7), (66, 77, 88, 0))
        source.save(root/'source.png')
        original_hash = sha(root/'source.png')
        (root/'sprite.meta').write_bytes(b'protected sprite identifier')
        metadata_hash = sha(root/'sprite.meta')
        spec = {'version': 1, 'grid': {'cell': [4, 4], 'columns': 4, 'rows': 2}, 'allowed_frames': [1], 'allowed_regions': [{'frame': 1, 'rect': [1, 1, 2, 2]}], 'preserve_occupancy': True, 'binary_alpha': True, 'palette_subset': True, 'max_colors': 3, 'protected_files': [{'path': 'sprite.meta', 'sha256': metadata_hash}], 'timeline': {'frames': [0, 1, 1, 0], 'durations_ms': [67, 83, 120, 30]}}
        (root/'spec.json').write_text(json.dumps(spec), encoding='utf-8')
        run('atlas_tools.py', 'inspect', '--image', root/'source.png', '--spec', root/'spec.json', '--out', root/'inspection')
        info = json.loads((root/'inspection/inspection.json').read_text(encoding='utf-8'))
        assert info['hidden_rgb_pixels'] == 1 and sha(root/'source.png') == original_hash
        clean = Image.open(root/'inspection/alpha-clean.png').convert('RGBA')
        assert sum(p[3] == 0 and any(p[:3]) for p in getattr(clean, 'get_flattened_data', clean.getdata)()) == 0
        passed.append('alpha-correct viewing keeps original bytes')
        candidate = source.copy(); candidate.putpixel((5, 1), skin); candidate.save(root/'candidate.png')

        def verify(name, image, valid):
            image.save(root/(name+'.png'))
            run('atlas_tools.py', 'verify', '--before', root/'source.png', '--after', root/(name+'.png'), '--spec', root/'spec.json', '--out', root/(name+'.json'), ok=valid)
            return json.loads((root/(name+'.json')).read_text(encoding='utf-8'))

        report = verify('good', candidate, True)
        assert report['changed_pixels'] == 1 and report['changed_frames'] == ['1'] and report['outside_allowed_pixels'] == 0
        passed.append('sparse RGB edit detected even when alpha is unchanged')
        wrong = candidate.copy(); wrong.putpixel((7, 0), skin)
        assert verify('outside-roi', wrong, False)['outside_allowed_pixels'] == 1
        wrong = candidate.copy(); wrong.putpixel((1, 1), skin)
        assert '0' in verify('frozen-frame', wrong, False)['changed_frames']
        wrong = candidate.copy(); wrong.putpixel((15, 7), skin)
        assert any('occupied/empty' in e for e in verify('blank-slot', wrong, False)['errors'])
        passed.append('ROI, frozen frame and blank slot violations rejected')
        wrong = candidate.copy(); wrong.putpixel((5, 1), (*skin[:3], 128))
        assert any('Alpha' in e for e in verify('soft-alpha', wrong, False)['errors'])
        wrong = candidate.copy(); wrong.putpixel((5, 1), (250, 0, 0, 255))
        assert any('palette' in e for e in verify('palette-leak', wrong, False)['errors'])
        assert verify('wrong-size', candidate.resize((32, 16)), False)['errors']
        passed.append('alpha, palette and canvas regressions rejected')
        (root/'sprite.meta').write_bytes(b'concurrent metadata edit')
        assert any('Protected' in e for e in verify('consumer-changed', candidate, False)['errors'])
        shutil.copyfile(root/'source.png', root/'target.png')
        run('atlas_tools.py', 'install', '--candidate', root/'good.png', '--target', root/'target.png', '--report', root/'good.json', '--expected-sha', original_hash, ok=False)
        assert sha(root/'target.png') == original_hash
        (root/'sprite.meta').write_bytes(b'protected sprite identifier')
        run('atlas_tools.py', 'install', '--candidate', root/'good.png', '--target', root/'target.png', '--report', root/'good.json', '--expected-sha', original_hash)
        assert sha(root/'target.png') == sha(root/'good.png')
        run('atlas_tools.py', 'install', '--candidate', root/'good.png', '--target', root/'target.png', '--report', root/'good.json', '--expected-sha', original_hash, ok=False)
        assert sha(root/'sprite.meta') == metadata_hash
        passed.append('protected-file drift and stale installation rejected; valid PNG install succeeds')
        run('atlas_tools.py', 'preview', '--before', root/'source.png', '--after', root/'candidate.png', '--spec', root/'spec.json', '--out', root/'preview')
        preview = json.loads((root/'preview/preview.json').read_text(encoding='utf-8'))
        assert preview['total_duration_ms'] == 300 and preview['gif_durations_ms'] == [70, 80, 120, 30]
        assert sha(root/'source.png') == original_hash
        passed.append('GIF cumulative timing and duplicate-frame duration preserved')
        run('atlas_tools.py', 'verify', '--before', root/'source.png', '--after', root/'candidate.png', '--spec', root/'spec.json', '--out', root/'source.png', '--overwrite', ok=False)
        assert sha(root/'source.png') == original_hash
        passed.append('report cannot overwrite its input PNG')
        if args.server:
            calls = [
                {'tool': 'pixel_duplicate_canvas', 'params': {'path': 'source.png', 'dest_path': 'mcp.png'}},
                {'tool': 'pixel_draw_pixels', 'params': {'path': 'mcp.png', 'pixels': [{'x': 5, 'y': 1, 'color': '#e9b867'}], 'preview': True}},
                {'tool': 'pixel_ascii_view', 'params': {'path': 'mcp.png', 'x': 4, 'y': 0, 'width': 4, 'height': 4}},
            ]
            (root/'calls.json').write_text(json.dumps(calls), encoding='utf-8')
            run('mcp_client.py', '--server', args.server, '--root', root, '--calls', root/'calls.json', '--log', root/'mcp-log.json')
            assert Image.open(root/'mcp.png').convert('RGBA').tobytes() == candidate.tobytes()
            log = json.loads((root/'mcp-log.json').read_text(encoding='utf-8'))
            assert log['success'] and log['server']['name'] == 'pixelart_mcp' and log['calls'][1]['images']
            outside = root.parent/(root.name+'-must-not-exist.png')
            (root/'escape.json').write_text(json.dumps([{'tool': 'pixel_duplicate_canvas', 'params': {'path': 'source.png', 'dest_path': str(outside)}}]), encoding='utf-8')
            run('mcp_client.py', '--server', args.server, '--root', root, '--calls', root/'escape.json', '--log', root/'escape-log.json', ok=False)
            assert not outside.exists()
            passed.append('actual MCP stdio read/draw/image receipt; write escape rejected')
        if args.tool_root:
            native = Image.new('RGBA', (32, 32))
            draw = ImageDraw.Draw(native); draw.rectangle((11, 10, 20, 23), fill=blue); draw.rectangle((14, 12, 17, 17), fill=skin)
            native.resize((256, 256), Image.Resampling.NEAREST).save(root/'hires.png')
            run('perfect_pixel.py', '--input', root/'hires.png', '--output', root/'native.png', '--grid', 32, 32, '--tool-root', args.tool_root)
            result = Image.open(root/'native.png').convert('RGBA')
            alpha = result.getchannel('A')
            assert result.size == (32, 32) and set(getattr(alpha, 'get_flattened_data', alpha.getdata)()) <= {0, 255}
            assert json.loads((root/'native.png.json').read_text(encoding='utf-8'))['trimmed_visible_pixels'] == 0
            passed.append('optional upstream PerfectPixel executes on integer-grid synthetic art')
    print(json.dumps({'success': True, 'checks': passed, 'real_game_assets_used': False}, ensure_ascii=False, indent=2))


if __name__ == '__main__':
    sys.stdout.reconfigure(encoding='utf-8')
    sys.stderr.reconfigure(encoding='utf-8')
    main()

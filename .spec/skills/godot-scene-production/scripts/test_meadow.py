import argparse, json, math, re, subprocess, tempfile
from pathlib import Path
from PIL import Image

parser = argparse.ArgumentParser()
parser.add_argument('--godot', required=True)
parser.add_argument('--project', required=True)
a = parser.parse_args()
root = Path(__file__).resolve().parents[1]
config = root / 'assets/meadow-example.json'
with tempfile.TemporaryDirectory(prefix='scene-production-test-') as tmp:
    def run(index):
        out = Path(tmp) / f'{index}.tscn'
        report = Path(tmp) / f'{index}.json'
        subprocess.run([a.godot, '--headless', '--path', a.project, '--script', str(root/'scripts/build_scene.gd'), '--', '--config', str(config), '--output', str(out), '--report', str(report), '--no-mcp'], check=True)
        text = out.read_text(encoding='utf-8')
        groups = {'trees': [], 'bushes': []}
        ys = {'trees': [], 'bushes': []}
        for block in text.split('[node name='):
            match = re.match(r'"(trees|bushes)_\d+".*?\ntransform = Transform3D\(([^)]+)\)', block, re.S)
            if match:
                nums = [float(v.strip()) for v in match.group(2).split(',')]
                groups[match.group(1)].append((nums[9], nums[11]))
                ys[match.group(1)].append(nums[10])
        return groups, json.loads(report.read_text(encoding='utf-8')), ys
    groups, report, ys = run(1)
    again, _, _ = run(2)
    assert groups == again, 'same seed changed placements'
    assert len(groups['trees']) == 12 and len(groups['bushes']) == 20
    assert [x['actual'] for x in report['layers']] == [12, 20]
    for name, filename, h in [('trees', 'Tree_17_Green.png', 4), ('bushes', 'Bush_01_Green.png', 1)]:
        image = Image.open(Path(a.project) / 'assets/world/nature' / filename).convert('RGBA')
        bbox = image.getchannel('A').getbbox()
        expected = h * ((bbox[3] - 1) / image.height - 0.5)
        assert all(abs(y - expected) < 1e-5 for y in ys[name]), 'visible-pixel ground anchor mismatch'
    for name, dist in [('trees', 3), ('bushes', 1)]:
        pts = groups[name]
        for i, (x, z) in enumerate(pts):
            assert -20 <= x <= 20 and -20 <= z <= -10
            assert not (-3 <= x <= 3 and -18 <= z <= -10)
            assert all(math.dist((x, z), q) >= dist - 1e-5 for q in pts[:i])
    assert all(math.dist(t,b) >= 2 - 1e-5 for t in groups['trees'] for b in groups['bushes'])
    print('PASS: counts, deterministic seed, bounds, exclusions, spacing, cross-layer avoidance, visible-pixel ground anchors')

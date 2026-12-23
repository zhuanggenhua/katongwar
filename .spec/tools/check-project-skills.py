"""Read-only checks for a checkout without global skills or host adapters."""
import argparse
import hashlib
import json
import os
import re
from urllib.parse import unquote
from pathlib import Path
import subprocess
import sys

PROJECT = Path(__file__).resolve().parents[2]
SKILLS = PROJECT / '.spec/skills'
ROUTER = SKILLS / 'game-development-router/scripts'
sys.path.insert(0, str(ROUTER))
from route import ROUTES, resolve


def git_names(*args):
    raw = subprocess.check_output(['git','--no-optional-locks',*args],cwd=PROJECT)
    return {p.decode('utf8') for p in raw.split(b'\0') if p}


def compare_global(names):
    home = os.environ.get('CODEX_HOME') or Path.home()/'.codex'
    root = Path(home)/'skills'
    if not root.is_dir():
        raise ValueError(f'global skills directory unavailable: {root}')
    local = {p.parent.name: p for p in SKILLS.glob('*/SKILL.md') if p.is_file()}
    user = {p.parent.name: p for p in root.glob('*/SKILL.md') if p.is_file()}
    shared = local.keys() & user.keys()
    missing = set(names) - shared
    if missing:
        raise ValueError('no matching pair: ' + ', '.join(sorted(missing)))
    results = {}
    for name in sorted(set(names) or shared):
        left, right = local[name], user[name]
        if left.samefile(right):
            results[name] = 'linked'
        elif left.read_text('utf-8-sig') == right.read_text('utf-8-sig'):
            results[name] = 'equal'
        else:
            results[name] = 'review'
    return {'directory': str(root), 'entries': results}


def inventory(base):
    """Compare the installed files, excluding generated environments and caches."""
    ignored = {'.git', '.venv', '__pycache__', '.pytest_cache', '.mypy_cache',
               '.ruff_cache', 'node_modules'}
    contents = {}
    def fail(error):
        raise error
    for folder, dirs, files in os.walk(base, onerror=fail):
        dirs[:] = [d for d in dirs if d not in ignored and not d.endswith('.egg-info')]
        for d in dirs:
            path = Path(folder)/d
            if path.resolve() != path:
                raise ValueError(f'review nested link: {path}')
        for file in files:
            path = Path(folder)/file
            if path.suffix in ('.pyc', '.pyo'):
                continue
            if path.resolve() != path:
                raise ValueError(f'review nested link: {path}')
            data = path.read_bytes()
            if b'\0' not in data:
                try:
                    data = data.decode('utf-8-sig').replace('\r\n','\n').encode()
                except UnicodeDecodeError:
                    pass
            contents[path.relative_to(base).as_posix()] = hashlib.sha256(data).digest()
    return contents


def compare_peer(local, peer):
    roots = [root.resolve(strict=True) for root in (local, peer)]
    a, b = [{p.parent.name for p in root.glob('*/SKILL.md') if p.is_file()} for root in roots]
    if not a & b:
        raise ValueError('no shared skills found')
    entries, extras = {}, {}
    for name in sorted(a & b):
        left, right = [(root/name).resolve(strict=True) for root in roots]
        if left.samefile(right):
            entries[name] = 'linked'
            continue
        x, y = inventory(left), inventory(right)
        delta = {}
        for key in sorted(x.keys() | y.keys()):
            if x.get(key) == y.get(key):
                continue
            side = 'peer-only' if key not in x else 'local-only' if key not in y else 'changed'
            # Report upstream packaging separately. Changed files always require review.
            head = key.split('/')[0]
            if name == 'sprite-gen' and side != 'changed' and head in {
                'tests', '.github', '.githooks', '.gitignore', '.gitleaks.toml',
                'CONTRIBUTORS.md', 'SECURITY.md', 'README.es.md', 'README.fr.md',
                'README.ja.md', 'README.ko.md'
            }:
                label = f'{name}/{head} ({side})'
                extras[label] = extras.get(label, 0) + 1
            else:
                delta[key] = side
        entries[name] = delta or 'equal'
    return {'directory': str(roots[1]), 'entries': entries, 'upstreamPackaging': extras,
            'localOnly': sorted(a-b), 'peerOnly': sorted(b-a)}


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--check-index',action='store_true',
                        help='also require skill paths and local changes to be present in the Git index')
    parser.add_argument('--compare-global', nargs='*', metavar='SKILL',
                        help='report shared SKILL.md differences without modifying either copy')
    parser.add_argument('--peer-skills', type=Path,
                        help='check shared project skill contents against this explicit directory')
    args=parser.parse_args()
    required = {Path(__file__).resolve(), PROJECT/'AGENTS.md', SKILLS/'README.md'}
    problems=[]
    paths=resolve(ROUTES,SKILLS,PROJECT,True)
    for key,value in paths.items():
        if not value or not Path(value).is_relative_to(SKILLS.resolve()):
            problems.append('unavailable project skill: '+key)
    for rel in (
        'pixel-game-reskin/scripts/sequence_audit.py','pixel-game-reskin/scripts/dual_matte.py',
        'pixel-game-reskin/references/sequence-audit.md','vfx-flipbook/scripts/slice_sheet.py',
        'godot-scene-production/scripts/build_scene.gd','godot-scene-production/scripts/landscape.py',
        'godot-scene-production/scripts/sites.py','game-architecture/scripts/check_layout.py',
        'game-camera/scripts/camera.py','game-motion/scripts/timeline.py',
        'game-asset-pipeline/scripts/preflight.py','godot-visual-validation/scripts/compare.py',
        'godot-mass-units/scripts/atlas_batch.gd','game-development-router/scripts/route.py'):
        required.add(SKILLS/rel)
    for name in ('landscape','meadow-example'):
        config=SKILLS/'godot-scene-production/assets'/(name+'.json')
        required.add(config)
        if not config.is_file():
            continue
        data=json.loads(config.read_text(encoding='utf-8-sig'))
        uris=[data['scene']]+[a['texture'] for a in data.get('layers',[])]
        for group in data.get('groups',[]):
            uris.extend(group['textures'])
        for uri in uris:
            if not uri.startswith('res://'):
                problems.append('non-project path: '+uri)
            else:
                required.add(PROJECT/uri[6:])
    # Project policy files can live outside the skill directory.
    for doc in [SKILLS/'README.md',*SKILLS.glob('*/SKILL.md')]:
        required.add(doc)
        if not doc.is_file():
            continue
        for ref in re.findall(r'\]\(([^)]+)\)',doc.read_text(encoding='utf-8-sig')):
            target=unquote(ref.split('#')[0])
            if not target or target.startswith(('https://','http://','mailto:')):
                continue
            absolute=(doc.parent/target).resolve()
            if not absolute.is_relative_to(PROJECT):
                problems.append('external link: '+str(doc)+' -> '+target)
            else:
                required.add(absolute)
    for path in sorted(required):
        if not path.is_file() or not path.resolve().is_relative_to(PROJECT):
            problems.append('missing or external: '+str(path))
    if '.spec/skills' not in (PROJECT/'AGENTS.md').read_text(encoding='utf-8-sig'):
        problems.append('root instructions lack project skills entry')
    result={'entries':len(list(SKILLS.glob('*/SKILL.md'))),'routes':len(ROUTES),
            'resolved':sum(bool(p) for p in paths.values()),'errors':problems}
    if args.compare_global is not None:
        try:
            result['globalComparison'] = compare_global(args.compare_global)
        except (OSError, ValueError) as exc:
            problems.append(str(exc))
    if args.check_index:
        scope=['AGENTS.md','.spec/skills','.spec/tools/'+Path(__file__).name]
        scope.extend(p.relative_to(PROJECT).as_posix() for p in required
                     if not p.is_relative_to(SKILLS) and p.is_relative_to(PROJECT))
        tracked=git_names('ls-files','--cached','-z','--',*scope)
        untracked=git_names('ls-files','--others','--exclude-standard','-z','--',*scope)
        changed=git_names('diff','--name-only','-z','--',*scope)
        missing={p.relative_to(PROJECT).as_posix() for p in required}-tracked
        result['not_in_index']=sorted(untracked | changed | missing)
    if args.peer_skills:
        try:
            report = compare_peer(SKILLS, args.peer_skills)
            result['peerComparison'] = report
            problems.extend('skill content differs: '+name for name, value in report['entries'].items()
                            if isinstance(value, dict))
        except (OSError, ValueError) as exc:
            problems.append(str(exc))
    print(json.dumps(result,ensure_ascii=False,indent=2))
    return int(bool(problems or result.get('not_in_index')))


if __name__=='__main__':
    raise SystemExit(main())

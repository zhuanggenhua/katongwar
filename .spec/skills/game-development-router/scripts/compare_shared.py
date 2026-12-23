"""Compare shared skill resources without writing to either skill root."""
import argparse
import hashlib
import json
from pathlib import Path

FULL = 'game-development-router game-architecture game-asset-pipeline game-camera game-motion godot-scene-production godot-visual-validation godot-mass-units vfx-flipbook'.split()
PARTIAL = ['pixel-game-reskin','sprite-animation']
SKIP = {'__pycache__','.git','.venv','node_modules','.pytest_cache'}


def inventory(root):
    files={}
    for name in FULL + PARTIAL:
        folder=root/name
        for p in folder.rglob('*'):
            if not p.is_file() or SKIP.intersection(p.relative_to(folder).parts) or p.suffix=='.pyc':
                continue
            if name in PARTIAL and p.name=='SKILL.md':
                continue
            if name=='pixel-game-reskin' and p.parent==folder/'references' and p.name in {
                'video-reskin.md','generation-and-pixels.md','frame-selection.md'}:
                continue
            raw=p.read_bytes()
            if p.suffix in {'.py','.md','.gd','.tscn','.json','.yaml','.lua','.mts'}:
                raw=raw.replace(b'\r\n',b'\n')
            files[p.relative_to(root).as_posix()]=hashlib.sha256(raw).hexdigest()
    return files


def check(a,b):
    first,second=inventory(a),inventory(b)
    errors=[]
    if a.resolve()==b.resolve():
        errors.append('same skill root')
    for name in FULL + PARTIAL:
        if (a/name).resolve()==(b/name).resolve():
            errors.append('shared directory instead of two copies: '+name)
        for root in [a,b]:
            doc=root/name/'SKILL.md'
            if not doc.is_file() or (name in PARTIAL and 'sequence-audit.md' not in doc.read_text('utf-8-sig')):
                errors.append('missing entry: '+str(doc))
    for path in sorted(first.keys()|second.keys()):
        if first.get(path)!=second.get(path):
            errors.append(path)
    return {'identical_directories_expected':FULL,'customized':PARTIAL,
            'file_counts':[len(first),len(second)],'differences':errors}


if __name__=='__main__':
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('other',type=Path,help='other skills directory, not a project root')
    args=p.parse_args()
    result=check(Path(__file__).resolve().parents[2],args.other)
    print(json.dumps(result,ensure_ascii=False,indent=2))
    raise SystemExit(1 if result['differences'] else 0)

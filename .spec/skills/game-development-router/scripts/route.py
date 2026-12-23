"""Resolve a task type to available skill documents. No shell invocation or network."""
import argparse,json
from pathlib import Path

ROUTES={
 'environment':['godot-scene-production','procedural-gen'],
 'layout':['game-architecture','level-design'],
 'building':['game-architecture','godot-scene-production'],
 'camera':['game-camera'],
 'lighting':['godot-scene-production','godot-visual-validation'],
 'review':['godot-visual-validation'],
 'crowd':['godot-mass-units'],
 'motion':['game-motion'],
 'reference':['game-motion','game-art-reference-search'],
 'model':['game-asset-pipeline'],
 'reskin':['pixel-game-reskin'],
 'character':['game-art-reference-search','game-graphics','pixel-game-reskin'],
 'animation':['sprite-animation','sprite-gen'],
 'matte':['pixel-game-reskin'],
 'scenes':['godot','godot-nodes-scenes','godot-gdscript'],
 'physics':['godot-physics'],
 'sequence':['pixel-game-reskin','sprite-animation'],
 'flipbook':['game-vfx','vfx-flipbook'],
 'site':['godot-scene-production','game-architecture'],
 'tilemap':['godot-2d-tilemap','godot-tilemap'],
 'state':['game-ai','godot-gdscript'],
 'test':['godot-gdscript-headless-testing'],
 'fx':['game-vfx','game-feel'],
}
def resolve(tasks,base,project=None,local_only=False):
    roots=[]
    if project:
        roots.append(project/'.spec/skills')
        if not local_only:
            roots.append(project/'.agents/skills')
    if not local_only:
        roots.append(base)
    matches={}
    for task in tasks:
        for key in ROUTES[task]:
            if key in matches:
                continue
            paths=[r/key/'SKILL.md' for r in roots]
            found=next((p.resolve() for p in paths if p.is_file() and
                        (not local_only or p.resolve().is_relative_to(project.resolve()))),None)
            matches[key]=str(found) if found else None
    return matches

if __name__=='__main__':
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('tasks',nargs='+',choices=list(ROUTES))
    p.add_argument('--project',type=Path)
    p.add_argument('--project-only',action='store_true',help='resolve only from the project .spec/skills directory')
    a=p.parse_args()
    if a.project_only and not a.project:
        p.error('--project-only requires --project')
    if a.project and not a.project.is_dir():
        p.error('unknown project')
    result=resolve(a.tasks,Path(__file__).resolve().parents[2],a.project,a.project_only)
    print(json.dumps(result,ensure_ascii=False,indent=2))
    raise SystemExit(2 if None in result.values() else 0)

"""Apply a reviewed, literal UTF-8 change to existing copies of a user-owned skill."""
import argparse
import hashlib
import json
import os
from pathlib import Path
import sys


def prepare(roots, name, changes):
    if not name or Path(name).name != name or name in ('.', '..') or ':' in name:
        raise ValueError('invalid skill name')
    copies = []
    for root in roots:
        root = root.resolve(strict=True)
        base = (root/name).resolve()
        if not (base/'SKILL.md').is_file():
            print('not installed, skipped:', root/name)
        elif base not in copies:
            copies.append(base)
    if len(copies) < 2:
        raise ValueError('fewer than two independent copies')
    if not isinstance(changes, dict) or not changes:
        raise ValueError('expected {relative_path: {before: ..., after: ...}}')
    plan = {}
    for rel, change in changes.items():
        before, after = change['before'], change['after']
        if not before.strip() or not after.strip() or before == after or '\r' in before+after:
            raise ValueError('use distinct, nonempty blocks with LF line endings')
        if Path(rel).anchor or '..' in Path(rel).parts or ':' in rel:
            raise ValueError(f'invalid path: {rel}')
        key = Path(rel).as_posix().casefold()
        if name.casefold() == 'game-vfx' and key.startswith('references/upstream/'):
            raise ValueError('upstream references are read-only')
        if name.casefold() == 'godot-gdscript' and key not in ('skill.md', 'project-guide.md'):
            raise ValueError('only the local GDScript guide is editable')
        if name.casefold() == 'sprite-gen' and key != 'skill.md' and not (
                key.startswith('docs/') and key.endswith('.md')):
            raise ValueError('sprite-gen package source is read-only')
        for base in copies:
            original = base/rel
            if name.casefold() == 'godot-gdscript':
                guide = base/'project-guide.md'
                original = guide if guide.is_file() else base/'SKILL.md'
                if not guide.is_file() and (base/'NOTICE').exists():
                    raise ValueError(f'cannot edit upstream entry: {base}')
            path = original.resolve(strict=True)
            if path != original or not path.is_relative_to(base) or path.stat().st_nlink != 1:
                raise ValueError(f'review linked file manually: {original}')
            if path in plan:
                raise ValueError(f'duplicate edit: {path}')
            raw = path.read_bytes()
            text = raw.decode('utf-8')
            if '\0' in text or '\r' in text.replace('\r\n','') or ('\r' in text and '\n' in text.replace('\r\n','')):
                raise ValueError(f'binary or mixed line endings: {path}')
            if '\r' in text:
                old, new = (block.replace('\n','\r\n') for block in (before, after))
            else:
                old, new = before, after
            # When adding or removing a paragraph, one block may contain the other.
            if text.count(new) == 1 and text.count(old) == new.count(old):
                result = raw
            elif (text.count(old) == 1 and text.count(new) == old.count(new)
                  and (new.strip() in old or new.strip() not in text)):
                result = text.replace(old, new, 1).encode('utf-8')
            else:
                raise ValueError(f'conflicting or ambiguous block: {path}')
            plan[path] = raw, result
    return plan


def apply(plan):
    for path, (before, _) in plan.items():
        if path.read_bytes() != before:
            raise ValueError(f'changed during review: {path}')
    written = []
    try:
        for path, (before, after) in plan.items():
            if before == after:
                continue
            if path.read_bytes() != before:
                raise ValueError(f'changed during sync: {path}')
            path.write_bytes(after)
            written.append(path)
            if path.read_bytes() != after:
                raise ValueError(f'check partial write: {path}')
    except Exception:
        for path in reversed(written):
            before, after = plan[path]
            if path.read_bytes() == after:
                path.write_bytes(before)
            else:
                print('review concurrent or partial edit:', path, file=sys.stderr)
        raise


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('skill')
    parser.add_argument('--peer-skills', required=True, type=Path)
    parser.add_argument('--apply', action='store_true')
    args = parser.parse_args()
    home = Path(os.environ.get('CODEX_HOME') or Path.home()/'.codex')
    roots = [home/'skills', Path(__file__).resolve().parents[1]/'skills', args.peer_skills]
    plan = prepare(roots, args.skill, json.load(sys.stdin))
    for path, (before, after) in plan.items():
        print('current' if before == after else 'edit', hashlib.sha256(before).hexdigest()[:12], path)
    if args.apply:
        apply(plan)
        print('updated', sum(a != b for a, b in plan.values()))


if __name__ == '__main__':
    try:
        main()
    except (OSError, ValueError, KeyError, TypeError, AttributeError) as error:
        sys.exit(str(error))

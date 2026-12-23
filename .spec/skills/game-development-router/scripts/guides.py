"""Browse bundled read-only documentation without extracting, registering or executing packages."""
from argparse import ArgumentParser
from pathlib import Path
from zipfile import ZipFile
import sys
ROOT=Path(__file__).resolve().parents[1]/'references'

def select(z, query):
    return [n for n in z.namelist() if query.casefold() in n.casefold()]

def main():
    p=ArgumentParser(description=__doc__)
    p.add_argument('pack',choices=('bevy','blender','threejs'))
    group=p.add_mutually_exclusive_group()
    group.add_argument('--find',default='',help='substring of guide path')
    group.add_argument('--read',help='exact internal path')
    p.add_argument('--lines',type=int,default=50,help='default 50, 0 shows full document')
    p.add_argument('--start',type=int,default=1)
    args=p.parse_args()
    if args.lines<0 or args.start<1:
        p.error('invalid range')
    with ZipFile(ROOT/(args.pack+'.zip')) as z:
        if args.read:
            if args.read not in z.namelist():
                p.error('use the exact path in --find results')
            rows=z.read(args.read).decode('utf-8-sig').splitlines()
            start=args.start-1
            print('\n'.join(rows[start:start+args.lines if args.lines else None]))
        else:
            names=select(z,args.find)
            print('\n'.join(names))
            return 0 if names else 1

if __name__=='__main__':
    sys.exit(main())

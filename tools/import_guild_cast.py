"""python tools/import_guild_cast.py <godot-console>   (requires PyYAML)."""
import subprocess
import sys
import tarfile
import tempfile
from pathlib import Path

import yaml

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / 'assets/source_packages/LayerLab/2D Minimal - Character Maker 1.1.0.unitypackage'
PARTS = {
    'Body': 'Body',
    'Head': 'Head',
    'Body_Beard_001': 'mustache',
    'Body_Beard_005': 'beard',
    'Body_Beard_011': 'goatee',
    'Body_Eye_006': 'plain',
    'Body_Eye_008': 'alert',
    'Body_Eye_010_Black': 'warm',
    'Body_Eye_010_Green': 'green',
    'Body_Eye_017': 'smile',
    'Body_Hair_003': 'curls',
    'Body_Hair_005': 'bun',
    'Body_Hair_007': 'braid',
    'Body_Hair_010': 'crop',
    'Body_Hair_016': 'part',
    'Body_Hair_018': 'bob',
    'Body_Hair_020': 'short',
    'Body_Hair_023': 'wave',
    'Body_Hair_024': 'tail',
    'FA_Chest_003_BrownWhite': 'vest',
    'FA_Chest_003_GrayWhite': 'linen',
    'FA_Chest_005_Green': 'tunic',
    'FA_Chest_006_Brown': 'travel',
    'FA_Chest_015_GrayBlack': 'coal',
    'FA_Chest_015_GreenSilver': 'sage',
    'FA_Chest_015_RedGold': 'wine',
    'FA_Chest_016_BlueYellow': 'blue',
    'FA_Chest_016_PurpleYellow': 'plum',
    'FA_WP_Sub_Book_001_Blue': 'book',
    'FA_WP_Sub_Book_001_Red': 'ledger',
    'FA_WP_Sub_Food_001_Rainbow': 'skewer',
    'FA_WP_Sub_Meat_001_Brown': 'meat',
    'FA_Helmet_011_Green': 'hat',
    'FA_Helmet_013_Dark': 'witch',
    'FA_Helmet_016_Blue': 'cap',
}


def unpack(folder):
    found = set()
    with tarfile.open(SOURCE, 'r:gz') as package:
        for entry in package.getmembers():
            if not entry.name.endswith('/pathname'):
                continue
            path = package.extractfile(entry).read().decode('utf8').splitlines()[0]
            if '/Thumbnail/' in path or not path.endswith('.png') or Path(path).stem not in PARTS:
                continue
            name = PARTS[Path(path).stem]
            base = entry.name[:-len('pathname')]
            meta = yaml.safe_load(package.extractfile(base+'asset.meta'))['TextureImporter']
            if name in found or meta['alignment'] != 0 or meta['spritePixelsToUnits'] != 100:
                raise ValueError(f'Duplicate or incompatible sprite: {path}')
            (folder / (name+'.png')).write_bytes(package.extractfile(base+'asset').read())
            found.add(name)
    missing = set(PARTS.values()) - found
    if missing:
        raise ValueError(f'Missing sprites: {missing}')


if __name__ == '__main__':
    with tempfile.TemporaryDirectory() as temp:
        unpack(Path(temp))
        subprocess.run([sys.argv[1], '--headless', '--path', str(ROOT), '--script',
                        'res://tools/build_guild_atlas.gd', '--', temp, '--no-mcp'], check=True)

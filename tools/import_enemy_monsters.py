"""将两套 Layer Lab Enemy Monster 的原预制体、分件及曲线转换到 Godot 4。

用法见 assets/enemy_monsters/README.md。只读包内数据，不向项目解包 Unity 工程。
"""
import argparse
import hashlib
import math
import re
import tarfile
from pathlib import Path

import yaml

ROOT = Path(__file__).resolve().parents[1]
ASSETS = "assets/enemy_monsters"
PACKAGES = {
    "2D Minimal - Enemy Monster1.unitypackage": "efc17a7f0b045f7c20f087140d0b1963973ce7ccb6b44ffcb0feed8029ee2219",
    "2D Minimal - Enemy Monster2.unitypackage": "a1169d5f518accd17149e68389b10443f213b3c6f1df228c9be9c709cc19f992",
}
LOADER = getattr(yaml, "CSafeLoader", yaml.SafeLoader)
PPU = 100


def read_package(path):
    with tarfile.open(path) as archive:
        raw = {i.name: archive.extractfile(i).read() for i in archive if i.isfile()}
    return {key.split("/")[0]: (data.decode("utf8").splitlines()[0].strip(), raw[key[:-8]+"asset"],
                                raw[key[:-8]+"asset.meta"], raw.get(key[:-8]+"preview.png"))
            for key, data in raw.items() if key.endswith("/pathname") and key[:-8]+"asset" in raw}


def images(package, outputs):
    sprites = {}
    outputs[f"{ASSETS}/previews/.gdignore"] = b""
    for guid, (path, blob, meta, preview) in package.items():
        if path.endswith(".png") and "/Sprites/" in path:
            settings = yaml.load(meta, Loader=LOADER)["TextureImporter"]
            if (settings["spritePixelsToUnits"], settings["spriteMode"], settings["alignment"]) != (PPU, 1, 0):
                raise ValueError(f"需要单张、中心枢轴、100 px/单位的分件：{path}")
            target = f"{ASSETS}/{path.split('/Sprites/')[1]}"
            outputs[target] = blob
            sprites[guid] = "res://" + target
        elif path.endswith(".prefab"):
            outputs[f"{ASSETS}/previews/{Path(path).stem}.png"] = preview
    return sprites


def documents(blob):
    # 将 Unity YAML 的对象 ID 作为文档内字段保留，组件和骨骼严格按 ID 追溯。
    text = re.sub(r"^%.*$", "", blob.decode("utf-8-sig"), flags=re.M)
    text = re.sub(r"^--- !u!\d+ &(-?\d+)", r"---\n_id: \1", text, flags=re.M)
    return {doc.pop("_id"): doc for doc in yaml.load_all(text, Loader=LOADER)}


def number(value):
    if value == 0:
        return "0.0"
    s = format(value, ".9g")
    return s if "." in s or "e" in s else s + ".0"


def vector(x, y):
    return f"Vector2({number(x)}, {number(y)})"


def prefab(blob, sprites):
    docs = documents(blob)
    nodes = {}
    root = next(i for i, d in docs.items() if "Transform" in d and not d["Transform"]["m_Father"]["fileID"])
    animator = next(d["Animator"] for d in docs.values() if "Animator" in d)
    controller = animator["m_Controller"]["guid"]

    def descend(index, parent):
        transform = docs[index]["Transform"]
        obj = docs[transform["m_GameObject"]["fileID"]]["GameObject"]
        path = (parent + "/" + obj["m_Name"]).lstrip("/") if index != root else ""
        if path in nodes:
            raise ValueError(f"同名节点：{path}")
        pos = transform["m_LocalPosition"]
        q = transform["m_LocalRotation"]
        scale = transform["m_LocalScale"]
        props = {
            "position": vector(pos["x"] * PPU, -pos["y"] * PPU),
            "rotation": number(-2 * math.atan2(q["z"], q["w"])),
            "scale": vector(scale["x"], scale["y"]),
            "visible": str(bool(obj["m_IsActive"])).lower(),
        }
        nodes[path] = props
        for comp in obj["m_Component"]:
            sr = docs[comp["component"]["fileID"]].get("SpriteRenderer")
            if sr:
                props.update({
                    "texture": sprites[sr["m_Sprite"]["guid"]],
                    "z_index": str(sr["m_SortingOrder"]),
                    "self_modulate:a": number(sr["m_Color"]["a"]),
                })
        for child in transform["m_Children"]:
            descend(child["fileID"], path)

    descend(root, "")
    return controller, nodes


def controller_clips(blob, clips):
    docs = documents(blob)
    states = [d["AnimatorState"] for d in docs.values() if "AnimatorState" in d]
    default = next(d["AnimatorStateMachine"]["m_DefaultState"]["fileID"] for d in docs.values()
                   if "AnimatorStateMachine" in d)
    if not docs[default]["AnimatorState"]["m_Name"].endswith("Idle"):
        raise ValueError("默认动作不是 Idle")
    result = {}
    for state in states:
        name = state["m_Name"].split("_")[-1]
        result[name] = clips[state["m_Motion"]["guid"]]
    if set(result) != {"Idle", "Walk", "Attack", "Hit", "Dead"}:
        raise ValueError(list(result))
    return result


def interpolate(a, b, t, component):
    def get(key, prop):
        return key[prop][component] if component else key[prop]

    dt = b["time"] - a["time"]
    u = (t - a["time"]) / dt
    return ((1 + 2*u) * (1-u)**2 * get(a, "value") + u * (1-u)**2 * dt * get(a, "outSlope")
            + (3 - 2*u) * u**2 * get(b, "value") - u**2 * (1-u) * dt * get(b, "inSlope"))


def continuous(keys, prop, rate):
    """分段求原始无权 Hermite 曲线，保留源键，按原采样率补足区间。"""
    def encode(value):
        if prop == "position":
            return vector(value["x"] * PPU, -value["y"] * PPU)
        if prop == "scale":
            return vector(value["x"], value["y"])
        if prop == "rotation":
            return number(-math.radians(value["z"]))
        return number(value)

    samples = [(keys[0]["time"], encode(keys[0]["value"]))]
    for a, b in zip(keys, keys[1:]):
        steps = max(1, round((b["time"] - a["time"]) * rate))
        for step in range(1, steps):
            t = a["time"] + (b["time"] - a["time"]) * (step / steps)
            if isinstance(a["value"], dict):
                value = {axis: interpolate(a, b, t, axis) for axis in a["value"]}
            else:
                value = interpolate(a, b, t, None)
            samples.append((t, encode(value)))
        samples.append((b["time"], encode(b["value"])))
    return samples


def clip_tracks(clip, sprites):
    tracks = {}
    for kind, prop in [("m_PositionCurves", "position"), ("m_ScaleCurves", "scale"),
                       ("m_EulerCurves", "rotation"), ("m_FloatCurves", ""), ("m_PPtrCurves", "texture")]:
        for curve in clip[kind]:
            if kind == "m_FloatCurves":
                prop = {"m_Color.a": "self_modulate:a", "m_IsActive": "visible"}[curve["attribute"]]
            if prop == "texture":
                keys = [(k["time"], sprites[k["value"]["guid"]]) for k in curve["curve"]]
            elif prop == "visible":
                keys = [(k["time"], str(bool(k["value"])).lower()) for k in curve["curve"]["m_Curve"]]
            else:
                keys = continuous(curve["curve"]["m_Curve"], prop, clip["m_SampleRate"])
            if keys[0][0] > 0:
                keys.insert(0, (0, keys[0][1]))
            tracks[curve["path"], prop] = keys
    return clip["m_AnimationClipSettings"]["m_StopTime"], [e["time"] for e in clip["m_Events"]], tracks


def references(paths):
    return {path: str(i+1) for i, path in enumerate(sorted(paths))}


def texture_refs(refs):
    return [f'[ext_resource type="Texture2D" path="{path}" id="{ident}"]' for path, ident in refs.items()]


def library_text(nodes, clips):
    # 同一控制器含其它变体的尾巴、翅膀等。只输出该预制体实际存在的轨道。
    animated = sorted({pair for _, _, tracks in clips.values() for pair in tracks if pair[0] in nodes})
    reset = {(p, prop): [(0, nodes[p][prop])] for p, prop in animated}
    all_clips = {"RESET": (0.001, [], reset), **clips}
    refs = references({value for _, _, tracks in all_clips.values() for (p, prop), keys in tracks.items()
                       if prop == "texture" and p in nodes for _, value in keys})
    lines = ['[gd_resource type="AnimationLibrary" format=3]', ''] + texture_refs(refs)
    for name, (duration, events, tracks) in all_clips.items():
        lines.extend(["", f'[sub_resource type="Animation" id="{name}"]', f'resource_name = "{name}"',
                      f"length = {number(duration)}", "step = 0.0166666667"])
        if name != "RESET":
            lines.append("loop_mode = 1")
        if events:
            lines.append(f'metadata/contact_time = {number(events[0])}')
            lines.append('metadata/event_times = PackedFloat32Array(' + ', '.join(map(number, events)) + ')')
        # Unity 的默认状态写回，防止上一段攻击、受击或死亡贴图停留到下一个动作。
        for i, pair in enumerate(animated):
            path, prop = pair
            keys = tracks.get(pair, reset[pair])
            discrete = prop in ("texture", "visible")
            times = ", ".join(number(t) for t, _ in keys)
            values = ", ".join(f'ExtResource("{refs[v]}")' if prop == "texture" else v for _, v in keys)
            transitions = ", ".join("1" for _ in keys)
            lines.extend([f'tracks/{i}/type = "value"', f'tracks/{i}/path = NodePath("{path}:{prop}")',
                          f'tracks/{i}/interp = {0 if discrete else 1}', f'tracks/{i}/loop_wrap = false',
                          f'tracks/{i}/keys = {{"times": PackedFloat32Array({times}), '
                          f'"transitions": PackedFloat32Array({transitions}), '
                          f'"update": {int(discrete)}, "values": [{values}]}}'])
    lines.extend(["", "[resource]", "_data = {"])
    lines.append(",\n".join(f'&"{name}": SubResource("{name}")' for name in all_clips))
    lines.append("}")
    return ("\n".join(lines) + "\n").encode("utf8")


def scene_text(name, nodes, library):
    refs = references({props["texture"] for props in nodes.values() if "texture" in props})
    lines = ['[gd_scene format=3]', "", f'[ext_resource type="AnimationLibrary" path="res://{library}" id="library"]']
    lines.extend(texture_refs(refs))
    lines.extend(["", f'[node name="{name}" type="Node2D"]'])
    defaults = {"position": "Vector2(0.0, 0.0)", "scale": "Vector2(1.0, 1.0)", "visible": "true",
                "rotation": "0.0", "self_modulate:a": "1.0"}
    for path, props in nodes.items():
        if not path:
            continue
        parent, _, node = path.rpartition("/")
        kind = "Sprite2D" if "texture" in props else "Node2D"
        lines.extend(["", f'[node name="{node}" type="{kind}" parent="{parent or "."}"]'])
        for prop, value in props.items():
            if defaults.get(prop) == value:
                continue
            if prop == "texture":
                value = f'ExtResource("{refs[value]}")'
            elif prop == "self_modulate:a":
                prop, value = "self_modulate", f"Color(1, 1, 1, {value})"
            lines.append(f"{prop} = {value}")
    lines.extend(["", '[node name="AnimationPlayer" type="AnimationPlayer" parent="."]',
                  'libraries = {&"": ExtResource("library")}', 'autoplay = "Idle"'])
    return ("\n".join(lines) + "\n").encode("utf8")


def convert(package, outputs):
    sprites = images(package, outputs)
    clips = {guid: clip_tracks(next(iter(documents(blob).values()))["AnimationClip"], sprites)
             for guid, (p, blob, _, _) in package.items() if p.endswith(".anim")}
    controllers = {guid: controller_clips(blob, clips) for guid, (p, blob, _, _) in package.items()
                   if p.endswith(".controller")}
    libraries = {}
    prefabs = sorted((p, blob) for p, blob, _, _ in package.values() if p.endswith(".prefab"))
    gallery = []
    for path, blob in prefabs:
        name = Path(path).stem
        family = Path(path).parent.name
        if not gallery or gallery[-1][0] != family:
            gallery.append((family, []))
        gallery[-1][1].append(f"[![{name}]({name}.png)]({name}.png)<br>[{name}](../../../scenes/monsters/{name}.tscn)")
        controller, nodes = prefab(blob, sprites)
        contents = library_text(nodes, controllers[controller])
        if contents not in libraries:
            suffix = family if f"data/monsters/{family}.tres" not in outputs else name
            libraries[contents] = f"data/monsters/{suffix}.tres"
            outputs[libraries[contents]] = contents
        outputs[f"scenes/monsters/{name}.tscn"] = scene_text(name, nodes, libraries[contents])
    print(f"{len(sprites)} 分件，{len(prefabs)} 预制体，{len(controllers)} 控制器，"
          f"{len(clips)} 源动作，{len(libraries)} 份可共享动作库")
    rows = []
    for family, entries in gallery:
        rows.extend(["", f"### {family}", "", "| 外观 | 外观 | 外观 | 外观 |", "| --- | --- | --- | --- |"])
        for i in range(0, len(entries), 4):
            row = entries[i:i+4]
            rows.append("| " + " | ".join(row + [""] * (4 - len(row))) + " |")
    return rows


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("dir", type=Path, help="两套 unitypackage 所在目录")
    parser.add_argument("--check", action="store_true", help="只读核对正式文件")
    args = parser.parse_args()
    outputs = {}
    gallery = ["# Layer Lab · Enemy Monster 原包预览", "",
               "图片来自作者随包提供的 Unity 预制体缩略图。点击图片看原图，点击名称打开 Godot 分件场景。"
               "动作与导入规则见[素材说明](../README.md)。"]
    for file, digest in PACKAGES.items():
        path = args.dir / file
        if hashlib.sha256(path.read_bytes()).hexdigest() != digest:
            raise ValueError(f"{file} 与已核对的源版本不一致")
        gallery.extend(["", "## " + path.stem, *convert(read_package(path), outputs)])
    outputs[f"{ASSETS}/previews/index.md"] = ("\n".join(gallery) + "\n").encode("utf8")
    changed = 0
    for relative, blob in outputs.items():
        target = ROOT / relative
        if target.is_file():
            existing = target.read_bytes()
            if target.suffix in (".tres", ".tscn", ".md"):
                existing = existing.replace(b"\r\n", b"\n")
            if existing == blob:
                continue
        if args.check:
            raise ValueError(f"文件缺失或与原包不一致：{relative}")
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_bytes(blob)
        changed += 1
    print(f"核对 {len(outputs)} 文件，写入 {changed} 文件。")


if __name__ == "__main__":
    main()

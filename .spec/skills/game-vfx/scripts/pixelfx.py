"""PixelFX 基线、Godot 离线烘焙、粒子检查和性能对比。"""
import argparse
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys

REV = "88eeaaf3033987843265eb81f6061510c0dd664d"
HOME = Path(os.environ.get("CODEX_HOME") or Path.home() / ".codex")
HERE = Path(__file__).resolve().parent
JS = """
import {loadEffect,renderFrames} from './tools/lib/fxlib.mjs';
const fx=await loadEffect(process.argv[1]);
const r=renderFrames(fx,{actor:false});
const stats=[r.w,r.h,r.n,r.fps,fx.meta.loop,...fx.meta.origin];
process.stdout.write(JSON.stringify(stats)+'\\n');
for(const frame of r.frames) process.stdout.write(Buffer.from(frame.clear));
"""


def run(cmd, cwd=None):
    p = subprocess.run(cmd, cwd=cwd, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                       timeout=900, encoding="utf8", errors="replace")
    if p.returncode or re.search(r"(?m)^(?:SCRIPT )?ERROR:", p.stdout):
        raise RuntimeError(p.stdout[-2400:] or f"退出码 {p.returncode}")
    return p.stdout.strip()


def check_id(key):
    if not re.fullmatch(r"[a-z0-9_-]+/[a-z0-9_-]+", key):
        raise ValueError(f"需要单个 category/name，收到 {key}")
    return key


def compare(sheet, raw, meta):
    from PIL import Image, ImageChops
    w, h, count, fps, loop, x, y = meta
    doc = json.loads(sheet.with_suffix(".json").read_text(encoding="utf8"))
    info = doc["meta"]["pixelfx"]
    if (info["frameSize"], info["frames"], info["fps"], info["loop"], info["pivot"]) != (
            [w,h], count, fps, loop, [x,y]) or len(doc["frames"]) != count:
        raise ValueError("帧尺寸、帧数、帧率、循环或原点不一致")
    step = w*h*4
    if len(raw) != step*count:
        raise ValueError("JS 原始帧数据不完整")
    img = Image.open(sheet).convert("RGBA")
    worst = [0]*4
    changed = []
    for i,row in enumerate(doc["frames"]):
        f = row["frame"]
        u,v = f["x"], f["y"]
        if (f["w"],f["h"]) != (w,h) or min(u,v)<0 or u+w>img.width or v+h>img.height:
            raise ValueError(f"非法图集区域 {i}")
        js = Image.frombytes("RGBA",(w,h),raw[i*step:(i+1)*step])
        gd = img.crop((u,v,u+w,v+h))
        delta = [r[1] for r in ImageChops.difference(js,gd).getextrema()]
        if any(delta):
            changed.append(i)
        worst = list(map(max,worst,delta))
    return {"frames":count,"fps":fps,"loop":loop,"pivot":[x,y],
            "max_rgba":worst,"changed_frames_zero_based":changed,
            "exact":not changed,"within_tolerance":max(worst[:3])<=1 and worst[3]==0}


def perf_rows(report, mode, ids, stress):
    port = "particle" if mode == "particle" else "pixel-"+mode
    if report["port"] != port or report["stress"] != stress or not report["machine"]["gpu"]:
        raise ValueError("性能报告与运行配置不符")
    for key in ids:
        stats = report["effects"][key]
        for case in ("single","crowd") + (("bake",) if mode=="baked" else ()):
            row = stats[case]
            if row["frames"] <= 0 or row["frame_ms"]["mean"] <= 0:
                raise ValueError(f"{key} 缺少帧耗时")
            yield [key,mode,case,row["frames"],row["frame_ms"]["mean"],
                   row["frame_ms"]["p95"],row["gpu_ms"]["mean"],row["draw_calls"]["mean"],
                   row["video_mem_mb"]]


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("action",choices=["list","bake","audit","gpu-check","perf"])
    p.add_argument("ids",nargs="+")
    p.add_argument("--repo",type=Path,default=HOME/"tools/pixelfx-godot")
    p.add_argument("--godot",default=os.getenv("GODOT") or shutil.which("godot") or shutil.which("godot4"))
    p.add_argument("--out",type=Path,help="新建的输出目录")
    p.add_argument("--stress",type=int,default=64)
    p.add_argument("--cache",type=Path,default=HOME/"cache"/("pixelfx-gpu-"+REV[:8]))
    a=p.parse_args()
    repo=a.repo.resolve()
    if run(["git","rev-parse","HEAD"],repo)!=REV:
        raise ValueError("请使用说明中的固定版本")
    if run(["git","status","--porcelain","--untracked-files=no"],repo):
        raise ValueError("上游有已跟踪文件变动，请用干净的固定版本")
    if a.action=="list":
        ids=sorted(str(f.relative_to(repo/"src/fx").with_suffix("").as_posix())
                   for f in (repo/"src/fx").glob("*/*.js") if not f.name.startswith("_")
                   and (repo/"godot/addons/pixelfx/fx"/f.parent.name/(f.stem+".gd")).is_file())
        print("\n".join(key for key in ids if any(q.lower() in key for q in a.ids)))
        return
    for key in a.ids:
        check_id(key)
        if not (repo/"godot/addons/pixelfx/fx"/(key+".gd")).is_file():
            raise ValueError(f"找不到 {key}")
    if not a.godot or a.stress < 1:
        raise ValueError("指定 --godot 和正数 --stress")
    version=run([a.godot,"--version"])
    print(version,flush=True)
    gpu=a.cache.resolve()
    if a.action in ("gpu-check","perf"):
        if gpu.is_relative_to(repo):
            raise ValueError("缓存请放在上游库外")
        if not gpu.exists():
            shutil.copytree(repo/"godot-particle",gpu,ignore=shutil.ignore_patterns(".godot","records"))
        if not (gpu/"project.godot").exists() or (gpu/"project.godot").read_bytes()!=(repo/"godot-particle/project.godot").read_bytes():
            raise ValueError("缓存目录不匹配，请指定新的 --cache")
        marker=gpu/".godot/pfx-version"
        if not marker.exists() or marker.read_text()!=REV+version:
            run([a.godot,"--headless","--path",gpu,"--import"])
            marker.write_text(REV+version)
        result=run([a.godot,"--headless","--path",gpu,"-s","res://tools/cli.gd","--","check",*a.ids])
        print(result)
        if f"{len(a.ids)} effects: {len(a.ids)} pass" not in result:
            raise RuntimeError("未核对所有粒子场景")
        if a.action=="gpu-check":
            return
    if not a.out:
        raise ValueError("需要 --out 指向新目录")
    out=a.out.resolve()
    if any(out.is_relative_to(d) for d in (repo,gpu,HERE.parent)):
        raise ValueError("请在源码和缓存外输出")
    out.mkdir(parents=True,exist_ok=False)
    gd=repo/"godot"
    if a.action=="perf":
        rows=[]
        machine=None
        for mode in ("live","baked","particle"):
            dst=out/(mode+".json")
            cmd=[a.godot,"--path",gpu if mode=="particle" else gd,"--rendering-method",
                 "gl_compatibility","--rendering-driver","opengl3","--disable-vsync",
                 "--audio-driver","Dummy","--resolution","1280x720","-s","res://tools/cli.gd",
                 "--","perf",*a.ids,"--stress",str(a.stress),"--out",dst.as_posix()]
            if mode!="particle":
                cmd+=["--mode",mode]
            print(run(cmd))
            report=json.loads(dst.read_text(encoding="utf8"))
            if machine is not None and machine!=report["machine"]:
                raise ValueError("三次测试环境不同")
            machine=report["machine"]
            rows.extend(perf_rows(report,mode,a.ids,a.stress))
        import csv
        with (out/"compare.csv").open("w",encoding="utf8",newline="") as f:
            table=csv.writer(f)
            table.writerow(["effect","mode","case","frames","mean_ms","p95_ms","gpu_mean_ms","draws","video_mb"])
            table.writerows(rows)
        return
    print(run([a.godot,"--headless","--path",gd,"-s","res://tools/cli.gd","--","sheets",
               *a.ids,"--spriteframes","--out",out.as_posix()]))
    verified=run([a.godot,"--headless","--path",gd,"-s",HERE/"verify_pixelfx.gd","--",out.as_posix(),*a.ids])
    if verified.count("SpriteFrames OK ") != len(a.ids):
        raise ValueError("未完整回读 SpriteFrames")
    print(verified)
    report={"revision":REV,"godot":version,"effects":{}}
    for key in a.ids:
        img=out/(key+".png")
        for path in (img,img.with_suffix(".json"),img.with_suffix(".res")):
            if not path.stat().st_size:
                raise ValueError(f"空文件 {path}")
        if a.action=="audit":
            data=subprocess.check_output(["node","--input-type=module","-e",JS,key],cwd=repo,timeout=180)
            stats,raw=data.split(b"\n",1)
            report["effects"][key]=compare(img,raw,json.loads(stats))
            print(key,report["effects"][key])
    if a.action=="audit":
        (out/"audit.json").write_text(json.dumps(report,indent=2),encoding="utf8")
        if not all(item["within_tolerance"] for item in report["effects"].values()):
            raise ValueError("超出比较容差，检查 audit.json")


if __name__=="__main__":
    try:
        main()
    except (OSError,ValueError,KeyError,RuntimeError,subprocess.SubprocessError) as exc:
        sys.exit(str(exc))

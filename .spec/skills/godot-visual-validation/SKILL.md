---
name: godot-visual-validation
description: 在 Windows 后台用 Godot 4 实际渲染并检查场景。适用于多机位完整视口截图、光照与氛围、分区曝光、同镜头前后差异、平地 Sprite3D 悬空或穿地、图集换帧验证和视觉回归检查。可单独运行接地测试。
---

# Godot 场景视觉检查

先确认项目入口、Godot 版本、渲染后端、目标分辨率和允许的后台截图方式。下列工具使用受信工程的脚本与自动加载项。如有存档等副作用，先按项目要求安排独立测试数据。诊断输出一律使用工程外的新路径。前后对照保持场景、时间、随机种子与相机一致。

## 后台取图

在技能目录运行以下 PowerShell 命令。$godot 为 Windows 图形版可执行文件，$project 为含 project.godot 的目录。项目已有导入缓存时直接复用。示例选用 ForestLegions 草地，其他工程替换场景、分辨率与地面高度。

```powershell
$run = Join-Path $env:TEMP ([guid]::NewGuid().ToString())
python scripts/desktop.py --godot $godot --project $project --size 1600x1000 --log "$run/game.log" -- --scene res://scenes/meadow_study.tscn --out "$run/frames" --views 0,-4,4 --floor 0
```

[启动器](scripts/desktop.py) 通过 CreateDesktopW 启动独立进程，绝不切到该桌面，失败时停止。默认传 --no-mcp，超时 90 秒仅终止本次子进程。默认上限 60 FPS。性能采样可用 --max-fps 0 --disable-vsync，并记录实际设备和分辨率。--script 可指定可信 SceneTree 驱动。所有启动器参数放在独立的 -- 前面。

[截图驱动](scripts/capture.gd) 默认等 8 个处理帧，可用 --wait 调整。缺省场景取项目主场景。--views 是相对初始相机的世界 X 轴偏移，2D 场景只用 0。检查 report.json 的实际相机和分辨率，游戏控制器可能会覆盖位置。多个视图依次拍摄，动态场景要另外锁定时间。全屏 PNG 取自视口，保留原图供用户检查。脚本驱动只能证明该场景，仍按任务核对正式入口。

## 接地与回归

--floor 是世界平面 Y，省略时只截图。--scope 指向场景内待查子树，检查其后代。按最后可见像素行、offset、pixel_size、节点变换推算脚点。正差为悬空，负差为下陷。--tolerance 默认 0.002 世界单位。角色贴图中的影子、透明留边、斜坡需要另定落脚依据。倾斜、广告牌、图集分帧和区域精灵等会跳过，MultiMesh 不在扫描范围。核对 checked 和 skipped，不能用接地结果判断构图或遮挡。退出 2 表示有问题或没有可检查对象，1 表示运行失败。

```powershell
& $godot --headless --path $project --log-file "$run/check.log" --script "$PWD/scripts/capture.gd" -- --scene "$PWD/assets/contact-example.tscn" --floor 0 --out "$run/check" --no-mcp
python scripts/compare.py "$run/frames/view-00.png" "$run/frames/view-01.png" --tolerance 2
```

[故障样例](assets/contact-example.tscn) 使用 ForestLegions 原树图，预期退出 2，详见[实测记录](references/validation.md)。[像素对比](scripts/compare.py) 需要 Python 和 Pillow，拒绝不同尺寸。任一 RGBA 通道差值超过容差即计入变化，输出比例及包围盒。--max-fraction 0 用于要求完全一致的回归。不同视角只用来确认机位有变化。判断换帧时，固定位置和相机，静态组与动画组分别取两个时刻，检查差异是否落在角色区域。

需要分辨主光、环境填充、雾和材质问题时，按[光照与氛围复核](references/lighting.md)读取真实视口的亮度分布。仅分析已有截图时不启动引擎。

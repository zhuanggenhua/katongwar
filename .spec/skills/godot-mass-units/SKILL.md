---
name: godot-mass-units
description: 在 Godot 4.x 的 3D 场景中用 MultiMesh 共享二维角色图集，处理脚底锚点、独立动画相位和固定帧。用于军团或人群的显示层原型、空场与百人负载对照、实例数据更新和性能记录分析、判断是否值得改用实例化。包含 Godot 4.7 可运行样例、无窗口逻辑测试和图形采样入口。
---

# Godot 大规模单位

先确认正式工程、引擎、场景、图集来源及输出目录。原始骨骼或逻辑层保留动作事件、命中、换装和状态。将远景角色的同动作同朝向图集用于显示对照。只有用户要求接入正式游戏时才修改其入口。

## 使用顺序

1. 用 [逻辑测试](scripts/test_batch.gd) 验证参数、脚点和相位。用 [测试场景入口](scripts/benchmark.gd) 加载项目提供的 3D 场景。无需安装外部引擎或启用插件。
2. 固定分辨率、随机种子、相机轨迹和样本时刻。按 `empty`、`static`、`animated` 分组，使用相同运行环境，重复并交错测试。先确认角色确实在画面中。失去可见性时即使帧率升高，也不能视为提速。
3. 截图只在有图形渲染且已获准的后台环境运行。审查完整视口中的射影、脚点、背景遮挡、相邻帧、朝向和图集边界。自动统计需配合原图。测试没有真实输入、碰撞、AI 或战斗规则，不能证明战斗性能。
4. 用 [实现文件](scripts/atlas_batch.gd) 复用方案。按材质、图集及空间块分批，同组共用一套 QuadMesh、ShaderMaterial 和 Texture2D。用 `place(index, local_foot, phase, playing)` 写局部脚点、起始采样帧和播放开关。每次 `set_tick(sample)` 只更新一个批次的采样时钟。逐个重新定位和按兵种切动作的开销要另测。

## 调用示例

下面的 PowerShell 在技能目录执行。`$Godot` 指向 Godot 控制台版，`$Project` 指向正式工程目录，`$Scene` 是 `res://` 下的独立场景，`$Atlas` 是用户资产导出的绝对 PNG 路径。定义这些参数后执行。示例使用五列四行，单格 128×128，20 帧，脚点距单格顶部 101 像素；其他图集需更换参数。例中的 `--no-mcp` 是用户参数，适用于支持关闭调试桥的工程。

~~~powershell
$Skill = (Get-Location).Path
$Out = (New-Item -ItemType Directory -Path (Join-Path $env:TEMP ([guid]::NewGuid().ToString()))).FullName
& $Godot --headless --path $Project --log-file "$Out/logic.log" --script "$Skill/scripts/test_batch.gd" -- --no-mcp
& $Godot --headless --path $Project --log-file "$Out/load.log" --script "$Skill/scripts/benchmark.gd" -- --no-mcp --scene $Scene --atlas $Atlas --mode animated --count 100 --duration 0.2 --warmup 0.1 --report "$Out/load.json"
~~~

在已授权的独立后台图形环境中，按下列参数调用同一入口。普通桌面运行可能打开窗口。应由现有后台设施调度，不在用户前台直接启动。每次使用新的输出路径。

~~~powershell
foreach ($Mode in 'empty','static','animated') {
    & $Godot --path $Project --resolution 1600x1000 --max-fps 0 --log-file "$Out/$Mode.log" --script "$Skill/scripts/benchmark.gd" -- --no-mcp --scene $Scene --atlas $Atlas --columns 5 --rows 4 --frames 20 --fps 60 --foot-y 101 --mode $Mode --count 100 --capture-time 2 --capture "$Out/$Mode.png" --report "$Out/$Mode.json" --warmup 2 --duration 8
}
~~~

## 参数与边界

| 参数 | 约定 |
|---|---|
| `--scene` | 必需。运行时实例化的 PackedScene，含可用 Camera3D。项目 autoload 仍运行。 |
| `--atlas` | 角色模式必需，文件系统 PNG。等大无间距、无旋转裁切的透明格，左上开始逐行排列。 |
| `--columns --rows --frames --fps` | 默认 5、4、20、60。FPS 为源动作采样率。循环长度为帧数除以采样率，移除重复尾帧。 |
| `--foot-y --height` | 默认 101 像素、2.35 世界单位。高度指完整单格；脚点以图片顶边为零。脚点水平方向取单格中点。 |
| `--mode --count` | 默认 animated、100。empty 仅背景；static 每人固定不同采样帧；animated 按原采样率循环。三组默认使用同一镜头轨迹。 |
| `--still-camera --still-units` | 独立开关。默认相机沿本地 X 平移，整批沿世界 X 每秒前进 1.05 单位。固定帧不等于停止移动。 |
| `--duration --warmup` | 默认计时 8 秒，预热 2 秒。预热、可选截图和两帧准备均在采样之前。 |
| `--capture --capture-time --report` | 可选绝对 PNG、截取姿态的时间秒数（默认 2）、JSON。输出目录应已存在，使用项目外未占用文件。截取时只将本样例的相机及角色设为该时刻，不会快进或倒带外部场景。 |

横排宽度为数量平方根向上取整。基准以 XZ 地面、Y 向上、固定朝向的 XY 贴片为前提；适配实际地形时先测每个脚点的高度。高俯角会压扁贴片，自由旋转需要重新选择朝向。图集使用半像素内缩与透明裁切，细线和半透明特效要另验。批次共用包围盒，建议按视域分区，避免一次绘制大量不可见角色。

JSON 记录进程帧间隔 P50/P99、实测帧数和时长、末帧全视口绘制调用、实例数、设备、分辨率和参数。`rendering=false` 的记录只能用于加载诊断。帧间隔含同步和调度等待，绘制调用是场景总量。优先比较同机同设置的配对差异，不能把帧间隔直接当 GPU 用时。停用同步前确认目标环境，`--max-fps 0` 只取消帧率上限。

[验证记录](references/validation.md)

## ForestLegions 角色工作台

先将 $BrowserExe 指向本机获准使用的浏览器可执行文件，遵循项目的后台与取图限制。[导出脚本](scripts/forest_legions_run.py) 只适用于本项目现有工作台，通用渲染入口直接接受 PNG。先确认项目正式角色预览服务的 /api/status 指向本工程，完成刷新，端口默认 8767。需要 Python 3.9+、Playwright 和本地 Chromium 或 Chrome。参数 --browser 可以省略，此时使用 Playwright 配套浏览器。脚本只在后台内存中调用工作台的 ClipStore 与 SnapshotRenderer，不改工作台源码。

~~~powershell
python scripts/forest_legions_run.py --project $Project --output "$Out/runner.png" --browser "$BrowserExe"
~~~

导出的是战斧突击队 raiders 的 Run，工作台标记游戏使用，时长约 1/3 秒。工作台 60 Hz 共 21 个采样，输出保留前 20 个，忽略循环终点。同名 JSON 记录素材来源和采样参数。角色变更后重新核对脚底基准 101 和裁切边缘。战斗事件仍由游戏原逻辑驱动。

如已安装 godot-visual-validation 且允许后台桌面，可在本技能目录下这样取得完整一轮。$Gui 指向 Godot 图形版。--sequence 21 把帧存入 loop-frames 新目录，文件从 000.png 开始，每步按 --fps 前进一个采样。020.png 用于和首帧对照。该模式仅控制样例相机、批次与动画时间，外部场景需要自行固定状态。省略 --sequence 则只在 --capture 指定的路径写一张截图。

~~~powershell
python ../godot-visual-validation/scripts/desktop.py --godot $Gui --project $Project --log "$Out/loop.log" --size 1600x1000 --script "$Skill/scripts/benchmark.gd" -- --mode animated --scene res://scenes/meadow_study.tscn --atlas "$Out/runner.png" --still-camera --still-units --capture-time 0 --capture "$Out/loop.png" --sequence 21 --report "$Out/loop.json"
~~~

比较多轮基准、分析批次与逻辑层开销时，先查[采样条件与统计](references/profiling.md)。实际动作、角色状态和显示层相位分开管理。

---
name: guild
description: 晴钟城公会的正式入口、建筑依据及平剖和装配验证。
metadata:
  type: doc
  status: 实施中
---

# 晴钟城冒险者公会

从 `RunTown.cmd` 或 `RunAtlas.cmd --town` 进入城镇，按 1 走进公会。过门后自动进入室内跟随视角，按 M 展开平面图，点击目的地自动回到跟随视角并前往。再按 M 或 Esc 可收起平面图。一楼按 E 去受理台、2 用餐、3 去炉边酒馆。按 4 从侧梯上二楼拜访会长。左键可以点人、设施和标牌。按 V 依次看门厅、餐区、委托处、侧厅、议事桌、酒馆、回廊、会长书房和二楼通道。Esc 退出环视或对话，行走时按 Esc 返回街道，H 隐藏界面。

- 正门对准公会接待，短工登记共用另一半柜面。读委托后能转身到柜台。腰门和两级侧踏步通往柜后，玩家不穿行员工区。
- 西侧窗边是招募桌和路线图。等候席及挂衣板收在楼梯旁，梯脚的横向通道接上入口中轴。短工和招募目前仅提供信息。
- 东侧两桌共用后厨和酒柜。送餐员从备餐台旁出发，按点餐桌位沿东墙往返。货物从东桥路拐入后巷，台阶接北侧常闭货门，门内左侧为储物架，右侧为炉灶和备餐案。卸货点至门内按几何净空验收，未制作开门、搬货和库存模拟。
- 侧梯有 16 级，通向标高 4.08 的局部楼板。楼下是封闭护墙，行走面在 XZ 平面不重叠。议事桌朝来访者开放，书房隔墙和档案柜界定会长办公区。两桌都从右侧绕到靠窗席。落脚高度包含踏面突出部分，踏步交界处按较高一级支撑角色。
- 行走时保留主厅屋架、二楼书房天花和档案柜。进入餐区时跟随镜头抬高，登楼后降低近侧门墙，靠近立柱时让遮挡镜头的柱子与灯具一起隐去。仅平面图切掉屋顶并展示档案抽屉。按 V 环视时恢复完整家具和墙体。

## 设计边界

[公会布局](../../../../scripts/atlas/guild_plan.gd)统一提供城镇与室内的门轴、阶梯、窗、柱网、栏杆标高、灯位、座位和互动点。街景和室内都用 XZ 平面，朝街为 +Z，室内剖面以地坪为零。通行尺寸取游戏角色和关卡需求。

- [约克商人会馆](https://merchantshallyork.org/the-hall/)的大厅兼有会商、宴席和交易功能。[底层照片](https://merchantshallyork.org/wp-content/uploads/2026/04/16022026-York-Merchant-House-127.webp)用于石础、木柱、斜撑和跨间关系。晴钟城选用一层公共大厅和局部夹层。
- [哈登庄园 1909 年出版的平面图](https://upload.wikimedia.org/wikipedia/commons/8/85/Haddon-Hall%2C-Derbyshire-q75-1459x1021.jpg)和[德比郡历史环境记录](https://her.derbyshire.gov.uk/Monument/MDR3481)显示屏风通道、食品间、酒水间和厨房的相邻关系。游戏把这些职能压缩在东侧，另设北向进货口，与访客中轴分开。
- 动画只作质感补充。保留[《爆焰》第十话](https://pbs.twimg.com/media/FyCHQGiaUAI1rhW.jpg)的梁下旗幔与灯色层次。早期《OVERLORD》《素晴》等参考中的窗饰、徽记和聚餐氛围可沿用。楼层、厨房、收货和桌席通道按实际使用设计。

## 室内角色与交互

- [任务板参考帧](https://pbs.twimg.com/media/FyCG_JJagAEICGf.jpg)可见厚框、底部空隙及与接待窗的直角关系。背面未展示。项目用[独立木牌](../../../../scripts/atlas/guild_notices.gd)和隔断背档承托。读牌处与柜前留出通路。任务板与会长可接委托，前台负责交付，实际进度见[晴钟城与区域行军](game-design.md#晴钟城与区域行军)。
- [图集导入工具](../../../../tools/import_guild_cast.py)从项目原包选取 35 个部件，经 [Godot 打包工具](../../../../tools/build_guild_atlas.gd)生成 `assets/character_maker/guild.res`，绑定于 `scenes/atlas.tscn` 的 IndoorCast。换件时按导入工具说明重建公会图集。战斗图集独立。

## 可重复核验

从项目根目录执行 `RunAtlas.cmd --check`。回归通过真实角色和交互路径进出公会，核对平面通路、角色站位与三维装配。需要出图和复查三维保护区时，在 PowerShell 使用以下命令。导出只写新建的临时目录，建筑数据由同一场景生成。

```powershell
$out = Join-Path $env:TEMP ([guid]::NewGuid().ToString())
New-Item -ItemType Directory -Path $out | Out-Null
$engine = 'D:/GodotEngine/Godot_v4.7.2-stable_win64_console.exe'
if ($env:GODOT4) { $engine = $env:GODOT4 }
& $engine --headless --path . --log-file "$out/atlas.log" --script res://tests/atlas_tests.gd -- --no-mcp "--layout-dir=$out"
if ($LASTEXITCODE) { throw '公会测试失败' }
$layout = Join-Path $out 'guild.json'
$arch = '.spec/skills/game-architecture/scripts'
python -B "$arch/check_layout.py" $layout
python -B .spec/skills/godot-scene-production/scripts/check_assembly.py $layout
$data = Get-Content -Encoding utf8 -Raw $layout | ConvertFrom-Json
foreach ($item in $data.assembly.expected) {
    if ($item.id -in 'threshold','stair_head','delivery') {
        python -B "$arch/draw_section.py" $layout "$out/$($item.id).svg" --axis x --at $item.position[0]
    }
}
```

剖面只绘声明的实体与保护区。门口按角色所需宽度在拱下取保守净高，角色高度取行走和待机网格的最大高度。灯环与梯段核对生成网格的世界包围盒，窗组核对中心和顶标高。静态几何检查未覆盖所有门扇运动、逐像素遮挡或动态碰撞，仍要回正式场景检查九个环视机位、正常行走镜头、M 平面图与穿门过程。

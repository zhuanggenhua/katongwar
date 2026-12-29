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

- [任务板参考帧](https://pbs.twimg.com/media/FyCG_JJagAEICGf.jpg)可见厚框、底部空隙及与接待窗的直角关系。背面未展示。项目用[独立木牌](../../../../scripts/atlas/guild_notices.gd)和隔断背档承托。读牌处与柜前留出通路。[实景纸张](../../../../scripts/atlas/guild_requests.gd)直接挂在木板上。巨蛙委托可持单向一楼接待员登记，也可向二楼会长接取。登记后停留在原地，按 P 可独立看队伍。晴钟河谷和城内按 C 也可打开，野外 P 仍控制行军暂停。任务板只管理墙上两份委托纸张。队伍默认进入滚动阵台。可直接查看个人装备，也能进入角色名册。实际编制与穿戴均读取本次旅程，关闭时同步领队形象。前台办理交付、疗伤和领奖，实际进度见[晴钟城与区域行军](game-design.md#晴钟城与区域行军)。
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


### 队伍入口与独立排练

- 河谷、城镇或公会自由行动时，点击「队伍」或按 C。公会也可按 P。通常按钮在右下，公会接单后右上追踪栏已有入口时不重复显示。首次打开[队伍](../../../../scripts/atlas/guild_dossier.gd)不预选编队，顶部总人数包括主角与同伴。点阵台查看该队，点姓名直达个人装备，点「角色」进入两人名册，点角色或槽位查看装备。Tab 切换队伍与角色。进入装备时记录来自哪一页，试穿时 Esc 或右键先取消预览，再返回来源页。退回队伍保留原选中队，继续返回可取消该选择，右上角 × 可直接合册。关闭恢复原处行军，不改变原目标与路线。
- [编队逻辑](../../../../scripts/atlas/army_roll.gd)使用[旅程名册](../../../../scripts/atlas/journey_roster.gd)的编队对象。队号不随排序和滚动变化，战报位置只用于本场回写。分队点数量条，合并选择同兵种，确认才执行，保留成员的生命分布。轻伤可战，重伤不参战。
- 在河谷或城镇无对话时，调试版 F7 打开 42 队排练，Shift + F7 打开 3 队排练。也能用 `RunAtlas.cmd --army`。排练单独使用一份名册，关闭即退出，不能带入旅程。C 打开正常队伍。
- [队伍与排练](../../../../scripts/atlas/parade.gd)使用[独立三维视口](../../../../scenes/parade.tscn)。六列三排沿纵向滚动，一至两队居中，三队和四队共用两列两排。滚轮逐行移动，右侧滚动条可以点按或拖动，PageUp、PageDown 移动三行，Home、End 到首尾。浏览不切换已选队伍。初始无选中，点阵台选定，再点解除。可用方向键选队。
- [阵台界面](../../../../scripts/atlas/parade_valley.gd)总览只列队号和实有人数。查看时给出兵种和非零伤情，选中后就地分队或合并。有多支编队时指向左上方标题即可展开筛选与排序，点击标题或按 F 可固定展开。选定条件后自动收起。F7 仅查看演练部队，不能切入旅程角色。[MarchGarrison](../../../../scripts/march_garrison.gd) 按实有人数采样原有 LayerLab 分件角色的待机动画，每个士兵都有独立的三维脚点。[阵台](../../../../scripts/atlas/parade_deck.gd)、摄像机和投影在同一三维场景内，点击区域和队签跟随同一镜头。
- [九切](../../../../scripts/atlas/muster_tiles.gd)参数来自 Light 2.0.0 的 CardFrame_02 六层原图，保留切片角。格子的顶角显示队号和最重伤势，底条显示可战数与总数。详见[图源](../../../../assets/ui/valley/sources.md)。

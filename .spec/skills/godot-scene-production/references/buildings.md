# Godot 可步行建筑与室内

从一个能走完的动作开始，例如从街道进门、走到柜台办理事务、到餐桌入座、返回街道。已确认只展示外观时只检查实际开放的动线。沿用项目的画风、角色、相机、坐标和后台验证规则。

## 一　锁定结构与参考

- 从正式入口找到建筑数据、生成节点、通行计算、交互站位和镜头控制。已有数据驱动的工程继续由同一份数据生成内外。静态场景可用可编辑的 Node3D 和独立碰撞做白盒。两种流程均避免另存一份需要人工同步的布局。
- 每一处重要关系写清来源、可见证据、待确认内容和游戏尺度。例如照片只显示侧梯、柱列、栏杆与后方桌席，便能确定梯前要留通路，无法据此补出一层房间。对角视图先用两处已知对象校正朝向。镜头左右不等于建筑东西，按同一个入口轴线回到俯视图。
- 以地坪和建筑原点为基准，联查外墙、开间、门洞、柱列、窗台、楼板、扶手、檐口和屋脊。每部梯各取沿行进方向的剖面，核对首末踏步、上下平台、横梁下净高和楼板洞口。按需使用配套 `game-architecture` 的 `references/sections.md` 与 `scripts/check_layout.py` 检查占地、保护体、门口与路线，并用 `scripts/draw_section.py` 从同份数据输出剖面。
- 交付时区分已经证实的形体、游戏尺度换算和可调整装饰。遇到无依据的结构，保留未定项并说明哪些地方仍可实施。

## 二　先跑白盒，再做一个完整开间

1. 在地块四角、门外和台阶上下沿采样地面。地坪水平，基础消化坡差。对可以旋转或升级的建筑，加测旋转后的门口及邻房净距。
2. 标出街道至入口、进入后第一决策点、各交互站位和返回路径。预留楼梯起步与转身、拉凳、排队、端菜以及相机视线。用真实角色足迹与正式镜头走过正反两向。检查静态障碍后再把住客或服务员放回原位复测。
3. 先在玩法缩放下辨认建筑用途和轮廓。按结构划分基座、使用空间与屋顶。主入口先占整跨，余下墙面分段排窗。给定剩余长度 L、两端留边 e 和目标跨宽 b，先验 L > 2e 且 b > 0，再取跨数 n = max(1, round((L − 2e) / b))，实际宽度为 (L − 2e) / n。结果窄于构件最小宽度时改跨数或留实墙。参考已明确柱网时直接按其开间排布。
4. 先完成一跨墙体、基脚、立柱、凹入窗框、窗台和屋檐。用侧面和斜视检查露缝、穿插、悬空和共面闪烁，再推广到同职责的开间。门、交互物与静态装饰分开。室内外切换时检查同一窗洞、栏杆和柱脚是否仍对齐。只给影响轮廓、遮挡或玩法的部位增加几何。

## 三　把白盒换成正式件

每个需要保留的部位使用稳定 ID。记录模块版本、局部轴、落地接触面、连接点、导入后实际尺寸、碰撞职责与交互对象。模型外形、占地、可点击范围和镜头遮挡可以不同。按项目自己的碰撞体或阻挡数据处理。

1. 先保存白盒的关键点与同机位画面。换件时保留功能节点、交互及导航身份，只替换其视觉子节点或生成器的几何分支。不同枢轴通过局部偏移对齐。不要为了弥补宽度差而拉伸整栋建筑。
2. 原型保留到复验结束，切换版本时只激活一套显示与碰撞。先换一件，在含父级旋转和缩放的实际场景中重测连接点。再批量替换，更新项目真正使用的导航网格或寻路阻挡数据。
3. 用下述检查比对稳定锚点，再走通必要路线。通过后移除被替代的占位件。最后按职责放置装饰。发现装饰挤占通路，优先移除或重新分配那一组摆件。保留门轴、端点或碰撞身份不保证中间面片没有凸出，仍须复验实物。

### 换件检查

在技能根目录运行 Python 标准库脚本。把实际测量报告保存在工程外。示例为人为构造的输入，命令行读取报告后将结果输出到标准输出。

```text
python -B scripts/check_assembly.py assets/assembly.json
python -B scripts/test_assembly.py
```

[示例数据](../assets/assembly.json) 的根对象可同时含其他布局字段。检查器只读取 `assembly`。

| 字段 | 用法 |
|---|---|
| `expected` | 非空锚点数组。来自已核实的设计数据或白盒基线 |
| `actual` | 由正式几何、碰撞或灯具的实测连接点导出。只列需比对的锚点 |
| `id`、`position` | 每项必填。组内唯一字符串 ID 与同坐标系的 [X,Y,Z] 数组 |
| `forward` | 可选的非零方向向量。比较前归一化。相对接的两面先统一到同一约定方向 |
| `role`、`collider` | 可选字符串，表示功能和碰撞身份。两侧填写一致，不能证明对应形体正确 |
| `tolerance`、`angle_degrees` | 由项目指定可接受的三维距离和朝向偏差，默认 0.01 场景单位与 1 度 |

例如门洞选铰链、锁边和门楣底部三个非共线点。将模型空间接点转换到建筑坐标后输出数值数组。采样时节点需要处在同一棵场景树，使用项目已约定的朝向轴。

```gdscript
var point := building.to_local(piece.to_global(local_contact))
var basis := building.global_basis.inverse() * piece.global_basis
var direction := (basis * local_axis).normalized()
var sample := {"id": anchor_id, "position": [point.x, point.y, point.z],
    "forward": [direction.x, direction.y, direction.z]}
```

从实物的网格顶点、材质分组边界或实际插接点取得 `local_contact`。用设计常量同时填写两组会漏掉实现偏移。旋转构件不能用世界轴对齐包围盒的角代替真实接点。丢失节点要从实测组缺席，不能用计划位置补值。JSON 结果中 `matches` 列出距离和可选角差，`errors` 列出缺失、多余、漂移与职责改变。退出码 0 表示通过，1 表示不一致，2 表示输入无效。脚本不启动 Godot，也不读取模型。

## 四　灯光和镜头要对应实际行为

- 从门口看室内，先选能指向接待、集合或就餐位置的光源。让灯具、发光面与受光区域有明确关系。灯光跟随所属对象的位置和开关，检查屋顶被隐藏后是否有残留照明。酒馆可用不同明暗区分服务与休息，保留角色轮廓及互动目标对比度。室内外采用同一套材质与描边基准。
- 先检查大形和明暗，再处理桌面、窗框等接触细节。家具按使用者与活动成组，走一遍取餐、入座、离席。用餐具、食物、任务物件表达正在发生的行为。避免把同一组装饰均匀复制到每个空位。
- 保存同分辨率、同投影参数、位置与朝向、相同人物状态和光照的原始视口。阶段对比要用同一机位。诊断机位补充看死角，不能替代实际游玩镜头。

| 检查位置 | 观察重点 |
|---|---|
| 街道接近与回望 | 隐去指示文字后是否能找到入口，人物是否浮在台阶上，前屋檐是否挡住目的地 |
| 门口与进屋后横移 | 入口轴、接待目标、可进入区域、窗内外对应、镜头近裁面 |
| 桌边、柜台和楼梯首阶 | 脚底接触，前景柱子、柜面、灯具与标签遮挡，转身后能否返回 |
| 侧后方与屋顶剖视 | 柱梁搭接、楼梯末端、悬空屋架、重复屋面、漏光与背面 |

有平面图或剖视模式时，在同一房间切入再退出，核对普通行走视角下屋顶、外墙和楼层隔断是否恢复。切层画面不能单独证明房间封闭。

镜头穿墙、前景挡人和 2D 角色贴片穿进 3D 家具分开诊断。依次检查近裁面、角色至相机的视线、脚点与贴片深度。沿柜台边缘左右移动，至少看接近、交互和离开三个状态。不能通过全局关闭深度测试来掩盖穿插。项目不允许或无法取图时标记画面待验。

## 方法来源与取舍

以下为固定版本的流程参考。这里的检查器独立实现，不依赖这些仓库。

- MengTo 的[建筑落地](https://github.com/MengTo/Skills/blob/b94a46da91b50358f961db38ad27c37ac10beb69/agent-skills/game-development/site-3d-game-structures/SKILL.md)、[模块开间](https://github.com/MengTo/Skills/blob/b94a46da91b50358f961db38ad27c37ac10beb69/agent-skills/3d/3d-modular-buildings/SKILL.md)和[可步行室内](https://github.com/MengTo/Skills/blob/b94a46da91b50358f961db38ad27c37ac10beb69/agent-skills/game-development/build-ultra-realistic-game-interiors/SKILL.md)用于地块、材质、光照和机位复核。保留项目自身画风和镜头。
- [Open Game Skills](https://github.com/jammyfu/open-game-skills/blob/cdd133e8fd71b45fb519c49cd3532b1bed3ec83c/skills/disciplines/scene-assembly/SKILL.md)用于连接点、碰撞身份和保护区域。实际可达性仍按项目寻路复核。
- Xenodot Forge 的[资产替换](https://github.com/arthur0n/xenodot-forge/blob/4c425b51ea9479a8690094b795001e3bbf86d3fc/plugin/skills/godot-greybox-to-asset/SKILL.md)与[运行时搭建](https://github.com/arthur0n/xenodot-forge/blob/4c425b51ea9479a8690094b795001e3bbf86d3fc/plugin/skills/godot-runtime-arena/SKILL.md)用于分阶段换件，保留项目原有的场景维护方式。
- [Architectural Concept Design](https://github.com/Mhrnqaruni/ai-agent-skill-architectural-concept-design/blob/93c3d79e296c1674136edfdf85ca67751c08e797/skills/architectural-concept-design/SKILL.md)与 [SketchUp Architect](https://github.com/Mentat-Uran/sketchup-architect-skill/blob/8be9ec80359cd90a7cfc5d9b03d2b0cf86188772/references/model-qa-delivery.md)用于同源平剖与逐梯复核，无需安装 CAD 软件。

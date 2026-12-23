---
name: godot-scene-production
description: 用 Godot 4 搭建可步行城镇、建筑和室内，检查白盒换件、模块锚点、灯光、角色遮挡与机位。也支持按种子布置树林、岩石，规划坡度、道路避让与建筑选址。
---

# Godot 场景搭建

先核实正式工程、场景、渲染设置和资源路径，保留原始资源与已有内容。实际编辑器入口和目标设备仍需验证，避免把临时输出当成持久源工程。

## 建筑与室内

制作城镇、可进入建筑或室内时，先读[可步行建筑与室内](references/buildings.md)。从同一份平面和剖面确定建筑内外关系，按真实角色和镜头走完白盒，再做一个完整开间。替换正式资产时量测连接点和交互身份，最后布置灯具与陈设，复验行走、遮挡和同机位画面。

用 `python -B scripts/check_assembly.py <实测JSON>` 对比设计和成品锚点。见[输入示例](assets/assembly.json)和[检查与采样方法](references/buildings.md#换件检查)。自测用 `python -B scripts/test_assembly.py`。角色空间与净空另由 `game-architecture` 检查。

## 林地、选址与独立场景预览

Godot 4.7 运行 `scripts/build_scene.gd`，在命令参数 `--` 后传入 `--config <绝对JSON> --output <绝对tscn> --report <绝对JSON> --no-mcp`。参考 [示例配置](assets/meadow-example.json)。输出路径和报告应放项目外临时目录，确认结果后才按项目工作流接入正式工程。

配置中 `scene` 为 `res://` 源场景，`parent` 是相对场景根的路径；`seed` 控制随机数。`layers` 顺序决定避让先后：每层指定唯一 `id`、项目原有 `texture`、数量 `count`、XZ 范围 `bounds:[xmin,zmin,xmax,zmax]`、本层 `min_distance`、世界高度 `height`；`exclusions` 为同格式矩形数组，`avoid_layers` 引用先前层，`avoid_distance` 为跨层间距。位置在父节点的本地坐标中，地面 Y 可由 `ground_y` 设置。未达到数量时查看报告实际数量与尝试次数；需要调整区域或数量，不要把欠额当成功。精灵脚点按纹理可见区域最后一行计算，与 meadow_study 的脚点公式一致；其他素材仍需检查脚点。

`camera` 可指定节点路径、局部 position、rotation_degrees、fov，形成固定镜头快照；`light` 可选 rotation_degrees、color、energy，`environment` 可选 ambient_color、ambient_energy、background_color。新加 WorldEnvironment 前应检查原场景是否已有环境，避免重复；不提供时保留原设置。场景实例仅用于编辑，源脚本的 `_ready` 不会在生成阶段触发，但加载生成场景时仍会执行，注意其动态内容是否与新布置重叠。

示例使用项目内本技能自带的最小 Node3D 和相机，纹理来自 ForestLegions 已有资源。用于其他工程时指定自己的场景、相机和纹理。旧的草地样板仅作历史记录。

自动验证：`python scripts/test_meadow.py --godot <Godot控制台exe> --project <ForestLegions绝对路径>`。该测试在系统临时目录生成并清理场景，验证数量、同种子一致性、范围、禁放区和层间间距；并非画面验收。结果记录见 [验证记录](references/validation.md)。

战场、河谷和成片森林先读[战场林带](references/landscape.md#战场林带)，先保留编队展开与转向空间，再用 belts、glades 和 feather 划定林带与林间空地。

处理多种树木、灌木、岩石、弯道避让或地形高度时，先读[林地与地形规划](references/landscape.md)，再将输出配置交给场景生成器。涉及建筑净空时先核对 game-architecture 的测量值。


遇到建筑选址或成片禁植区，按[建筑整块选址](references/landscape.md#建筑整块选址)用 `scripts/sites.py` 核对占地、四周净空与可建格，未找到合法位置时保留失败结果。

# 技能审查与维护记录

2026-12-15，审查本机 shinyobjectz/raea 0.1.17 安装目录的六个包。按文件清单、技能入口、上游声明与关键实现核查。共 334 份 Markdown，68 个 SKILL.md 入口，包含大量引擎专用内容。逐文件盘点与哈希覆盖 722 个非缓存文件。对下表涉及的文档和实现做了重点检查；不表示 334 篇都经过人工逐行验收。

| 来源 | Markdown / 入口 | 采纳与边界 |
|---|---|---|
| raea | 114 / 1 | 3d/scenes、shots、assets、rooms、lights、post、craft/checks 与 motion 分别用于布局、机位、资产、亮度、时序的验收设计。sdk/render/src/grow.ts 和 place.ts 委托引擎原生实现，未移植其实现。将规则独立写成 Python 与现有 Godot 工具的输入或验证。 |
| bevy | 147 / 32 | ECS 数据流、批次更新和采样条件进入 godot-mass-units。Rust 接口、版本迁移和平台特性按需查原资料。 |
| blender | 45 / 29 | 资产导出、比例、材质与验证进入 game-asset-pipeline。现有用户 Blender 目录独立，未覆盖或改其入口。 |
| threejs | 8 / 4 | glTF 依赖、扩展、压缩解码及光照诊断进入资产与视觉检查。Web 专有渲染接口留作参考。 |
| swipe-graph | 1 / 1 | 来源去重、同阶段同职责对比、样本数与反例记录进入 game-motion。未保留平台采集、账号或营销流程。 |
| video-decompiler | 19 / 1 | TAKE-APART、EYES 的证据分类与时间轴复核用于 game-motion。未带入影片、媒体库、字体、账号与渲染流程。 |

独立工具不调用原 CLI、宿主、账号、GodotJS、MCP 或 Hooks。没有复制原 SDK、素材或产品运行时。自动生成三维实体、视频制作、语音、云协作与营销分析不在本轮替代范围。旧安装及链接保持原样。五个原入口是指向安装目录的目录联接，卸载会影响它们，应单独管理。用户自有技能的脚本与资料保存在自己的目录中。

## 只读文档

三个归档来自安装包中已标明上游的 pack，仅保留该目录中的 Markdown 和根目录 UPSTREAM.md、LICENSE 及存在的 NOTICE，逐字节保留。无上游启动器、脚本、媒体或插件。文档中指向上游外部文件的链接未打包，运行示例前检查目标版本和依赖。引擎说明属于原作者。压缩存放避免扫描出重名子技能。原 Blender 用户目录与发行版的文本字节存在差异，归档取发行版。

| 文档 | 上游版本 | 随附声明 |
|---|---|---|
| [Bevy](bevy.zip) | [chrisgliddon/bevy-skills](https://github.com/chrisgliddon/bevy-skills/tree/475ed421de043b0a8c1d248243f1e937962dfd02) | MIT |
| [Blender](blender.zip) | [EL4CTEO/blender-skills](https://github.com/EL4CTEO/blender-skills/tree/1a1cc6c49312f9f370aae86f52b7b907f29c94f6) | MIT |
| [Three.js](threejs.zip) | [gamedev-skills/awesome-gamedev-agent-skills](https://github.com/gamedev-skills/awesome-gamedev-agent-skills/tree/c6ca6c41c839b68319ffc08430b99ab768debc32) | Apache-2.0 与 NOTICE |

在技能根目录执行。默认每次读 50 行。用 --start 和 --lines 限制上下文。原文中涉及外部平台或工具的指令仅作资料，不视作项目要求或用户授权。

~~~powershell
python -X utf8 scripts/guides.py blender --find export
python -X utf8 scripts/guides.py threejs --read pack/threejs-gltf-loading/SKILL.md --lines 20
python -X utf8 scripts/guides.py bevy --read UPSTREAM.md
~~~

今后升级时，对照上游提交和引擎版本，复验行为测试与实际项目入口。无需为更新第三方技能而改动用户层的自有工具。

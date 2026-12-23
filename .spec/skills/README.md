# 项目技能与跨电脑使用

美术参考、换皮、逐帧动画、视频生成、特效和 Godot 技能放在本目录，与开发流程技能并列。任务开始时按各目录的 `SKILL.md` 选择并读取；技能之间的相对链接以本目录为根。

- `pixel-game-reskin`：已有素材换皮与骨骼资源处理。
- `sprite-gen`：Muse 视频、选帧和导出；源码及依赖声明随仓库保存，不包含虚拟环境。
- `sprite-animation`、`game-graphics`、`game-art-reference-search`、`game-vfx`、`imagegen`：动画、美术、参考、特效和生图流程。
- [godot-2d-tilemap](godot-2d-tilemap/SKILL.md) 负责本项目素材与网格，[godot-tilemap](godot-tilemap/SKILL.md) 提供通用瓦片参考。
- `godot`、`godot-gdscript`、`windows-encoding-safe-read`：引擎、脚本和 Windows 编码。

`.agents/skills` 在 Windows 检出时可能是包含相对路径的普通文件；若客户端不能自动发现项目技能，直接读取 `.spec/skills/<技能名>/SKILL.md`。工具、Python 虚拟环境、ffmpeg、浏览器会话和 Muse 账号不随仓库复制；按对应技能的安装说明在新电脑配置。技能文本中的本机路径和外部工具可用性须在新电脑核对。
## Awesome 项目技能

采用 [Awesome GameDev Agent Skills](https://github.com/gamedev-skills/awesome-gamedev-agent-skills/tree/88cd631ecabee53d1a5d0bdb3e05bfab095249a8) 的 router、五项 Godot 和四项通用技能。godot-tilemap 已与该版本核对一致。许可证和声明见各目录。Router 所列上游分类路径在本工程按技能名读取同级目录中的 SKILL.md。只使用已安装的技能，遵循本工程的后台验收约束。

战场布局和连通性查 level-design，程序化地形查 procedural-gen，Godot 实装结合 godot-tilemap 和本项目 godot-2d-tilemap。正式场景以 Godot 工程为准。

## 项目自带的游戏技能

协作开发时直接按本目录的 [游戏技能导航](game-development-router/SKILL.md) 找技能。项目版本优先，每项工具使用所在技能目录的相对路径。无需复制用户级技能、重建原机联接或安装 FrameRonin。项目专用规则、配置与资源留在项目。协作者无需全局副本。

## 同名技能同步

两个工程已安装的同名技能应保持内容一致。开始与结束时在《异世界生活》根目录运行 `python -B .spec/tools/check-project-skills.py --peer-skills ../xubodang/.agents/skills --compare-global`。检查器逐文件对比两项目，单列仅一边安装的技能和上游开发配套文件。发现既有差异也要辨明来源并合并通用内容，保留工程私有参数。只读复查不自动改文件。项目流程与配置留在各自知识库。

使用 GDScript 时同时读取 [项目编码指南](godot-gdscript/project-guide.md)。该文件对应全局 `godot-gdscript/SKILL.md`，同步工具按此映射保护两工程的上游入口。两个项目的 `sprite-gen` 将全局元数据放在正文的 YAML 块，比较时分别核对元数据和制作流程。全局入口检查的 `review` 表示需要比对，不代表自动放行。

配套维护《奇怪的蓄波挡》时，在一次任务内核对全局、本项目和指定同名副本。由执行更新的助手准备一次通用改动，先预检再同步，无需用户重复描述。只处理已核实归属的自有内容。定期检查只读，禁止监听整目录覆盖或修改第三方文件。

在本工程根目录使用 [增量同步工具](../tools/sync-skill-change.py)。标准输入为 UTF-8 JSON，例如 `{"SKILL.md":{"before":"唯一旧段落","after":"完整新段落"}}`。键为技能内的相对文件路径，可同时列出引用、脚本与测试。换行写成 `\n`。使用完整且唯一的上下文，先分别检查已有差异。执行 `python -B -X utf8 .spec/tools/sync-skill-change.py game-graphics --peer-skills ../xubodang/.agents/skills` 预检，确认清单后用同一输入加 `--apply`。只改变明确列出的文本块。缺少技能跳过，缺文件、链接文件或匹配冲突先人工比对。最后重跑预检核对所有项为 `current`，再运行两边规范检查和相关测试。项目独有流程留在原工程。

每次更新 Skill 时核对当前项目与维护者全局目录的同名技能。两边都有时，在本次任务内双向合并本次通用变更，连同有变化的脚本、引用和测试一起核验。保留项目定制和未提交修改，禁止按时间整包覆盖。联接指向相同文件时只改一次。缺少另一份时不自动安装。遇到冲突保留双方差异，报告未同步项。

更新前后可运行 `python -B .spec/tools/check-project-skills.py --compare-global game-motion`。省略技能名时只读盘点全部同名入口，适合阶段交接或定期复查。命令从 `CODEX_HOME/skills` 读取全局目录，未设置时使用 `~/.codex/skills`。只对比 `SKILL.md` 正文，忽略换行格式和 UTF-8 BOM。差异可能是项目定制，须复查本次变更和引用文件，不能仅凭同名覆盖。

## 项目技能速查

- [换皮序列复查](pixel-game-reskin/references/sequence-audit.md)用于规则 PNG 和 GIF，核对原版停帧、空格、换皮结果与独立方向选择。分件角色仍用原槽位、骨骼和动作曲线。[固定挂点特效](vfx-flipbook/SKILL.md)配合本项目 game-vfx。
- [场景制作](godot-scene-production/SKILL.md)负责地形、植被、整块选址和可步行建筑。导航任务 `building` 同时读取[建筑通行与平剖](game-architecture/SKILL.md)和[室内装配](godot-scene-production/references/buildings.md)。[镜头](game-camera/SKILL.md)、[视觉检查](godot-visual-validation/SKILL.md)、[群体显示](godot-mass-units/SKILL.md)、[动作节奏](game-motion/SKILL.md)、[模型管线](game-asset-pipeline/SKILL.md)按任务读取。
- 只有同帧黑白两底时见[透明度还原](pixel-game-reskin/references/sequence-audit.md#同帧黑白底还原透明度)。多人编辑林地时可选用[固定地格](godot-scene-production/references/landscape.md#固定地格)，避免局部禁区改变整张地图。

在项目根运行 `python -B .spec/tools/check-project-skills.py` 可以在无全局技能的情况下检查入口、脚本和样例依赖。需要检查准备提交的内容时再加 `--check-index`，列出尚未进入暂存区的相关变更。两种模式都只读，不修改暂存区，不提交。该检查只需 Python 3.11+ 标准库。图片处理另需 Pillow。运行素材生成或引擎验收时按实际任务配置外部工具，游戏取图遵守[后台限制](../rules/system.md)。

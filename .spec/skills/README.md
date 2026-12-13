# 项目技能与跨电脑使用

美术参考、换皮、逐帧动画、视频生成、特效和 Godot 技能放在本目录，与开发流程技能并列。任务开始时按各目录的 `SKILL.md` 选择并读取；技能之间的相对链接以本目录为根。

- `pixel-game-reskin`：已有素材换皮与骨骼资源处理。
- `sprite-gen`：Muse 视频、选帧和导出；源码及依赖声明随仓库保存，不包含虚拟环境。
- `sprite-animation`、`game-graphics`、`game-art-reference-search`、`game-vfx`、`imagegen`：动画、美术、参考、特效和生图流程。
- [godot-2d-tilemap](godot-2d-tilemap/SKILL.md) 负责本项目素材与网格，[godot-tilemap](godot-tilemap/SKILL.md) 提供通用瓦片参考。
- `godot`、`godot-gdscript`、`windows-encoding-safe-read`：引擎、脚本和 Windows 编码。

`.agents/skills` 在 Windows 检出时可能是包含相对路径的普通文件；若客户端不能自动发现项目技能，直接读取 `.spec/skills/<技能名>/SKILL.md`。工具、Python 虚拟环境、ffmpeg、浏览器会话和 Muse 账号不随仓库复制；按对应技能的安装说明在新电脑配置。技能文本中的本机路径和外部工具可用性须在新电脑核对。
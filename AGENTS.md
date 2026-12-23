# 异世界生活 工程入口

跨项目检查优先用 [godot_projects](tools/godot-mcp/README.md)，工程标识为 `forest`。东门侧翼增援检查为 `east_march.flank`。实时编辑器离线时仍可做无界面检查，不要将其他工程的编辑器当成本项目。

开始工作前按顺序读取 [项目中心](.spec/AGENTS.md)、[系统规则](.spec/rules/system.md)和[知识索引](.spec/knowledge/README.md)。规范与任务流程维护在 `.spec/`。实际玩法、引擎版本与入口见[项目事实](.spec/knowledge/features/project/README.md)。


## 项目技能入口

游戏任务先查[项目技能索引](.spec/skills/README.md)，按任务直接读取 `.spec/skills/<名称>/SKILL.md` 和对应相对路径的脚本。即使客户端没有列出项目技能、Windows 将 `.agents/skills` 检出为文本文件，或机器没有全局副本，也执行这一步。项目规则与定制版本优先。跨领域选型见[本地导航](.spec/skills/game-development-router/SKILL.md)。

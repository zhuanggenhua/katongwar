---
name: spec-steward
description: 维护 .spec 规范结构、知识落点、skill 合并和反复错误升级；新增或修改项目规范时使用。
---

# Spec Steward（规范管家）

用于保证规范放对层、索引同步、单一口径、不膨胀腐化。

## 落点判断

先分层，再写内容：

- **根 `AGENTS.md` / `CLAUDE.md`**：只做极薄指针，不写详细规范与 SOP。
- **`.spec/rules/system.md`**：跨模块不可违背的硬红线（必须、只能、不得）。
- **`.spec/knowledge/standards/`**：长期遵循的工程做法与技术标准（架构、语言边界、资源、测试、风格）。
- **`.spec/knowledge/features/project/`**：当前 Godot 项目的具体事实、系统设计、目录与已用插件现状。
- **`.spec/knowledge/lessons.md`**：反复出现但尚未升格的经验暂存区。
- **`.spec/decisions/`**：架构/流程拍板 ADR（`NNNN-<slug>.md`，只增不改）。
- **`.spec/skills/<name>/SKILL.md`**：可复用的执行 SOP 工作流。
- **`.spec/tasks/<slug>.md`**：跨宿主共享的在途任务卡（做完即移除）。

## 反复错误升级机制

- 第一次：当轮解决并说明，不入长期规范。
- 第二次：记录到 `.spec/knowledge/lessons.md`。
- 第三次左右：升级为 `.spec/rules/system.md`、`.spec/knowledge/standards/` 或 `.spec/skills/`，并在 lesson 中标注 `已升格 -> <落点>`。

## 同步与校验

- 更新已有技能时执行[同名技能同步](../README.md#同名技能同步)，在同一任务内核对项目版与全局版。

- 新增/移动 `.spec/knowledge/` 下任何文档后，同步 `.spec/knowledge/README.md` 路由表。
- 新增 skill 后确认 frontmatter 只有 `name` 和 `description`，且 `name` 与目录名一致。
- 同一规范口径只能有一个权威文档；禁止把会漂移的命令参数、清单或规则同时抄进多个文件。
- 每次修改 `.spec/` 后必须运行：`node .spec/tools/spec-lint.mjs`。

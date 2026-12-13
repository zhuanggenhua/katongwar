# 异世界生活 工程规范中心

本项目由 AI 编程助手主导日常实现、重构、测试与文档维护。**主 Agent 调度，子 Agent 执行，Skill 是方法，`.md` 是规则。**

> 知识导航见 [`knowledge/README.md`](knowledge/README.md)，硬红线见 [`rules/system.md`](rules/system.md)。沉淀或同步规范时用 `spec-steward` 技能。

## 项目事实入口

- 当前项目的引擎版本、产品定位、核心闭环、目录结构和专项文档见 [`knowledge/features/project/README.md`](knowledge/features/project/README.md)。
- 长期架构与语言分工见 [`knowledge/standards/godot-architecture-and-language.md`](knowledge/standards/godot-architecture-and-language.md)。

## 调度核心

**子 Agent 名册**（权威定义在 `.spec/agents/`）：

| 名称 | 职责 | 何时调度 |
|------|------|----------|
| `reviewer` | 对照任务目标、项目红线和验证证据做隔离审查，产出放行 / 退回裁决 | 高风险代码、核心场景/资源、跨语言边界、存档/结算、第三方插件改动；用户明确要求 review |

- **需求未收敛**：用户目标、方案或验收口径还不清楚时，先用 `brainstorming` 探索；需要跨会话长期计划时，再用 `writing-plans`。
- **需求拆分**：目标涉及多个模块、多个文件集、多个验收入口，或需要交接 / 并行时，先用 [`task-breakdown`](skills/task-breakdown/SKILL.md) 拆成互不重叠、可独立验收的任务卡；单模块小改不强制建卡。
- **耗时例行任务**：参考搜集、核图、筛选排序和素材盘点优先交给 Terry High，交回前完成筛选；其他任务按[子代理执行流程](skills/subagent-driven-development/SKILL.md#耗时例行任务)配置。
- **修复与排障**：用户已经明确要求实现 / 修复，且四项前提已锁定时，直接进入实施；bug、测试失败、异常行为或 Godot 报错先用 `systematic-debugging` 找根因。
- **完成声明**：声称完成、修好、通过、可提交或可交付前，走 `verification-before-completion` 核对新鲜证据。
- **收口门槛**：`.spec` 结构改动默认跑 `node .spec/tools/spec-lint.mjs`；涉及战斗规则或 Godot 场景修改时，按 [`godot-testing-and-visual.md`](knowledge/standards/godot-testing-and-visual.md) 执行对应测试与验证。
- **交回物格式**：改动清单；验证证据；已知缺口；知识沉淀落点或无需沉淀说明。

## 编码约定

- 动手前先用 `before-you-code` 锁定问题对象、真相来源、目标入口/环境和验收口径。
- 涉及 Godot 生命周期分层、GDScript/C# 语言分工或跨语言调用时，先读 [`knowledge/standards/godot-architecture-and-language.md`](knowledge/standards/godot-architecture-and-language.md)。
- 涉及 `.tscn`、`.tres`/`.res`、资源落位、命名规范或编码安全时，先读 [`knowledge/standards/godot-scene-and-resources.md`](knowledge/standards/godot-scene-and-resources.md)。
- 新增业务功能、拆职责、选设计模式或审查反模式时，先读 [`knowledge/standards/code-design.md`](knowledge/standards/code-design.md)。
- 写运行时逻辑、配置真相、依赖入口、UI 或性能热路径时，先读 [`knowledge/standards/runtime-implementation-boundaries.md`](knowledge/standards/runtime-implementation-boundaries.md)。
- 运行工程回归测试或动作视觉逐帧验收前，先读 [`knowledge/standards/godot-testing-and-visual.md`](knowledge/standards/godot-testing-and-visual.md)。
- 只做当前目标要求的改动，不顺手重构、不夹带玩法、不引入任务外新依赖。
- 游戏美术、换皮和特效先读[素材模式与特效入口](knowledge/standards/art-asset-mode-and-vfx.md)，按原分件／骨骼模式调用宿主美术技能；特效走 `game-vfx` 与库试跑入口。
- 2D 地形、坡口、城防与瓦片分层按 [godot-2d-tilemap](skills/godot-2d-tilemap/SKILL.md) 执行。
- 关卡、城防、建筑及世界内信息的视觉改造按[关卡改造阶段门禁](knowledge/standards/level-design-gates.md)执行。
- 角色动作参考的检索、委派与选用按[2D 角色动作参考流程](knowledge/standards/workflow.md#2d-角色动作参考)执行。

## 宿主差异

| 能力 | Claude Code | Codex |
|------|-------------|-------|
| 任务持久化 | 宿主任务工具可作个人草稿 | `.spec/tasks/<slug>.md` 可作多宿主共享任务真值 |
| 子 Agent 发现 | `.claude/agents` 适配到 `.spec/agents` | 主 loop 手动读 `.spec/agents` |
| 技能加载 | `.claude/skills` 适配到 `.spec/skills` | `.agents/skills` 指向 `.spec/skills` |

项目 skill 和 agent 的唯一权威源在 `.spec/skills` 与 `.spec/agents`。宿主适配入口只是指针；`.codex/skills` 不作为项目 skill 来源。

## 决策与校验

- 架构与规范拍板一律记 [`decisions/`](decisions/README.md)，不在功能文档里留第二套决策历史。
- 结构一致性由 `node .spec/tools/spec-lint.mjs` 校验；改完 `.spec/` 必跑一次。

> 硬性禁令在 [`rules/system.md`](rules/system.md)。

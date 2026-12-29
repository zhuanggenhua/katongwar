---
name: knowledge
description: 项目知识库导航：查“某事怎么做”或“某功能怎么设计”时，从这里找到对应正文。
metadata:
  type: index
---

# Knowledge（项目知识库 · 导航）

本文件是 `knowledge/` 下所有 `.md` 的导航索引：一行描述 + 路径，按需下钻。

## standards/（开发规范 · 要遵守的“怎么做”）

| 文档 | 一句话 |
|------|--------|
| [`standards/godot-architecture-and-language.md`](standards/godot-architecture-and-language.md) | Godot 架构与语言分工：GDScript/C# 边界、生命周期分层、三层分离与 AI 可推进性设计 |
| [`standards/godot-scene-and-resources.md`](standards/godot-scene-and-resources.md) | Godot 场景与资源规范：Inspector 引用、`data/` 与 `scenes/units/` 落位、命名与编码安全 |
| [`standards/godot-testing-and-visual.md`](standards/godot-testing-and-visual.md) | Godot 无窗口测试、指定后台MCP图像入口、产物目录与视觉验收标准 |
| [`standards/level-design-gates.md`](standards/level-design-gates.md) | 关卡、建筑和道具的参考可见性、对象身份、样件与实机截图放行条件 |
| [`standards/art-asset-mode-and-vfx.md`](standards/art-asset-mode-and-vfx.md) | 两图换皮、原动画复用、参考由Terry初筛后交用户最终选择、装备试穿与特效入口 |
| [`standards/code-design.md`](standards/code-design.md) | 代码设计原则、设计模式选择、新类型来源门槛与反模式预防规范 |
| [`standards/code-style.md`](standards/code-style.md) | 代码与文档风格：中文优先、正式主语命名、注释纪律、生成物与 skill frontmatter 约定 |
| [`standards/runtime-implementation-boundaries.md`](standards/runtime-implementation-boundaries.md) | 运行时实现边界：单一配置真相、首帧同步、正式依赖入口、缺失报错与热路径性能边界 |
| [`standards/debugging-evidence.md`](standards/debugging-evidence.md) | 排查证据规范：症状保真、四层证据、调用链分段、日志取证与同类问题横向扫描 |
| [`standards/workflow.md`](standards/workflow.md) | 开发与规范治理：四前提、原生2D动作参考准入、用户最终选择、提交限制与结构校验 |

## features/（项目事实与功能设计 · 供了解）

| 文档 | 一句话 |
|------|--------|
| [`features/project/README.md`](features/project/README.md) | 当前 Godot 项目事实入口：产品方向、引擎版本、核心闭环、目录布局与已采用插件 |
| [`features/project/march-lines.md`](features/project/march-lines.md) | 东门会战的阵线、受压和退守规则，全面战争各代机制证据及差距。 |
| [`features/project/game-design.md`](features/project/game-design.md) | 设计总纲：多身份沙盒定位、广度优先路线、会战基线、双攻击假人测试和候选用户故事 |
| [`features/project/2d-source-reference-review.md`](features/project/2d-source-reference-review.md) | 纯2D源码对照：单向素材、接敌、盾面、已复现问题及参考边界 |
| [`features/project/character-preview.md`](features/project/character-preview.md) | 统一动作预览、项目新Hit与原Stun分离、单假人试斩及实际特效 |
| [`features/project/siege-handoff.md`](features/project/siege-handoff.md) | 攻城战场当前进度、已锁定需求、已否决视觉方案与新会话续接要点 |
| [`features/project/character-preview.md`](features/project/character-preview.md) | 统一动作预览、Hit/Stun分离、单假人试斩与露比动作验证 |
| [`features/project/siege-handoff.md`](features/project/siege-handoff.md) | 攻城战场当前进度、已锁定需求、已否决视觉方案与新会话续接要点 |
| [`features/project/character-ui-handoff.md`](features/project/character-ui-handoff.md) | 角色、职业、技能和部队训练原型的退回原因与重做交接 |

## skills/（项目流程 · 需要执行时读取）

| Skill | 一句话 |
|-------|--------|
| [`before-you-code`](../skills/before-you-code/SKILL.md) | 动手前锁定四项前提（对象、真相来源、目标环境、验收口径）与多参考源裁决标准 |
| [`imagegen`](../skills/imagegen/SKILL.md) | 项目位图生成、编辑与参考素材处理 |
| [`game-vfx`](../skills/game-vfx/SKILL.md) | 游戏特效制作与验收，含[画面主次与分层回放](../skills/game-vfx/references/vfx-direction.md)、[3D 特效](../skills/game-vfx/references/3d-vfx.md)和[旋镰刀光](../skills/game-vfx/references/3d-slash.md) |
| [`sprite-gen`](../skills/sprite-gen/SKILL.md) | 精灵图集、视频帧提取与动画素材，版本和依赖见正文 |
| [`godot-2d-tilemap`](../skills/godot-2d-tilemap/SKILL.md) | 正交战区原包 PSD、原子格位、统一世界网格、分层与坡口收边 |
| [`router`](../skills/router/SKILL.md) | 按引擎和任务选择技能 |
| [建筑通行](../skills/game-architecture/SKILL.md) · [Godot 建筑搭建](../skills/godot-scene-production/references/buildings.md) | 用同一平剖数据检查门槛、梯前净空和正式模型装配，晴钟城用例见[公会验证](features/project/guild.md) |
| [`godot-gdscript`](../skills/godot-gdscript/SKILL.md) | GDScript 编写及编译检查，保留[原工程指南](../skills/godot-gdscript/project-guide.md) |
| [`godot-nodes-scenes`](../skills/godot-nodes-scenes/SKILL.md) | 节点与场景结构 |
| [`godot-physics`](../skills/godot-physics/SKILL.md) | 物理与碰撞 |
| [`godot-gdscript-headless-testing`](../skills/godot-gdscript-headless-testing/SKILL.md) | 无窗口自动测试 |
| [`procedural-gen`](../skills/procedural-gen/SKILL.md) | 程序化生成 |
| [`level-design`](../skills/level-design/SKILL.md) | 关卡布局和连通性 |
| [`game-ai`](../skills/game-ai/SKILL.md) | 游戏 AI 和寻路 |
| [`game-feel`](../skills/game-feel/SKILL.md) | 打击感和视觉反馈 |
| [`godot-tilemap`](../skills/godot-tilemap/SKILL.md) | Godot 瓦片图集、多层铺图、Terrain 自动连接与 Y-Sort；采用上游技能，来源见技能目录内 SOURCE.md |
| [`brainstorming`](../skills/brainstorming/SKILL.md) | 需求或方案未收敛时先探索意图、比较候选、经用户确认后再实施 |
| [`task-breakdown`](../skills/task-breakdown/SKILL.md) | 把多模块、多文件集或需要交接的任务拆成互不重叠、可独立验收的任务卡 |
| [`subagent-driven-development`](../skills/subagent-driven-development/SKILL.md) | 子代理边界、Terry High参考初筛与用户最终选择、其他例行任务派发与主代理验收 |
| [`systematic-debugging`](../skills/systematic-debugging/SKILL.md) | 遇到 bug、测试失败或 Godot 报错时，按根因排查与单一假设验证执行 |
| [`verification-before-completion`](../skills/verification-before-completion/SKILL.md) | 声称完成、修好、通过或可提交前，核对新鲜证据的强制收口门禁 |
| [`receiving-code-review`](../skills/receiving-code-review/SKILL.md) | 收到审查反馈后先核实再处理，不盲从、不表演式认同 |
| [`spec-steward`](../skills/spec-steward/SKILL.md) | 维护 `.spec` 规范落点、索引同步、skill 合并与反复错误升级 |
| [`writing-plans`](../skills/writing-plans/SKILL.md) | 需要跨会话长期计划时的计划写作入口与边界约定 |
| [`using-git-worktrees`](../skills/using-git-worktrees/SKILL.md) | 仅在用户当轮明确授权隔离开发时使用的受控 worktree 流程 |

## lessons（经验教训 · 复发问题暂存区）

| 文档 | 一句话 |
|------|--------|
| [`lessons.md`](lessons.md) | 反复经验升级池：同类错误再次发生、判断经验是否应升级为正式规范或 skill 时查 |

新增 / 修改 /维护知识文档时先用 `spec-steward` 判断落点；决策记录的唯一落点是 [`../decisions/`](../decisions/README.md)。
东门军团作战与 GF 会话见[决策 0016](../decisions/0016-east-march-battle.md)。

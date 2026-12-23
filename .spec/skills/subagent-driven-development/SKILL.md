---
name: subagent-driven-development
description: 任务已拆好且需要子 agent 分析、实现、修复、测试或审查时使用；继承主 agent 能力，不再派生。
---

# Subagent Driven Development（子 agent 执行流程）

## 前提

- 核心架构和主设计已由主 agent 收敛，文件集边界清晰，任务互不抢同一批文件。
- 子 agent 的使用本身有价值：隔离上下文、低耦合并行分析/实现或独立审查。

## 耗时例行任务

参考检索、去重、核图、初筛排序和素材盘点优先按 [ADR0008](../../decisions/0008-terry-reference-screening.md) 委派 Terry High（当前宿主 `gpt-6.1-terra` + `high`）；其他例行工作仍按下述ADR0004。用户当轮明确指定模型优先。入口为宿主 `game-art-reference-search`：Terry High交回前完成核图、初筛和排序，主代理复核证据后展示，由用户最终选择采用项，见 [ADR0012](../../decisions/0012-user-final-reference-selection.md)；辅助与淘汰项不凑推荐数量。派发必须写明用户的后台限制：禁止操作桌面、原生Edge/Chrome、鼠标键盘；内置浏览器连接失败就报告，不自动切桌面。详细检索、逐项门槛与制作前的用户选择门槛沿宿主 skill，不在项目复制第二份。

按 [ADR 0004](../../decisions/0004-routine-task-delegation.md) 判断任务是否适合 Terry High。派发时给出可写范围、可用来源、验收门槛和交回证据，没有改动需求的研究任务按只读派发。由主代理检查证据和复验关键结论，参考选型仍按原验收门槛裁决。正式主参考未通过时，交回候选的失败依据，停在参考阶段。宿主没有对应配置时，由主代理接手或使用可用的等效配置。

## 强制配置

派发与改代码直接相关的任务时，耗时例行任务按上节配置，其余任务必须在提示里写明：

```text
模型配置：继承当前主 agent 的模型与推理强度。
只有工具无法继承且不显式指定会导致降级时，才指定与当前主 agent 等效的配置。
不得降级模型，不得改用其他更弱配置。
不得再派生子 agent。
```

## 派发内容

每个子 agent 只拿：

- 任务目标。
- 可改和不可改范围。
- 必读规范路径（含 `.spec/rules/system.md` 与相关 `standards/`）。
- 真相来源。
- 验收标准与输出格式。

不要把未验证的猜测当成既定结论塞给子 agent；关键架构拍板必须由主 agent 负责。

## 工作区限制

- 不自动创建、切换、删除分支、tag、worktree。
- 如需 worktree，必须先取得用户当轮明确许可，并转用 `using-git-worktrees`。
- 子 agent 产出要由主 agent 核实 diff 和验证证据，不能直接相信“已完成”。

## 收口

- 子 agent 返回后，主 agent 读取改动、验证证据和 known gaps。
- 高风险交付触发 `reviewer` 隔离审查。
- 不通过则退回具体问题，不让子 agent 盲目重试同一方案三次以上。

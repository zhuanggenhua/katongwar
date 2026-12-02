---
name: subagent-driven-development
description: 任务已拆好且需要子 agent 分析、实现、修复、测试或审查时使用；继承主 agent 能力，不再派生。
---

# Subagent Driven Development（子 agent 执行流程）

## 前提

- 核心架构和主设计已由主 agent 收敛，文件集边界清晰，任务互不抢同一批文件。
- 子 agent 的使用本身有价值：隔离上下文、低耦合并行分析/实现或独立审查。

## 强制配置

派发与改代码直接相关的任务时，必须在提示里写明：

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

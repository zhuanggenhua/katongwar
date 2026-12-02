---
name: project-readme
description: 异世界生活当前引擎、玩法范围、正式入口、目录和外部参考。
metadata:
  type: doc
  status: 实施中
---

# 异世界生活 · 项目事实

已确认的玩法边界、设计候选和待定规则见[游戏设计与候选用户故事](game-design.md)。

## 当前范围

- Godot 4.7.2 stable，Compatibility 渲染，桌面 2D 军团战斗，GDScript。正式场景为 [`scenes/battle.tscn`](../../../../scenes/battle.tscn)。
- 默认桥头会战为 40 对 40。每方 12 盾剑、12 长枪、8 弓手、8 战斧。人数密度以默认镜头下能辨认兵种、队列和动作为验收依据。
- 从部署进入实时会战。当前验证编队选择、移动、列阵、窄道通行、接敌、士气和溃逃。两名实际弓手可从现有编队登塔、射击和下塔。
- 敌我共享兵种资源与战斗规则，分别由玩家或敌军决策驱动。联机、战略地图和生产供给尚未接入。

## 正式入口与目录

| 路径 | 职责 |
|---|---|
| [`Run.cmd`](../../../../Run.cmd) / [`OpenEditor.cmd`](../../../../OpenEditor.cmd) | 试玩 / 编辑器 |
| [`RunTests.ps1`](../../../../RunTests.ps1) | 后台执行本工程的 GDScript 回归 |
| `scripts/` | 会战编排、编队/士兵运行时、规则、输入与表现脚本 |
| `scenes/` | 正式会战、地图和可复用的 `scenes/units/` 单位场景 |
| `data/` | 敌我共用的兵种 Resource |
| `assets/` | 游戏引用的原始素材导入产物、角色动作与音画资源 |
| `tests/`、`tools/` | 回归套件、素材和地图生成工具 |
| `experiments/hybrid/` | 归档的 3D 试验 |

开发工具接线见 [Godot MCP 说明](../../../../MCP_SETUP.md)。已有玩法、操作和外部参考版本见 [正式工程 README](../../../../README.md)，动画来源见 [原生动画记录](../../../../NATIVE_ANIMATIONS.md)。

## 规范来源

工程知识库基于用户提供的 `godot-spec-template.zip` 导入。语言、测试、目录和 Windows 宿主适配按本工程的实际入口调整，技术选择见[决策记录](../../../decisions/README.md)。

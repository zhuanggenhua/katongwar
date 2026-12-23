---
name: godot-scene-and-resources
description: Godot 场景与资源规范：Inspector 序列化引用、Resource/PackedScene 落位、命名边界与 UTF-8 文件安全。
metadata:
  type: doc
  status: 已交付
---

# Godot 场景与资源规范

本文件规范 Godot `.tscn`、`.tres`/`.res` 的引用方式、目录归属与安全编辑纪律。

## 依赖绑定：Inspector 序列化优先

- `PackedScene`、`Resource`、`Node`、`CharacterBody2D/3D`、环境传感器等依赖，优先在脚本中使用 `@export` / `[Export]` 并在场景 Inspector 中绑定。
- 代码里手写 `res://...` 路径只允许用于动态注册表发现、测试夹具或工具链入口，不得把正式场景依赖长期散落硬编码成路径字符串。
- `NodePath` 只能作为过渡期 fallback，不得长期充当跨节点 authoring 主真相。

## Resource（`.tres/.res`）与 PackedScene 落位

落位先按“真相类型”判断，不按“当前顺手放哪”决定：

- **共享正式数据真相**（角色/敌人/技能/掉落/系统参数等 `.tres`）：集中放入本工程的 `data/` 对应子域。
- **正式可复用实体 `PackedScene`**（玩家、敌人、可交互物、投射物等）：以正式对象主语命名，放入对应的正式复用目录（如本工程的 `scenes/units/`），不与测试入口、白盒夹具混放。
- **场景夹具 / 白盒验证 / 预览资源**：可贴近测试或预览场景，但必须明确标明非正式共享数据真相，且不反转塑造正式角色命名（如禁用 `hero_flow_host.tscn` 这类把测试用途写进正式对象名的命名）。

## 编辑器与文本安全修改纪律

- 复杂 `.tscn`、`.tres`、节点属性与工程配置变更优先通过 Godot 编辑器完成；只有改动极小且格式（如 `ext_resource` / `sub_resource` / `uid`）完全可控时才直接编辑文本。
- **UTF-8 防乱码纪律**：包含中文文案或中文注释的 `.gd`、`.cs`、`.md`、`.tscn` 读写时必须显式保证 UTF-8 编码。禁止用 PowerShell 盲目整段写回包含大量中文字符的脚本或文档，优先使用精确小块编辑并在批量修改后扫描 U+FFFD 替换字符、乱码和断裂引号。
- 修改资源或重命名目录时，同步更新关联 `.uid` / `.import` 引用及文档路径，避免留下断链。

## 动画数值轨道的类型与原生求值

- 文本生成 `Animation` 的连续数值轨道时，所有键值显式写浮点字面量（包括 `0.0`、`1.0`）。旋转轨道首值为整数时，Godot可能以整数求值，将后续小数角度取整；文本里有小数不代表播放保留精度。
- 验收同时检查实际加载后的键值类型与 `AnimationPlayer.seek()` 后的节点姿态，覆盖非整数角度和已核对的源关键相位。不能只核对生成脚本或资源文本。

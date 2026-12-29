# Decisions（决策记录 · ADR）

用 ADR 记录架构与流程拍板：为什么定这种分层、为什么选这个插件、为什么划这条边界。**本目录是全仓决策记录的唯一落点**，feature 文档只描述现状，不留决策流水。

## 怎么写一条 ADR

- 一个决策 = 一个文件 `NNNN-<slug>.md`，编号从 `0001` 递增；写完在下方索引加一行。
- 一旦记录不改写：被推翻就新增一条，把旧的状态标成“被 NNNN 取代”，历史留痕。
- 无 frontmatter；正文标题必须以 `# NNNN · <标题>` 开头。

## 索引

| 编号 | 决策 | 状态 |
|------|------|------|
| 0001 | [现阶段采用 GDScript 承载战术会战](0001-gdscript-battle-runtime.md) | 采用 |
| 0002 | [独立持有攻击命中时间线](0002-combat-resolution.md) | 采用 |
| 0003 | [大剑英雄采用统一骨骼表现](0003-greatsword-bone-presentation.md) | 采用 |
| 0004 | [耗时例行任务可委派给 Terry High](0004-routine-task-delegation.md) | 采用；参考筛选配置由0008明确 |
| 0005 | [角色动作参考优先检索同类 2D 素材](0005-2d-action-reference-priority.md) | 采用，由 0006 补充 |
| 0006 | [俯视角色动作主参考必须匹配实际视角](0006-topdown-action-reference-view.md) | 采用 |
| 0007 | [参考搜集类例行工作优先委派 Luna](0007-luna-reference-research.md) | 默认模型由0008取代 |
| 0008 | [参考检索与视觉筛选改用 Terry High](0008-terry-reference-screening.md) | 采用 |
| 0009 | [停止全部3D试验并以源码对照前置2D修改](0009-pure-2d-source-reference-gate.md) | 采用；执行次序由0010纠正，东门原型另见0015 |
| 0010 | [场景优先，按同职责场景参考与源数据验证](0010-scene-first-reference.md) | 场景优先保留；镇区与攻城分离由0011明确 |
| 0011 | [取消日常城镇与守城同图，交互归大地图，战场采用纯 2D 正交双基准](0011-battle-siege-separation-2d-ortho.md) | 采用，东门原型的场景方向由0015更新 |
| 0012 | [参考由 Terry 初筛、用户最终选定](0012-user-final-reference-selection.md) | 采用；反馈归因由0013纠正 |
| 0013 | [参考筛选与成品反馈分别记录](0013-reference-status-and-feedback-scope.md) | 状态分离保留；动作推论由0014纠正 |
| 0014 | [播放完整动作后判断核心机制](0014-motion-reference-playback-before-selection.md) | 采用；选定8帧挥镰制作新旧对比 |
| 0015 | [东门城防采用卡通 3D 环境与原 2D 士兵](0015-east-march-3d-environment.md) | 采用，限东门原型 |
| 0016 | [东门军团作战与 GF 会话](0016-east-march-battle.md) | 采用 |
| 0017 | [长阵分队指挥权](0017-field-orders.md) | 采用 |

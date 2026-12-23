# 0016 · 东门军团作战与 GF 会话

2026-12-16 采用。延续 [0015](0015-east-march-3d-environment.md)。保留现有 2D 主入口，3D 东门通过 Run3DPrototype.cmd 进入。战斗使用项目 GDScript 和 [C76GN/gf-framework](https://github.com/C76GN/gf-framework/tree/69b874e0dbb2c46cf9c8146a6f54e636eea5b441) 的会话容器、状态机和对象池，模拟由一个固定步长时钟驱动，暂停、重开、退出由会话统一管理。GF 在 addons/gf 作为只读依赖，固定上游提交 69b874e0dbb2c46cf9c8146a6f54e636eea5b441，使用官方导出归档。不开编辑器扩展或额外 MCP。

军团使用 LegionCommand 和 LegionRegiment。单兵根据同一时刻的邻域和占位选择目标，友军可以共享敌人，不能共享落脚位置。宽阵的空闲侧翼可以向内接敌，守阵限制追击，撤退释放目标。攻击由原生动画事件入队，BattleCombat 和 CombatDamage 继续拥有结算。角色的动画计时每个模拟步推进一次，镜头只影响表现。兵种 Resource 为只读定义。战斗节点与视觉对象的生命期属于本场，禁止跨场携带旧目标。

首轮范围为东门外开阔地上的近战。以不同阵宽、纵向、侧翼、暂停重开和同指令换镜头为验收场景。旧配对录制脚本退出战斗规则职责。

## 入口与职责

- `Run3DPrototype.cmd --battle` 直达，或在东门按 B。F1 宽阵迎击，F2 纵向交锋，F3 侧翼增援。空格暂停时仍可下令，下一次模拟步生效。Tab 切换 F3 的守军，Z 进攻、X 坚守、C 回撤、Shift + 左键指向演练区内地面。R 重开，B 或 Esc 恢复入场前的镜头。
- [MarchSession](../../scripts/march_session.gd) 每场创建 GFArchitecture，注册 GFSystem，驱动 60 Hz [模拟](../../scripts/march_battle.gd)。GFStateMachine 区分战斗、暂停与结束。GFRefCountedPool 只复用短时命中特效记录。未将 GF 设成常驻 Autoload。
- [显示适配](../../scripts/march_fighter_view.gd) 把原骨骼分件映射到三维地面，复用 WeaponDirection2D。相机投影决定出手方向，世界坐标决定距离与正侧面。动画负责报告接触时刻，战斗按步统一处理伤害。
- 队列、编队朝向、队形与个体运动分离参考 [Cohors 队列](https://github.com/rluders/cohors/blob/33f86a35e5bddda764cb5eb57712cc6e03fdbbac/godot/addons/cohors/features/command/command_queue.gd)。其[近战组件](https://github.com/rluders/cohors/blob/33f86a35e5bddda764cb5eb57712cc6e03fdbbac/godot/addons/cohors/features/combat/melee_attack_component.gd)仍需传入目标。东门自行实现局部选敌、位置预留、推挤和阵亡补位，不依赖 Cohors 运行时。
- 项目间只复用组织方式。PenguinFarm 按对象聚合场景的做法体现在每场独立的宿主。DrinkOcean 的入口校验与执行前复核用于入队和消费命令。Desert Cleaner 的共享目标与空间位置分开处理用于单兵选敌与空位预留。GodotGameFramework 的有序更新落实到快照、下令、规划、移动分离、动作事件、伤害、胜负的固定顺序。没有引入第二个框架。
- [Rome II 更新记录](https://wiki.totalwar.com/w/Total_War_ROME_II%3A_Patch_7) 关于保持阵形和防御阵形的描述，以及 [Sparta 的方向性防御思路](https://github.com/Lacaedemon/sparta/blob/main/docs/combat-model.md) 用于设计验收。具体数值由本项目试定。盾卫坚守且身旁有同队支援时，起手锁定的正面伤害乘 0.70。侧背仍走原结算。援军由主阵持续接触触发，玩家提前下令可取消。具体触发条件、阵距和验证见[东门会战](../knowledge/features/project/march-lines.md)。预设属于遭遇战演练，暂未实现跨桥、攻城或按高差裁决。
- [回归](../../tests/march_battle_tests.gd) 进入 RunTests.ps1，覆盖相同初始条件下援军出击和坚守（允许反击）、上下接敌、旋转相机、重复切场、指令和胜负。GPU 另用 [接敌录制](../../tests/east_march_contact.gd) 默认只录 F3 侧翼增援，在固定 60 帧下检查前 420 帧，命中记录中 shared 代表结算时至少有两人正对同一目标播放攻击动作的命中次数。另在回归里用实际结算事件检查同一目标 30 步内遭到几个不同攻击者命中，以 peak_unique 报告峰值。

## 2D 分件士兵推挤

用世界空间的脚点做推挤。友军与敌军接触均取两兵半径之和。同体型步兵在移动和近战时统一使用 C 密阵。前方受阻时减速，只占用有效空位。临近的后排可给前排有限推力。受击冲量独立衰减，步态按主动位移平滑切换。显示层保留原图集、骨骼和脚点，武器允许伸过接触线。相机与投影只用于显示和测试，不决定推挤方向。
侧翼增援的回归按第 150 至 600 步期间的固定间隔取样。头身近似椭圆仅记录遮挡，不设失败阈值。间距回归按实际脚点距离判断。其他阵形保留无界面回归。演练录屏默认只交付侧翼增援。

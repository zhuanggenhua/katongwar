# 东门攻城的调兵、接战与突破

适用于 [东门实机](../../scenes/east_march.tscn) 的 F4 攻城。工程使用 3D 地形、2D 士兵、固定物理步。先看哪个入口有空间，再决定谁停下来打、谁继续前进。一次位移或一次挥击只有一个决定来源。

## 先看开发中的《中世纪 3》

[Creative Assembly 中文官方回放](https://www.bilibili.com/video/BV16BmmzBEhM/?t=1007) 的时间按 B 站播放器读数。以下两段是不同镜头，不能跨切镜计算同一人的位移。

| 片段 | 能看见的变化 | 对东门的约束 |
| --- | --- | --- |
| [16:47](https://www.bilibili.com/video/BV16BmmzBEhM/?t=1007) 至 [16:57](https://www.bilibili.com/video/BV16BmmzBEhM/?t=1017) | 前沿摊宽并卷向两侧，近端绿方后队仍有成行的纵深，随后空地被补上 | 行军有队形，只有受到阻挡的一段解开横向落脚点。空地不能传递推力 |
| [17:14](https://www.bilibili.com/video/BV16BmmzBEhM/?t=1034) 至 [17:20](https://www.bilibili.com/video/BV16BmmzBEhM/?t=1040) | 平行的窄长队接触，接缝先出现浅折。两侧仍有空地和成列的第二梯队 | 空缺优先由靠近的活兵补。不能把尚未接上的整支部队加到前排质量上 |
| [17:25](https://www.bilibili.com/video/BV16BmmzBEhM/?t=1045) 至 [17:43](https://www.bilibili.com/video/BV16BmmzBEhM/?t=1063) | 左右梯队先后接入，绿色向右凸的地方和紫色向左切入的地方同时存在。远处较短的紫色队伍比长队晚靠近 | 用局部接触链、受击和支撑差决定进退。用相邻两处受力反向作测试 |
| [17:51](https://www.bilibili.com/video/BV16BmmzBEhM/?t=1071) 至 [18:16](https://www.bilibili.com/video/BV16BmmzBEhM/?t=1096) | 中段紫方形成窄舌，前端和侧面仍有绿色个体，近端白绿突出部两侧仍有紫方 | 把压弯、牵制、可过人的侧隙和真正过线分开。不能从突出部推断已击溃全队 |

这是野外原型演示。画面不足以读出单兵质量、约束迭代数或胜负算法，镜头也没有演示攻城寻路。项目沿用原兵种、伤害、2D 角色和战术指令，在可用宽度内检验同类行为。

## 可追溯的技术依据

| 资料与定位 | 可用于本工程的结论 | 适用边界 |
| --- | --- | --- |
| [CA，GDC 2016《Siege Battle AI in Total War: Warhammer》](https://media.gdcvault.com/gdc2016/Presentations/Arsenault_Andre_Have_Fun_Storming.pdf#page=52)，第 15、52–67 页 | 战术间移交部队，通路可达后重新配对入口与预备兵力。第 63、65 页有交接顺序 | 初代战锤。调度单位是部队，不能据此让单兵排成一列 |
| [《战锤 3》6.0.0，Battle → AI](https://community.creative-assembly.com/total-war/total-war-warhammer/blogs/53-total-war-warhammer-iii-update-6-0-0) | 把破门后站桩、接战与赶路来回切换、入城后返身追墙上人列入回归 | 公开的故障与修改结果，未披露寻路或战斗源码 |
| [《罗马 2》补丁 3](https://wiki.totalwar.com/w/Total_War_ROME_II%3A_Patch_3.html) 与 [补丁 4](https://wiki.totalwar.com/w/Total_War_ROME_II%3A_Patch_4.html) | 排深会影响抵抗冲撞的能力。正侧同时受敌时调整局部阵线方向 | 两条分别涉及冲撞与战术，不能推出步兵每帧受力 |
| [CA《中世纪 3》原型说明](https://community.creative-assembly.com/total-war/total-war-medieval-iii/forums/81-total-war-medieval-iii/threads/16818-medieval-iii-in-the-total-war-show-tell-end-of-year-2026-livestream) | 逐排传压、局部退让而邻侧仍守住，是可以分开检查的现象 | 结合上方原片核对。未公开实际求解器 |
| [Son 与 Sung，SRD 队形控制 §3.3](https://www.mdpi.com/2076-3417/14/8/3386) | 队形可以是软约束，身体碰撞仍须满足 | 本工程根据接触与入口切换，脱离后才重新分配集结位 |
| [Moussaïd 等，PNAS，公开稿第 5–6 页](https://arxiv.org/pdf/1105.2152#page=5) | 分开处理主动寻找可行方向和被动的身体接触 | 坡与门按前方一截圆弦检查可落脚的肩位，不使用行人全向避敌 |
| [Sparta，Godot 步进入口](https://github.com/Lacaedemon/sparta/blob/main/scripts/Battle.gd#L2497-L2508) 与[接触求解](https://github.com/Lacaedemon/sparta/blob/main/scripts/PushBackSettle.gd) | 全体先读同一批脚点，正反迭代并处理地形，最后回写 | 源码结构参考，未运行该工程。增援传力与双向争夺由这里的战斗系统决定 |
| [Macklin 等，XPBD 算法 1 和 §6](https://mmacklin.com/xpbd.pdf#page=3) | 不能用被动接触纠正量再额外推进一次 | 这里只使用零柔顺度的法向分离，不实现完整 XPBD |
| [TaleWorlds 攻城开发日志](https://www.taleworlds.com/en/Games/Bannerlord/Blog/127) 和 [e1.8.0](https://www.taleworlds.com/en/News/508) | 依据可同时交战的人数分流窄梯和破口，处理破墙后城门超配与重复调兵 | 描述战术与已知故障，没有公布权重 |
| [SiegeLane](https://apidoc.bannerlord.com/v/1.2.12/class_tale_worlds_1_1_mount_and_blade_1_1_siege_lane.html)、[SiegeQuerySystem](https://apidoc.bannerlord.com/v/1.2.12/class_tale_worlds_1_1_mount_and_blade_1_1_siege_query_system.html)、[TeamAISiegeComponent](https://apidoc.bannerlord.com/v/1.2.12/class_tale_worlds_1_1_mount_and_blade_1_1_team_a_i_siege_component.html) | 入口容量、局部来兵、守军、是否能过墙、已经入城，分别记录 | 骑砍 2 的公开接口，不能反推出内部实现 |
| [Game AI Pro《Squad Coordination in Days Gone》](https://www.gameaipro.com/GameAIProOnlineEdition2021/GameAIProOnlineEdition2021_Chapter12_Squad_Coordination_in_Days_Gone.pdf#page=9)，第 6 节和 7.4 节 | 优先从边缘派侧击者，避免离队者带偏整条战线的估计 | 射击小队。这里按现有列和接替者处理，未复制其分波人数或虚拟阵位 |
| [0 A.D. PETRA，目标分配](https://github.com/0ad/0ad/blob/61a3b9507d974084e6badb88a0826bd89a6d5b8b/binaries/data/mods/public/simulation/ai/petra/attackPlan.js#L1406-L1479) 和 [拥堵时推进](https://github.com/0ad/0ad/blob/61a3b9507d974084e6badb88a0826bd89a6d5b8b/binaries/data/mods/public/simulation/ai/petra/attackPlan.js#L1645-L1660) | 保护有效交战，只改派多余兵力，避免附近所有人冲向同一目标 | 属于开源 RTS 战术层。局部侧位数量由本工程定 |
| [OpenRA 进入攻击距离](https://github.com/OpenRA/OpenRA/blob/858393b16c9510b799ed183bdbea8d15aadd420f/OpenRA.Mods.Common/Activities/Move/MoveWithinRange.cs#L38-L75) 和 [暂阻处理](https://github.com/OpenRA/OpenRA/blob/858393b16c9510b799ed183bdbea8d15aadd420f/OpenRA.Mods.Common/Activities/Move/Move.cs#L275-L343) | 区分需要绕行和等待前人腾位，能站稳出手时无需继续追目标中心 | 格点游戏。项目用连续脚点与肩距 |
| [Weiss 等，Position-Based Multi-Agent Dynamics for Real-Time Crowd Simulation](https://arxiv.org/pdf/1802.02673#page=3)，第 4 节 | 预判接触可沿切线让开。实际碰撞必须把身体分开 | 处理运动约束，不能代替选敌与补位 |
| [RBM 野战分支](https://github.com/Fellow93/RealisticBattleProject/blob/ae47b423295c5e36762b0fed9e773795876e1c98/RealisticBattleAiModule/AiModule/Frontline/FrontlinePositioning.cs#L315-L326)、[邻域扫描](https://github.com/Fellow93/RealisticBattleProject/blob/ae47b423295c5e36762b0fed9e773795876e1c98/RealisticBattleAiModule/AiModule/Frontline/FrontlinePositioning.cs#L948-L1055)、[攻城拦截](https://github.com/Fellow93/RealisticBattleProject/blob/ae47b423295c5e36762b0fed9e773795876e1c98/RealisticBattleAiModule/AiModule/Siege/SiegePatches.cs#L14-L58) | 前方投影、走停阈值、持续受阻时重新决策，移动任务中允许局部交战 | 第三方模组。邻域决策有野战和指令限制，不能归入原生攻城 |

以上资料用于研究设计和代码路径。未复制外部实现、未改变兵种数值或角色资源。损耗、人数、地图尺度与角色脚距均取自本项目。

## 一次物理步怎么处理

1. [会战](../../scripts/siege/assault.gd) 在固定 60 Hz 下推进。[战术](../../scripts/siege/tactics.gd) 每 15 步按实际来兵、砸墙、通路、锁定命令与剩余兵力决策。预备队必须走到入口才提供支撑。
2. [入口分区](../../scripts/siege/front_line.gd) 给门前集结和转角让位提供粗略引导。接敌后由[连续接触](../../scripts/siege/contact_field.gd)逐人读取敌我肩距、前后位置和可达侧位，移动与交战读取同一份个人任务。行军列号不参与接触力计算。
3. 两个方向共用一次预测。仅对身后、在压缩距离内的友军计算支撑，沿接触链最多回读三人并衰减。受击、破盾、斜侧协攻影响局部进退。后排按身前实测净距收步，前方松开后再补入。牵制和侧击有分工，有空间的人可以过，重新封口就恢复交战。
4. [城门](../../scripts/siege/gate_flow.gd) 两路仍从冲车两边绕行。门内共用[脚点约束](../../scripts/siege/footprint_solver.gd)，按纵向分桶找近邻，正反遍历解决重叠。碰撞保留切向位移，两路中线不再是墙。门角和冲车占位仍有效。
5. [瓦砾坡](../../scripts/siege/rubble_flow.gd) 在坡脚释放行军列，求解后再用最终脚点取高度。穿出后按实际位置转入最近的城内队列，仍由街道和楼梯控制交接。
6. [近战](../../scripts/siege/combat.gd) 在移动完成后处理。放行者不重新起手，已经起手者锁定原目标，到接触时再验距。离开瓦砾坡去[门楼](../../scripts/siege/gate_flank.gd)的分队可以重新接战。越线与已经完成全部任务是两个判断。
7. [运动](../../scripts/siege/motion.gd) 和 [角色显示](../../scripts/siege/cast.gd) 根据实际位移、朝向与挥击相位显示现有 2D 角色。检查反向跑、待机滑行和短时翻面时使用脚点及动作记录，镜头转动不参与计算。

## 回归入口

项目根目录运行 `python -B tests/run_siege_checks.py`。引擎路径默认来自 [Run3DPrototype.cmd](../../Run3DPrototype.cmd)，其他电脑可传 `--godot` 指向本机 Godot 4.7.2 控制台程序。脚本顺序运行十一组测试，检查进程退出码、错误和完成标记，独立日志放在系统临时目录。

| 检查 | 必须看到的结果 |
| --- | --- |
| [elastic](../../tests/march_elastic_tests.gd) | 单侧添援、同时反向进退、重新编号不改脚点、跨中线、重新封口、地形与间距 |
| slots、support、[breakthrough](../../tests/march_breakthrough_tests.gd) | 逐排压缩、邻列不被整排拉退、空位让肩、侧位竞争、已发出攻击收势、无主残兵拦截、门角放行与浮点净宽 |
| gate_flow、frontage、ranks | 孤列、十种出手间隔、两半门相互支援、后排进入接战、首轮错开、无穿墙 |
| tactics、siege、breach | 锁定和延迟调兵、双梯、混合路线、双破墙、登楼、结算和重置 |
| [motion](../../tests/march_motion_tests.gd) | 实际有人占侧位并对目标出手、通行列不另起攻击、有守军存活时已有人突入、无大幅倒跑和待机滑行 |

最后用 `Run3DPrototype.cmd --siege` 进入正式场景。需要录制对照时沿用 [录像入口](../../tests/march_siege_record.gd) 的 `--contact --film`，用项目外目录保存。双屏按相同指令和游戏时间同步，镜头切换、死亡与换位后不能用画面位置代替士兵编号。此套验证覆盖东门试验的固定通道，不能据此外推到任意街巷、全军迂回、士气溃逃或开放地形寻路。

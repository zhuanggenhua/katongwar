# 0017 · 长阵分队指挥权

适用 Run3DPrototype.cmd --line 的 field_line.tscn。沿用 0016 的 GF 和固定步长。东门攻城路线与城镇入口保持各自职责。

- 军团或玩家向有稳定编号的整队下令。每个分队同时只接受一个主任务，记录目标、阶段、结束原因。明确改令与释放、被迫溃退、目标失效各有记录。遇敌自卫不自动完成指定任务。
- 分队行为树选择执行动作。生存状态优先，受命分队不得被自动战术横向抽调，未受命分队交给原军团 AI。士兵只作局部避让、格挡、选敌与跟随。
- 允许独立交战。取消按间距强行补线和按敌军周界从邻队借兵。普通演练关闭自动合编，授权配置可保留。分开统计在列与在场，临时退下的人仍有归属。
- 验收坚守、整队接敌、自由冲锋、指定目标攻击、独立侧翼作战和有序撤退。按任务执行情况核验，不要求形成包围、连线或固定胜负。

依据 [骑砍 2 分层](https://www.taleworlds.com/en/Games/Bannerlord/Blog/83)、[接敌与冲锋](https://store.steampowered.com/news/posts/?appids=261550&enddate=1694527426&feed=steam_community_announcements)、[罗马 2 编组职责](https://r2enc.totalwar.com/en/manual/single-player/0082_enc_page_battle_play_phase_conflict_groups/)。这些来源说明可观察的命令语义，项目独立实现。

## 在原野会战中下令

用 `Run3DPrototype.cmd --line --no-wing 7356` 启动，空格暂停，左键点士兵选择所属分队。实验入口允许分别指挥两边。F4 跟随所选队伍，查看命令、上一次评估和最近的改令原因。F4 调整在本局生效。

| 按键 | 用途 | 结束方式 |
| --- | --- | --- |
| 1 | 按下令瞬间的存活脚点锁定队心和朝向，允许自卫 | 保持到改令、交还或失去建制 |
| 2 / 3 | 保持阵位接敌 / 解除阵位让个人冲锋 | 无可攻击目标时就地坚守 |
| 4 | 右键点敌队，优先接近其阵面 | 目标离场转为就地坚守 |
| 5 | 右键点敌队，从外肩迂回，先头接住目标侧面后转向施压 | 目标离场转为就地坚守 |
| 6 | 右键点当前朝向的后方，整队脱离 | 队心抵达且脱战后坚守 |
| 0 | 单队交回军团 | 后续战术评估接管，保留旁队命令 |

Esc 取消尚未点选的目标或取消选择。无效输入保留旧军令。正常士气撤离、溃败、离场可中断玩家指挥。普通交战期间玩家命令没有硬性倒计时，军团 AI 的自动任务另有时限和受阻判定。

单队停步只影响本队。相邻队仍执行自己的命令，不能把两队前缘的纵深差直接判为失控。军团选择守势时，自动结阵的部队到达守阵位置后继续保持，直到战况或命令发生变化。停步与守卫行为分开理解，参看[全面战争的停止命令](https://r2enc.totalwar.com/en/manual/single-player/0092_enc_page_battle_play_interface/)和[骑砍 2 的编队移动指令](https://apidoc.bannerlord.com/v/1.2.10/struct_tale_worlds_1_1_mount_and_blade_1_1_movement_order.html)。

## 第二梯队的兵种替换

- [轻骑兵会战](../../scenes/field_line_cavalry.tscn)继承正常长阵。用 `Run3DPrototype.cmd --line --cavalry --no-wing 7365` 与 `Run3DPrototype.cmd --line --no-wing 7365` 做同种子对照。两者去掉 `--no-wing 7365` 均保留右侧增援。选中骑兵时，指挥栏标题为“骑兵指挥”。
- [第二梯队配置](../../data/field_cavalry.tres)的 Left 和 Right 各按负 Z 到正 Z 编号 0–7。示例仅把左军 0、7 两个位置换为[同一种轻骑兵](../../data/field_light_cavalry.tres)，当前对应 #24、#31，各 15 人。清空位置沿用本军默认兵种。修改共享兵种会影响引用它的两队，单独替换时改对应位置的资源。
- 在轻骑兵的 Stats 下改 Mobility。Cavalry 采用 Mounted Speed Ratio，示例 1.5 倍仅用于行军对照，步兵忽略此项。行军、预备队到达估时和侧击路线均读实际步速。骑兵不自动使用步兵并盾和战斧破阵姿态。没有增加冲击伤害、特殊质量或强制派单。
- 暂用盾剑卫队的战斗数据和 2D 表现。长阵读取 Stats → Visual Scene，换装时同时核对本配置的动作、命中时点和步幅。现有渲染要求兼容 LayerLab、方向攻击挂点和受击动作 reactions/Hit。当前阵距仍全场共用，换大体型需要另验占地。
- 自动复核用 `tests/field_cavalry_tests.gd` 和 `tests/field_balance_tests.gd` 的 `--cases=base,cavalry --seed=7365 --contacts`。脚点采样入口 `tests/field_line_tests.gd` 可加 `--cavalry`。

启动脚本可在原长阵参数前加 `--headless <固定测试目录中的日志路径>` 检查正式场景前 360 帧，不取图。加载第二梯队资源时会列出实际骑兵人数。

下表记录接入骑兵冲锋前的行速试验，用作历史对照。复查采用 Godot 4.7.2、7365–7374、双方各 360 人，无侧援。每场只统计 4.5 秒发给 #24 和 #31 的绕侧令，按 `coordination.wheels[].segments[0]` 取首次目标，每条令每项至多计一次。命中按格挡前已通过判定的攻击统计。形成接战和侧翼施压分别要求 `formed` 和 `press` 至少出现一拍，并不保证持续压制。

| 左军第二梯队两端 | 至少一次命中 | 成队接战 | 侧翼施压 |
| --- | --- | --- | --- |
| 原盾剑步兵 | 15/20 | 2/20 | 1/20 |
| 轻骑兵，临时把 Mounted Speed Ratio 设为 1.0 | 15/20 | 1/20 | 0/20 |
| 轻骑兵，1.5 倍 | 20/20 | 8/20 | 7/20 |

原步兵和 1.5 倍骑兵跑至战例结束。同速组仅在进程内临时覆盖倍率，观察 26 秒，最晚一段首次目标在 20.25 秒结束。三组的原始目标均为 #12、#23。该结果只用于检查机动影响，不作胜率、真实骑乘物理或最终平衡依据。

## 骑兵的侧击令

对轻骑兵下达 5 并右键点名敌方分队，或由军团自动分配侧击。3 仍为自由冲锋。指挥树先检查安全职责和指挥权，[冲锋阶段](../../scripts/field_line/mounted_cycle.gd)由原军令持有。重建行为树不会重发军令或延长截止时间。改令、失去建制和过期仍可中断。

- **接近与冲锋**。按阵宽、纵深和助跑净距外绕。仅到侧方且通路可用时锁定冲程，近战保留碰撞、挥击和盾牌判定。目标转身迎敌后，侧击令可能只打到正面。
- **脱离**。整队冲越、多人实际交锋后陷入缠斗、行进受阻或目标退出时收住。交锋计入受击和格挡，主动命中另按结算记录。[选点](../../scripts/field_line/mounted_reform.gd)区分冲穿与被挡，检查路径、敌人触及范围和友军占地。接敌者可断后，已起手的动作继续结算。退路受阻可自卫，无法重整则结束或被上级中断。
- **集结**。检查实际队心、主体人数、朝向和脱战状态。保持稳定后复核同一目标、侧面、助跑距离与通道。军团还要求友军牵制仍在、剩余时间足够。条件不再成立时，自动队交回军团，玩家队在集合点坚守。玩家可随时用 1、6 或 0 改令。
- **可调字段**。轻骑兵 Stats 的 Mounted Runup 按肩距设置助跑空间，Mounted Melee Seconds 是多人交锋后的缠斗时间，Mounted Reform Share 是集结所需的主体比例。示例的 4、1.5 秒和 75% 是项目试验值，不是外部游戏参数。没有增加冲锋伤害、击飞、额外质量或骑乘动画。

[全面战争学院](https://academy.totalwar.com/category/armies/)给出步兵牵制、骑兵侧击后撤出再冲的战术。[骑砍 2 官方公告](https://store.steampowered.com/news/posts/?appids=261550&enddate=1595597165#:~:text=Enabled%20charging%20agents)说明建制完整时尝试整队再冲。实现层读了 RBM 固定版本 ae47b423 的[侧击待冲点](https://github.com/Fellow93/RealisticBattleProject/blob/ae47b423295c5e36762b0fed9e773795876e1c98/RealisticBattleAiModule/AiModule/Behaviors/Custom/RBMBehaviorReact.cs#L594-L609)、[冲越与受阻判断](https://github.com/Fellow93/RealisticBattleProject/blob/ae47b423295c5e36762b0fed9e773795876e1c98/RealisticBattleAiModule/AiModule/Behaviors/Custom/RBMBehaviorCavalryCharge.cs#L245-L325)、[再冲条件](https://github.com/Fellow93/RealisticBattleProject/blob/ae47b423295c5e36762b0fed9e773795876e1c98/RealisticBattleAiModule/AiModule/Behaviors/Custom/RBMBehaviorCavalryCharge.cs#L437-L478)和[集合点筛选](https://github.com/Fellow93/RealisticBattleProject/blob/ae47b423295c5e36762b0fed9e773795876e1c98/RealisticBattleAiModule/AiModule/Behaviors/Custom/CavalryReform.cs#L276-L423)。RBM 是模组，临时侧击与常规冲锋分开实现，本项目将两者串入同一版侧击令。

复核仍用上面的 cavalry 战例及 7365–7374。读取 [mounted 逐冲记录](../../tests/field_mounted_observer.gd)，按编号与军令版本区分后续新令和同令再冲。侧后方命中按受击者当时的朝向判定，和编组侧压口径分开。20 次首轮冲程中，19 次打到指定队，15 次至少有一次从侧后方打中，20 次完成重整。全场共 26 次冲程，25 次完成重整，7369 的 #31 第二道令在 28.5 秒到期，仍有一人接敌。7370 的 #31 于 17.25 秒同令再冲，18.25 秒目标后撤，二冲零命中。可运行[自动冲锋回归](../../tests/field_mounted_cycle_tests.gd)和[手动军令回归](../../tests/field_mounted_orders_tests.gd)。

## 复核入口

- [停步对照](../../tests/field_hold_tests.gd) 以相同开局在第 1.5 秒分别停第 0 队和全部 12 支主阵分队，独立读取第 3 秒的实际脚点。另测双方持续守势和切换。录像第一章按 01A、01B 展示两种命令范围。
- [输入检查](../../tests/field_input_tests.gd) 走正式场景的视口事件，核对选队、暂停改令、检查面板、交还及旁队命令。旁队预先赋予一个测试任务。
- [战例](../../tests/field_drills.gd) 与 [断言](../../tests/field_drills_tests.gd) 共用演练时间表，也供后台录像使用。无界面运行参数为 `--headless --path . --script res://tests/field_drills_tests.gd -- --no-mcp --seed=7356`。可换随机种子，加 `--case=5` 单看侧翼。目标消失、溃逃等强制条件独立于正常长阵。
- [归属与交接](../../tests/field_orders_cleanup_tests.gd)、[任务进展](../../tests/field_task_progress_tests.gd)、[局部补位](../../tests/field_seams_tests.gd) 检查边界。另用 [完整会战](../../tests/field_balance_tests.gd) 的 `--cases=base,units,plans,delay,slots,mirror` 隔离兵种、战术、动员和布置变量。

## 自动调兵权限

在 F4 的「调兵权限」页选择一军，按需允许以下三类新军令。关掉权限不撤销在途任务。F2 停止预备队调度仍按原规则处理。军团只选择空闲整队，按原有接防、迂回、突击分支交给分队行为树。任务目的、对象与版本同生效，新命令清空旧目的。目标撤离、条件失效、受阻、撤退和玩家接管仍走原交接流程。

默认允许两翼侧击和突击接应。缺口接防单独试验，默认关闭。预备队补空、据点防守和[攻城 AI 按战况调派预备队](https://www.gamedeveloper.com/design/war-hammer-the-ai-of-total-war-part-5-)有依据，目前没有直接证据表明参考游戏的野战 AI 自动识别两场交锋之间的敌军穿插并专门派队封口。原有的常规增援和已被突破后的拦截仍然独立运行。

玩家在暂停后决定允许哪一军自动调兵、是否需要亲自改令。三项开关集中在 F4 的同一页，军团选择用于确定作用范围。已派队号让玩家知道关闭权限后还有哪一队在执行任务，避免把禁止新调派误解为撤销军令。切换分队只改变观察对象，交还指挥权须显式操作。录制中的观察队号、采样时钟和接敌人数只用于对照，不增加到玩家常驻界面。

| 权限 | 可核实的参考行为 | 本项目的取舍 |
| --- | --- | --- |
| 缺口接防 guard_lane | [拿破仑官方战术提示](https://wiki.totalwar.com/w/Loading_Screen_Advice_%28NTW%29.html)建议用后备兵力补缺。[骑砍 2 据点防守](https://apidoc.bannerlord.com/v/1.3.4/class_tale_worlds_1_1_mount_and_blade_1_1_behavior_defend_key_position.html)让分队挡在威胁和保护对象之间。 | 只在敌军主群朝两处交锋之间的通路前进、无人接管且己方有兵可调时接防。识别方法由项目设计，独立战场之间的距离本身不触发。 |
| 对翼侧击 second_flank | [幕府将军 2 补丁说明](https://www.pcgamer.com/total-war-shogun-2-patch-adds-80-unit-battles-22-new-maps-hundreds-of-fixes/)提到 AI 双翼包抄。 | 一翼出动后再独立检查另一翼的通路、被牵制目标和留守兵力。没有同步抵达或围住的保证。 |
| 突击接应 support_push | [战锤 3 更新记录](https://steamdb.info/patchnotes/15650765/)说明主力接战时援军更早投入。[骑砍 2 正面骑兵突击](https://apidoc.bannerlord.com/v/1.3.4/class_tale_worlds_1_1_mount_and_blade_1_1_tactic_frontal_cavalry_charge.html)明确有后续投入。 | 本项目把分批投入用于步兵。先头队已经接战、有合适的空肩和留守名额以外的预备队时才增援。接应队不能再请求接应。 |

以上只确认战术职责。没有取得两款游戏的底层决策源码。公开材料不足以排除它们有其他协同机制。保留分离的战场、队内补位、突破拦截和既有合编开关。[骑砍 2 的 AI 编队调整](https://apidoc.bannerlord.com/v/1.3.4/class_tale_worlds_1_1_mount_and_blade_1_1_tactic_component.html)不能证明自动吞并交战中的残队。[禁止 AI 拆分的编队标记](https://apidoc.bannerlord.com/v/1.3.4/class_tale_worlds_1_1_mount_and_blade_1_1_formation.html)有成立条件。残阵合编默认关闭，单独授权。没有按固定间距拉齐战场、按敌军周界抽人或为包围预留缺口的要求。

## 同种子对照

在项目根目录用 Godot 4.7.2 控制台运行以下两套入口。current 读取项目配置。off 关闭新增三项及合编，gap、wing、push、merge 各开一项。together 为三项开、合编关，all 为四项全开。各档共用按移动阵线核算留守人数的修正。它们与修改前存档的比较要单列。

```text
godot --headless --path . --script res://tests/field_balance_tests.gd -- --no-mcp --seed=7356 --cases=base,units,plans,delay,slots,mirror --variant=together
godot --headless --path . --script res://tests/field_drills_tests.gd -- --no-mcp --seed=7356 --variant=together
```

[观察记录](../../tests/field_observer.gd)按分队和军令版本去重，每四分之一秒检查一次。两翼同时有令、两翼至少各两人从侧后接触各自的指定目标、完整包围一支队伍是不同的判据，最后一项不由这组计数推断。每秒另记录脚点、归属、部署与血量用于核对录像。[接防测试](../../tests/field_gap_guard_tests.gd)和[调度测试](../../tests/field_coordination_tests.gd)主动构造条件，只能证明触发和拒绝路径。

补充战例单独使用 `--cases=reinforced --seed=7349`，左右各 360 人开战，右军另有 72 人按原时间表增援。比较 current 和 together 只改变缺口接防权限。该组不计入六场无援军统计。

## 受令后的机动

- [罗马 2 第十四次更新](https://wiki.totalwar.com/w/Total_War_ROME_II:_Patch_14)明确记录过侧击分队滑回敌军正面的故障。[骑砍 2 开发更新 12](https://www.taleworlds.com/en/News/536)区分指定敌队、保持编队接敌和个人冲锋。两者给出可以观察和验证的行为。净空、转向距离和空位评分是本项目的实现选择。
- [侧击路线](../../scripts/field_line/flank_march.gd)按本队纵深提前外移，留出内列通过需要的宽度，经过敌军外肩才内切。定位前沿时排除本队自己造成的接触。玩家手动迂回仍沿用原路标。[阵位](../../scripts/field_line/formation_motion.gd)把指定敌队传给已有近战选择逻辑，武器范围、近身自卫和挥击仍有效。
- [接应](../../scripts/field_line/push_support.gd)只有在先锋与可调余兵同时出现时才可能下令。受令后根据先锋正在交战的敌人和友方占位微调同侧落点。看见敌人不等于贴身，不重发军令，不顺延到期时间。[接应测试](../../tests/field_follow_tests.gd)区分临时路标、到达阵段和有效接战。
- 对照时查看 `coordination.wheels` 中每条命令的 `flank`。至少两人同拍从侧后贴到指定敌队且被任务采纳才计入。另列 `physical`（即时接触）、`initial`（仅原目标的即时接触）和 `both_contact`（同拍两翼均有侧后接触）。接应用 `events` 中的 FOLLOW 和 `contact` 核对。无令时不计算成功率。不可从侧击次数推断包围、伤害或胜率。

## 第二梯队的调度职责

本节为正式野战入口的统一分工。军团在一次态势读取下，先扣除玩家、撤离、救援和已落实的突破拦截职责，统一评估其余可调队对轮换、接防、接应、后跟、两翼和普通进攻的用途。按有效需求择优提交，已派队和已占入口立即从后续匹配扣除。优先级只由军团裁决，各任务提供候选与执行方式。GF 分队树继续执行，士兵不改军令。调参只影响相关能力，未被禁用的有效在途令保留原版本。

自动迂回跟踪同翼的受牵制目标。转弯前用外绕路标判断范围，回切后根据本队和目标的当前位置复核。分别观察真实侧接、有效侧压、被其他敌队挡住和原地自卫。交班复核原防段和对手，敌人已走时允许接管阵地。到位、接触、威胁离开、拦截与超时分别记账。

军团只给尚未提交的新任务估值。普通进攻先过整段战术门槛，再按实际落点的局部敌我需求衡量收益。后跟检查先锋身后的通道、已经在场的支援和停滞余时，按接应点的实际路程与拥堵选人。缺口和后跟落点共同占位，避免把两队派到同一处。轮换、紧急接防和撤退掩护保留各自的成立条件。分队树继续执行已获批的命令。

[普通接防](../../scripts/field_line/relief_dispatch.gd)用发令前的同一份在列名单，按实际接触点定位中路和两肩。双方以相同宽度和纵深清点前后排，排除未投入的待命队。已在阵段的人不重复算作在途，过期前赶不到的分队不抵扣缺额。相邻阵段都有守军时合计缺员，完全空出的入口仍可单独求援。只对本轮新批的接防令比较可行路线，交叉数减少且合计预计耗时缩短时才交换入口。旧令、紧急拦截和玩家命令均不参与。见[双向调度测试](../../tests/field_relief_dispatch_tests.gd)。

[普通接防行军](../../scripts/field_line/formation_motion.gd)保留编队阵位，遇到未让开的其他友队时允许局部绕行。主动轮换的进退两侧由原交班计划确定。旧队挡路的空闲后排朝约定出口让行。同一人同时挡住接替队和路过的友队时优先让接替队通过。前排维持接战，原交班条件继续生效。见[双向通行测试](../../tests/field_passage_tests.gd)。

[战锤 3 热修 4.0.5](https://steamdb.info/patchnotes/12422552/)涉及接触多支敌队时的犹豫和丢令。[骑砍 2 战术接口](https://apidoc.bannerlord.com/v/1.4.7/class_tale_worlds_1_1_mount_and_blade_1_1_tactic_component.html)公开按编队、命令与目标评估效用的接口。下述空间判断和时效估算采用本项目的运动与军令条件，商业游戏没有提供这些计算公式。

[军团](../../scripts/field_line/army_director.gd)保有发令权。[预备队](../../scripts/field_line/reserve_pool.gd)统一判断未被占用、可重新投入的真实分队，管理常规留守数与接应余量。先对付已经确认的突破、营救与迫近的空缺；常规接防和跟进先锋比较实际威胁、分队可达性、现有目标与军团偏好，再发令。普通正面突击优先使用已动员的机动队，不能预先用完全部接应兵力。脱战后只回收仍有建制、离开交锋面、没被其他任务占用的整队。玩家接管、失去建制和紧急突破仍走现有流程。

《全面战争》的[野战建议](https://wiki.totalwar.com/w/Loading_Screen_Advice_(NTW).html)明确提到留后队补缺和护翼。[CA 的战术间兵力移交](https://media.gdcvault.com/gdc2016/Presentations/Arsenault_Andre_Have_Fun_Storming.pdf#page=65)与[战锤攻城 AI 分析](https://www.gamedeveloper.com/design/war-hammer-the-ai-of-total-war-part-5-)支持留兵、回收和重新调派。攻城案例不能证明野战的评分公式。《骑砍 2》的[骑兵先冲、后续投入](https://apidoc.bannerlord.com/v/1.3.4/class_tale_worlds_1_1_mount_and_blade_1_1_tactic_frontal_cavalry_charge.html)是特定战术。对重复支援、在途和可达性的判断参考了 [RBM 模组事件指派源码](https://github.com/Fellow93/RealisticBattleProject/blob/ae47b423295c5e36762b0fed9e773795876e1c98/RealisticBattleAiModule/AiModule/Tactics/ReactionMonitor.Assign.cs#L241-L411)。该模组的独立 Reserve Plug 实验有[暂停启用记录](https://steamcommunity.com/sharedfiles/filedetails/changelog/2859251492)，不作为原版行为依据。

本项目以 [盾剑](../../data/guard_command.tres)和[战斧](../../data/axe_command.tres)各自的 keep 为常规留守数，沿用军团减员达到 57% 后解除留守的规则。接应开启且突击可用时，普通进攻再给第二梯队留一支机动队。接防、轮换和营救仍可动用这支队。待命位置跟随本段实际交锋队的后沿，预留换防空间。未动员、仍在执行任务、受玩家控制、正掩护或被掩护、正在撤离的队伍不计可调数。

在[军团调度](../../scripts/field_line/army_allocation.gd)中，每次出兵前统一比较接防、敌队正在穿过的通路、轮换、接应、突破后跟、侧击和普通进攻。分支开关和阈值决定能否提名，战况与偏好决定收益，按预计路程耗时和军令保持时间折算。接应要有正在交战的先锋、可达且无人占用的侧面。正面按中路和两肩检查实际参战者，候选位置数独立于出兵上限。上一拍的截后、后跟和掩护也占用入口。两个缺口连续出现时重新评估近处未接敌的机动队，远处正在执行的任务保留。紧急拦截和安全撤离仍可先行，分队受命后不会因下一拍分数变化被反复抽走。

同一份部署分别检查[双向调度和跨拍占位](../../tests/field_allocation_tests.gd)、[侧击目标和拦截](../../tests/field_flank_contract_tests.gd)以及[交班双方](../../tests/field_handoff_tests.gd)。[接防观测](../../tests/field_reserve_observer.gd)在原队交班前最后一秒取最近一次接触的敌队。接替队在三秒内与其中同一支敌队有两人同时接触才记一次，掩护关系结束即停止计数。两名士兵各打一支敌队不算。侧击的原目标、获准续接的同翼目标、途中遇到的其他对手分开记录。单拍峰值和持续接战分开报告。

[争用测试](../../tests/field_reserves_tests.gd)覆盖双方的兵力底线、抢占、回补和在途槽位。[自然战例](../../tests/field_command_tests.gd)在 7349 检查两军实际执行普通接防和突击，在 7350 的开局另查普通接防或对同一纵队同时落实正面拦截与截后。复盘中分开记录三种事实，即军令抵达、命令有效时在目标区同时有至少两人交战、任务结束原因。紧急岗位和突破纵队的后跟队单独计算。

## 战术接触与编组进攻

1. 每个指挥拍由 [分队主体](../../scripts/field_line/formation_body.gd) 用实际朝向和脚点投影中位数识别主体，远离队列的散兵照常战斗。士气仍按相连人群衡量凝聚力。近身距离、挥击对象、已经打到的对象分别保留。
2. 军团保留任务方向和原始目标，只有原指挥链可改派。[分队接战](../../scripts/field_line/engagement.gd) 按受命目标或受命阵段收集有效接触。玩家指定队不会自动换敌。整队接敌优先延续已接触的有效目标，自由冲锋仍允许单兵脱离阵位。旁敌可以威胁和拦截，但自卫不替指定敌队完成任务。
3. 同一目标下区分接近、局部接触、主体投入、短暂脱离。接触点和朝向取自本拍实际交锋的主体。接战中断时沿用原有脱离宽限，不能把空拍累进持续侧压。换敌、到期和玩家接管分别清理本段记忆，不能借用旧队的支点和计时。
4. [邻队牵制](../../scripts/field_line/engagement_front.gd) 从同一组交手双方确定能否出发、正在牵制的友军及外肩。新目标要有双方主体的不同士兵在场，交接时允许友军换班。同一敌队的短时松动可沿用已有阵位。接应沿先锋受命侧交锋，引导本队优先攻击该处可达的敌队。接应区域、军令时限和碰撞仍然有效。

方法来源为第三方 RBM 的 [主体投影与近战记录](https://github.com/Fellow93/RealisticBattleProject/blob/ae47b423295c5e36762b0fed9e773795876e1c98/RealisticBattleAiModule/AiModule/Orders/ChargeGuard.cs#L636-L679) 及 [R4 牵制确认和保持](https://github.com/Fellow93/RealisticBattleProject/blob/ae47b423295c5e36762b0fed9e773795876e1c98/RealisticBattleAiModule/AiModule/Tactics/ReactionMonitor.Detect.cs#L708-L777)。R4 原用于骑兵。本项目用步兵肩距、阵形跨度和实际交手者适配。[战锤 3 编组进攻接口](https://chadvandy.github.io/tw_modding_resources/WH3/battle/ai_planner.html) 区分行军、整队攻击、快速进攻及沿路反应，未公开各自的接战公式。

复测用 `Godot --headless --path . --script res://tests/field_balance_tests.gd -- --no-mcp --contacts --seed=7356 --cases=base,units,plans,delay,slots,mirror`。补测只用 plans，种子依次为 7357 至 7364。开关仅启用[逐步采样](../../tests/field_contact_audit.gd)，不改变调兵。

- `coordination.wheels[].segments[]` 在每次改派时分段。同一军令转回旧目标也重新计数。每秒四拍，specific 记同时接触该目标的峰值人数，physical 只计从侧后接触，side_seconds 只计连续双人侧触。事件中的 current_target 和 specific 对应当前段，legacy_specific 保留首个目标的旧统计。
- 打开 `--contacts` 后，只在指定敌队处于 LINE 时采集 live_peak、starts 和 impacts。每秒 60 步，依次统计实际近身峰值人数、向指定队起手次数、进入格挡前结算次数。最后一项不能用来推断伤害。formed、press 是指挥拍数。逐段复盘时区分行军途中改派、原队投入后转攻，以及目标撤退后无合适邻队的收令。

## 出兵可达性和临时指挥权

适用场景为野战军团自动出兵及玩家点名攻击、迂回。军团派兵先查本队能否脱离，再沿实际要走的各段检查在列敌军是否封住通路。无路的候选不能占用派遣名额。士兵仍处理近身攻防，分队遭成队阻击时暂按交锋面整队，原令和指定敌队仍在，临时对手无权替原目标结算。军团复核期限、原敌建制、牵制和通路后决定恢复、同翼接续或收令。玩家点名只恢复原目标，换令、撤离和失去建制优先。

验收从同一版令追踪临时接管、解围、原敌离开、继续受阻和新令覆盖。比较无预留缺口的六类战例和八个补测种子，分开报告真实命中、临时接管、恢复和最终结束。沿用原接战和军令预算，不改兵种数值。

依据为 [RBM 的出兵筛选](https://github.com/Fellow93/RealisticBattleProject/blob/ae47b423295c5e36762b0fed9e773795876e1c98/RealisticBattleAiModule/AiModule/Tactics/ReactionMonitor.Assign.cs#L725-L826)、[骑砍 2 的指定攻击](https://www.taleworlds.com/en/News/547)和[全面战争的编组进攻](https://r2enc.totalwar.com/en/manual/single-player/0082_enc_page_battle_play_phase_conflict_groups/)。临时状态、可用宽度和复核规则属于本项目实现。

- [派兵检查](../../scripts/field_line/maneuver_access.gd)沿用整队空闲、士气和留守底线。沿折线逐段检查在列旁敌的主体脚点，在一个肩距内比较横截面，所需净宽按本队实际列距和过半列计算。目的地只扣一次前排至队心的距离加一肩距。允许接敌，不允许穿过整道旁敌阵线。检查的是当前走廊，无法保证未来一直畅通。
- 常规进攻、接防、先锋接应、后跟、轮换接替、迂回、可选缺口接防先验路再比价。紧急救援保持优先。已派的普通接防队若在途中被截，原队继续受令，尚未抵达的入口可由可达队补位。已在受命阵段接战的队伍保留岗位。
- [分队自卫](../../scripts/field_line/local_engagement.gd)让接战者继续挥击，空闲排依靠实际交锋点补位。至少两名独立敌兵参与，忽略脱离主体的散兵。撤离中的敌队只有缠住过半成员才能牵住整队。预定任务未交还，临时状态 LOCAL 不续期、改敌、发新令或抢道。
- [军令复核](../../scripts/field_line/formation_task.gd)区分原目标接战和脱离后恢复行军。前者能就地接战，正面交手不记侧压。后者仍须能从在列旁敌抽身，并包含敌兵已起手、未结算且能触及本人的攻击。自动侧击按实际外移、越肩、回切路点复核，回切时另一端可达才换端点。阵段任务需保留原阵段与接应对象。持续受阻沿用既有交战上限，侧击 5 秒，阵段 2.75 秒。玩家点名没有自动转攻和上述自动收令时限。
- [通路](../../tests/field_maneuver_access_tests.gd)、[调度](../../tests/field_dispatch_access_tests.gd)、[临时迎战](../../tests/field_local_control_tests.gd)各有双向测试。整局以 `field_balance_tests.gd -- --no-mcp --contacts --seed=7356 --cases=base,units,plans,delay,slots,mirror` 观察。补测 7357 至 7364 只跑 plans。侧击看 `coordination.wheels[].segments[].control`，接防和增援看 `coordination.post_control`。恢复要求同一版、同一目标、同一期限，仍有效。命中判定在盾牌减伤前，不能直接换成伤亡数。

## 指挥时序与分队执行的约定

以下规则来自本项目的操作复验。商业游戏的公开资料没有给出这些判定公式。

- **朝向与撤退**　自由冲锋时个人独立选敌。分队随主体的攻击方向转动，方向合力不超过全队人数的一半时保留上一次稳定朝向。撤退点须在当前朝向后方，拒绝错误目标时保留旧令。离群成员仍能报近敌，只有位于分队主体后方且威胁主体成员的敌人才计入侧后压力。[镜像用例](../../tests/field_heading_tests.gd)
- **减员与补位**　保持阵形期间复用阵位，编制变化时按实际脚点和阵位做最小代价匹配。以纵向距离平方加原有的横向移动代价计分。允许多排各前进一步，接敌和挥击优先。解除冲锋后按当前朝向重新列队。验收既核对槽位，也核对士兵到达时的脚点。[补位用例](../../tests/field_slot_refill_tests.gd)
- **军团决策**　F4 四项权重全零时用中性固守权重求分，仍尊重分队树的开关和门槛。军团比较已动员人数，剩余编制另计。已领拦截岗的待命队按实际到场人数计入局部守备。任一方先满足接触门槛即可开放双方机动。敌纵队撤离或跌破成队条件后，不再触发新的紧急拦截，普通补防仍按实际战况评估。原地超时的纵队需要实际向前推进，或退出原通道再进入，才能再次触发。[调度用例](../../tests/field_army_consistency_tests.gd)
- **接触与军令**　每个 0.25 秒指挥步先核对参战状态、敌我归属、实际挥击对象和距离，再判断换防。两人到岗且有人接住本段敌队可以交班。无人交锋时须三人到岗并覆盖中心。全灭、撤离和截止均先于到达、接敌和恢复检查。自动军令在首次达到或越过期限的指挥步结束，旧期限不能撤掉玩家新令。每道令按版本记录结束原因。[交班用例](../../tests/field_handoff_tests.gd) · [时序用例](../../tests/field_order_boundary_tests.gd)

从工程根目录运行 `pwsh -NoProfile -File .\RunTests.ps1 -FieldLine`。另用 `field_balance_tests.gd` 加 `--contacts --seed=7356 --cases=base,units,plans,delay,slots,mirror` 跑六场，再对 7357 至 7364 各跑一次 `plans`。战报同时检查指挥冲突、逾期持令和有令未执行的采样。单兵命中、主体接战和成队侧压分开报告，均不规定目标比例。

## 侧击目标离开后

开战中的追击和全线清场分开处理。[全面战争战锤 3 的 8.1 说明](https://community.creative-assembly.com/total-war/total-war-warhammer/blogs/101-total-war-warhammer-iii-patch-8-1-release-notes)把追击溃兵和附近仍有可战目标、紧急职责区分开。[骑砍 2 的 1.5.7 说明](https://www.taleworlds.com/en/News/611)描述了守方派兵处理孤立骚扰者、对方回到友军附近后停止追击的情形。[骑砍 2 正面骑兵突击战术](https://apidoc.bannerlord.com/v/1.3.4/class_tale_worlds_1_1_mount_and_blade_1_1_tactic_frontal_cavalry_charge.html)有先后投入的分工。这些证据不涵盖步兵侧击全部决策。下面是本工程对这些行为的实现。

- [分队任务](../../scripts/field_line/formation_task.gd)在原目标撤离、散失建制时进 REVIEW。队形暂稳，贴身自卫继续。指挥权、最初目标、军令版本和到期时间沿用原令，持续侧压从头计时。玩家指令和就近突破警报仍优先。
- [侧击机动](../../scripts/field_line/flank_march.gd)在同翼找正被其他友队牵制的邻敌。接战前看原目标的位置，接战后从实际交锋点量到邻敌外肩。须在剩余时间内可达。只有原目标已失效才走这条改派分支。原敌仍缠住至少两人、其他在列敌队牵制主群或找不到可达邻队时交回军团。原目标仍有效时，途中拦截只触发临时自卫。已经接战的分队也按军团复核时刻更新最后一次友军牵制或有效侧接的时间。改由邻敌阻击时，沿用这次观测判断 1.5 秒宽限，不追溯到出发时，也不以普通正面交锋自动续期。复验见[换班时序](../../tests/field_flank_contact_tests.gd)。正在撤回友军附近的敌队不进入常规[追击](../../scripts/field_line/pursuit.gd)候选。
- [穿插纵队](../../scripts/field_line/thrust.gd)分开检查两肩能否支撑前压以及入口是否有人守。正在离开且未交手的队伍不能支撑前压。已有后队在途时先锋只推进到原限深，等后队靠拢。超出限深、退回又前压均不能刷新原有的无进展期限。后队接手的是缺口，普通 FOLLOW 则增援正在交战的先锋，两者分开统计。

[接续测试](../../tests/field_continuation_tests.gd)和[后跟测试](../../tests/field_thrust_link_tests.gd)覆盖两军。复盘先读 wheels 的 marks，再对照同版任务的接触对象与时间。途中换目标、交手后改派和改派后持续侧压分开评估。仅有军令记录不能证明接敌。reserves.rear_guard 的 closest 是后队队心到移动接应点的最小距离，以兵位计。peak 为全队接敌人数，不能从抵达推断发生战斗。

## 接战后转攻相邻阵段

[战锤 3 热修 4.0.6](https://steamdb.info/patchnotes/12581239/)区分少数人遇险和主力遇险，[罗马 2 补丁 7](https://wiki.totalwar.com/w/Total_War_ROME_II:_Patch_7)强调脱离近战时继续前往指定位置。[骑砍 2 更新说明](https://www.taleworlds.com/en/News/547)说明指定敌队要考虑能否够到，[早期测试服记录](https://www.reddit.com/r/mountandblade/comments/dti5bd/)描述了先处理阻路者再继续移动。公开资料没有给出统一的自动换敌算法。这里保留本工程的选敌及权限，按以下规则执行已批准的军令。

- 改派之前，两个仍在交手、没有退让的旧敌接触仍可阻止改派。接令后，士兵记住同一道令内已撤的各支队伍，不再对正在让开的旧敌主动起手。已经挥出的攻击要结算，阻路者和反击者照常处理。旧队断后牵住少数人时主群可以继续，多数人陷入危险才整体停下自卫。新拦截队和重整后的旧敌仍按正常拦截规则判断。
- 改向时从正面友军和敌兵的实际交锋方向找外侧位置。邻阵换人时每次沿已有步长跟进。发令、贴身、双人接敌和持续侧压分别记录。军令历史里的下一支敌队不等于已经接上。
- 突击接应沿受命侧转向先锋正在交战的前沿。该侧暂时失去接触时，移动路标逐步收回。敌队明确撤走就取消前移。对侧仍在打不能把后队拉过先锋。接应区、到期时间和交战判据保持不变。录像显示的是当下身体接触，正式结算另查军令采样时两人是否同时在队心及受命点范围内。

[脱离和改向](../../tests/field_disengage_tests.gd)与[接应侧切换](../../tests/field_follow_link_tests.gd)按左右双方、上下两翼重复验证。复盘要分别比较尚未接敌时换目标和已经进入 PRESS 后换目标。按种子成对比较整场结果时，另列原有机会是否仍然出现。

## 通道与接替

军团继续发整队命令。行为树选定具体任务后，[局部让位](../../scripts/field_line/formation_passage.gd)按掩护和接防、突击和接应、侧翼机动的顺序检查行进方向上真实存在的邻兵。让位者保留自己的军令和阵位，只调整横向期望速度。玩家控制、前排交手、挥击、自卫和其他优先任务不让位。碰撞照常，路被堵住时没有通行保证。两军可分别关闭 ArmyPlan.yield_files。

[主动轮换](../../scripts/field_line/rotation.gd)选择接入的一侧并保持。以守队实际接战者的局部中心为交接点，接替兵至少三人抵近，或两人抵近且至少一人接战，才令原队从另一边后撤。原队先溃退时转入已有的掩护流程。交接后保持交锋位置，避免接替队跟随撤兵倒退。侧翼入弯从队首留空间，外移时本队靠近目标侧面的两人已经接战就可转入压迫。目标退出后由军团判断相邻目标，不追溃兵。

[全面战争玩家穿行对照](https://www.reddit.com/r/totalwar/comments/jhsw8r/ca_can_we_please_get_some_detail_back_from/)的 00:14 展示战锤 2 的拥挤穿行，01:37 与 01:48 为中世纪 2 模组的让列和恢复。[骑砍 2 玩家记录](https://www.gamersky.com/handbook/202004/1284393.shtml)展示前后分队部署和出击回收，[LineFormation](https://apidoc.bannerlord.com/v/1.4.7/class_tale_worlds_1_1_mount_and_blade_1_1_line_formation.html)仅说明阵内补空。[RTS 群体移动文章](https://www.gamedeveloper.com/programming/group-pathfinding-movement-in-rts-style-games)讨论空闲单位让路再归位。跨队交班条件、通行范围和优先级均为本项目设计。

在 field_balance_tests.gd 中分别用 --variant=current 和 --variant=no_yield 做相同种子对照。后者只禁用友军横移。reserves.exchanges 记录派出、主动交接以及同一掩护任务下三秒内的全队接敌人数峰值，不能证明阵地守住或接手同一敌队。yield_samples 是每四分之一秒统计的让位人数之和，不等于独立士兵或成功穿行次数。wheels 中 physical 和 flank 分别记录观测到的指定侧面同时接触人数峰值和军令有效期内记录的峰值。

侧击复盘还需查 terminal_flank。交战面形成和军令结束可能在同一拍发生，flank 此时只记录到上一次在令采样。terminal_flank 读同版军令关闭后的记录，-1 表示未取得同版结束读数。旧战例只按原字段横向比较。

## 实机回放

Programme.CONTACT 依次记录种子 7356 的行军接近、转攻受阻、外侧接触、拦截、先锋接应和转攻邻队。青黄下划线跟踪受令队和当时的敌队，第五段改为青色先锋、黄色后队。下方接敌人数取当前物理步、包含所有对手，右上主体人数取最近一次指挥拍、限定本次任务相关的交手者。两处的采样时刻与范围不同。按完整测试的逐秒摘要复核录像，不能用选段替代整局统计。

Programme.DISENGAGE 使用种子 7356 的六类完整长阵，依次跟随 29 与 26 队、15 与 33 队、24 队和指定邻敌、23 与 39 队、31 队和指定邻敌、39 队和指定邻敌。青色为先头或侧击分队，黄色为后队或当前目标。右上角区分指定敌队和旧敌，接应片段按两队共同接触的敌军分队计人数。全程沿用前述正式军令与接敌判据。

Programme.CONTINUATION 使用 7356、current、无增援和完整长阵。青色跟踪侧击队或先锋，黄色跟踪该令最新目标或后队。右上角在军令结束后保留目标历史。四项互换一章在局内第 35 秒改看 30 队和 31 队。字幕和镜头只读战斗状态，沿用下面的逐秒复核方法。

Programme.DISPATCH 复放本次军团调度对照。依次为常规长阵、交换兵种、交换战术、交换动员、交换待命部署和四项互换。每场均使用 7356、current、无额外侧翼援军。第一场从全阵拉近，最后一场保留一次接应对象撤离的失败记录。完整战例按 `tests/field_balance_tests.gd` 的 `--seed=7356 --cases=base,units,plans,delay,slots,mirror` 运行。对照六段 `report.json` 里的 `runs[].trace` 和各场 `coordination.trace` 相同秒数的摘要，允许录屏在正片结束前停下。

Programme.PASSAGE 以 7356、current、无侧翼增援录制六段。青、黄标记两支追踪分队，白点提示为青队临时让位的友军。录制专用叠层不参与战斗和正式玩家界面。

Programme.RESERVES 以 7356、current、无侧翼增援逐场从零演算，右上角记录当前可调的待命队，左下角显示两支追踪分队全队的实时接敌数。录像每秒保存所有士兵的位置、生命、所属分队、部署状态的联合摘要，逐秒与同配置完整战例核对。录像只截取观察时段，不能据此判断整场胜负。

Programme.MANOEUVRES 用 together 复放原六段的时窗、镜头与分队。Programme.SUPPORT 单独使用 7356 的 base / push，从先锋与对手两个角度复查同一接应窗口。章节标注只对应这次的确定性回放。战术变更后先用观察记录重新核对时间与队号。

后台录制仍使用 game_player_background 的 forest / line 入口。[录制入口](../../tests/field_drill_record.gd)中 RECORD 默认为 Programme.ORDERS，保留手动军令演练。Programme.TACTICS 录制[同种子自动战术对照](../../tests/field_tactics_record.gd)，每组依次输出 off 与 together 两段。Programme.REINFORCED 在入口校验后由战例重置为种子 7349，录制同样有侧翼援军的 current 与 together。按 report.json 中的战例种子及 runs 复核，start 为原始序列首帧编号。录完恢复默认值。

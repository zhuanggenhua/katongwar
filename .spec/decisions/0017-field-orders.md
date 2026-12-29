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

[战锤 3 热修 4.0.5](https://steamdb.info/patchnotes/12422552/)涉及接触多支敌队时的犹豫和丢令。[骑砍 2 战术接口](https://apidoc.bannerlord.com/v/1.4.7/class_tale_worlds_1_1_mount_and_blade_1_1_tactic_component.html)公开按编队、命令与目标评估效用的接口。下述空间判断和时效估算采用本项目的运动与军令条件，商业游戏没有提供这些计算公式。

[军团](../../scripts/field_line/army_director.gd)保有发令权。[预备队](../../scripts/field_line/reserve_pool.gd)统一判断未被占用、可重新投入的真实分队，管理常规留守数与接应余量。先对付已经确认的突破、营救与迫近的空缺；常规接防和跟进先锋比较实际威胁、分队可达性、现有目标与军团偏好，再发令。普通正面突击优先使用已动员的机动队，不能预先用完全部接应兵力。脱战后只回收仍有建制、离开交锋面、没被其他任务占用的整队。玩家接管、失去建制和紧急突破仍走现有流程。

《全面战争》的[野战建议](https://wiki.totalwar.com/w/Loading_Screen_Advice_(NTW).html)明确提到留后队补缺和护翼。[CA 的战术间兵力移交](https://media.gdcvault.com/gdc2016/Presentations/Arsenault_Andre_Have_Fun_Storming.pdf#page=65)与[战锤攻城 AI 分析](https://www.gamedeveloper.com/design/war-hammer-the-ai-of-total-war-part-5-)支持留兵、回收和重新调派。攻城案例不能证明野战的评分公式。《骑砍 2》的[骑兵先冲、后续投入](https://apidoc.bannerlord.com/v/1.3.4/class_tale_worlds_1_1_mount_and_blade_1_1_tactic_frontal_cavalry_charge.html)是特定战术。对重复支援、在途和可达性的判断参考了 [RBM 模组事件指派源码](https://github.com/Fellow93/RealisticBattleProject/blob/ae47b423295c5e36762b0fed9e773795876e1c98/RealisticBattleAiModule/AiModule/Tactics/ReactionMonitor.Assign.cs#L241-L411)。该模组的独立 Reserve Plug 实验有[暂停启用记录](https://steamcommunity.com/sharedfiles/filedetails/changelog/2859251492)，不作为原版行为依据。

本项目以 [盾剑](../../data/guard_command.tres)和[战斧](../../data/axe_command.tres)各自的 keep 为常规留守数，沿用军团减员达到 57% 后解除留守的规则。接应开启且突击可用时，普通进攻再给第二梯队留一支机动队。接防、轮换和营救仍可动用这支队。待命位置跟随本段实际交锋队的后沿，预留换防空间。未动员、仍在执行任务、受玩家控制、正掩护或被掩护、正在撤离的队伍不计可调数。

在[军团调度](../../scripts/field_line/army_allocation.gd)中，每次出兵前统一比较接防、敌队正在穿过的通路、轮换、接应、突破后跟、侧击和普通进攻。分支开关和阈值决定能否提名，战况与偏好决定收益，按预计路程耗时和军令保持时间折算。接应要有正在交战的先锋、可达且无人占用的侧面。正面按中路和两肩检查实际参战者，候选位置数独立于出兵上限。上一拍的截后、后跟和掩护也占用入口。两个缺口连续出现时重新评估近处未接敌的机动队，远处正在执行的任务保留。紧急拦截和安全撤离仍可先行，分队受命后不会因下一拍分数变化被反复抽走。

同一份部署分别检查[双向调度和跨拍占位](../../tests/field_allocation_tests.gd)、[侧击目标和拦截](../../tests/field_flank_contract_tests.gd)以及[交班双方](../../tests/field_handoff_tests.gd)。[接防观测](../../tests/field_reserve_observer.gd)在原队交班前最后一秒取最近一次接触的敌队。接替队在三秒内与其中同一支敌队有两人同时接触才记一次，掩护关系结束即停止计数。两名士兵各打一支敌队不算。侧击的原目标、获准续接的同翼目标、途中遇到的其他对手分开记录。单拍峰值和持续接战分开报告。

[争用测试](../../tests/field_reserves_tests.gd)覆盖双方的兵力底线、抢占、回补和在途槽位。[自然战例](../../tests/field_command_tests.gd)在 7349 检查两军实际执行普通接防和突击，在 7350 的开局另查普通接防或对同一纵队同时落实正面拦截与截后。复盘中分开记录三种事实，即军令抵达、命令有效时在目标区同时有至少两人交战、任务结束原因。紧急岗位和突破纵队的后跟队单独计算。

## 通道与接替

军团继续发整队命令。行为树选定具体任务后，[局部让位](../../scripts/field_line/formation_passage.gd)按掩护和接防、突击和接应、侧翼机动的顺序检查行进方向上真实存在的邻兵。让位者保留自己的军令和阵位，只调整横向期望速度。玩家控制、前排交手、挥击、自卫和其他优先任务不让位。碰撞照常，路被堵住时没有通行保证。两军可分别关闭 ArmyPlan.yield_files。

[主动轮换](../../scripts/field_line/rotation.gd)选择接入的一侧并保持。以守队实际接战者的局部中心为交接点，接替兵至少三人抵近，或两人抵近且至少一人接战，才令原队从另一边后撤。原队先溃退时转入已有的掩护流程。交接后保持交锋位置，避免接替队跟随撤兵倒退。侧翼入弯从队首留空间，外移时本队靠近目标侧面的两人已经接战就可转入压迫。目标退出后由军团判断相邻目标，不追溃兵。

[全面战争玩家穿行对照](https://www.reddit.com/r/totalwar/comments/jhsw8r/ca_can_we_please_get_some_detail_back_from/)的 00:14 展示战锤 2 的拥挤穿行，01:37 与 01:48 为中世纪 2 模组的让列和恢复。[骑砍 2 玩家记录](https://www.gamersky.com/handbook/202004/1284393.shtml)展示前后分队部署和出击回收，[LineFormation](https://apidoc.bannerlord.com/v/1.4.7/class_tale_worlds_1_1_mount_and_blade_1_1_line_formation.html)仅说明阵内补空。[RTS 群体移动文章](https://www.gamedeveloper.com/programming/group-pathfinding-movement-in-rts-style-games)讨论空闲单位让路再归位。跨队交班条件、通行范围和优先级均为本项目设计。

在 field_balance_tests.gd 中分别用 --variant=current 和 --variant=no_yield 做相同种子对照。后者只禁用友军横移。reserves.exchanges 记录派出、主动交接以及同一掩护任务下三秒内的全队接敌人数峰值，不能证明阵地守住或接手同一敌队。yield_samples 是每四分之一秒统计的让位人数之和，不等于独立士兵或成功穿行次数。wheels 中 physical 和 flank 分别记录观测到的指定侧面同时接触人数峰值和军令有效期内记录的峰值。

侧击复盘还需查 terminal_flank。交战面形成和军令结束可能在同一拍发生，flank 此时只记录到上一次在令采样。terminal_flank 读同版军令关闭后的记录，-1 表示未取得同版结束读数。旧战例只按原字段横向比较。

## 实机回放

Programme.DISPATCH 复放本次军团调度对照。依次为常规长阵、交换兵种、交换战术、交换动员、交换待命部署和四项互换。每场均使用 7356、current、无额外侧翼援军。第一场从全阵拉近，最后一场保留一次接应对象撤离的失败记录。完整战例按 `tests/field_balance_tests.gd` 的 `--seed=7356 --cases=base,units,plans,delay,slots,mirror` 运行。对照六段 `report.json` 里的 `runs[].trace` 和各场 `coordination.trace` 相同秒数的摘要，允许录屏在正片结束前停下。

Programme.PASSAGE 以 7356、current、无侧翼增援录制六段。青、黄标记两支追踪分队，白点提示为青队临时让位的友军。录制专用叠层不参与战斗和正式玩家界面。

Programme.RESERVES 以 7356、current、无侧翼增援逐场从零演算，右上角记录当前可调的待命队，左下角显示两支追踪分队全队的实时接敌数。录像每秒保存所有士兵的位置、生命、所属分队、部署状态的联合摘要，逐秒与同配置完整战例核对。录像只截取观察时段，不能据此判断整场胜负。

Programme.MANOEUVRES 用 together 复放原六段的时窗、镜头与分队。Programme.SUPPORT 单独使用 7356 的 base / push，从先锋与对手两个角度复查同一接应窗口。章节标注只对应这次的确定性回放。战术变更后先用观察记录重新核对时间与队号。

后台录制仍使用 game_player_background 的 forest / line 入口。[录制入口](../../tests/field_drill_record.gd)中 RECORD 默认为 Programme.ORDERS，保留手动军令演练。Programme.TACTICS 录制[同种子自动战术对照](../../tests/field_tactics_record.gd)，每组依次输出 off 与 together 两段。Programme.REINFORCED 在入口校验后由战例重置为种子 7349，录制同样有侧翼援军的 current 与 together。按 report.json 中的战例种子及 runs 复核，start 为原始序列首帧编号。录完恢复默认值。

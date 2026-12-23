---
name: march-lines
description: 东门会战的阵线、受压和退守规则，全面战争各代机制证据及差距。
metadata:
  type: doc
  status: 实施中
---

# 东门会战与全面战争的机制对照

2026-12-16。范围为 [东门 3D 会战](../../../../scripts/march_battle.gd)，原 2D 主入口不变。上游证据分为官方资料、模组数据结构、玩家实验与本文建议。系列不同版本和模式的规则不可互相代用。

## 先区分三种突破

| 现象 | 依据 | 本项目取舍 |
|---|---|---|
| 完整阵线被高冲击实体挤开 | [战锤3 8.0 官方补丁](https://community.creative-assembly.com/total-war/total-war-warhammer/blogs/98)讨论骑兵来向对步兵迎击的影响。[6.0 官方补丁](https://community.creative-assembly.com/total-war/total-war-warhammer/blogs/53-total-war-warhammer-iii-update-6-0-0)分开调整大型怪物的范围攻击与战车碰撞攻击 | 怪步是典型候选，骑兵、战车、单体怪物也值得分别测。施加碰撞伤害、造成击退、持续穿过多排是三个判定。没有证据支持怪步专属或所有大单位必穿。当前三个普通步兵兵种均无穿阵特权 |
| 前排减员，双方争夺空位 | [罗马2补丁 3](https://wiki.totalwar.com/w/Total_War_ROME_II%3A_Patch_3)将纵深计入迎击质量。[战锤玩家对接触面的讨论](https://www.reddit.com/r/totalwar/comments/yuatsx)仅作假设来源 | 后排可以不出手。前排出现空位时同列后备接替目标槽，移动仍须走实际地面。敌方可以沿暴露面接近，尚无专门识别缺口并分配突击队的决策 |
| 士气跌破临界，部队离开战斗 | [罗马2官方手册](https://r2enc.totalwar.com/en/manual/single-player/0087_enc_page_battle_play_phase_conflict_morale/)列出伤亡、疲劳、数量劣势等因素 | 沿用原有破盾、侧击和伤亡的全队士气扣减。分队动摇只降低局部抗挤压能力，不重复扣整队士气。当前未接疲劳、邻队溃散传播或重整 |

## 模组数据能回答什么

核读社区维护的 [RPFM WH3 schema 固定版本](https://raw.githubusercontent.com/Frodo45127/rpfm-schemas/342e5aba0b09c0175b0c7c54ae302df97d7a86bf/schema_wh3.ron)。在文件中搜索下列表名。表结构说明可配置维度，无法从中推导引擎完整公式、执行次序或特定补丁的原版兵种数值。

| 表与版本 | 值得区分的字段 | 设计意义 |
|---|---|---|
| battle_entities v39，约 51414 行 | mass、radius、shape、charge_speed、combat_reaction_radius | 质量、占地、冲锋运动与感知距离分开。2D 角色投影宽度不参与地面物理 |
| 同表，约 52184 行 | dealt_collision_knocked_flying_threshold_multiplier、dealt_collision_knocked_down_threshold_multiplier、dealt_collision_knocked_back_threshold_multiplier | 三类碰撞反应有各自阈值倍率，不能用同一个伤害值代替 |
| land_units v54，约 169192 行 | man_entity、mount、class、charge_bonus、morale、rank_depth、spacing、can_brace | 编制、坐骑、士气和迎击资格与实体物理分开。兵种分类不足以判断能否穿阵 |
| unit_spacings v7，约 246997 行 | close_formation_spacing_horizontal、close_formation_spacing_vertical、close_formation_spacing_variation | 比较同人数不同阵深和展开宽度。东门部署、补位和城门试走共用兵种间距 |
| melee_weapons v25，约 179900 行 | contact_phase、collision_attack_max_targets、collision_attack_max_targets_cooldown | 命中附效、伤害目标数和名额恢复规则不能证明寻路允许穿过阵线 |
| _kv_morale | key、value | 还需要游戏实际数据才能确认键值。不要从 schema 猜士气系数 |

[ExOne Ethereal Phasing](https://steamcommunity.com/sharedfiles/filedetails/?id=3777915534) 作者报告保持质量、速度及间距，单独缩小幽灵实体半径就能改善穿行，同时可能改变接敌和投射物命中。此处核对了作者说明，未解包实测。这个反例提醒我们先测接触和遮挡，再改碰撞半径。东门沿用现有角色的视觉尺寸。

## 东门编队的参数归属

[兵种资源](../../../../scripts/troop_stats.gd)定义横向中心距、纵向中心距和实体半径，均使用战斗模拟单位。换算沿用 MarchBattle.PX。队形几何只从兵种和队伍行列计算。地面碰撞只看两兵半径之和，攻击距离单独取 reach。城门巡逻和 F1–F3 战斗使用同一套站位几何。旧 2D 玩法的 FormationPlanner 保持独立。

[战锤 3 的间距表说明](https://tw-modding-cn.com/warhammer3/rpfm-表单详解/陆战单位详解/)用于区分兵种、行列、实体占地。震旦普通步兵横距小于排距，长枪的两轴相等。东门按自身角色轮廓和战斗接触测试定值。实机证据须分别覆盖整队、接敌和过闸。

## 可追溯的演讲

- [GDC 2016 原讲稿](https://media.gdcvault.com/gdc2016/Presentations/Arsenault_Andre_Have_Fun_Storming.pdf)，Creative Assembly 战斗 AI 主程 Andre Arsenault，*Have Fun Storming the Castle! Siege Battle AI in Total War: Warhammer*。第 14–23、42–44、58 页用于理解决策与执行的分层、分队和特殊单位职责。下方东门的三个观察区与计时阈值由本项目设计，讲稿未给出这些规则。
- [GDC 2008 官方目录](https://gdcvault.com/play/436/Teaching-Players-Tutorial-and-Opening)，Relic 的 Neil Jones-Rodway 与 Aldric Sun，*Teaching Players: Tutorial and Opening Mission Design for COMPANY OF HEROES*。仅用于[关卡布局](game-design.md)，原记录指向[讲稿第 29 页](https://media.gdcvault.com/gdc08/slides/S6529i1.pdf#page=29)。本次重查已核实目录，原 PDF 返回 403，未重新核图。

这里只登记可从项目材料追溯的来源。文章、开发日志、手册和模组测试分别见相应条目。

## 分系列判断差距

| 来源 | 可核实机制 | 东门现状与选择 |
|---|---|---|
| [CA 战斗 AI 主程 GDC 演讲](https://media.gdcvault.com/gdc2016/Presentations/Arsenault_Andre_Have_Fun_Storming.pdf#page=15)，14–23、42–44、58 页 | 区分玩家级决策和实际战斗执行。攻城示例用目标、分队和战术组织部队，新增奇幻单位用用途标记 | 东门可执行命令，有邻域、占位与碰撞。F3 已有预备队调度，缺少多目标兵力预算。攻城案例不能证明野战士兵有自动协攻算法 |
| [罗马2 MARS 首轮测试](https://community.creative-assembly.com/total-war/total-war/blogs/108-total-war-rome-ii-the-pantheon-updates-mars-first-beta)与[补丁记录](https://community.creative-assembly.com/total-war/total-war/forums/118-mars-first-beta/threads/15583-mars-first-beta-patch-notes) | 测试侧击、疲劳、士气与部队运动调整。仅代表该测试分支 | 缺少疲劳与包围态势评价。先评估侧翼暴露与支援时间，避免只累计击杀数 |
| [法老开发日志字幕](https://commons.wikimedia.org/wiki/TimedText%3ATotal_War-_PHARAOH_-_Dev_Diary_-3.webm.en.srt)和[实机采访](https://www.gamespot.com/articles/total-war-pharaoh-hands-on-preview-war-like-an-egyptian/1100-6514706/) | 有推进、守住和正面退让姿态 | 东门已加入 V 短距离退守。Z 仍为原有进攻追敌，尚无独立的限速整线推进命令 |
| [三国两模式对比](https://www.pcgamer.com/total-war-three-kingdoms-romance-and-records-mode-differences/) | 演义单体将领与史实亲卫队改变战斗对象 | 同一指挥层可以用不同角色能力。将领单体不应照搬普通步兵的补列、伤亡比例与群体士气 |
| [战锤2 战术教学](https://academy.totalwar.com/category/armies/)和[兵种分工](https://academy.totalwar.com/battle-unit-types-strengths-and-weaknesses/) | 侧翼冲击、预备队、兵种克制，另有飞行与施法单位 | 先定义守线、牵制、侧击、预备等用途。将来再按游戏真实需要加入落点、冲击、脱离与技能风险 |
| [战锤3 5.1 支配模式 AI](https://community.creative-assembly.com/total-war/total-war-warhammer/blogs/23-total-war-warhammer-iii-patch-5-1-0) | 占点与攻击主力之间的优先级，按条件投入与撤回增援 | F3 已由固定时间切换成主线接敌确认。敌军主力牵制盾卫，另有四人预备队观察侧翼、判断投入或脱离时机 |

## 当前指令与调参

从 Run3DPrototype.cmd 进入 F3。Tab 切盾卫或长枪。Z 进攻，X 坚守，V 保持正面后移约两米再转坚守，C 脱离回撤。V 可以在近距离继续还击，已溃散部队不接受退守。F3 主力首次交锋后仍保持接触满 22 个模拟步，预备队才自动出击。手动指挥预备队优先。

[TroopStats](../../../../scripts/troop_stats.gd) 的东门参数使用本项目尺度。三种人类步兵相对质量均为 1。坚守、有后排承托且正面受击时才使用额外的支撑系数。近邻阵亡引起局部动摇，侧击或破盾影响当事人。动摇降低推进贡献并增加受挤退的份额，随时间恢复。该局部量独立于全队士气。整队溃逃仍走原有阈值。

| 兵种资源 | 支撑系数 | 每秒局部恢复 |
|---|---:|---:|
| [盾卫](../../../../data/shield_guard.tres) | 1.6 | 0.35 |
| [长枪](../../../../data/spears.tres) | 1.9 | 0.25 |
| [突击队](../../../../data/raiders.tres) | 1.1 | 0.20 |

长枪 F3 初始仅单排，默认没有后排加成。配置值为设计初值，未做多地图平衡。正面承托减震与既有盾卫左右相邻减伤分开计算。

## 共享单兵战斗状态

- 依据[代码设计规范](../../standards/code-design.md)和[运行时分层](../../standards/godot-architecture-and-language.md)，每个士兵各持有一份[单兵战斗状态](../../../../scripts/soldier_combat.gd)。它不保留场景引用，持有生命、护盾、动作时间、冷却与单次接触窗口。生死由生命推导。战前零生命的成员保留原名单位置，隐藏且不参战，不再额外扣士气。
- [士兵节点](../../../../scripts/legion_soldier.gd)负责绑定军团、目标、姿势与动画事件。交战使用 step_battle，规则先推进冷却与受击计时，原生动作报告当步的接触事件，再关闭到期的攻击窗口。纯预览和战后表现使用 step_visual，不得推进战斗计时或产生新命中。动画时长取自实际播放资源，英雄横扫仍依赖原生接触信号。
- 普通攻击与场景目标攻击共用同一冷却计算。已由场景目标规则单独结算的动作不再创建第二个命中。接触事件只报告一次，距离、伤害与士气仍由规则判断。阵型、空间位置和场景引用没有纳入跨场景存档。
- 更换动画或接入新目标时，回归[纯状态与正式名单](../../../../tests/battle_tests.gd)、[原生接触和只读刷新](../../../../tests/native_animation_tests.gd)、[东门对照](../../../../tests/march_battle_tests.gd)。攻城另验 [siege_v1_tests](../../../../tests/siege_v1_tests.gd)。

## 东门编制与指令

- [编制](../../../../scripts/march_deployment.gd)定义 F1–F3 预设。自定义编制可传给 [deploy](../../../../scripts/march_battle.gd)，每组指定职责、阵营、兵种资源、出生点、朝向、列数、人数及初始进攻或坚守。必须各有一支守方主力和敌方主力。守方援军与敌方预备队各最多一支，现有预备队 AI 需要守方援军作为观察对象。附加军团用 OTHER。提交的编制在生成前统一校验。
- 运行时编号由部署顺序分配，只用于本局索引。选队按可控军团列表循环，主力、援军、预备队按职责查找。共享士兵以编号错开初始动作节奏，重排后不保证逐帧复现，不能用编号作为跨战斗成员标识。
- [会话](../../../../scripts/march_session.gd)向战斗提交玩家意图。暂停期间的命令排队到下一模拟步。指挥 AI 在同一模拟步观察后下令。两路都走战斗的 _execute 和[军团执行](../../../../scripts/march_wing.gd)的 issue。已溃逃、已撤出或人数为零的军团不接收新命令。
- 东门以军团 order 决定指令，order_text、running、settled 是投给共享角色和界面的兼容字段。移动到位自动坚守。没有正在执行的攻击时，移动不会截短剩余冷却。移动转进攻保留惯性，退守允许继续交战。旧 2D 主场景保留原有命令流程。
- [回归](../../../../tests/march_battle_tests.gd)以重排编制对照玩家和敌军的移动命令，覆盖冷却、到位、显式坚守、溃逃覆盖与非法配置。F3 新旧编队的对照记录分别保留下文。

## F3 敌军指挥

[指挥逻辑](../../../../scripts/march_commander.gd)每 12 步观察一次。默认守方主力为盾卫、援军为长枪。突击队主力 14 人、预备队 4 人。主力优先牵制盾卫。军团的目标只影响行军方向，单兵仍可就近应战。F1、F2 和原 2D 入口不调用此决策。

- 预备队起初留守。长枪队心从出发点向主力靠近超过 0.3 个身位、且距离在 8 个身位以内时，优先拦截。没有读取玩家的命令队列。
- 主力人数落后于盾卫或士气低于 55 时，可派预备队支援正面。这是全队支援条件。
- 局部支援另按主力朝向划分左中右三区。以实际接敌者平均纵深为前沿，只统计附近仍存活的主阵与盾卫。某区守方至少有两人且多出至少两人，连续三次观察同一区域才派预备队靠近。侧翼拦截优先，已转入绕侧接战的分队不因局部短缺折返。缺口消失后解除定点支援，已贴身交战者优先完成当前接战。
- 左右镜像回归在同一 F3 场景中人为让突击队一端三列落后。第 36 步实际发出局部支援，检查第 90 步队心向对应一侧移动超过一米。绕侧后若改为正面支援，也可能再次响应局部缺口。
- 主力接敌持续 132 步且没有上述需求时，选择远离长枪的一端。用盾卫实际外沿和场地边界选取绕行点。队心到点一身位内后接战，受阻五秒则就近接战。移动期间仍可能被阻挡。
- 已投入的预备队减员至少一半且士气低于 45，退到主力后方。主力或盾卫出局时改为直接接战，溃逃仍由原有逻辑接管。没有增加士气回复或复活。
- [回归脚本](../../../../tests/march_battle_tests.gd)检查等待、拦截、绕行位移、支援、撤回、主力溃散后的接管、玩家指令、队列补位、退守及重开。补位的三排测试改用 F1，F3 主阵现在只有两排。

## C 密阵与 F3 对照

盾卫、长枪、突击队、弓手共用[步兵默认占地](../../../../scripts/troop_stats.gd)，横距与排距 31.5 个模拟单位，身体半径 15.75，中心距约 1.47 米。待命、行军、接战和补位沿用同一套阵距，不因屏幕遮挡切换阵型。允许角色轮廓遮挡。贴身时按脚点推挤，攻击距离仍由武器决定。近战只认领容得下身体的攻击位，邻位夹角按攻击半径和身体直径计算。推进中接敌后，前两排主动找攻击位，后排沿本列补缺。敌人进入攻击范围时，任何一排都能还击。侧翼预备队仍可接受绕侧命令。

东门巡逻 8 列 6 排，横向占宽约 11.72 米。14.5 米门洞左右各余约 1.39 米。向内折返时最后一排必须越过门闸保护区，路边喷泉退到通道外。巡逻仍走固定路线。F2 用 8 × 2 实际移动单独验证与过门前两排站位一致。两者尚未合成攻城寻路。

[战斗回归](../../../../tests/march_battle_tests.gd)在原有 F1–F3 首帧全员检查外，另用两队各 8 × 6 从静止开始对冲，采样第 1、45、90、180、360 步，检查最近友军距离的中位数、阵线主体宽度、防穿透及有效命中。宽度按队伍侧轴投影，剔除两端各约一成的绕位者后计入身体直径，允许主体比初始阵宽多一列。第 360 步盾卫和突击队的主体分别宽 11.72、11.66 米。该大编制由测试传入，不改变 F3 人数。屏幕头身重叠率仅作诊断。

Godot 4.7.2 每秒 60 步。默认 F3 保留 17 对 18，盾卫 6 × 2，突击队 7 × 2，长枪 5 × 1，敌预备队 2 × 2。第 175 步首次命中。出援组第 228 步拦截，第 412 步首次发生涉及长枪的命中。坚守组第 240 步绕侧，第 408 步转入接战，第 1525 步首次发生涉及长枪的命中。前十秒默认出援 25 人有效命中，同一目标半秒内多人命中计 12 次。

默认编制和原中段七枪对照在两种指令下均由突击队获胜。旧版中段七枪出援能够扭转胜负的结果已经改变。另在不改变 19 对 18 兵力的情况下将七枪起点对齐敌主队侧翼，单独比较同一起点出援与坚守的结果。该组只用来检查战术差异，不能推断常规胜率或代替中段编制平衡检查。

## 2026-12-16 F3 对照（重构前）

Godot 4.7.2，每秒 60 步，双方 17 对 18。两组第 171 步首次命中。长枪默认出动时，第 228 步敌军选择拦截，第 281 步首次发生涉及长枪的命中。第 1536 步下达撤回指令，24 步后主力退出战斗，未完成整队回撤。第 1857 步守军胜。

手动让长枪坚守时，第 228 步敌军向南绕行，第 396 步转为接战，前十秒预备队队心向南最大位移 8.43 米。第 1260 步转为支援正面，第 2754 步突击队胜。坚守组也会遭到主动攻击。仅验证这组固定部署，不代表胜率或战术优劣。

默认组前十秒 27 人造成有效攻击，半秒内同目标多人命中计 14 次。抽样每百人次 5.36 对可能遮挡，步态切换 48 次。V 退守 155 步后中心后移 1.74 米，守方新增 7 次命中。

## 战斗深化待办

下列实验可独立安排，均不阻塞[广度优先路线的 S1](game-design.md#s1-首个可玩的流程)。保留现有 F3 对照作为基线。

- [ ] 疲劳。复核现有体力字段，在同等兵力下对照连续作战与轮换休息，观察脱离接触后的恢复。
- [ ] 士气传播。比较邻队和远队溃散的影响，同一事件只结算一次，避免重复扣除已有伤亡和局部动摇。
- [ ] 溃逃与重整。复核现有溃逃及恢复逻辑，分别测试脱离后恢复指挥、持续受压和已经撤出战场。战果区分存活撤离与阵亡。
- [ ] 侧向和纵深对照。交换阵深与进攻方向，记录缺口持续时间、补位耗时、首次侧击、回撤成功率和屏幕重叠。
- [ ] 高冲击单位。引入时分别回归薄线、纵深坚守、侧面与已有空位，普通步兵继续检查最小间距。

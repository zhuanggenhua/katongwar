# 假人分件换皮与特效来源

## 动作最新状态：项目独立Hit（2026-12-05）

用户否决将Stun前段称作受击后，明确授权我们自主做一个。当前新增项目独立Hit，沿同一原分件制作，不换v7形象，也不新建骨架。普通士兵与假人共享`data/animations/humanoid_reactions.tres`，命中播放0.30秒非循环Hit后回Idle，原Stun及20段源动画保持原样。下文“共用Stun前0.22秒”的段落均为历史接入状态，不代表现在。

实际剑盾姿势参考、原帧职责、0.30秒自主节奏、原生驱动及关键姿势复核统一记录在[Hit来源说明](../../../data/animations/README.md)。原包没有Hit，新资源明确归属本项目；网页普通动作列表显示，不单开播放器或特殊受击按钮。

## 当前正式分件v7与统一预览（2026-12-05）

用户已认可下文第二张木剑修正形象，并明确要求据此生成正式角色和全部角色／动作／特效预览网页。认可整身母版保留为 `mannequin_approved_master_v7.png`。当前 `training_dummy.tscn` 已引用五张 `mannequin_*_straw_v7.png`；后文“当前v6”“仍未拆件”等字样均是对应日期的历史状态，不代表现运行资源。

本轮内置ImageGen逐件图生图，共五次：原Head＋母版、原Chest＋母版、原Shield＋母版各一次；首Head有灰褐模糊阴影、首Chest草束被剑遮挡，两个部件分别从原件＋同一母版重做。没有拿失败生成件当新基准或加入第三图。最终头为简洁双眼与缝线嘴，衣身为黄颈绳、腰带与下摆草束，盾为母版棕色板盾。Body复用原躯干，Sword直接复用同包 `Sword_002_Wood.png`，未再生成包布护手或独立手臂。

五槽画布依然为Head67×52、Body44×48、Chest78×70、Shield52×58、Sword120×61。生成图只做alpha裁边、等比缩放和平移；衣身在原78×70画布内落低让草束露在横剑下，骨架、节点、枢轴、曲线和原部件动画库不变。记录见 `mannequin_v7_provenance.json`、`mannequin_v7_final_generation.json`；`mannequin_v7_prompts.json`保留首轮提示词，其头／衣身输出被退回。

正式训练场原兵／v7同镜头实机检查：模糊头影已消失，眼嘴、颈绳、剑盾和剑下草束可辨；Terry独立复核待机、短受击与恢复抽帧未见部件脱离。剑仍遮住部分衣身，草束在正常尺寸较小，不能称逐像素复现母版。受击继续使用原Stun前0.22秒并回Idle，不因新形象改成完整2秒眩晕。

统一网页工具见工程根 `StartCharacterPreview.cmd` 与 `tools/character_preview/README.md`。角色动作由正式Godot对象采样，源动画、游戏短受击、英雄实际动作及独立特效分别列明；网页不另画或重写动作。原包20动作均可浏览，不代表假人已经接入攻击AI或活化法术。

## 当前选择：第二张有脸形象，局部修木剑（2026-12-05）

用户选择无头顶袋口的第二张有脸完整形象，继续指出木剑形状异常。此前概念将原金属短弯刀轮廓改成木色并保留大灰护手，造成不合适的形状；本轮改用同包 `Sword_002_Wood.png` 的直刃、钝尖和短木护手作具体形状参考，仅修选中形象中的剑。两次内置ImageGen均上传用户选中的整图＋该原木剑；首次盾牌与草束被附带改动而退回，第二次局部修正经主代理和Terry核看可作静态候选。头脸、盾牌和草束未见明显越界变化，部分遮挡随剑形略变，不称像素级不变。

最新候选原件为 `E:/zhanggenhua/codex/generated_images/01a239b0-b967-7fe0-b973-e1e1e00dd0a0/exec-4a771a05-4e78-4d02-9f7f-1d22ac5a46e8.png`。输入、提示词和对照图保存于项目外 `outputs/稻草假人_木剑修正_20261205`。当前仍为完整形象探索，不拆件、不更新游戏运行资源；上一张主体造型继续作为选中基准。

## 当前阶段：回到有脸完整形象探索（2026-12-04）

用户退回v6：木剑护手被误画成包布状，且不接受自行限定的无脸形象。核对原Sword部件可见灰色竖条是剑护手；v6提示词将它改成米白包布并加金带，造成像手的误读。上一轮没有用户认可的完整生成形象作定稿，直接从外部假人参考写部件提示词并硬限定无脸，现撤回这种形象约束。当前先生成完整静态形象，不继续拆件或更换运行资源。

本轮两次内置ImageGen图生图，均仅上传原版完整剑盾角色裁取图与用户假人裁取图：前者约束画风与大头短身比例，后者约束布包填草及剑盾身份。首图额外出现夸张头顶袋口，未采用；后图去掉该结构，保留普通布包头、简洁眼睛和缝线嘴、原灰护手及木剑。最终原件为 `E:/zhanggenhua/codex/generated_images/01a239b0-b967-7fe0-b973-e1e1e00dd0a0/exec-a334838b-6485-4c6d-8724-6a4f824d8161.png`，只作待用户评价的形象候选。完整提示词与输入职责保存在项目外 `outputs/稻草假人_有脸形象候选_20261204/生成与来源.json`；没有把它当成已完成分件或运行替换。

## 当前v6：按两图流程重做（2026-12-04）

五个实际原版部件分别作为编辑目标，第二图仅为用户指定假人参考；没有额外实机图或生成部件输入。参考来自原GIF完整第0帧，后续只裁出上方完整假人(328,20,449,132)，不重绘。共9次内置ImageGen调用：首头保留人耳及首身体像素轮廓被弃用；头部小样先同原兵身体／装备合成核对，再扩展整套；首套因露草被横剑遮挡退回，重新从原Head及Chest加强扎口与肩侧露草。实际输入、逐字提示词及各次状态见 `generation-prompts-v6.json`，等比导出参数见 `generation-contract-v6.json`。

当前正式场景引用 `mannequin_{head,body,wrap,shield,sword}_straw_v6.png`，源画布及原节点、枢轴、Visual scale0.6不改。头部不再使用v5的33×36自设小占位；当前包含扎口的可见尺寸57×50，以原头65×50范围作等比适配。木剑保留原宽厚横握，维持共用0.22秒短受击。

Terry在同镜头原兵／假人待机、0.1秒受击和0.3秒恢复抽帧中复核：描边、大头短身和装备体量较协调，扎口与肩侧露草可辨，可作为本轮审阅候选；横剑仍遮住部分下摆，整体配色较素，不宣称等同原参考姿势或用户已定稿。完整视口对照、两段新录屏及五件PNG包位于项目外 `outputs/稻草假人_v6_两图重做_20261204`。

## 当前美术状态：v5风格退回（2026-12-04）

用户用同屏原剑盾兵与假人的截图指出风格不一致，并明确分件图生图应只有“原版对应部件编辑目标＋形象参考”两张输入。v5调用实际额外使用原版实机截图，以及新生成的头／衣身作其他部件的画风输入；盾牌返修还将生成候选当作编辑目标。导出时头在67×52画布内仅占33×36，改变了相对头身尺度。调用和导出记录仍保留，不改写成合规历史。

v5因此不通过风格验收。先前通过仅涵盖部件连接、抽查动作与运行，不得延伸为风格一致；共用短受击的修复与回归仍单独有效。本轮先修正生成及验收流程，不用继续给生成候选追加参照来掩盖问题。后续重新制作按宿主pixel-game-reskin两图流程，从实际原部件与用户选定形象出发；先一件同屏核对风格再扩展，保持原版可见部件相对尺度，不能靠逐件缩小改成另一套体型。

## 当前共用短受击修复（2026-12-04）

用户指出假人的动作异常并提醒正式角色已有统一受击。实查正式士兵用原Stun前0.22秒，假人误播2秒完整眩晕；此外假人切换未RESET，残留了待机呼吸缩放。已让假人共用正式士兵的动作名/时长常量，并在受击起点按相同方式复位；原包、原动画曲线与v5部件均未改。

同包只读核盘20个.anim含Stun，无独立Hit/Hurt/Damage。修复后的原兵/假人姿势在0.04、0.10、0.20秒逐部件自动对照；同步实机9张全视口图显示0.233秒均回Idle，0.30/0.50秒继续Idle，Terry复核未再见长时间晃头。原生曲线回归9582/9582通过，英雄慢放、重复命中、命中计数与恢复回归通过。资料与新录像位于项目外 `outputs/假人统一受击修复_20261204`。以下v5首次接入时关于完整Stun的描述属于当时记录，当前行为以本节及实际代码为准。

## 历史分件版本v5（2026-12-04，已退回）

用户否决前两张整身候选，明确要求按新附GIF生成部件。实际参考为 `codex-clipboard-fa2194a6-aa50-4f09-9e9f-29a381ad51f6.gif` 的完整第0帧，负责无脸布包填草、黄绳、木剑与板盾身份；原Character Maker的实际部件负责槽位、画布、枢轴和动作消费。部件已接回正式 `scenes/units/training_dummy.tscn`，不替换原角色源场景或动画库。

内置ImageGen共6次图生图：头、身体、衣身、初版盾（像素轮廓，未采用）、修正盾、修正木剑。木剑先试原包原图，但横挡下摆且握持不清，Terry退回；后以原包木剑为编辑目标，生成短上举剑与包布握柄后复核。最终五张PNG保留原画布：Head67×52、Body44×48、Chest78×70、Shield52×58、Sword120×61，文件名为 `mannequin_*_v5.png`。仅等比缩放与平移导出，剑握点按原槽位定位，未加新肢体、骨架或动作曲线。完整输入与提示词见 `generation-prompts-v5.json`，导出参数见 `generation-contract-v5.json`。

Terry High与主代理在正式训练场景正常视口及外部诊断放大镜头检查待机、抽查Stun和旋风姿态：头身相接、无脸无耳、上举木剑不横挡下摆，草束可见，握柄未见明显脱离；抽帧复核通过。源动作仍为AnimationPlayer的Idle和Stun，不是新Hit。与参考有装备左右位置及贴身程度差异；当前造型待用户审阅，不能称逐帧临摹或全动作视觉覆盖。源动作与英雄命中/重置回归使用现有 `tests/hero_tests.gd`。

实机对照与录屏交付在项目外 `outputs/稻草假人_分件接入_20261204`；旧逐帧预览页保留播放器格位并更新当前部件与录像，旧原动作对照明确标历史外观。以下为此前的形象探索与历史素材，不是v5运行引用。

## 最新需求与静态候选（2026-12-04）

用户随后指定 `C:/Users/ADMINI~1/AppData/Local/Temp/codex-clipboard-5002801c-190f-4f4a-83f2-1a5588c885b8.gif` 为本次形象主参考。源为700×400、8帧，第0帧100毫秒；本轮仅无改画地提取完整第0帧作图生图输入，不制作或宣称复现动画。上方中央假人负责无脸布包头身、颈部及下摆绑绳、图左木板盾与图右持剑的构造；项目原剑盾实机图仅负责卡通画风，不用其人类头脸或装备布局替换用户选择。

按该输入生成的后续候选为 `E:/zhanggenhua/codex/generated_images/01a239b0-b967-7fe0-b973-e1e1e00dd0a0/exec-ce81b35b-a595-4e9b-87cd-163ee9585398.png`。采用内置ImageGen透明背景图生图；实际输入是用户GIF第0帧PNG与 `stock_guard_actual.png`，未传此前整身候选或Hades。保留原图中的无脸设计、绑绳、盾剑分置，不自行加X眼或圆盾。当前仍为静态形象候选，尚未获造型定稿，不改运行资源、不拆件或改动作。完整提示词和输入职责记录在本次会话项目外产物中。

以下为此前候选和已完成核验，不能将其当作用户选中的最终造型。

用户澄清所指不是Hades的Skelly，实际目标为持剑盾的稻草假人，后期拟通过活化法术使其行动；本轮只授权并制作静态形象候选，不实施法术或新动作。参考研究默认Terry High，见ADR0008；原ADR0007仅属历史。

本轮使用内置ImageGen生成一张透明底整身概念。实际上传两张图片：项目外 `outputs/剑盾假人参考筛选/images/stock_guard_actual.png`（character_3＋shield_guard原版实机，用于比例、视角、剑盾位置及视觉语言）；同目录 `elthen-training-dummy-source-frame.png`（既有Elthen训练假人参考，用于填充结构，不采用其像素风、长臂或底座）。未上传Hades图片。生成目标为麻布填草大头短身、缝线眼、绳结、少量露草、原装备位置的木质练习剑和圆盾；不加长臂、柱座或法术特效。

生成原件：`E:/zhanggenhua/codex/generated_images/01a239b0-b967-7fe0-b973-e1e1e00dd0a0/exec-91dd31fe-04da-4b39-92b9-b43b5b025caa.png`。此图只作外观候选，尚未拆入原槽位、接入引擎或核验原动作；不能将整图覆盖原角色称为分件复用。当前运行v4仍未定稿。后续剑盾换皮应使用原Sword/Shield槽位，不能把当前清空武器当固定要求。同包木剑／木盾可作为实际装备来源。

Terry High与主代理已核看生成图和原版实机：稻草填充身份、剑盾可读，无独立底座或明显额外长臂，可展示为静态概念；但头更圆更大、朝向更正，肩脚外扩以及剑盾大小与遮挡仍与原版不同。接入前须按原部件画布、锚点和装备槽分别制作并以实际0.6缩放核对，不标为已兼容。文件检查为1312×1199、RGBA、含真实透明像素；该检查不代替视觉或动作验收。

## 此前检索历史

前轮曾由两名Luna搜集与盘点，主任务复看9项（8新增＋原附图）；未在该轮生成或改运行资源。已实际渲染确认原剑盾底板为character_3＋shield_guard（盾值45），候选及来源保存在项目外 `outputs/剑盾假人参考筛选`；该轮流程ADR0007现已被ADR0008替代。

当前正式入口：`scenes/greatsword_trial.tscn` → `scenes/units/training_dummy.tscn`。用户明确要求沿用原素材模式：已有骨骼／分件只替换对应贴图，不重新创建整身角色。旧木柱图和上一轮整身假人图均已退出运行引用，仅留历史。

当前 v4 修正：Head 改为无耳布包头与X缝线，Chest 改为短袖草束T形躯干；文件路径与画布不变，Body 沿用。v3 保留人耳／披风轮廓的部件已否决，保留结构不等于保留旧形状。新生成／编辑输入与未采用候选见 `generation-prompts-v4.json`。

## 当前实际驱动与原部件

假人场景继承 `scenes/units/character_3.tscn`，保留原 Node2D/Sprite2D 分件层级、Visual scale 0.6 和 `assets/character_maker/animations/native_library.tres` 的 AnimationPlayer。它不是 Spine 运行时，也没有为假人新增 Skeleton2D。原英雄仍使用已确认 Skeleton2D，未改动作或剑长。

| 槽位 | 实际原图与 Atlas 区域 | 新纹理与合同 |
| --- | --- | --- |
| Visual/Body/Head | a3c60b394d099132f99cf9a5d2fffdc0.tres，(114,292,67,52) | mannequin_head.png，67×52，中心(33.5,26)，原局部位置(-3,-31.5) |
| Visual/Body | c60d8c7670bd94516400646cdfac1020.tres，(185,292,44,48) | mannequin_body.png，44×48，中心(22,24)，原局部位置(0.600,-17.600) |
| Visual/Body/Chest | 14b019a6e9dbe79e0887d3040ae43e09.tres，(2,218,78,70) | mannequin_wrap.png，78×70，中心(39,35)，原局部位置(0,0) |

v3 的三张原部件从实际 Atlas 提取并逐张上传 ImageGen，见 `generation-prompts-v3.json`。v4 以已否决的 Head/Chest 作编辑目标，Elthen 第0帧仅作布包假人结构参考，Straw_02 作配色参考；未用整身新图作角色母版。Head/Chest 重画身份轮廓，导入仍是原画布、中心锚点和节点，Chest 可在78×70画布内画出横向袖端，不再强行缩回旧披风的alpha边界。

保留原影子、节点和动画挂点；无原槽位的独立骨骼、人臂、腿、木柱不另造。旧眼、头发、装备等纹理清空但节点保留。Idle 原长1.8333秒；Stun 原长2秒、循环。假人当前原速播放完整Stun一轮后回Idle，时长读原资源，再次命中回首帧；草屑独立0.18秒，两者跟随相同时钟。此前0.22秒截断是项目士兵约定，已退出假人入口，不是专用Hit。

## 本地受击动作核盘

Character Maker 1.1.0 原包共20个动作，没有独立 Hit/Hurt/Damage，只有Stun相关动作。另一个 Minimal Characters unitypackage 的8个预制体／Demo没有 Animator 或动作；同名ZIP是静态PNG/PSD。FREE_SkeletonPack_ByPhewcumber 的 Hurt 是另一画风整身两帧（白剪影／原色），姿态完全相同，无时长元数据，不能直接作为此分件的回弹动画。控制器中的 attack/skill Hit 是攻击者命中事件，不是受伤动作。

因此“可直接复用的原动作”限定为Stun眩晕；尚无核实到的配套独立短受击。当前整轮演示不代表短受击效果已定稿或用户已认可。

## 具体功能参考（与原部件参考分开）

- [Elthen 原动图](https://img.itch.zone/aW1nLzEzOTYzNTEzLmdpZg==/original/qA0Ntq.gif) / [作者页](https://elthen.itch.io/2d-pixel-art-training-dummy)：训练目标的身份与受击用途，不决定本轮骨架、部件规格或动画。本轮原件结构以本项目 Character Maker 为准。上一轮曾上传其第0帧生成整身图，该路线已否决。
- [VibeForge 横扫原动图](https://img.itch.zone/aW1hZ2UvNTQ2NDMzMS8zMzE1Njc5NC5naWY=/original/Of8EVd.gif) / [作者页](https://vibeforge.itch.io/free-top-down-chibi-hero)：短刀光与前后遮挡，未作角色驱动或上传生成。
- [Ella Lee 前后层示意](https://img.itch.zone/aW1hZ2UvNTQ4MDMyMC8zMzA0NDY0OS5wbmc=/original/BiTHB8.png) / [作者页](https://ella-lee.itch.io/ununstandard-spin-slash-fx)：特效分层方法，不是新角色动作。
- [Skulitom 原动图](https://img.itch.zone/aW1hZ2UvNTMyODk3MS8zMjAyNzUzMS5naWY=/original/xZPxtR.gif) / [作者页](https://skulitom.itch.io/sword-slash-pixel-fx)：旋转特效展开和退场；纯特效不能证明角色动作。

## 已登记特效技能与库原样例验证

宿主已登记 `game-vfx`，其 `references/sources.md` 原本就有 pixelfx 和 pixelfx-godot。项目调用路由现见 `.spec/knowledge/standards/art-asset-mode-and-vfx.md`；不是缺少库，也不是此前生成的效果来自 pixelfx。

2026-12-04 实际只读运行 [Patch pixelfx](https://github.com/patch-gg/pixelfx)，commit `5294518ce7c72e48b6100a744596e0acf57f2826`。命令 `node tools/render.mjs <ID> --sheet --gif --no-actor`，每项另跑 `node tools/check.mjs <ID>`，均1通过、0失败、0警告。图集RGBA含0–255 alpha；loop=false，fps=30，帧数含边界末帧。

| 实际 ID | 源元数据时长 | 导出帧数 | 看到的内容与使用边界 |
| --- | --- | --- | --- |
| melee/spin-slash | 0.8秒 | 25 | 椭圆蓝白弧、成环、碎点与火星；当前仅原样基线 |
| melee/sword-slash | 0.75秒 | 24 | 偏竖的月牙；不是已适配本项目横扫 |
| impacts/hit-spark | 0.5秒 | 16 | 接触闪点与金色火花；不是木屑或稻草 |

原样例位于项目外 `E:/zhanggenhua/temp/outputs/特效库原样例核查/`，包含GIF、contact、透明图集、JSON、LICENSE、NOTICE与核查说明。临时只读库副本 `%TEMP%/pixelfx-trial-20261204/pixelfx` 可重建，不是游戏运行依赖。MIT 与 NOTICE 保留；gallery字体不在MIT范围，纯效果导出未使用字体。[Godot 移植](https://github.com/winkidney/pixelfx-godot) commit `88eeaaf3033987843265eb81f6061510c0dd664d` 本轮未执行，不声称与原库逐帧一致。

库原样例尚未替换项目现有刀光与草屑。当前刀光仍用 `steel_streak.png` 沿原英雄刃路采样，草屑仍为 `straw_impact.png` 四帧，来源见旧提示词记录。是否采用库输出，要按实际动作／挂点与用途适配，不能把导出成功当接入完成。

## 历史输出

`generation-prompts.json`：最早木柱／刀光／木屑。`generation-prompts-v2.json`：上一轮整身假人和草屑，整身角色路线已否决。`training_mannequin.png`、`wooden_dummy.png` 与 `wood_impact.png` 不再是当前运行角色资源，不作为骨骼换皮交付。

---
name: 2d-source-reference-review
description: 纯2D战斗的源码证据、本地问题复现、参考适用边界和后续验收。
metadata:
  type: doc
  status: 实施中
---

# 2D战斗源码对照

核查日期：2026-12-05。当前项目 `E:/zhanggenhua/temp/project/ForestLegions`，分支 `main`，Godot 4.7.2，正式入口 `scenes/walled_town_session.tscn`。用户要求停止全部3D方向，并以源码级参考为继续实施的前提。相关决定见[0009](../../../decisions/0009-pure-2d-source-reference-gate.md)。

本轮完成源码阅读与定向诊断，没有修改战斗规则、原动作、美术或地图，没有通过新的实机视觉验收。源码参考与画风基准分开，仍沿用本项目认可的LayerLab资源。

## 当前首要任务：场景，战斗源码研究降为辅助

用户已明确纠正：目前最严重的是战斗场景不可用。Legatus参考对象是战斗地图，以及左右朝向角色在有纵深地面上的战斗呈现，不是营地建设或城镇街坊。此前先偏向接敌代码、再偏向营地布局，均没有对准该对象。0010中“先验可游览镇区”的解释不适用于本轮，当前范围以游戏设计和本节为准。

本次后台使用正式工程配置的主入口和真实OpenGL渲染取得1600×1000全幅截图，未改地图/资源/配置。默认镜头为原场景状态，街区图仅移动运行态镜头。文件位于系统Temp的 `ForestLegions-scene-audit-20261205/01_default.png`、`02_gate.png`、`03_street.png`，诊断脚本与日志同目录。没有操作桌面键鼠，截图不是headless数值测试。

画面与源码对照：

- 默认画面中，城门主要呈现为纵墙两端之间的缺口，未形成可辨认的完整城门构造。`city_gate.tscn`实际只组合固定石体与隐藏/显示的门障；开关功能存在不能证明城门美术过关。
- 街区以一条贯通主路和上侧单排房屋为主，缺少成组地块、院落及支路关系。`tools/build_walled_town.gd:131–145`先铺道路/院坪，`:165–181`再按坐标摆少量房屋与道具；当前这些具体布局没有形成可游览镇区。道路是否足够容纳部队与街区是否成立要分别验收，不能简单缩窄所有道路。
- 墙体来自同一母图的七段重复切片（`build_walled_town.gd:103–127`）；接缝同源只说明贴图来源一致，不证明墙体投影、结构、局部遮挡及场景关系已经合理。大画布、Y排序和碰撞测试均不能替代场景构图验收。

### 用户指定重点参考：Legatus

跨电脑交接输入已纳入仓库：[战斗原图](../../../../references/battlefield/legatus_4.png)、[原厂画风树木](../../../../assets/world/nature/Tree_03_Green.png)，来源、图片职责及完整性信息见[战场参考](../../../../references/battlefield/README.md)。以下Temp路径仅保留历史取证记录，继续工作请使用仓库文件。

**参考职责纠正**：本轮主参考为官网战斗图 `4-QrDgH42ZsKfzbvxx.png`，完整1920×1080本地文件为 `ForestLegions-scene-audit-20261205/legatus_4.png`。主代理与Terry均已实际查看：人物以左右持武器的姿态呈现，士兵同时沿地面上下分布成多排；交锋区以连续草地为主，树木偏外围，碎石、草丛、灌木形成不同密度。参考职责是战场纵深、地物疏密、人物可读尺度及交锋密度。人物不必拥有上下动作才能在有纵深的地面移动；现有素材缺少方向不构成强制固定地图高度、压成窄带或改成清版动作玩法的依据。

用户指出Legatus同样只有左右朝向。当前已核静图与这一表现相符，但尚未核实全部动作资源、纵向移动、斜向接敌和冲锋的动态流程；不能把静图当作碰撞/AI实现证据。`legatus_5.png`存在横向不连续，不作为完整单帧布阵依据。动态片段本轮未核看成功，不宣称已看完宣传片。

- **攻城与城镇交互边界更新（2026-12-07，[决策 0011](../../../decisions/0011-battle-siege-separation-2d-ortho.md)）**：已明确取消“日常城镇访问与守城会战同图统一”，交互式城镇建筑收归 S1 大地图据点界面（借鉴《部落与弯刀》聚落架构）；同时排除《部落与弯刀》的 **3D 透视/斜角城墙视角**，纯 2D 攻城结构改以 **《英雄之时》（Hero's Hour）**（纯 2D 正交竖直城墙分割、墙顶射手、城门/破墙口、城内外上下宽阔纵深、局部战区切片）＋ **LayerLab 原厂正交画风** 为主基准。
- **LayerLab 原包实查补证**：只读核查 `2D Minimal World - Forest Village.unitypackage` 可知，原厂演示场景使用正交相机（`orthographic size = 5`，缩放范围 4～7.5），层级自下而上按 `Field (-10) → Road (-9) → Cobblestone (-8) → Water (-7) → Bridge (-1) → Woodfence (0)` 组织；包内包含 `GateFrame_01`、`GateField_01`、`Gate_01` 与 `Tower_01`，**不含专门命名的石制可驻军 `Wall` 资源**（因此攻城墙体仍需符合正交平视画风的专用模块，并须解决此前长墙共享单一根排序点造成的遮挡失真）。

以下营地图记录仅保留来源追溯，退出本轮主参考；其建筑地块分析不得再作为战斗地图验收标准。

已核实为Chronotactica开发的[Legatus（Steam 4335630）](https://store.steampowered.com/app/4335630/Legatus/)，不是同名SourceForge项目。经内置Browser实际显示[官网](https://legatusgame.com/)轮播，再通过文档化pageAssets导出已加载图片；浏览器返回AVIF，仅转存PNG，保持1920×1080完整画面，没有重绘、裁切或修改比例。主代理与Terry均已实际查看营地图并与本项目截图比较。

具体营地图：[官方图片](https://assets.zyrosite.com/cdn-cgi/image/format=auto,w=1920,fit=crop/XPPHf9e6XQtTck6A/2-qCfYEXbGPC1IIFg5.png)，本地 `ForestLegions-scene-audit-20261205/legatus_2.png`。

| 图中可见结构 | 对当前场景的参考职责 |
|---|---|
| 多排营房形成若干地块，工坊/物资、训练设施分别成组 | 建筑组和功能区之间的空间关系；不照搬罗马营地阵列或替换LayerLab画风 |
| 地块浅土色地皮、连接细路、中央完整活动场具有不同尺度 | 区分主通道、建筑出入口、日常活动空间和部队集结空间，避免一条宽土带承担所有职责 |
| 围栏、转角及高台共同围合，内部设施与边界留有空间 | 研究防御边界与内部街区的关系；木栅不是可登石城门的结构依据 |

边界：未找到该款公开源码或可信引擎实现说明。静态宣传图不能证明通行、碰撞、遮挡、可登墙及纯2D底层；只作为场景布局重点视觉参考，不宣称按其源码实现。

可读取的制作依据另核：原LayerLab包确含 `Demo/ForestVillage.unity` 与 `ForestVillage Variant.prefab`，应读取真实实例与原部件关系，不再凭单个贴图名字猜用法。The Mana World 的 `maps/009-1.tmx` 已核实Ground/Fringe/Over/Collision分层，可作街坊地图数据辅助；它不证明Legatus的实现，也不证明可驻军城防。两项均保持只读，不把外部美术引入正式工程。

## 一、本项目实际存在的问题

复现方式：加载正式入口，暂停自动推进，在同一场景内布置诊断状态并调用现有方法。不是独立模拟战斗，也不是正常UI流程验收；没有本轮截图。脚本与日志在系统Temp的 `ForestLegions-2d-source-audit-20261205/current_2d_probe.gd`、`current-2d.log`，不进入源码仓库。

| 问题与证据 | 本地负责层 | 结论边界 |
|---|---|---|
| 敌人脚点在正上方30单位，Attack命中时剑挂点在右侧约31.2单位，仍造成4.55伤害 | `scripts/battle.gd:357` 只按圆形距离与通路起手；`scripts/legion_soldier.gd:154–161` 只按X分量翻转 | 规则与动作表达矛盾；没有上下动作是素材约束，允许朝上命中却向右挥是当前规则未适配 |
| 编队朝左、单兵转向右侧目标，盾牌可见朝右；右侧10点来袭仍判侧背，造成12.5伤害 | `scripts/legion_soldier.gd:157,197` 表现看局部目标，防御读编队朝向 | 即使只打左右，也能出现规则和可见盾面不一致 |
| 起手畅通，命中前添加阻挡后 `walk_segment=false`，仍造成4.55伤害 | `scripts/battle_combat.gd:57` 命中只复核距离，不再检查通路 | 结算接口缺口；尚未证明正常关门UI能触发同一情况 |
| 箭释放时记录旧目标位置；目标移开400单位，飞行结束仍扣移动后对象2.7血 | `scripts/battle_combat.gd:38,49–68` 固定画面落点，但保留目标引用结算 | 已知原型简化造成画面与伤害脱节；不能因飞出射程就断言必须失效，需统一弹道与命中规则 |
| 两支友队同槽，推进1秒后对应士兵仍完全重叠 | `scripts/battle.gd:302` 排斥跳过极小距离 | 完全重合没有分离方向，是代码边界问题；不是正常重叠队形方案 |

其他静态证据：`formation_planner.gd:10` 与 `legion_regiment.gd:124` 允许完整旋转槽位，角色无法提供相应攻击朝向。城镇已有Y排序，不能笼统归咎于未启用Y排序；长墙把约500单位墙体置于一个根排序点（`scenes/fortifications/east_curtain.tscn:11`），其局部遮挡能力有限，但未有本轮画面复现。接战补本列阵亡空位确实存在，尚不足以认定是队伍抖动的根因。

## 二、可用于理解单向角色与纵深的源码

### OpenBOR：接敌位置、方向与命中分开处理

仓库：[DCurrent/openbor](https://github.com/DCurrent/openbor)，核查提交 `541e59c5525b22f706c2d0260831fe07b7ab8b2e`。根[LICENSE](https://github.com/DCurrent/openbor/blob/541e59c5525b22f706c2d0260831fe07b7ab8b2e/LICENSE)已读，BSD三条款文本；本轮没有复制代码。

- [common_try_chase](https://github.com/DCurrent/openbor/blob/541e59c5525b22f706c2d0260831fe07b7ab8b2e/engine/openbor.c#L41525)：允许对应轴移动时，X目标在敌人左/右并留攻击距离（41560–41585），Z目标设为敌人地面纵深位置（41590–41593）。这证明“接敌位置”可以先适配动作方向，而不是一直奔向圆心。
- [check_range_target_all](https://github.com/DCurrent/openbor/blob/541e59c5525b22f706c2d0260831fe07b7ab8b2e/engine/openbor.c#L44152)：分别检查X、Y、Z及基面范围；[check_range_target_z](https://github.com/DCurrent/openbor/blob/541e59c5525b22f706c2d0260831fe07b7ab8b2e/engine/openbor.c#L44318)使用动画对应的纵深范围。
- [check_collision](https://github.com/DCurrent/openbor/blob/541e59c5525b22f706c2d0260831fe07b7ab8b2e/engine/openbor.c#L29073)：攻击/身体框按左右朝向镜像X坐标，并单独排除不相交的Z纵深区间（29147–29156）。[checkhit](https://github.com/DCurrent/openbor/blob/541e59c5525b22f706c2d0260831fe07b7ab8b2e/engine/openbor.c#L29490)读取当前动画帧的攻击框与目标身体框。

**适用边界**：这是清版动作引擎的接敌/碰撞参考，不是军团编队方案；不证明骑兵纵向冲锋好看，也不证明城墙、盾面规则与本项目兼容。本轮已读代码，未运行其游戏或核实相同场景的官方实录，不列为已通过画面匹配的主场景参考。

### F.LF：左右表现与地面纵深可以分别建模

仓库：[Project-F/F.LF](https://github.com/Project-F/F.LF)，核查提交 `21341737e4154d06d9784e9a629c9dd4db9148d6`。这是小朋友齐打交LF2的clean-room重实现，并非Hero Fighter源码。[官方架构说明](https://project-f.github.io/F.LF/docs/project.html)将引擎代码与LF2转换素材分别放在两个仓库。本轮只读取引擎代码，没有下载LF2商业素材；根LICENSE为GPLv3，没有复制代码。

- [character.js:216–232](https://github.com/Project-F/F.LF/blob/21341737e4154d06d9784e9a629c9dd4db9148d6/LF/character.js#L216)：左右输入驱动X速度，上下输入驱动独立Z速度。[sprite.js:138–142](https://github.com/Project-F/F.LF/blob/21341737e4154d06d9784e9a629c9dd4db9148d6/LF/sprite.js#L138)只做水平镜像。
- [mechanics.js:325–359](https://github.com/Project-F/F.LF/blob/21341737e4154d06d9784e9a629c9dd4db9148d6/LF/mechanics.js#L325)：地面X/Z、离地高度Y分开，投影到屏幕并按地面纵深排序。这里的Z是2D地面的纵深变量，不要求3D场景。
- [character.js:1879–1884](https://github.com/Project-F/F.LF/blob/21341737e4154d06d9784e9a629c9dd4db9148d6/LF/character.js#L1879)的普通攻击查询明确把攻击体 `zwidth` 设为0；目标身体仍有纵深宽度。[scene.js:128–139](https://github.com/Project-F/F.LF/blob/21341737e4154d06d9784e9a629c9dd4db9148d6/LF/scene.js#L128)同时检查矩形与纵深区间，不能简化描述成全方向圆形攻击。

**适用边界**：证明左右动作、有纵深的移动与受限攻击范围可以共同存在，不证明拥有上下攻击动作。未核到F.LF的AI自动侧向对齐流程，不作此项背书。官方README外链战斗截图无法读取，仓内未找到对应截图，视觉状态为未核实。

## 三、已看图且读源码的辅助候选

### Age of Tinies：部分近战兵先走到目标侧面

仓库：[hoangpx/age-of-tinies](https://github.com/hoangpx/age-of-tinies)，提交 `78b72bfd00714d393eb9c73afd49cc35dec34f08`。已实际查看仓内[完整战斗截图](https://github.com/hoangpx/age-of-tinies/blob/78b72bfd00714d393eb9c73afd49cc35dec34f08/cap_fight.png)，仅核对3/4角色在有纵深地面战斗的用途，不采纳其TinySwords画风。

[Fighter.gd:569–582](https://github.com/hoangpx/age-of-tinies/blob/78b72bfd00714d393eb9c73afd49cc35dec34f08/Fighter.gd#L569)对Lancer/Pawn检查纵向误差和横向距离，不合适时移动到目标侧面；Lancer距离极近时允许例外。其他兵种仍有圆形距离逻辑。**不能整套照搬，否则同样带回纵向攻击问题。** 根目录未找到覆盖项目代码的LICENSE；插件LICENSE不等于本项目许可证。只读比较，不复制或移植。该项目不是经过验证的完整全战式军团参考。

### Random Medieval Battles：编队与绕侧规则辅助，排除其角色画法

仓库：[ali-raheem/random-medieval-battles](https://github.com/ali-raheem/random-medieval-battles)，提交 `5334c15beb5c1f1b6856eaf218f0233c996f5b08`，根LICENSE为MIT。已查看仓内 `docs/screenshots/desktop.webp`。

[sim.js:135–147](https://github.com/ali-raheem/random-medieval-battles/blob/5334c15beb5c1f1b6856eaf218f0233c996f5b08/js/sim.js#L135)是槽位布局；[sim.js:384–415](https://github.com/ali-raheem/random-medieval-battles/blob/5334c15beb5c1f1b6856eaf218f0233c996f5b08/js/sim.js#L384)有进入阶段后选择绕侧方向并维持、再转冲锋的逻辑。但[render.js:415–416](https://github.com/ali-raheem/random-medieval-battles/blob/5334c15beb5c1f1b6856eaf218f0233c996f5b08/js/render.js#L415)把俯视示意人形整体旋转，不适用于本项目的侧面角色；不能用它证明骑兵四方向画面成立。

Sparta的示意人形与MultiMesh绘制也不满足现有角色方向条件，本轮未采用其视觉方案。没有找到同时覆盖现有单向素材、全战式编队、骑兵与城墙驻守的一套完整替代源码。

## 四、下一步顺序与放行条件

1. **战斗场景实证对照**：以Legatus战斗图及后续实际动态片段核对地面纵深、地形疏密、角色尺度、左右移动/攻击、斜向接敌和遮挡关系。源码研究继续按相同职责补证，不以营地或城镇布局替代战场参考。
2. **战场局部样件**：沿用原LayerLab画风，以足够看清角色的镜头验证连续地面、开阔交锋区和周边地物。保留上下纵深和移动镜头，不自行规定窄带高度、不扩建城镇、不用文字或随机堆道具填空。城墙随后按实际战斗用途单独核对。
3. **正式入口验收**：验证场景、通路、部队部署及遮挡在同一地图对得上，提交同镜头全幅截图；交锋状态参考真实战斗画面，通过后再扩展。大画布、缩小角色或空草地不能单独证明大型战场成立。
4. **战斗修复随后安排**：保留已复现的单兵攻击、盾面、弹道和重叠问题；场景阶段不继续扩展这些机制。它们仍需修复，但不是当前场景任务的前置替代品。

每步先对照源码与本体，再做最小改动；以正式入口的原尺寸截图和实际操作验收表现，以回归验证规则。纯静态源码审核、headless方法调用或数值测试均不能单独解除视觉门禁。当前状态：已取得可追溯功能源码并定位本地问题，画面匹配与战斗修复尚未完成。

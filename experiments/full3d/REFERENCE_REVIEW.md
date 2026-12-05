# 3D 参考核验与实现对照（2026-12-04）

本轮用户指定先看 SEND MORE MEN 如何组织 3D 场景，同时允许找有源码的同类游戏。以下区分实见画面、公开源码与本工程选择；参考不等于采用其画风或整套玩法。

## SEND MORE MEN：视觉与空间参考

已通过 Codex 内置 Browser 打开[官网](https://sendmoremen.com/)，实际放大 PL.01 近战、PL.21 竞技场，查看 Tools 区域及首页静音循环视频。官网自述单位为手绘 sprite，近战图也可见平面绘制的角色。因此不能把它称为全员 3D 模型游戏，更不能从宣传片推断其碰撞、导航、精灵朝向或具体渲染代码。未找到可核验的公开源码。

实际核看的图片及职责：

- [PL.01 原图](https://sendmoremen.com/assets/plates/phalanx-960.jpg)：近战阵线、单兵间隙和战场留白；不能据静图证明移动稳定或 AI 好坏。
- [PL.21 原图](https://sendmoremen.com/assets/plates/colosseum-960.jpg)：建筑在场地外围形成边界，中间保留显著大于部队占地的空地；不照搬竞技场玩法。
- [地图编辑器原图](https://sendmoremen.com/assets/ui/map-maker.jpg)：河流、林地、建筑以区域组织，地形有连续空间；不据此推断编辑器数据结构。
- [单位编辑器原图](https://sendmoremen.com/assets/ui/unit-editor.jpg)：可见原单位预览与配置分开；不是本项目装备系统需求。

首页 `assets/hero.mp4` 为 18.6 秒静音循环；核看过播放画面，未完成逐帧动作复现研究。未使用任何参考图作为生成工具输入，本轮没有生图。

## 有源码的实现参考

### 0 A.D.：成熟 3D RTS 的编队与门

来源：[官方仓库](https://github.com/0ad/0ad)、[Formation.js](https://github.com/0ad/0ad/blob/master/binaries/data/mods/public/simulation/components/Formation.js)、[Gate.js](https://github.com/0ad/0ad/blob/master/binaries/data/mods/public/simulation/components/Gate.js)。只读核对：编队按成员占地计算间距，有明确重排条件；门的表现、通行阻挡与锁定状态分开，关闭前检测阻挡单位。

本工程已有 FormationPlanner 和编队状态，不引入第二套全战规则。吸收“基于占地定间距”和“不要每帧重排”的方法。门扇旋转必须同时改变真实物理与导航；门内有人时拒绝关门。没有照搬 0 A.D. 的外交、经济或全套自动开门规则。其 GarrisonHolder 是容量管理，不能据此声称支持本项目要求的可见墙顶行走。

[许可证](https://github.com/0ad/0ad/blob/master/LICENSE.txt)：代码 GPL-2.0-or-later，媒体另有授权；本工程不复制其代码或美术。

### Godot Open RTS：同引擎的 3D 输入

来源：[仓库](https://github.com/lampe-games/godot-open-rts)，核对版本 `a628ad3bb6a9a903587a181a7ee3300dbf735e81`；[IsometricCamera3D.gd](https://github.com/lampe-games/godot-open-rts/blob/main/source/match/IsometricCamera3D.gd)、[ArealUnitSelectionHandler.gd](https://github.com/lampe-games/godot-open-rts/blob/main/source/match/handlers/ArealUnitSelectionHandler.gd)。实际代码使用 Camera3D 正交投影、屏幕射线与地面求交、镜头旋转和区域选择。其坦克场景引用原 GLB 及移动/碰撞子场景。

对照本工程：原 2D 相机和点选坐标不能直接复用。新增相机由 3D 投影负责，指令落点用物理射线；框选按当前相机投影检查可见士兵，旋转后仍一致。保留已有四张编队卡与九人编制。该项目是科幻坦克 RTS，不能用来证明骨骼近战、门墙或驻守能力。代码 MIT，素材许可独立核对；仅吸收方法，本轮未复制其代码或美术。

## 本轮资产与实现门槛

完整 3D 模型试验是用户要求，区别于 SEND MORE MEN 的精灵单位。KayKit 仅为候选模型来源，按其原模型、原骨骼、原动作和官方指南装配，不把素材目录示例当成已经完成的游戏场景。

目前原 2D 默认入口不变。新增 3D 样段必须从自身正式启动脚本核验：人物比例、源动作、整队过门、关门阻挡、旋转镜头选队、接战与结算。脚本解析通过只证明可加载，不证明场景合格。截图只报告实际观察到的状态，未验证项保留在交付记录。

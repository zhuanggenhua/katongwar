# 独立受击 Hit 的来源与实现

正式资源为 [humanoid_reactions.tres](humanoid_reactions.tres)，注册在原角色AnimationPlayer的 `reactions` 库，动作名 `reactions/Hit`。这是本项目新作的0.30秒非循环动作；不属于原包20段，也不复制或截取Stun。

## 实际参考

主姿势参考：[RGS_Dev Animated 2D Top Down Character](https://rgsdev.itch.io/free-animated-2d-top-down-8-directions-character-warrior-by-rgsdev)。通过作者正常免费入口取得 `2D Top Down Character by RgsDev.zip`，实际检查 `Character/Damage Weapon And Shield/` 的8方向，每方向9张完整PNG。采用 `downRight_1HandWeaponDamageLight_00..08.png` 的待姿、头肩内收、盾抬收和回正顺序；重点复看00、03、04、08。源包没有帧率或动作时长元数据，不能由九帧推断其秒数；0.30秒是项目自主设计。

源相机俯视角更高、人物较长，剑刃在downRight方向有遮挡，因此不复制源人物比例、投影或不可见的握点。剑盾沿用本项目原挂点及贴图，只给持械父节点编写随身动作。原图片仅在项目外研究，不导入游戏或公开再分发；原制作方式未核实为Spine，不能称Spine源。

辅助核查：[Mankibo作者页](https://booth.pm/en/items/4415272)明确有Spine文件和Hurt；[作者演示](https://www.youtube.com/watch?v=1oi_MYSHNSA)约22秒可见法师HURT。只用于区分独立Hurt与眩晕的用途，不拿法杖角色的持械姿势当剑盾动作。

## 本项目作者数据

- 沿用Node2D/Sprite2D原分件层级、绑定位置、装备、纹理和比例，由AnimationPlayer驱动；不是新建Spine运行时或替换原骨架。
- 八条位置／旋转轨道：Body、Head及HandLeft／HandRight；不切换纹理、武器尺寸或角色形象。
- 时间点0、0.0333、0.0833、0.1667、0.2333、0.30秒：快速受力、短暂压住、回弹、归位。没有循环摇头。
- Body围绕其原画布下沿局部点(0,24)回转，头相对躯干内收，盾牌内抬，剑随原持械父节点；世界根和阴影不移动，不增加脚骨或假手臂。
- 假人和普通士兵共享同一个Animation资源，时长直接读取资源；命中、慢放、重复命中和恢复都走现有时钟。战斗攻击优先级沿原规则，不新增受击取消攻击机制。
- 原Native AnimationLibrary保持只读。四个转换角色绑定附加库，`tools/import_character_maker.py`同步保留该绑定，重新导入不会丢失。
- 网页仍用普通动作下拉和动画墙显示Hit，不加专门入口；原Stun在素材库源动作中保存。英雄尚无受伤玩法，不虚构它已经支持Hit。

## 验证边界

关键姿势由真实Godot SubViewport输出60Hz的19张采样（含0.30秒末帧），原兵与假人同画幅对照，Terry独立逐帧复核后通过短促内收、盾随动与回正。首版整体平移较明显，已改为固定下沿支点并加强头身相对内收；未把首版称为已通过。

`tests/hero_tests.gd`覆盖实际命中启动新Hit、资源共用、左右朝向、19相位下沿支点误差、影子固定、剑长和贴图不变、慢放、连续命中、恢复及大步长。原20动作曲线仍由原生动画测试单独验证。衍生帧位于忽略的预览缓存audit目录，不作为正式资源；网页采样和组合读取正式对象。

2026-12-05从原有角色工作台入口重新加载最终缓存，实际检查普通假人动作墙的Idle／Hit、0.5倍播放与逐帧，以及横扫0.500秒、旋风斩0.967秒实际命中后的姿势与恢复；两组均只有一个面向攻击者的假人。网页控制台无错误。英雄用例、原生9582项曲线校验、战斗74项和网页9项测试通过。

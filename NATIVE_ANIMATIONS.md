# Character Maker 原生动作接入

正式工程：本目录；Godot 4.7.2 stable。
源包：`E:\zhanggenhua\temp\换皮测试\卡通角色尝试\2D Minimal - Character Maker 1.1.0.unitypackage`。

## 来源和驱动

- 原角色层级：`Common/Prefabs/Character.prefab` 的 `Character/Rider`，51 个节点保留父子关系，映射为 Godot `Visual`；源根容器 `Character` 由游戏自己的 `Soldier` 容器承接。
- 原动作：`Common/Animations/*.anim`，20 个 Unity Transform / SpriteRenderer 动画片段。没有骨骼蒙皮或 Spine；实际驱动为 Godot AnimationPlayer。
- 实际资源：`assets/character_maker/animations/native_library.tres`；四个 `scenes/units/character_*.tscn` 引用同一动画库。
- 实际外观：剑盾、枪盾、弓、斧四套源包兼容部件，沿用职责和大致配色。与初版静态 Minimal Characters 相比，头盔、脸、武器等具体轮廓有变化。
- 映射、原关键帧、原事件、选定 PNG 路径及 SHA256 记录在 `assets/character_maker/conversion_report.json`。PNG 直接复制源文件，没有重绘或生成图片。

## 战斗当前使用

| 原动作 | 源时长 | 当前触发 |
|---|---:|---|
| Idle | 1.8333s | 待机 / 部署 |
| Walk | 0.6667s | 普通编队移动 |
| Run | 0.3333s | 战斧行进、溃逃 |
| Attack | 1.8333s | 剑砍、枪刺、弓射、斧击，各武器使用各自原轨道 |
| Jump Attack | 1.6500s | 满足冲锋条件的近战起手 |
| Stun | 2.0000s | 非攻击时的短受击反馈，截取前段；不新增硬控规则 |
| Dead1 | 1.0000s | 普通单位死亡（倒下与幽灵） |
| Dead2 | 0.8667s | 战斧死亡（散骨） |
| Victory | 1.3333s | 获胜方存活且未溃逃的单位 |
| Defeat | 3.0000s | 结束时其他存活单位 |

其他 10 段也保留为资源供后续使用：Dead3、Double Attack、Skill、Roll、Jump、Dance 与 4 段 Fishing。没有因有动作资源就额外添加钓鱼等玩法。Fishing_Catch / Fishing_Real 的自定义 `sag` 鱼线脚本曲线未实现其 Unity 专用线条消费者；转换报告明确列出这 2 处非战斗脚本曲线，不能称已完整移植钓鱼功能。原包没有独立 Hit / Block 动作，未用别的动作冒充原厂格挡动画。

## 时间、转换与事件

原包关键帧为连续曲线，不能用 PNG 数量表示动作帧数。各片段原时长见表和转换报告；没有导出角色 PNG 逐帧序列。录屏另按 30fps 采集。

Unity 的 x/y 映射到 Godot x/-y，位置按 100 像素/单位，z 角度转换为反号弧度。保持原关键时刻与停帧，以源 in/out tangent 的三次 Hermite 曲线自适应采样成 Godot 浮点轨道；没有重排姿势或用统一摆动替代。PNG 枢轴按 TextureImporter alignment（含 Gravestone 的 BottomCenter）及自定义 pivot 转换，源 PPU 均核对为 100。

原包中 Attack、死亡等预览片段都标记为循环；资源保留原循环标记，战斗播放器将攻击和死亡按完整一次播放并停在尾端，防止重复命中 / 重复死亡。切换状态前恢复原绑定姿态和透明度，再应用当前装备，避免上一动作的弓、盾或鬼魂残留。

Attack 的 OnAttackHit 位于 1.0s；Jump Attack 的 OnProjectileRelease 位于 0.6333s，OnAttackHit 位于 0.8167s。方法轨道转发原事件，实际打击在事件触发后统一结算。远程箭轨迹从释放时刻开始表现；远程仍是原型中的轻量目标结算，不是完整弹道模拟。

## 重建和验证

从正式工程运行：

```powershell
python tools/import_character_maker.py 'E:\zhanggenhua\temp\换皮测试\卡通角色尝试\2D Minimal - Character Maker 1.1.0.unitypackage'
.\RunTests.ps1
```

导入工具依赖本机已有 PyYAML。只读取原包并生成项目自己的 Godot 适配资源，不导入 / 修改原包 C#。

原生动作 9,582 项检查通过，覆盖源曲线与 Godot 实际姿态、一次命中、暂停、状态复位、PNG 枢轴、死亡、最后一击后的死亡与胜利动作。原战斗 30 项检查通过。

临时近景核对使用正式四套场景实例，在相同朝向、时间点查看 Attack 0.500 / 0.917 / 1.000 / 1.167 / 1.833、Jump Attack 0.817、Stun 0.600、Dead1 / Dead2 0.500；这里只做等比放大以检查挂点，没有改图。诊断图片、录制暂存、日志全部位于工程外的本次会话 work 目录，唯一维护来源仍是本正式工程。

## 大剑英雄旋风斩

2026-12-04 用户确定采用修改前的旧版骨骼动作，作为后续技能动作与特效测试基线。正式试斩使用现有 `Skeleton2D`、基础 `AnimationPlayer` 姿势及 `greatsword_sweep_rig.gd` 的 `pose_whirlwind`，动作长 1.24 秒。

旧版辅助来源为 [Michael Games 的 ARPG 示例](https://github.com/michaelmalaska/aarpg-tutorial/blob/main/Player/player.tscn)中的俯视单手剑 `charge_attack`。源动画驱动 `Sprite2D:frame` 的 66–73 帧，仅用于刀路和前后遮挡分析。双手大剑的完整同视角动作主参考仍待核实。

Guts 横版回旋参考试做被用户因视角不符否决。该试做录屏保留在工程外的原对照页，标明已否决及来源，正式角色场景恢复原资源引用。视角匹配遵循 [ADR 0006](.spec/decisions/0006-topdown-action-reference-view.md)。

每个目标每次技能结算一次。结束相位在本物理步结算后清除，避免卡顿跨过结束点时漏击。`tests/hero_tests.gd` 覆盖当前基线的固定剑长与贴图、左右镜像尺寸、回到横扫和待机、正式 Q 输入、连续释放、六个范围内目标各命中一次及跨结束点结算。原横版试做特有的水平刀路和提剑时间断言随该动作退出正式入口而移除，当前测试按恢复后的基线验证。

## 训练假人分件换皮与特效

`RunHeroPrototype.cmd` 当前只展示一个面向玩家角色的假人，继承 `character_3.tscn`，v7沿用原Head（67×52）、Body（44×48）、Chest（78×70）、Shield（52×58）及Sword（120×61）五个槽位，保留原层级、枢轴、offset、影子与 `native_library.tres`。头、衣身、盾按对应原部件＋用户认可母版两图生成；躯干与木剑复用原包。具体输入与导出记录见[来源记录](assets/hero/training/SOURCES.md)。旧木柱和整身假人贴图均已退出当前运行引用；多目标只用于范围伤害回归夹具。

原包没有独立Hit/Hurt，历史Stun前段占位不算受击。用户随后授权自主制作，当前假人和普通士兵共用项目新作`reactions/Hit`，0.30秒非循环，时长读取同一Animation；RESET后播放并回Idle。原分件、装备、形象不变，八条关节轨道只做位置／旋转。来源与实际关键姿势验收见[Hit说明](data/animations/README.md)。原20段和Stun曲线未改；网页在普通列表展示项目新Hit，不恢复project_hurt派生项或专用入口。

修复核验：实际原剑盾兵与假人分别由receive_hit/step_visual驱动，在0.04、0.10、0.20秒比较头、身和持剑节点局部Transform；0.25秒均回Idle，慢放、重复命中和跨帧恢复也在原英雄回归内核验。9张同步捕获覆盖进入、0.10/0.217秒推进、0.233秒退出及0.30/0.50秒待机，由主代理和Terry复看；不把抽样检查称为全动作视觉覆盖。

v4旧造型在原Head和Chest槽位内重画为无耳布包X头、T形草束短袖，现已由无脸布包剑盾v5替代。历史输入和被退回候选见 `generation-prompts-v4.json`，当前五部件输入见 `generation-prompts-v5.json`。源动作对照为同镜头、同相位的原角色与换皮假人，造型审阅不替代动作验收。

英雄的横扫与旧版旋风斩仍用原骨骼、贴图、尺寸和时间轴。`GreatswordTrail` 只记录实际刃路。pixelfx 库的横扫／旋风斩／命中原样例已另外导出校验，尚未替换当前效果，不能将库预览当项目成品。假人仅累计测试伤害，不重复实现护甲或盾牌。

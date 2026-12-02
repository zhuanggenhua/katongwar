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

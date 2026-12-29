# Layer Lab · Enemy Monster

巨蛙玩法使用下方的[河谷巨蛙](#河谷巨蛙)。本次交接不含两套商用怪物原包和批量提取的 100 款样例。需要单独核对样例时，先用已授权的原包运行文末导入器，再查看本地生成的 `previews/index.md`。

两个源包各含不同的 50 个预制体，原始归档保持只读。导入器用 SHA-256 确认包版本。包内路径以 `Assets/Layer Lab/2D Minimal-EnemyMonster/` 为根。

| 原包 | 分件 PNG | 预制体 | 控制器 | 源动画 |
| --- | ---: | ---: | ---: | ---: |
| 2D Minimal - Enemy Monster1.unitypackage | 395 | 50 | 17 | 85 |
| 2D Minimal - Enemy Monster2.unitypackage | 441 | 50 | 17 | 85 |

只提取游戏使用的 `ResourcesData/Sprites` 原图、预制体缩略图与原生动画相关数据。两包相同的样例背景 `_Common/Sample/BG.png`、Unity 演示场景和材质留在原包。缩略图来自每个预制体的 `preview.png`，由 `.gdignore` 排除在 Godot 资源导入之外。

## 分件和动作

- [分件场景](../../scenes/monsters)沿用原预制体名，根据 Transform 父子关系和 SpriteRenderer 层次装配。根为 Node2D，坐标原点为原预制体地面锚点。每 Unity 单位对应 100 像素，Y 轴和绕 Z 轴的角度反向。原图均为单张中心枢轴。
- 根节点的 AnimationPlayer 默认播放 Idle。通过原控制器 GUID 和 AnimatorState 的 Motion 追到 Idle、Walk、Attack、Hit、Dead 五段源动作。源包统一使用 60 Hz，动作各自保留原时长和循环标志。战斗逻辑控制攻击、受击与死亡的结束时刻。
- [动作库](../../data/monsters)按完整轨道内容共享。34 个控制器的 170 段源动作在不同预制体下存在尾巴、翅膀等部件差异，实际生成 57 份库。每个预制体仅绑定现有节点。RESET 和各动作缺省轨道恢复预制体默认值，避免切换时沿用上一段的口型或透明度。
- 连续位置、缩放、旋转与透明度保留源关键时刻并按原采样率求值，Godot 在采样点间线性插值。显隐和换图使用离散键。Attack 动画的 `contact_time` 元数据保存原包第一个事件时间，`event_times` 保留全部事件时间。原包事件没有函数名，伤害由游戏规则处理。

## 河谷巨蛙

两包均无 Frog 或 Toad 预制体。项目自建的[巨蛙场景](../../scenes/monsters/Valley_Frog.tscn)由[Spine 4.2 数据](../characters/valley_frog/spine/valley_frog.json)、[区域表](../characters/valley_frog/spine/valley_frog.atlas)和[单页图集](../characters/valley_frog/spine/valley_frog.png)派生。14 根骨骼和 12 个区域附件使用刚性绑定，近侧前后肢各有两节，远侧脚趾包含在掌部图中。没有网格蒙皮或 IK。

前掌 `palm` 的腕口和 `arm` 重叠，内侧不封黑边。后肢从后向前为 `fold`、`heel`、`thigh`。外缘 `fold` 和后腿 `thigh` 共用 `hip` 骨与淡出时间，屈腿时由后掌遮住内侧描边，蹬开时保留大腿下缘。重切后检查 Attack 29–31 帧的腕踝连接和 Walk 12–33 帧的趾端支撑、腾空轮廓与落脚。

- [蹲姿](../characters/valley_frog/Body.png)提供侧面轮廓、身体和四肢，同时仍作公会头像。[张口原稿](../characters/valley_frog/Attack.png)提供口腔和舌头。[投影](Slime/Shadow.png)来自用户提供的第一包。完整姿势图均不参与战斗换帧。[分件](../characters/valley_frog/spine/images)仅用于 Spine 编辑器。
- 巨蛙的原始造型参考[第一季第二话侧面剧照](https://anibanashi.com/anime/konosuba/episodes/02/)和第一包 Slime_Green 的描边及色块。动作只目视参考[吞咬](https://knowyourmeme.com/photos/1071635-konosuba)和[追逐](https://tenor.com/view/kono-subarashii-sekai-ni-shukufuku-wo-konosuba-aqua-run-away-toad-gif-17375225)的动画片段。原片没有进入项目。游戏按单侧视角、已有战斗节奏和脚点重新编排，未继承史莱姆时间轴。
- [转换脚本](../../scripts/atlas/frog_poses.gd)只支持此资产的单页未旋转图集、线性变换、显隐与淡出键。维护 JSON 和图集后运行下方命令重建原生 Skeleton2D、Bone2D、Sprite2D 和 AnimationPlayer。保留首个 OnAttackHit 的时间，由[战斗适配](../../scripts/atlas/hunt_monster.gd)处理一次命中。地图和野战使用同一场景，世界位移仍由各自玩法处理。

| 动作 | 时长 | 巨蛙表现 |
| --- | ---: | --- |
| Idle | 80/60 秒 | 贴地呼吸、眨眼，循环 |
| Walk | 40/60 秒 | 前掌第 7 帧抬起，后趾第 13 帧蹬离。前掌第 28 帧接地，后掌第 33 帧收回着地 |
| Attack | 35/60 秒 | 第 4 帧张口，第 17 帧前掌着地，第 18 帧咬合，第 24 帧后掌落稳，前掌撤回 |
| Hit | 35/60 秒 | 退缩、抬掌、闭眼 |
| Dead | 90/60 秒 | 趴伏，随后分件淡出 |
| Swallow | 78/60 秒 | 第 20 帧舌尖粘住卫兵，第 36 帧头先进嘴，第 42 帧合口，第 47 帧吞咽，第 68 帧双掌回稳 |

在 Godot 里用 F6 运行[双角色动作场景](../../scenes/monsters/FrogSwallow.tscn)，空格暂停或继续，左右键逐帧，Home 回开头。[场景脚本](../../scripts/atlas/frog_swallow.gd)从转换后的动画读取 `TongueCatch` 和 `MouthClosed` 时刻。胸甲跟随舌骨尖端，靠近嘴边时由上下颌遮住卫兵，入喉后隐藏。卫兵保留原有的站立和受击动画。两个事件均不结算伤害。

弹射与回卷分别参考[弹舌捕食](https://tenor.com/view/frog-eating-side-eye-catch-gif-11757530)和[蛙类慢镜头](https://tenor.com/view/frog-eat-beetle-tongue-nom-gif-5458458)。[动画片段](https://tenor.com/view/konosuba-frog-gif-22742230)只看得清近处俯身、扣口与遮挡。将三段动作接到同一只侧视巨蛙上时，前掌在第 10 帧离地、第 20 帧接重，后掌在第 21 帧抬起、第 37 帧落稳，前掌在第 46 至 67 帧回收。

双角色场景的巨蛙缩放为 0.84。运行 `RunAtlas.cmd --hunt-field` 进入[草地排练](../../scenes/hunt_rehearsal.tscn)，这里走正式三对三战斗，巨蛙缩放仍为 0.44，普通攻击使用 Attack。Swallow 尚未接入战斗规则。

帧号从 0 起算。动画近景遮住了脚底，另查[前肢与后肢协作的高速摄影图 2](https://pmc.ncbi.nlm.nih.gov/articles/PMC8216972/)、[腾空慢镜头](https://tenor.com/view/frog-jump-fly-gif-11167403)和[扑食慢镜头](https://tenor.com/en-ZA/view/frog-jumping-slow-mo-at-woman-giving-worm-frog-attack-attack-gif-10133382806936707850)。前后掌交接顺序参考动作，具体落点和帧号由游戏侧视姿势确定。回归检查从图集取两掌不透明轮廓，逐帧核对相对地面间隙，另查后趾蹬伸方向和支撑切换。

```powershell
$engine = 'D:/GodotEngine/Godot_v4.7.2-stable_win64_console.exe'
& $engine --headless --path . --log-file "$env:TEMP/FL-frog-import.log" --script res://scripts/atlas/frog_poses.gd -- --no-mcp
& $engine --headless --path . --log-file "$env:TEMP/FL-frog-battle.log" --script res://tests/hunt_battle_tests.gd -- --no-mcp
.\RunAtlas.cmd --check
```

## 重建和校验

在正式工程根目录用 Python 3.11+ 和 PyYAML 运行[导入器](../../tools/import_enemy_monsters.py)。默认重建原包对应的派生资源，加入 `--check` 只读比对。Godot 导入后的回归脚本逐款加载并播放五段动作，检查绑定、事件时刻、旋转类型和局部关键姿势。无界面检查不覆盖实际镜头下的显示效果。

```powershell
$source = 'assets/source_packages/LayerLab'
python -B -X utf8 tools/import_enemy_monsters.py $source --check
$engine = 'D:/GodotEngine/Godot_v4.7.2-stable_win64_console.exe'
& $engine --headless --path . --log-file "$env:TEMP/FL-monster-tests.log" --script res://tests/monster_assets_tests.gd -- --no-mcp
```

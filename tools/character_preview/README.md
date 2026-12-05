# 角色工作台

在工程根目录双击 `StartCharacterPreview.cmd`，把输出地址打开到浏览器：

http://127.0.0.1:8767/

启动器只启动或复用本工程的后台服务，不切换桌面窗口。也可以运行：

```powershell
python -X utf8 tools/character_preview/server.py --ensure
```

引擎不在本机默认位置时附加 `--godot "D:/路径/Godot_console.exe"`。需要Python 3.10+，无需额外Python包。

## 查看

- **全部角色**：正式四兵种、假人、村民、哨兵、英雄，以及溪湾场景已经配置的居民换装。每个角色可单选动作，也可统一选择同名动作。
- **角色动画墙**：点击左侧角色，在统一列表中查看实际动作，没有角色专属播放入口。
- **特效与技能组合**：独立箭矢、命中、格挡、法术、草屑、刀光，以及正式横扫／旋风斩与假人命中组合。
- 底部统一播放、暂停、循环、0.25／0.5／1／2倍速、时间轴与前后逐帧；点击命中标记直接跳到该相位。
- 背景、镜像、缩放以及角色／特效显隐用于检查遮挡。角色整段共用固定构图，逐帧不自动重新居中。

默认只显示游戏使用的动作，钓鱼、跳舞等未接入源动作只在勾选“包含未接入动作”后出现。假人和普通士兵新增项目独立Hit，0.30秒非循环，在普通列表查看；原Stun保留为眩晕源动作。原包没有Hit，新Hit是本项目原分件关节曲线，具体参考及来源见[data/animations](../../data/animations/README.md)。英雄只列实际支持的四种动作。溪湾居民注明来源，不替换城镇主入口。

两种试斩组合均只有一个面对英雄的假人，实际命中触发同一新Hit及独立草屑；多目标范围伤害仍在回归测试中验证。不额外导出project_hurt，也不添加专门受击按钮或播放器。

## 正式来源与刷新

`export.gd`实例化正式场景、读取正式兵种资源并在Godot内推进原AnimationPlayer、英雄与试斩逻辑；网页播放导出的贴图、变换、原网格UV、顶点颜色及事件。它不是Spine播放器，也没有在JavaScript重写攻击动作。

`render_effects.gd`在后台透明视口采样正式战场绘制，保留原箭矢、火花和法术表现。采样固定60Hz；假人草屑仍是原四格序列，不能把60Hz采样数称为原图集帧数。组合命中来自正式命中队列。

衍生数据写入Git忽略的 `.cache/character_preview/`。首开或素材变化时需要后台Godot导入／采样，正常重复查看直接使用缓存，不必开编辑器。网页检测到正式文件改变后，点击“刷新素材”。后台失败会显示原因并保留上一份可看版本，不把旧缓存称为最新。每代数据独立，完成校验后再原子发布。

服务仅监听127.0.0.1。若端口被另一个工程占用会报错，不覆盖其他进程。关闭网页不会结束后台服务；停止服务时只结束本工程的 `server.py` 进程。

## 维护与验证

数据协议见[FORMAT.md](FORMAT.md)。新增正式角色或独立玩法需要在导出目录显式登记；不会自动把所有未验证素材包都当成游戏角色。未知的纹理／蒙皮Polygon2D会报告未导出警告，不能冒充完整支持。需要浏览器WebGL渲染真实刀光网格；没有WebGL时明确提示。

```powershell
node --check tools/character_preview/viewer.js
node --test tools/character_preview/viewer.test.cjs
python -m py_compile tools/character_preview/server.py
```

交互参考：[Spine Web Player](https://esotericsoftware.com/spine-player)、[Spine demos](https://esotericsoftware.com/spine-demos#skins)的动作选择、时间轴和速度控制；[DragonBones时间轴文档](https://github.com/dragonbones/loongbones-doc/blob/main/en/editor/ui-dope-sheet.md)的逐帧检查。只借鉴交互，不引入其运行时或替换本项目骨骼。

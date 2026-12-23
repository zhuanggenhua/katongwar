# 旋转刀光与弧形拖尾

## 先找到真正移动的部分

核对同一招、同一次接触的前后连续帧。用握点、杆尾、刃根、刃尖四个标记区分杆轴方向和弯刃所在侧。分开跟踪实体、拖尾头、最亮区域与受击点。实刃已经离开而亮部留在接触侧时，分别驱动两者。停帧遮挡和单张截图只能提供局部证据，标出推断的过渡。

关特效核对原骨架和道具。只改刀光时保留动作，发现方向偏差单独报告。需要修动作时，先按[二维道具转面](../../game-graphics/animation-reference.md#handedness-and-equipment-roles)核对参考。真实 3D 的透视缩短用世界尺寸和第二机位确认。

## 轨迹变成一条有深度的带

- 已有合格的引擎拖尾时，先看当帧网格的形状、挂点和透明度。增强纹理可直接复用。规则回旋可用局部弧带，非规则挥动可沿历史姿态的内外缘各采一排顶点。选择跟随施放者还是保留世界轨迹，防止角色移动被计算两次。
- 下式为规则回旋的起点。O 是空间中心，X、Y 是旋转平面的正交单位轴，N 是法线。先统一到同一局部坐标系，角度沿时间解包。u 从头到尾，v 从内缘到外缘。弧长、宽度与扭转由参考和动作时间决定。

```text
a = headAngle(t) - direction * sweep(t) * u
radial = cos(a)*X + sin(a)*Y
P(u,v) = O + (radius(u,t) + v*halfWidth(u,t))*radial + lift(u,v,t)*N
UV = (u, 0.5*v + 0.5)      # v ∈ [-1, 1]
```

- 使头端中心贴合实际刃缘采样，交替连接两排顶点。换侧视检查真实倾角与翘曲。投影穿过角色时按[前后层规则](3d-vfx.md)合成。只有二维参考时，把纵深标为设计值。随意改观察角不应改变原动作和受击位置。
- 将有效弧段与材料滚动分开。发力时头部跟随，退场从尾部消散，换向时结束上一段或显式建立新段。停帧、倒放、随机跳转从动作时钟重建有效区间。对跨 ±π、连续两圈、左右镜像、突然位移分别测试，避免长弦、断缝或旧轨迹穿屏。

## 选择手调曲面或双挂点采样

固定招式的弧线需要美术夸张时，沿实际动作外沿放少量控制点，建立可编辑曲线和内外两条边。让曲线驱动网格与纵向 UV，改弧度后复查纹理密度。用顶点色或遮罩收掉边界，让流纹和整体擦除独立计时。对照 [Oli McDonald 的制作拆解](https://realtimevfx.com/t/tutorial-for-creating-non-destructive-attack-swipe-meshes-in-maya-maya/11561)与[实机动图](https://realtimevfx.com/uploads/default/original/2X/2/256953625080e28a91bc136465b22bd66ea1fa1d.gif)，留意连续两击的倾角、留白和接触位置。只借用做法。

路径随动作变化时，可从本技能目录运行[双挂点拖尾工具](../scripts/trail_strip.py)。它用于检查轨迹和构造单时刻的三角网格，运行时可按等价规则在引擎重建。无需安装插件。

```sh
python -B scripts/trail_strip.py swing_slash.motion.json --time 0.4083 --start 0.28 --duration 0.09
python -B tests/test_trail_strip.py
```

- 示例输入取自 Maneki 的[公开动作轨道](https://raw.githubusercontent.com/francosae/maneki-vfx/38e2a71403ebbf30bab5836360419b0c7c5a9a32/tests/fixtures/follow/motions/swing_slash.motion.json)，文件需另备，也可用 - 读标准输入。等间隔格式使用 rate 和 tracks 下的三维 pos 扁平数组，默认轨道 blade_base、blade_tip，可用 --inner 和 --outer 改名。
- 自有数据也可用 `{"samples":[{"t":0,"a":[0,0,0],"b":[0,1,0]},{"t":0.1,"a":[1,0,0],"b":[1,1,0]}]}`，对应 --time 0.1 --duration 0.1。a、b 为同空间的内外缘。跳变后的第一条样本加 `"cut":true` 断开上一段。采样不足先加密动作求值，线性插值无法找回漏掉的转圈。
- --time 和 --start 用动作秒数。样例峰速 0.4083 秒对应特效本地 0.1283 秒，--duration 只控制向过去保留的秒数。实际发射结束和整层淡出由调用方控制。按[分层回放](vfx-direction.md)处理事件。
- 输出 indices 为从零开始的三角形索引，vertices 每行是 [x,y,z,U,V,age]。U 从头到尾按两边平均路程归一化，V 已映射到 0 和 1，age 为经过时间除以历史窗口。按 age 淡出，按 U 塑形。需固定纹理密度时用 U 乘 length 再除以单次重复距离。镜像后检查绕序与背面剔除。网格不含材质、镜头遮挡或引擎渲染。

## 纹理配方

可用手绘、程序生成或已有授权控制图。一个可复用的起点是把低频流动、细长丝纹、撕裂阈值打包到 RGB，按线性数据读取，沿 U 平铺。也可用分开的贴图。以下是可调的材质关系，颜色按目标画风选取。

```text
flow = sample(control, (u - speedA*t, y)).r - 0.5
detail = sample(control, (u*repeat + speedB*t, y + warp*flow))
body = softenedBand(y, width(u,t), flow) * headTailMask(u,t)
alpha = body * smoothstep(cutoff(t)-aa, cutoff(t)+aa, detail.b)
color = ramp(edgeDistance, detail.g, contactHighlight(u,t))
```

带宽、尖尾、内锋、外缘和少量游丝分开调。重复噪声从两侧检查接缝，开放弧段端点另做淡出。先关辉光看黑白轮廓，再检查明暗和透明背景。命中闪光、交叉长线与特写光点须有独立依据。查亮部停留时按旋转方向把接触时的相位映射回当前弧段，裁掉已过期相位，不能取绝对角度代替方向。

用 Godot 粒子做旋斩时，先按[PixelFX 旋斩拆解](pixelfx-godot.md#从原样例到项目画面)分开前后弧、闭环亮闪和残迹，再按实际动作重定时。

## 出样与复查

同一播放器提供同帧切换和慢放或步进。逐击记录展开、接触、最大覆盖、回摆、翻面、收势及相邻帧。先看全幅原速，再逐帧查头端偏差、握点、弯刃侧、镜像、边缘与撤销。用[同条件性能比较](3d-vfx.md)决定实时或烘焙。记录制作方式和运行方式，无法从录像断言原作使用某种技术。

## 可核对的外部实现

2026-12-15 按相关文件历史核查。以下是可选技术资料，不依赖安装外部插件。

- Godot 4 的 [Maneki VFX 技能](https://github.com/francosae/maneki-vfx/blob/38e2a71403ebbf30bab5836360419b0c7c5a9a32/skills/maneki-vfx/SKILL.md) 与 [3D 斩击示例](https://github.com/francosae/maneki-vfx/blob/38e2a71403ebbf30bab5836360419b0c7c5a9a32/addons/maneki_vfx/examples/slash_3d.vfx.json)，2026-11-28。对照弧面、沿 U 扫过的遮罩、细纹和消散。JSON 依赖其插件。
- [rng-vfx](https://github.com/MRRengi/rng-vfx/blob/d9b9de3eca5113bb56836b2785659f04caf04a4a/skills/rng-vfx/SKILL.md)，2026-11-29。检查主体优先级、事件节奏和发光控制。
- [Scenario Unity 弧形网格代码](https://github.com/scenario-labs/skills/blob/9ac7861f751aa712cbc98813ac4ead81ff4e073a/skills/game-engines/unity/scenario-unity-vfx/scripts/AgentKit/Vfx/VfxMeshFx.cs)，2026-09-26。对照单网格、UV 控制和尾部擦除。Unity 参数不直接套到其他引擎。

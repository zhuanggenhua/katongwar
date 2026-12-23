# PixelFX 在 Godot 的制作与验收

先用效果 ID 找原样例，按项目机位和画风判断是否适用。固定短击先试离线烘焙，连续变距、受力或绕行先拆层。沿用项目角色、动作和命中事件。仅制作特效时关闭示范角色与附带声音。

## 可重建的工具

[上游源码和 Skill](https://github.com/winkidney/pixelfx-godot/tree/88eeaaf3033987843265eb81f6061510c0dd664d/godot/skills/pixelfx-godot)保存在 `$CODEX_HOME/tools/pixelfx-godot`，两个 Skill 副本共用。仓库根目录包含 JS 原版，godot 是 GDScript 版，godot-particle 是粒子重制版。上游只读。换机可在空目标路径执行以下命令，已有目录先核对仓库和版本。也可通过 --repo 指定独立工具目录。不要把整库放进游戏。

```powershell
$repo = Join-Path $env:CODEX_HOME 'tools/pixelfx-godot'
git clone --no-checkout https://github.com/winkidney/pixelfx-godot.git $repo
git -C $repo checkout --detach 88eeaaf3033987843265eb81f6061510c0dd664d
```

在当前 game-vfx 目录运行[工具](../scripts/pixelfx.py)。需要 Git、Python 3.10+ 和 Godot 4.7 系列，GODOT 或 --godot 指向本机可执行文件。audit 另需 Node 18+ 与 Pillow。输出目录须为项目外的新目录。工具默认用原始参数。

```powershell
$fx = 'scripts/pixelfx.py'
$ids = @('melee/spin-slash','impacts/crit-hit','arcane/arcane-beam')
$dest = Join-Path $env:TEMP ([guid]::NewGuid().ToString())
python -B $fx list slash beam
python -B $fx audit @ids --out "$dest/audit"
python -B $fx gpu-check @ids
```

- **bake / audit** 均产出 PNG、JSON 和 .res。用独立 Godot 进程[重新加载](../scripts/verify_pixelfx.gd)，查帧数、尺寸、帧率、循环和缓存。audit 另按 JSON 帧矩形逐帧比 JS 原始 RGBA，audit.json 标出零基差异帧。Alpha 必须相等，RGB 各通道最大差 1 只算舍入容差，exact 才是完全一致。不要用 JS 已导出的 PNG 代替原始帧，固定版本的 JS 拼图会先对 RGB 乘 Alpha。导入后对亮底、暗底检查光晕和边缘，避免二次预乘。
- **gpu-check** 首次在独立缓存复制并导入粒子工程，检查场景、时间轴、发射器、种子和寿命。缓存由固定版本重建，损坏时用 --cache 指向新的空路径。查看警告并核实尾迹是否被截断。结构检查不能代替 GPU 画面和速度验证。

## 选择运行方式

|场景|做法|重点|
|---|---|---|
|固定短击或重复播放|AnimatedSprite2D 加载 .res，使用 default 动画|centered=false，offset 取 JSON 中 meta.pixelfx.pivot 的负值。原点可能在脚下，另核实际亮核。一次性效果结束后回收|
|重复但需要分色光层|PixelFx2D 的 BAKED 模式|颜色正常混合、光层加法。已合光的图集不再叠一遍光。加载期按实际参数预热|
|持续响应与大量细节|PixelFxParticles2D 或项目自己的材质|先关 sound、show_actor。pixel_view 每实例使用子视口，检查多实例成本和实际像素尺度|
|少量需逐帧改变计算参数|对照 CPU LIVE|先测峰值。持续变化的参数不要逐帧写入缓存键|

以下仅在项目已接入对应插件时使用。缓存区分效果脚本、最终参数、前后层。正反向、调色和随机种子可能分裂缓存。只预热常用组合，区分首次生成和首次纹理上传。清缓存会影响共用方。

```gdscript
var fx := PixelFx2D.new()
fx.effect = "impacts/crit-hit"
fx.flip = facing_left
fx.mode = PixelFx2D.Mode.BAKED
# BOTH 层用空字符串。实际项目把预热移到加载阶段，用相同参数。
PixelFx2D.prebake(fx.effect, fx.fx_options(), "")
fx.free_when_done = true
fx.position = hit_local
add_child(fx)
```

## 从原样例到项目画面

- [旋斩](https://github.com/winkidney/pixelfx-godot/blob/88eeaaf3033987843265eb81f6061510c0dd664d/godot-particle/addons/pixelfx_particles/fx/melee/_spin.gdshader)把倾斜平面分前后，按亮头经过的时间衰减，闭环闪光与断续残迹独立控制。移植到[动作轨迹](3d-slash.md)时用真实挂点替换固定角度，保留局部年龄和深度分层。关闭粒子核对弧面，再沿切向补少量碎屑。原样例是二维着色器。
- [光束](https://github.com/winkidney/pixelfx-godot/blob/88eeaaf3033987843265eb81f6061510c0dd664d/godot-particle/build/fx/arcane/arcane-beam.gd)独立处理发射口、束身、命中和火星。按[光束流程](beam.md)连续拖动端点，固定纹理密度，停发后保留已脱离的粒子。
- 命中短闪按接触帧、局部锚点和消散时长适配。原样例一整轮不等同于项目所需的播放区间。先对齐动作时钟，再看源帧和候选的实际合成。保留采用部分的 LICENSE 和 NOTICE，另查字体、音效许可。

## 同条件性能比较

仅在允许打开图形窗口时执行 `python -B $fx perf @ids --stress 64 --out "$dest/perf"`。依次运行 CPU LIVE、运行时 BAKED 和粒子版。三组 JSON 保留设备与空场数据，compare.csv 列单实例、并发、首轮烘焙的平均和 P95 帧耗时、GPU、绘制次数与显存。GPU 计时为零时核实驱动是否支持。不要把首轮均值当峰值或把显存总量当单效果用量。离线 .res 另在游戏入口测。画面接近后结合目标设备实测选择，后台检查不报 GPU 帧率。

升级时对照上游 JS、GDScript、粒子场景和缓存接口。先在独立目录验证，再更新固定版本、缓存和测试。执行[工具测试](../tests/test_pixelfx.py)，覆盖半透明、容差和性能报告。

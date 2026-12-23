# 实时粒子、材质与网格制作

这是生产流程，不是仅靠审核寻找效果。基础工程知识按问题读取随包rng-vfx原文，不通读所有引擎和风格：

|问题|对应技术资料|
|---|---|
|主形、层次、力度与节奏|[craft](upstream/rng-vfx/references/craft.md)、[elements](upstream/rng-vfx/references/elements.md)|
|运动、消散、拖尾和稳定性|[motion](upstream/rng-vfx/references/motion.md)、[physics](upstream/rng-vfx/references/physics.md)|
|HDR、混合、Bloom和颜色发白|[brightness](upstream/rng-vfx/references/brightness.md)|
|实际渲染实现|[WebGL/three.js](upstream/rng-vfx/references/engines/threejs.md)、[Unity](upstream/rng-vfx/references/engines/unity.md)、[Unreal](upstream/rng-vfx/references/engines/unreal.md)，只选当前引擎|
|轮廓、色块、边缘与纹理|当前认可风格及原文references/styles中的对应文件；anime、stylized、toon等各有不同约束|

## 先确定主运动，再搭实现

按[任务分工](ability-workflow.md)的规格，为每层说清是什么力量推动什么材料。光体发光；烟、灰尘、土石需要遮挡和受光；不能把所有层都做成同样的加色亮雾。用目标游戏距离检查主形和相对尺度，再加细节。视觉作用范围应符合实际命中/状态范围；允许出画是镜头裁剪，不代表可擅自扩大结算范围。

先搭主形及出现/保持/退场，再建立亮芯、色阶、明暗面和发光，之后加前后层、环境交互与次级碎屑，最后处理运动/抗锯齿。爆炸必须呈现参考中膨胀、掀开或解体的传播；普通球变大不自动等于爆炸。几何只可当空间骨架，不能在最终机位仍只读成规则几何。

作者工程可用时先走[源场景复现](3d-to-2d.md)。现效总像错误物件时先追真实网格/粒子/材质，或找实际教程拆解；不要循环换提示词和噪声来猜。

## 每层必须实际配置

|对象|需要落到实现的参数|
|---|---|
|发射器|事件、局部坐标/朝向、burst或rate、种子、数量、分布、速度/加速度、阻力与寿命|
|时间曲线|相对出生年龄的尺寸、亮度、颜色、透明度、拉伸及退出；避免所有层等速淡出|
|材质|使用的贴图/网格/体积数据、UV及滚动/裁剪通道、颜色空间/HDR、预乘约定、混合、软深度和排序|
|交互|目标和地面接触、遮挡、光照/印痕/尘石及适用的冲击反馈；不是所有招式都强加震屏或爆炸|
|接口|当前端点、方向、状态和结束事件；回放可暂停/seek，运行时从游戏事件取时机|

多层可以复用同一资源，以独立旋转、延迟、寿命和前后排序组合；飞行、掌口、命中亮核、冲击片与余烬不烘成一张不可复用的整招图。粒子少、发光强或用了WebGL都不证明关键主体已经实现。

做不出原片关键形变、遮挡和裂解时，回到选型：真实网格/体积、生成控制贴图或[生成序列](flipbook-production.md)分别解决不同问题。用生成灰度贴图驱动UV/裁剪时，空间深度和运动仍由真实网格与事件负责。

## 保持实现诚实

区分CPU逐像素、GPU shader/实例粒子、序列播放和屏幕合成；不能因浏览器流畅就断言算法在GPU，也不能把CPU移植慢归因于引擎不如网页。先复核实际源算法和瓶颈，再在相同画幅、像素数量、层数及视觉范围测量。优化应保留已成立的空间尺寸和层次。

材质/时间可诊断性、透明与曝光检查见[shader复核](realtime-shader.md)，边界见[尺度与画幅](scale-and-framing.md)。最终仍回到[统一验收](visual-review-gate.md)，不能用参数表替代实际成品。

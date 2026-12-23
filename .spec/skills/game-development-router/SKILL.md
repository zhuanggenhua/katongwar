---
name: game-development-router
description: 当游戏任务横跨场景、建筑、相机、动画、素材管线和验证，或需要决定用哪个自有游戏技能时使用。按项目实际入口选择最少的技能，定位独立工具和引擎参考。单一明确任务直接用专项技能。
---

# 游戏开发技能导航

先读取目标工程的工作约束与真实入口。以正式引擎、已认可的角色和美术资产为准。用户只要求分析时先做离线验证，接入时以项目正常入口验收。每次只读取相关行的首选技能，遇到具体问题再查补充资料。

| 请求 | 首选技能 | 交付前检查 |
|---|---|---|
| 同帧黑白底提取透明度 matte | pixel-game-reskin | 检查底图一致性、两次回合成误差与软边 |
| 换皮 reskin、逐帧复核 sequence | pixel-game-reskin，逐帧制作补 sprite-animation | 核对原消费者、源摘要、重复帧、方向与时长 |
| 独立特效图集 flipbook | game-vfx、vfx-flipbook | 按原挂点切格，检查峰值、软透明和事件时机 |
| 整块选址 site | godot-scene-production、game-architecture | 先核可建范围，再核通行与入口 |
| 森林、草地、石群、道路留白 | godot-scene-production | 固定种子与禁放区，检查数量、脚点和视野 |
| 建筑平面、剖面、门洞、楼梯净空 layout | game-architecture、level-design | 量占地和净宽，确认通行端点，实测导航 |
| 可步行建筑、城门、室内重建 building | game-architecture、godot-scene-production | 从同一数据输出平剖，保护通道，换件后核实内外锚点、灯源与实际视线 |
| 纵深相机、俯视指挥、缩放 | game-camera | 锁落点，检查投影高度与遮挡，再测点选 |
| 光照、色调、截图和回归 | godot-visual-validation | 先对齐机位、动作和时间，再比较局部亮度与接地 |
| 军团贴片与动画性能 | godot-mass-units | 检查相位、动作循环、真实可见数与受控负载 |
| 跳字、滚数、参考片节奏 | game-motion | 保留原帧率与关键事件，检查低帧率漏采 |
| Blender 导出和 glTF 导入 | game-asset-pipeline | 先查依赖、尺寸、动作及扩展，再进目标引擎 |
| 2D 瓦片、关卡、AI、测试 | 项目 router 及对应专项技能 | 项目资源规范、上游版本和原入口回归 |

在本技能目录执行以下命令。Python 标准库。优先读项目 .spec/skills，再查 .agents/skills 和用户目录。配合 --project 使用 --project-only 时仅从项目 .spec/skills 解析，打印实际路径供读取。空值表示缺失，退出 2，不会自动安装或执行技能。没有相关任务时不需要运行。

~~~powershell
python -B scripts/route.py camera crowd review --project "$project"
python -B scripts/route.py --help
~~~

**组合示例**　固定角度草地要支持缩放指挥，先取实际相机和代表单位，按 game-camera 采样近、中、远三个状态。画面中的竖直贴片变薄时，对照面向相机、队标两种显示方案，逻辑脚点和选中 ID 保持不变。先用已有原图和数据验证，再在允许的入口核对实际点选。不要为了试镜头重做人物。

仅在需要 Bevy、Blender 或 Three.js 具体接口时查[上游资料与审查记录](references/audit.md)。[文档读取器](scripts/guides.py) 只读本地 ZIP 内的指定文本，未注册额外技能。版本相关做法要与目标工程核对。工程内实现与自动选用规则以用户和项目要求为准。


## 换机与双份维护

在用户技能根目录与项目自己的技能目录各保留实际文件。先在使用范围内修改，再把通用检查、样例与测试同步到另一处，避免把项目角色、审批习惯或特定预览入口覆盖到全局。若项目用 .spec/skills 维护正文，宿主指针继续指向该目录。新增机器直接读取该目录的 SKILL.md，无须依赖原机的联接或盘符。

在本技能目录运行 `python -B scripts/compare_shared.py "<另一份技能根目录>"`。只读对比本批共享内容，文本忽略 CRLF 与 LF 差异；退出 1 代表需逐项核对。换皮和动画入口允许项目定制，检查两处均已链接序列复查；换皮另保留视频、选帧、像素制作三篇不同版本。其他配套文件按相对路径和 SHA-256 对照。两份同时缺少同一文件无法靠互比发现，需要再跑自检。

序列工具本地需 Python 3.11+ 与 Pillow，选址只用标准库。图集与 GIF 复查无需账号。Godot、Aseprite、浏览器、外部模型及 MCP 均按目标工程和实际任务配置。以项目后台渲染授权为准，受限时仅分析已有图像或数据，不运行示例取图。

# 资料与工具入口

以下是已有研究保留的来源，不是本轮已运行或最新兼容性的保证。采用时核实际checkout、帮助、资产许可及能否导出；只读到说明不能称工具已安装或原作者工程已取得。具体生产步骤分别在[实时制作](realtime-production.md)、[pixelfx制作](pixelfx-production.md)与[生成序列](flipbook-production.md)，本页不再维护重复流程。

|资料/工具|解决什么；取得范围|
|---|---|
|[rng-vfx随包原文](upstream/rng-vfx/ORIGINAL-SKILL.md)，[上游](https://github.com/MRRengi/rng-vfx)|实时粒子、材质、物理、亮度、画风与引擎资料已内置，原文及MIT许可保持只读；按问题读取，不要求另装skill。|
|[pixelfx随包原文](upstream/pixelfx/ORIGINAL-SKILL.md)，[上游](https://github.com/patch-gg/pixelfx)|像素特效基线、透明序列与实时复用。只内置说明/许可/NOTICE，完整引擎checkout需另取；Node版本与ffmpeg分支按所用版本确认。|
| [pixelfx-godot](https://github.com/winkidney/pixelfx-godot#use-it) | [固定版本、烘焙、粒子与逐帧对照](pixelfx-godot.md)。工具库与游戏插件分开管理。 |
|[Clean Align Sprite Lane](https://github.com/Sunwood-ai-labs/generate2d-assets-clean-align/blob/a58c289caba0d5670fb0a1c433454d875b5f6f5b/SKILL.md#sprite-lane)|参考驱动独立图集的提示词组织；固定触点采用本包保留原格切分，不盲用逐帧包围盒居中。无需另装该skill。|
|[Agent Sprite Forge FX Image Route](https://github.com/0x0funky/agent-sprite-forge/blob/main/skills/generate2dsprite/references/hibit.md#route-b-the-image-route)|生成分层、统一缩放/挂点的补充资料；例子格数不是强制帧数。|
|[Sprite Sheets规则](https://github.com/Yuki001/game-dev-skills/blob/main/skills/game-image-generation-rules/references/sprite-sheet/sprite-sheets.md)|顺序、几何、时长与打包的补充资料，不替代实际生成和视觉检查。|
|[体积爆炸拆解](https://www.jd.swardson.com/projects/raymarched-explosion.html)|距离场、密度累积与轮廓侵蚀；按目标风格验证，方法可借鉴不等于确认原招式也这样做。|
|[Drawcall VFX资料](https://github.com/drawcall-ai/game-skills/blob/fbd8ab99de342bf33f2693162b2abee3b6f9f72b/skills/vfx/SKILL.md)|层次与预渲染方法候选，不默认安装另一套入口。|
|[Effekseer工作流](https://github.com/kanaworksai-hue/effekseer-vfx-skill)、[SpriteFX](https://github.com/HoangLong256/spritefx)|复杂发射器/专门像素规格的候选，实际使用前核目标平台、工具依赖和导出小样。|
|[GDQuest Laser](https://www.gdquest.com/library/laser_2d/)|可变长度、平铺和端点的技术补参；代码与美术许可分开核。|
|[VSG FX Charge](https://opengameart.org/content/fx-charge)、[PVFX Foundry](https://nerijs.itch.io/pvfx-foundry)|免费素材检索候选，采用前看实际序列、对应文件许可、透明与循环，不把预览或目录声明当成完整包已核验。|

Python切帧器需要Pillow；公开页面图片线索提取器只用标准库。rng-vfx采样脚本需Python Playwright/Chromium及页面window.fx接口，只用于有权限的本地诊断。生图/视频、账户额度和引擎不包含在资料包，按[外部交接](optional-workflows.md)确认实际能力。

需要新方案时沿真实作者仓库、skills目录、文档索引和调用方查证能力、输入输出、依赖、费用与副作用；没有解决当前缺口就不增加安装项。代码、素材、字体、模型及工具的许可各自记录，保留采用部分的来源和NOTICE。

## 补充资料

- [仓库内 skill](https://github.com/patch-gg/pixelfx/tree/main/skills/pixelfx)
- [AUTHORING.md](https://github.com/patch-gg/pixelfx/blob/main/docs/AUTHORING.md)
- [arcane-beam.js](https://github.com/patch-gg/pixelfx/blob/main/src/fx/arcane/arcane-beam.js)
- [NOTICE](https://github.com/patch-gg/pixelfx/blob/main/NOTICE.md)
- [rng-vfx](https://github.com/MRRengi/rng-vfx/tree/main/skills/rng-vfx)
- [agent-sprite-forge](https://github.com/0x0funky/agent-sprite-forge#fx-pixelfx-recommended-or-the-image-route)
- [Godot Line2D](https://docs.godotengine.org/en/stable/classes/class_line2d.html)

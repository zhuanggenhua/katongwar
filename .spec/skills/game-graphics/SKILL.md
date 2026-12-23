---
name: game-graphics
description: >
  Game graphics and visual art reference covering pixel art, sprite creation, character design,
  animation, concept art, tilesets, UI/HUD design, VFX, and art direction. Includes color theory,
  shading techniques, sprite sheet specifications, animation cycles, sub-pixel animation,
  anti-aliasing, outline styles, parallax, lighting, and style guide creation. Tool guidance for
  Aseprite, Pyxel Edit, Piskel, Krita, and Photoshop. Use when creating game art, designing
  characters, directly drawing stick figure sprites and motion, making pixel art, building sprite sheets, animating sprites, creating tilesets,
  designing game UI, establishing art direction, or answering questions about 2D game graphics.
---

# Game Graphics & Visual Art Reference

## 已有游戏的换皮边界

只要求换皮、换图标或改样式时，默认保留原有布局、功能名称、信息层级、交互和解锁关系。仅对用户明确指定重排的页面或组件移动位置。主页入口的位置要求不延伸到子页面。先核对实机模型与用途，再绘制对应的图标，避免主题词取代功能名称。修改后在原画面比例下核对位置、触控区域与状态。

角色换模时，先核对游戏引用的模型、关节、动作和各成长阶段。3D 角色按 Blender 建模与资产检查流程验收，基础体搭建只用于验证比例。检查轮廓、面部、衣物接缝和活动部件，再用实际引擎检查远近视角、动作和成长阶段，记录三角面及材质数量。遵守用户明确指定的建模分工。

## 游戏 UI 位置

固定界面元素的移动直接修改正式场景或实际引用的预制体，让编辑器和成品共用同一布局。不要为了固定坐标引入逐帧更新、运行时补挂或第二套位置来源；检查并清除会覆盖用户已确认布局的旧定位逻辑，保留控件的既有状态和交互。确有屏幕尺寸或安全区适配需求时，优先使用锚点和布局组件，必要时由变化事件驱动。

## 标题文字验收

每次更换游戏标题必须同时检查标题图片和所有显示游戏名的实际界面（包括渠道入口、侧边栏、分享及加载界面）：逐字比对指定文字与最终显示，检查文字使用的实际字体子集、图集和导出资源是否包含每个字符。发现缺字须在既有字体资产中补齐并复验；检查原图及实际显示尺寸的裁切、笔画，并核对导入压缩与实际导出包体。不能只凭源字体、生成结果或 OCR 判断通过。

游戏标题或带字图形先记录用户指定的完整文字及实际字数。涉及项目内文字时，先追踪正式工程中相同用途实际使用的字体：若项目统一使用唯一中文字体，沿用这套字体和已有字体资产，不另引入第二套字体；有多语言或多个既有字体时按实际职责和用户指定范围选择，不仅凭文件名判断。逐字检查现有图集、必要回退及构建设置，并在项目已有字体/图集中补齐缺字，保留原字形、GUID 和引用；不能仅检查源字体包含该字符或依赖运行时动态补字后就宣称完成。缺字修复属于实现工作，而非等用户再次提出。用户明确要求生图时仍按指定生成；图片中的生成字形与工程字体资产分别验收，不能把图片文字当作工程字体已复用或已补字的证据。生成后在原图和游戏实际显示尺寸逐字核对字数、顺序、字形和关键笔画，特别检查易混字的内部结构。生图结果、OCR 或提示词不等于文字正确；缺字、错字或笔画残缺时修正并复验后才能接入和交付。需要可控中文排版时使用已确认的项目字体，同时沿用已确认的视觉风格。将实际采用的资源接入正式工程，并区分静态核对和游戏实机验收。

## Art Production Pipeline

Every game art project follows this flow — scale steps to your scope:

```
1. Art Direction    → Define style, palette, resolution, proportions
2. Concept Art      → Silhouettes, thumbnails, turnarounds, expression sheets
3. Asset Production → Sprites, tiles, UI elements, backgrounds, VFX
4. Animation        → Keyframes, in-betweens, timing, state machines
5. Polish           → Anti-aliasing, sub-pixel animation, particles, lighting
6. Export & Integration → Sprite sheets, atlases, engine import
```

### Visual references and review

#### 火柴人和模块化角色先查原包部件

做换装、修接缝、加槽位或找装扮案例时，先读项目交接里的原包部件索引。按部位、覆盖范围和运动职责检索全包，打开同组素体与带装扮原装，优先看同骨架或同关节链实例。抽查单个基础角色、凭名称猜贴图、只看正面静图都不足以判断原包缺件。没有索引时由 Terry High 先盘点实际原包并核图，建立可复查的部件表；工具或来源不足的条目标待核。

记录候选的原包版本、角色编号、贴图与图集框、实际节点、父骨或蒙皮目标、图层和动画曲线。通过单件显示及开关对照确认职责，检查同相位弯曲、转动、遮挡和接缝。区分整张贴图内的细节、刚性挂件和蒙皮件。不能把可见部位直接推定为独立槽位。

先判断能否直接复用、仅换材质或沿用原挂法重绘，再列出缺项；外搜和生图只补缺项或执行用户明确要求。指定角色原图决定造型，原包决定风格和装配，原动作决定运动。显式指定生成时仍先查原件；缺关键姿态继续遵守停工条件。交付记录用到的原件及未覆盖项，试装不自动升级为全局槽位。

#### 多项目共用原始参考

先锁定制作范围，再追溯原始参考。跨项目复做已选动作时，按用户取舍、源项目实际采用的动作与版本、目标项目进度确定下一项。先记录动作标识、选用依据和对应原始片段。源项目的清单用于查选项，原片用于查表现。源项目未做、用户排除、只供参考或仅留作历史对比的招式均不加入复做队列，除非用户明确重新选用。不得按素材包顺序、参考清晰度或同类招式名称另选动作。

1. 先确定一份共同的原始参考清单。按造型、动作和特效分别列出原文件或原片、版本、帧号或时码、可见细节与缺项。逐项核验后共用这次分析，变更时只复查受影响的原帧。清单存放在哪个工程都不改变来源。
2. 从同一批原始参考分别制作各项目版本。各自的原包决定画风、比例、骨架和蒙皮。任何一个项目的成品、生成候选、导出帧、预览截图、重渲染图及反推线稿都不能充当另一项目或自身的原始参考。重渲染须标注数据来源与用途，只能辅助排查。明确授权复用的部件或动画数据归入实现资源，不能据此认定动作已有依据。
3. 只有完全没有所选动作的可用原始参考时，才停止该动作并报告缺项。有原始动作但局部遮挡、缺少中间帧或刻意跳帧时，继续制作。先按阶段标明可见姿态、接触、重心与遮挡。双手持物时记录能辨认的左右手、前后握点与肩肘腕关系。看不清的部分依据相邻姿态、原骨架和接触约束做最小适配，在线稿和验收记录里区分原帧事实与补足设计。保留有依据的跳变和停帧，不为补齐过程擅自增加动作。
4. 各项目分别画关键姿态线稿，和同相位原始参考并排核对，通过后再绑定、上色、制作特效。各自在实际入口原速、慢放与逐帧验收，分别记录结果。技术测试不能替代视觉核验，项目间不传递通过状态。

用户要求以参考图生成完整战场、再据图搭建关卡时，按[参考图主导的战场地形流程](references/reference-led-battlefield.md)执行：短提示词明确图片职责与全图范围；大形或透视偏离时重新生成，不能在错误底稿上持续微调。

先区分本轮是找形象参考、图生图探索长相，还是为实际素材换皮。前两者可以交完整角色候选；正式换皮才按原素材消费者交付部件／整图／帧。图片在生成调用中分别标为编辑目标、形象参考、画风基准或姿势参考，不能把“传了参考图”称为“已编辑原部件”。具体阶段分流见 [pixel-game-reskin](../pixel-game-reskin/SKILL.md#先区分形象参考与正式换皮)，不因以后需要复用骨架就把当前形象探索自动升级为分件制作。

对此用户的正式分件图生图，按[原件与形象参考两图流程](../pixel-game-reskin/SKILL.md#分件图生图原件与形象参考两张输入)执行；不自行追加生成候选作画风基准。结构兼容与风格一致分别裁决：同一骨架、相同贴图尺寸或动画能播放，不能证明描边、部件相对尺度、色块和细节密度已接上原版。审查必须先看同屏实际尺寸，不以放大后可辨或功能正常代替风格结论。

When retaining an approved character while creating new poses or changing the drawing method, complete the [character identity check](references/character-identity.md) before expanding the animation. Verify a matching dressed pose, body contours and garment structure; matching hair and palette is insufficient. Keep identity, motion, VFX and runtime verdicts separate.

For an existing game, lock the actual asset production/consumption mode before discussing visual similarity. Trace the running scene to its rig, component slots, textures and animation driver. If the user asks to reskin skeletal or separated-part artwork, replace the corresponding component textures in the existing slots; preserve the hierarchy, pivots, offsets, binding/weights and animation timeline unless changing those is explicitly in scope. A newly generated whole character is not a compatible component reskin, even if its appearance seems similar. Whole-character pictures may serve as clearly labelled concepts, never as a substitute runtime deliverable. Do not introduce new visible anatomy or a new rig to accommodate such a picture. Style references guide the component artwork; they do not change the asset mode.

Preserving the rig and slot contract does not freeze the old attachment's silhouette or identity. Repaint the requested object's parts within the compatible canvas and anchor; do not retain human ears, facial features or cape shapes merely because the previous skin had them. Evaluate the assembled requested object as well as the separate attachment files.

When the user asks to keep the original style or make a small change, apply both rules:

1. **Change only what the task needs.** Start from the asset or scene currently used in the project. For an animation change, try its existing parts, pivots, positions, rotations, and timing first. Add visible anatomy, equipment, effects, or substitute artwork only when the user requests that addition. An equipment pivot without artwork stays invisible.
2. **Match the approved visual baseline.** Compare the source and result at the same scale, camera, and action phases. Check proportions, silhouette, outline weight, palette, and level of detail. Check that visible parts and weapon proportions carry through adjacent frames. An earlier experimental edit becomes a baseline only after the user approves it. Use outside references for the specific motion or function they were chosen to illustrate.

For this user's game UI or art redesigns, compare references matching the actual purpose and interaction stage, prioritizing games with a similar style. Recommendation counts follow verified quality: never pad a shortlist to reach three. Show the specific images before implementation and respect an existing selection. In style selection, produce only the representative assets needed to compare options; complete the set after selection. Use the project's approved visual style unless the user specifies otherwise.

Open the specific reference images before designing. For each image you use, record the original image link or file, its source, and the elements it informed, such as camera, layout, silhouette, or palette. Record whether the generator received the image or a text prompt derived from it.

When this user asks for references or rejects the current direction, follow the [reference search procedure](references/reference-research.md). It owns background-only tool selection, source-image research, and Terry High's screening and ranking before handoff. The main agent audits the shortlist and shows actual references. Do not immediately redraw from the same single rejected reference.

Show the actual reference images in the review, with links to open them at full size. For a background replacement, also provide separate before and after shots of the full gameplay viewport at the same camera and game state.

Before producing reference-based art, display the actual selected source images directly in the conversation with their source links and roles. A source list, a document link, a collapsed gallery, or a tool-only inspection does not replace this user-visible reference display. When revising an existing preview, also keep these images visibly paired with the candidate; do not hide the only references behind an accordion.

Lock the requested object's role separately from its appearance and art style. Verify what it does in the actual game flow, then identify the shape features the user explicitly wants. A training target may be a sparring character, such as Hades' Skelly, or a constructed dummy; do not assume it must have a stuffed body. When the user specifically requests a stuffed humanoid, its head, torso and filling cues matter, and a support post alone does not satisfy that request. Functional references do not automatically approve their character design, anatomy or rig. Simplification must preserve the requested identity, and a visually similar generic fighter or controller placeholder does not prove the same gameplay role. Reject the relevant identity mismatch before integration even when technical checks pass.

For a gameplay action cluster, use the approved reference to identify the primary button and map each secondary button by role. Before moving the controls, compare their center offsets from the primary button, relative diameters, visible edge gaps, and margins from the screen edge. Use ratios so the comparison holds across viewport sizes. Preserve deliberate staggering around the primary button when adjusting spacing. Only align buttons into rows or columns when the approved design calls for it. If a layout correction is ambiguous, show the proposed placement on the actual game frame or ask which relationship to change before editing. Check the resulting full gameplay frame at the target aspect ratio, including whether visible circles and touch areas leave room for camera gestures.

For every new or substantially reworked character action, start with [2D action reference search and viewpoint validation](animation-reference.md#2d-action-reference-search), then pass the [action production gates](animation-reference.md#action-production-gates) in order. Match the project's established gameplay camera and character projection when selecting the primary reference. A verified primary motion reference is required before any animation work, including pose studies and prototypes. If none qualifies, report the missing evidence and wait for a reference. For attacks and equipment handling, also check [handedness and equipment roles](animation-reference.md#handedness-and-equipment-roles).

For an animation review, use the [animation acceptance workflow](animation-reference.md#animation-acceptance). A frame-for-frame redraw preserves source poses and holds. Independently generated video keeps its native time and is reviewed for approved design, intended action, internal continuity and a usable loop when required.

For Xubodang, default to [rigged stick figure costumes](animation-reference.md#rigged-stick-figure-costumes). Follow the project's current handoff. Only use the [whole-character generation workflow](animation-reference.md#xubodang-generate-and-edit-workflow) or direct drawing when explicitly requested.
If independently generated Xubodang sprite frames drift during playback, see the [pending hand touch-up trial](animation-reference.md#xubodang-hand-touch-up-of-ai-sprite-sequences-pending).
For Xubodang stick figures using an existing rig, follow [reuse the original rig](animation-reference.md#reuse-the-original-rig) before posing, dressing, or exporting a preview.

## Tool Recommendations

| Task | Primary Tool | Free Alternative |
|------|-------------|-----------------|
| Pixel art & animation | **Aseprite** ($20, one-time) | Piskel (browser), LibreSprite |
| Tileset creation | Aseprite, Pyxel Edit | Piskel, GIMP |
| Concept art / painting | Krita (free), Photoshop | GIMP, MediBang |
| Tile map editing | Tiled, LDtk | Built-in engine editors |
| Sprite sheet packing | TexturePacker | Free alternatives in engines |
| Vector art | Inkscape (free), Illustrator | — |

**Aseprite** is the gold standard for pixel art. Key features: onion skinning, timeline tagging, integrated tilemap editor, palette management, live preview, indexed color mode.

## Pixel Art Fundamentals

### Resolution & Canvas Size

Choose resolution based on target style:

| Style | Sprite Size | Tile Size | Color Count |
|-------|------------|-----------|-------------|
| 8-bit (NES) | 8x8 – 16x16 | 8x8, 16x16 | 4–16 |
| 16-bit (SNES) | 16x16 – 32x32 | 16x16 | 16–32 |
| Hi-bit (modern) | 32x32 – 64x64 | 16x16, 32x32 | 32–256+ |
| HD pixel | 64x64 – 128x128 | 32x32, 64x64 | Unlimited |

Use **power-of-2 dimensions** (16, 32, 64, 128, 256) for GPU texture optimization. Always scale with **integer multiples** (1x, 2x, 4x) using nearest-neighbor filtering.

### Color Palettes

Start limited — constraints drive creativity:

- **Per character**: 4–8 base colors + 2–3 shading levels each
- **Per tile set**: 8–16 colors for visual cohesion
- **Global palette**: Share shadow/highlight colors across all assets

Build palettes with purpose:
1. Pick a **base hue** for the character/element
2. Add **1–2 darker values** for shadows (shift hue toward cool/purple)
3. Add **1 lighter value** for highlights (shift hue toward warm/yellow)
4. Add **accent color** for contrast and focal points
5. Define **outline color** (pure black, dark tone, or selective)

**Hue shifting**: Don't just darken/lighten the same hue. Shift shadows toward blue/purple and highlights toward yellow/orange for richer, more natural color.

### Shading Techniques

| Technique | Description | When to Use |
|-----------|-------------|-------------|
| **Flat** | No shading, base colors only | Minimalist/retro styles |
| **Cel shading** | 2–3 hard-edged value steps | Most pixel art styles |
| **Dithering** | Alternating pixels of two colors | Faux gradients, retro look |
| **Anti-aliased** | Intermediate colors at edges | Smooth curves, large sprites |
| **Sub-pixel** | Color shifts suggesting detail smaller than 1px | Small sprites, animation |

Pick a single **light source direction** (typically top-left at ~45 degrees) and apply consistently across all assets.

### Outline Styles

| Style | Look | Best For |
|-------|------|----------|
| **Black outline** | Strong silhouette, classic pixel art | Small sprites, busy backgrounds |
| **Dark-tone outline** | Softer, uses darker shade of fill color | Larger sprites, painterly feel |
| **Selective outline** | Outline only on exterior/shadow side | Natural look, advanced technique |
| **No outline** | Shapes defined by color contrast alone | Painterly, hi-bit styles |

## Character Design Quick Start

1. **Silhouette first** — Must be recognizable at thumbnail size
2. **Shape language** — Circles = friendly, Squares = sturdy, Triangles = aggressive
3. **Readable at 1x** — If the sprite is 32x32, it must read clearly at 32x32 pixels
4. **Consistent proportions** — Define head-to-body ratio and use across all characters
5. **Color identity** — Each major character gets a distinct primary color

### Standard Character Sprite Sizes

| Game Type | Recommended Size | Notes |
|-----------|-----------------|-------|
| Platformer | 16x16 to 32x32 | Celeste: 16x16, Shovel Knight: 28x32 |
| RPG (top-down) | 16x16 to 24x32 | Stardew Valley: 16x32 |
| Fighting | 48x48 to 128x128 | Larger for detail and animation |
| Strategy | 16x16 to 32x32 | Must read clearly when zoomed out |

## Animation Essentials

### Frame Counts by Action

| Action | Frames | FPS | Notes |
|--------|--------|-----|-------|
| Idle | 2–4 | 4–6 | Subtle breathing/bobbing |
| Walk | 4–8 | 8–10 | 4 for small sprites, 6–8 for larger |
| Run | 6–8 | 10–15 | Faster timing, not necessarily more frames |
| Jump | 3–5 | — | Ascend, peak, descend (often pose-held) |
| Attack | 3–6 | 12–20 | Anticipation → strike → recovery |
| Death | 4–8 | 8–12 | Often non-looping |
| Hurt/Hit | 2–3 | 12–15 | Quick flash or knockback |

### The 12 Principles (Applied to Pixel Art)

Focus on these for 2D games:
- **Squash & Stretch** — Compress on land, elongate on jump
- **Anticipation** — Wind-up before actions (attack pullback)
- **Follow-through** — Hair, cape, weapon continue after body stops
- **Ease in/out** — Slow start and end, fast middle
- **Timing** — Fewer frames = snappy; more frames = fluid
- **Exaggeration** — Push poses beyond reality for game feel

### Sprite Sheet Export Specs

```
Format:      PNG (lossless, alpha channel)
Padding:     1–2px between frames (prevents texture bleed)
Layout:      Horizontal strip or grid
Dimensions:  Power-of-2 total sheet size preferred
Scaling:     Integer only (1x, 2x, 4x) with nearest-neighbor
Mobile alt:  WebP (40% smaller than PNG)
```

Include JSON/XML metadata with frame rectangles and animation definitions for engine import.

## Art Direction & Style Guide

Before creating your second asset, lock down these six pillars:

1. **Resolution** — Sprite and tile pixel dimensions
2. **Palette** — Exact colors (hex codes), max count per asset
3. **Outline rules** — Style, color, thickness
4. **Shading style** — Technique, number of value steps, light direction
5. **Animation timing** — Default FPS, frame counts per action
6. **Proportions** — Head-to-body ratio, limb thickness, stylization level

Create a **calibration asset** (one finished character + one finished tile) as the visual benchmark. All subsequent assets must match this reference.

### Common Style Inconsistencies to Avoid

- Mixing outline styles (black on some sprites, none on others)
- Inconsistent shadow colors or light direction
- Different sprite resolutions in the same scene
- Varying levels of detail between foreground and background
- Mismatched animation frame rates

## Additional Resources

Detailed deep-dives for each topic area:

- [pixel-art-reference.md](pixel-art-reference.md) — Advanced pixel art: dithering patterns, hue shifting, anti-aliasing, sub-pixel animation, color ramps, readability
- [animation-reference.md](animation-reference.md) — Walk/run/attack cycles, state machines, onion skinning, frame timing, directional sprites, animation principles
- [concept-art-reference.md](concept-art-reference.md) — Character turnarounds, expression sheets, silhouette design, shape language, creature design, props and weapons
- [environment-ui-reference.md](environment-ui-reference.md) — Tilesets, autotiling, parallax, lighting, particles, UI/HUD design, backgrounds, VFX

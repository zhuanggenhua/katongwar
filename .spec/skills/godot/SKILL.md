---
name: godot
description: >-
  Godot Engine 4 specialist: architecture patterns, scene/node design, signals,
  resources, autoloads, project settings, export presets, and engine-level decisions.
  Use when working on Godot 4 game projects for: (1) Designing scene/node architecture,
  (2) Deciding between GDScript vs C# vs GDExtension, (3) Setting up autoloads or
  singletons, (4) Configuring project settings or export presets, (5) Reviewing Godot
  code for engine best practices, (6) Any general Godot 4 question.
  Includes bundled engine reference docs for version 4.6 with breaking changes,
  deprecated APIs, current best practices, and module references.
---

# Godot Engine Specialist

## 本用户的后台运行与截图入口

先执行当前工程规定的后台验收入口。工程明确限定工具时，不自行换成其他方式运行或截图。

- 先清点当前实际可用的 Godot MCP、编辑器桥和后台运行／截图能力，核对目标正式工程、引擎版本及运行入口。不要把未经验证或当前不存在的工具名（例如曾写入本节的 `game_player_background`）规定为唯一入口。
- 缺少能力时，先检查本机已安装的 MCP 服务端、目标工程插件及客户端注册；在任务授权范围内完成安装、匹配版本、启用和连接验证。服务端已装但工程未接通，应继续修好连接，不把“工具列表没有某个名称”当作无法验收的最终结论。会话尚未刷新注册时，可以用同一已安装 MCP 的标准协议客户端验证，仍须检查返回的工程和版本。
- 客户端优先维护通用 `godot_live` 服务，由当前聊天工作目录定位工程并使用桥自身的端口发现机制；不要为每个游戏新增专用 MCP 服务。工程内启用桥接插件和客户端注册服务是两件事。只有查明端口碰撞等实际故障后才配置例外，并核对返回工程，避免连接到另一个项目。
- 将命令工具自动审批、MCP 初始化／协议、工程插件连接和引擎运行分别诊断。`exec_command` 在进程启动前返回 `blocked by policy`，不能据此认定 Godot MCP 故障；无详细原因时明确未知，不把换 MCP 当成绕过审批的方法。
- 优先使用已验证不会抢前台的后台 MCP／应用接口。保留用户“不抢前台”的约束：移出屏幕、`--no-focus` 或没有操作桌面键鼠本身不构成证明。需要重启编辑器时保护未保存工作，正常退出，保留其他项目；不得为接通桥强制杀进程。确需占用现有窗口且无已有授权时，按用户的电脑操作规则先取得授权。
- 找参考、更新 skill／文档本身不启动引擎。只有实际验收需要时才运行工程。分别报告资源／行为检查与真实图像、动作、性能验收；无窗口检查、临时副本和旧运行画面不能替代正式入口的新结果。

For game-title or game-name changes, follow `game-title-update` as well: synchronize the homepage title and the active channel's displayed game name unless the user explicitly limits the scope.

This skill provides Godot 4.6 engine expertise: architecture, scene/node patterns,
signals, resources, autoloads, project configuration, and engine best practices.
Bundled reference docs cover breaking changes, deprecated APIs, and post-cutoff
features the model may not know.

## Version Awareness

**CRITICAL**: Training data has a May 2025 cutoff. The bundled references cover
Godot 4.4 through 4.6. Before suggesting any Godot API, read these files:

1. `references/VERSION.md` — current engine version
2. `references/deprecated-apis.md` — avoid deprecated APIs
3. `references/breaking-changes.md` — version-specific changes
4. `references/current-best-practices.md` — new/updated patterns
5. `references/modules/<subsystem>.md` — subsystem-specific reference

Key post-cutoff changes: Jolt Physics default (4.6), D3D12 default on Windows (4.6),
glow before tonemapping (4.6), variadic arguments and @abstract in GDScript (4.5),
stencil buffer and SMAA (4.5), Accessibility via AccessKit (4.5).

When in doubt, prefer APIs documented in the reference files over training data.
For a 4.5 → 4.6 upgrade with rigid skinned characters, check the changed
`MeshInstance3D.skeleton` default and runtime skin binding in
`references/breaking-changes.md`; changing bone poses alone does not prove the
visible mesh is animated.

## Language Decision Guide

| Language | Best For | Avoid For |
|----------|----------|-----------|
| GDScript | Game logic, rapid iteration, scenes, UI, prototyping, 2D | Heavy computation, data processing >1000/frame |
| C# | Complex systems, AI, data processing, unit-tested code | Simple behaviors, scenes needing fast iteration |
| GDExtension | Hot paths >1000/frame, native libs, SIMD, multithreading | Game logic, prototypes, simple behaviors |

Prefer signals over direct cross-language method calls at language boundaries.

## Scene and Node Architecture

- Prefer composition over inheritance — attach behavior via child nodes
- Each scene should be self-contained and reusable
- Use `@onready` for node references, never hardcoded distant paths
- Scenes should have a single root node with a clear responsibility
- Use `PackedScene` for instantiation
- Keep the scene tree shallow — deep nesting causes performance and readability issues
- Maximum inheritance depth: 3 levels after `Node` base class

## Control UI Layout

- Author persistent or static UI controls directly in `.tscn` scenes. Do not
  implicitly create buttons, panels, HUD controls, or other persistent UI in
  script as a convenience; keep their hierarchy, anchors, textures, and layout
  inspectable in the Godot editor. Runtime UI generation is allowed only when
  the user explicitly asks for it, or when the control is genuinely data-driven,
  repeated, or transient and scene-authored nodes would create real duplication.
- When the user supplies UI art or has already placed reference UI in a scene,
  treat that as a request to update the scene-authored nodes directly. Do not
  replace the intended static UI with helper-generated controls such as
  `_add_*_button()` unless the user explicitly asks for dynamic generation.
- Before replacing an existing prompt, hint, or interaction UI, inspect the
  current scene nodes and script call sites that show it. Prefer updating the
  existing node's texture/text/state logic over adding a second parallel prompt
  path; duplicate prompt systems commonly produce repeated labels or stale
  state-specific copy.
- When the requested UI change is a narrow asset swap, preserve the existing
  node hierarchy, anchors, offsets, text style, materials, visibility behavior,
  and script ownership. Change only the requested asset reference and any
  compensating scale needed because the replacement source image has different
  pixel dimensions.
- When Chinese/CJK text wraps in the editor but overflows on mobile, Web, or
  RPK exports, treat it as a text-wrap policy issue before changing font
  assets or SDK code. For the affected `Label`/`RichTextLabel`, prefer
  `TextServer.AUTOWRAP_ARBITRARY`, keep a concrete width constraint, and
  disable `RichTextLabel.fit_content` in fixed-size dialogue boxes unless a
  maximum width is also enforced. Mirror critical wrap settings in the scene
  and in runtime setup when exported instances or cached scenes may diverge.
- For blurry mobile UI text, inspect the entire rendering path: viewport/stretch,
  SubViewport resolution, parent Control scale and font rasterization. Compare
  actual screenshots at matching viewport sizes with a clear page in the same
  project. Enlarging a Control does not automatically increase glyph raster
  resolution; where confirmed, adjust sampling for the affected scaled UI,
  including the project's CJK fallback, while reusing existing fonts. Check
  memory cost and separately drawn text, and verify on the target runtime;
  do not assume one clear compliance page proves all game UI is clear.
- For mobile UI creation, scale changes or reports of blur, make text clarity a
  required review: inspect the full-resolution target-runtime screenshot at
  actual display size, identify each affected text region, and compare it with
  a clear page using the same project font. Trace each region's actual font and
  CJK fallback, font size, viewport and parent scales, raster sampling, and any
  low-resolution intermediate viewport. Check dynamically created or refreshed
  labels and buttons after they are created, plus manually drawn text; a single
  initialization pass over existing controls does not cover later children.
  Reuse project fonts and existing sampling helpers, avoid duplicating font
  assets or creating font resources per frame, and inspect memory/layout impact.
  Verify refreshed states and the real target output; numerical checks alone do
  not establish visual sharpness. For small parameter-only changes, keep checks
  proportional and do not require an unnecessary full device regression run.
- Treat UI positioning as a Godot `Control` layout problem, independent of any platform integration. Use anchors, offsets, containers, and presets to express relationships such as center, bottom-center, and safe margins.
- Ensure a fullscreen `Control` actually fills its `CanvasLayer`/viewport before positioning children. Do not mix logical viewport coordinates with window-pixel coordinates or apply a second scale to a child already affected by project stretch.
- If a control has a theme-derived minimum size, calculate anchors/offsets from its final effective size (`get_combined_minimum_size()`) so minimum-size expansion cannot move it away from the requested anchor.
- When adapting a reference UI, use the reference only to infer the intended visual result and geometry. Do not copy an intermediate hierarchy when a simpler Godot layout produces the same result. Keep geometry and styling as separate decisions, and preserve the target project's existing theme unless a redesign is requested.
- For layout changes, run the relevant scene and inspect an actual screenshot when MCP/debug tooling is available. Validate both the initial frame and the interaction path, including hit area and transitions. Store temporary test captures and diagnostics outside the project in a system or session temporary directory; keep requested deliverables and actual game assets at their designated locations. Before committing, inspect staged files and ignore rules so temporary captures and Godot import sidecars are not committed or uploaded.
- For content that changes size, inspect the complete container hierarchy and sample its size across the transition, not just before and after. A wrapping label temporarily laid out at near-zero width can inflate its minimum height; if a parent copies that minimum into its own size, it can lock in the oversized result. Give wrapped text a meaningful width and verify populated → empty → populated, resizing and scroll states at the target viewport.

### 按钮内激励角标

- 保留原按钮尺寸、位置、样式和点击区域。复用认可的角标，按项目配色调整。普通激励按钮将角标放在原文案左侧。商店购买按钮保留原价格和货币图标，不另加文字。
- 在原按钮内容区用居中的 HBoxContainer 或等效布局，按「激励角标、价格、货币图标」顺序排列，垂直对齐，整组水平居中。按实际内容宽度排版，间隔优先沿用项目小间距，参考 8 个逻辑像素。角标隐藏时收回占位和间距，剩余内容自动居中。图标不拦截点击。避免绝对定位、固定偏移、为角标单独加宽按钮。长价格放不下时在可读范围内适配字号与间距，保留完整数字和分隔符。
- 金币不足可看广告购买时，仅对满足购买条件且余额不足的商品显示角标。余额足够时正常扣款。两种状态都保持可点击，余额、等级或价格变化后立即刷新。锁定、满级遵循原业务规则。
- 从正式 Godot 编辑器运行，检查同一商品余额足够和不足两种状态，覆盖短价、带分隔符的长价及实际最高价。核对角标与文字间距、整组中心、按钮边饰、相邻控件、点击和切换后无残留占位。保留原分辨率全幅截图供对照，明确未测项。Desert Cleaner 验收示例为 2,050、63,300、73,000、400,000，其他项目按自身价格范围选取。

## 临时测试入口

- 用户只要求临时测试按钮时，复用项目现有测试动作和界面，直接保证目标测试环境里能看到、能点击并完成该动作；只处理已经存在的输入冲突。不要顺手扩展成可配置的调试系统、额外多指兼容或重复的全流程验收；仅在用户要求或发现实际缺陷时扩展。临时入口应容易移除，明确它是否进入测试包。

## Naming Conventions

**GDScript**:
- Files: `snake_case.gd` matching `class_name`
- Classes: `PascalCase` (`class_name PlayerCharacter`)
- Functions/variables: `snake_case` (`func calculate_damage()`, `var current_health: float`)
- Constants: `SCREAMING_SNAKE_CASE` (`const MAX_SPEED: float = 500.0`)
- Signals: `snake_case`, past tense (`signal health_changed`, `signal died`)
- Private members: prefix with `_` (`var _internal_state: int`)
- Scenes: `snake_case.tscn` matching root class

**C#**:
- Files: `PascalCase.cs` matching class name
- Classes: `PascalCase`
- Public members: `PascalCase`
- Private fields: `_camelCase`
- Methods: `PascalCase`
- Constants: `PascalCase`
- Signal delegates: `PascalCase + EventHandler`
- Scenes: `PascalCase.tscn`

## Resource Management

- Use `Resource` subclasses for data-driven content (items, abilities, stats)
- Save shared data as `.tres` files, not hardcoded in scripts
- Use `load()` for small resources, `ResourceLoader.load_threaded_request()` for large assets
- For incremental scene loading, separate readiness for the menu, player-critical nearby objects, nearby decoration, and distant or submerged assets. Trace every producer and shared scheduler, including preload barriers and fixed delays; do not assume a sorted list guarantees global priority. Prioritize only work that is actually ready, yield between expensive steps, and verify object-creation order and visible progression from the real entry path. Report menu readiness separately from full scene completion; do not call per-frame deferral true asynchronous loading or claim a device speedup without measuring it.
- Custom resources must implement `_init()` with default values
- Use `resource.duplicate()` for per-instance data; use `duplicate_deep()` for nested trees (4.5+)

## Signals

- Use signals for decoupled communication
- `signal.emit(args)` not `emit_signal("name", args)`
- Connect via `signal.connect(callable)`, never string-based `connect()`
- Check `is_connected()` before connecting or use `CONNECT_ONE_SHOT`
- Always include types in signal declarations
- Prefer `EventBus` (autoload) for global events, direct signals for parent-child

## Autoloads

- Use sparingly — only for truly global systems:
  - `EventBus` — global signal hub
  - `GameManager` — game state (pause, scene transitions)
  - `SaveManager` — save/load system
  - `AudioManager` — music and SFX management
- Autoloads must NOT hold references to scene-specific nodes
- Never use autoloads as a dumping ground for utility functions

## Performance

移动端 3D 项目使用已安装的 `performance-optimization/references/mobile-scene-review.md` 移动端场景检查表（如有）。按正式编辑器入口和目标渲染器分别测量，覆盖满级自动设备与玩家持续操作。

本用户的移动端 3D 游戏及小游戏默认关闭实时投影。检查场景灯光、运行时创建的灯光、画质切换和阴影图集配置，编辑器预览与手机保持一致。保留环境光、直接光照和已有低成本接触暗斑。用户明确要求或玩法依赖动态影子时单独评估。按实际渠道渲染器检查画面，记录同机位绘制调用和帧耗时。

- Minimize `_process()` and `_physics_process()` — disable with `set_process(false)` when idle
- Use `Tween` for animations instead of manual interpolation in `_process()`
- Object pooling for frequently instantiated scenes (projectiles, particles, enemies)
- Use `VisibleOnScreenNotifier2D/3D` to disable off-screen processing
- Use `MultiMeshInstance` for large numbers of identical meshes
- Profile with Godot's built-in profiler and `Performance` singleton

## Common Pitfalls

- Using `get_node()` with long relative paths instead of signals or groups
- Processing every frame when event-driven would suffice
- Not freeing nodes (`queue_free()`) — memory leaks with orphan nodes
- Connecting signals in `_process()` (connects every frame, massive leak)
- Using `@tool` scripts without proper editor safety checks
- Ignoring `tree_exited` signal for cleanup
- Not using typed arrays: `var enemies: Array[Enemy] = []`

## Godot MCP：实际编辑器与版本

如全局技能有 `godot/references/local-mcp.md`，可用于核对本机路径。其他电脑以实际注册和工程约束为准。

- 先确定目标正式工程、已打开的编辑器进程及其实际 Godot 主次版本和可执行文件，再选择 MCP。不要把独立 headless 进程、临时工程或另一版本的结果当作当前编辑器结果，也不要让错误版本打开或改写正式工程。
- 选场景抖音包的资源选择不应无意包含编辑器辅助插件或其运行时文件；按实际导出列表核验。对要求从编辑器导出的任务，MCP 的 headless/临时副本导出只能诊断，不能代替该编辑器入口。当前编辑器未连接时先保留未保存工作，检查插件和端口；不要为建立连接强行结束其他进程。用户已授权为 MCP 接入或工程验证直接重启 Godot；先核对目标工程和进程、备份磁盘配置并尽量正常退出，再在授权范围内完成重启和连接检查，无需每次重复询问。用户不熟悉 Godot，由代理完成后台配置，不把可自动处理的启用步骤推给用户；保护其他项目和正在进行的工作。

## Tooling

**ripgrep for GDScript**: There is no `gdscript` type in ripgrep. `*.gd` files are
registered under the `gap` type. Always use `--glob "*.gd"` or `glob: "*.gd"`
in the Grep tool — `--type gdscript` produces a hard error.

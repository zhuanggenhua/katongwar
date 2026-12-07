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

## Tooling

**ripgrep for GDScript**: There is no `gdscript` type in ripgrep. `*.gd` files are
registered under the `gap` type. Always use `--glob "*.gd"` or `glob: "*.gd"`
in the Grep tool — `--type gdscript` produces a hard error.

extends Node2D
## 大剑试斩场景记录两招对训练假人的实际命中。
const BLADE_DAMAGE: float = 29.0
const SWEEP_RANGE: float = 105.0
const SWEEP_DOT: float = 0.68
const WHIRLWIND_RANGE: float = 86.0
const NEAR_EDGE_PHASE: float = 0.445
const FAR_EDGE_PHASE: float = 0.54
const START: Vector2 = Vector2(383,111)

@export var training_dummy: PackedScene
@export var target_offsets: PackedVector2Array = PackedVector2Array([Vector2(82, 1)])

var _targets: Array[TrainingDummy] = []
var _pending_hits: Dictionary[TrainingDummy, float] = {}
var _attack_origin: Vector2
var _attack_name: String = ""
var _movement_keys: Dictionary[int, bool] = {}
var _time_scale: float = 1.0
var last_hits: int = 0
var last_damage: float = 0.0

@onready var field: LegionBattlefield = $Battlefield
@onready var actors: Node2D = $Actors
@onready var hero: GreatswordHero = $Actors/Hero
@onready var camera: Camera2D = $Camera2D
@onready var status: Label = $HUD/Panel/Status

func _ready() -> void:
    hero.sweep_contact.connect(_resolve_sweep)
    hero.attack_finished.connect(_refresh_result)
    _reset_drill()
    _follow_hero()

func _physics_process(delta: float) -> void:
    var heading: Vector2 = Vector2(
        int(_movement_keys.get(KEY_D,false)) - int(_movement_keys.get(KEY_A,false)),
        int(_movement_keys.get(KEY_S,false)) - int(_movement_keys.get(KEY_W,false)))
    var step_delta: float = delta * _time_scale
    hero.step(heading, step_delta, field)
    # 本步新触发的碎屑从首帧开始，卡帧补步也不会把它直接跳过。
    for target: TrainingDummy in _targets:
        target.face_toward(hero.position)
        target.step_visual(step_delta)
    _apply_pending_hits()
    _follow_hero()

func _follow_hero() -> void:
    camera.position = hero.position + Vector2(78,-12)

func _unhandled_input(event: InputEvent) -> void:
    if DisplayServer.window_get_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS) and event.device != 99:
        return
    if event is InputEventKey:
        var key: Key = event.physical_keycode if event.physical_keycode != 0 else event.keycode
        if key in [KEY_W, KEY_A, KEY_S, KEY_D]:
            _movement_keys[key] = event.pressed
        elif event.pressed and not event.echo:
            if key == KEY_R:
                _reset_drill()
            elif key == KEY_TAB:
                _time_scale = 0.35 if _time_scale == 1.0 else 1.0
                _refresh_result()
            elif key == KEY_Q and hero.begin_whirlwind():
                _queue_whirlwind()
    elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
        var point: Vector2 = get_canvas_transform().affine_inverse() * event.position
        if hero.swing_toward(point):
            status.text = "横扫准备"

func _reset_drill() -> void:
    _pending_hits.clear()
    for target: TrainingDummy in _targets:
        target.free()
    _targets.clear()
    hero.reset_at(START)
    last_hits = 0
    last_damage = 0.0
    _attack_name = ""
    for offset: Vector2 in target_offsets:
        _add_target(offset)
    _refresh_result()

func _add_target(offset: Vector2) -> void:
    var target: TrainingDummy = training_dummy.instantiate()
    target.position = field.closest_formation_slot(START + offset)
    actors.add_child(target)
    target.face_toward(hero.position)
    _targets.append(target)

func _resolve_sweep(origin: Vector2, facing: Vector2) -> void:
    _start_hit_queue("横扫", origin)
    var strike_phase: float = hero.get_sweep_phase()
    for target: TrainingDummy in _targets:
        if not _can_reach(target, SWEEP_RANGE):
            continue
        var bearing: Vector2 = origin.direction_to(target.position)
        if facing.dot(bearing) < SWEEP_DOT:
            continue
        # 在该次朝向的源画面纵深排序；左右镜像仍保留原worldDOWN顺序。
        var source_depth_axis: Vector2 = Vector2(-facing.y, facing.x) * signf(hero.bone_sweep.skeleton.global_transform.determinant())
        var blade_phase: float = lerpf(FAR_EDGE_PHASE, NEAR_EDGE_PHASE, smoothstep(-0.38, 0.38, bearing.dot(source_depth_axis)))
        _pending_hits[target] = maxf(strike_phase, blade_phase)
    _refresh_result()

func _queue_whirlwind() -> void:
    _start_hit_queue("旋风斩", hero.position)
    for target: TrainingDummy in _targets:
        if _can_reach(target, WHIRLWIND_RANGE):
            _pending_hits[target] = hero.whirlwind_contact_phase(target.position - _attack_origin)
    _refresh_result()

func _start_hit_queue(attack_name: String, origin: Vector2) -> void:
    _pending_hits.clear()
    _attack_name = attack_name
    _attack_origin = origin
    last_hits = 0
    last_damage = 0.0

func _can_reach(target: TrainingDummy, reach: float) -> bool:
    return target.position.distance_squared_to(_attack_origin) <= reach * reach and field.walk_segment(_attack_origin, target.position, 0.0)

func _apply_pending_hits() -> void:
    if _pending_hits.is_empty():
        return
    var phase: float = hero.get_attack_phase()
    var previous_hits: int = last_hits
    for target: TrainingDummy in _pending_hits.keys():
        if phase + 0.0001 < _pending_hits[target]:
            continue
        _pending_hits.erase(target)
        target.receive_hit(BLADE_DAMAGE, _attack_origin)
        last_hits += 1
        last_damage += BLADE_DAMAGE
    if last_hits != previous_hits:
        _refresh_result()

func _refresh_result() -> void:
    var playback: String = " · 慢放" if _time_scale < 1.0 else ""
    status.text = ("%s命中 %d　本次假人伤害 %.0f%s" % [_attack_name, last_hits, last_damage, playback]) if not _attack_name.is_empty() else "假人归零　选择挥砍方向" + playback

func _notification(what: int) -> void:
    if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
        _movement_keys.clear()

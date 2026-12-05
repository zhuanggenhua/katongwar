class_name GreatswordHero
extends Node2D
## 大剑试斩沿用士兵的动作时钟，统一由英雄骨架显示。

const SweepRig = preload("res://scripts/greatsword_sweep_rig.gd")
const SPIN_WINDUP: float = 0.16
const SPIN_REVOLUTION: float = 0.84
const SPIN_RECOVERY: float = 0.24
const SPIN_DURATION: float = SPIN_WINDUP + SPIN_REVOLUTION + SPIN_RECOVERY

signal sweep_contact(origin: Vector2, facing: Vector2)
signal attack_finished

@export var movement_speed: float = 146.0
@export var sweep_animation: Animation

var _regiment: LegionRegiment = LegionRegiment.new()
var _spin_elapsed: float = -1.0

@onready var rig: LegionSoldier = $Rig
@onready var bone_sweep: SweepRig = $BoneSweep
@onready var blade_trail: GreatswordTrail = $BladeTrail
@onready var source_body: Node2D = $Rig/Visual/Body
@onready var source_head: Node2D = $Rig/Visual/Body/Head

func _ready() -> void:
    var stats: TroopStats = TroopStats.new()
    stats.shield = 0.0
    stats.speed = movement_speed
    _regiment.stats = stats
    _regiment.initial_count = 1
    rig.visual.hide()
    _install_sweep()
    rig.strike_ready.connect(_on_strike_ready)

func _install_sweep() -> void:
    var library: AnimationLibrary = rig.animation.get_animation_library(&"").duplicate() as AnimationLibrary
    library.remove_animation(&"Attack")
    library.add_animation(&"Attack", sweep_animation)
    rig.animation.remove_animation_library(&"")
    rig.animation.add_animation_library(&"", library)

func reset_at(point: Vector2) -> void:
    position = point
    _spin_elapsed = -1.0
    blade_trail.clear()
    rig.cancel_attack()
    rig.moving = false
    rig.velocity = Vector2.ZERO
    _regiment.facing = Vector2.RIGHT
    rig.initialize(_regiment, Vector2.ZERO, 0)
    _update_sweep_visual()

func step(direction: Vector2, delta: float, field: LegionBattlefield) -> void:
    if _spin_elapsed >= SPIN_DURATION:
        _spin_elapsed = -1.0
    var attacking: bool = _is_attacking()
    var before: Vector2 = position
    if not attacking and not direction.is_zero_approx():
        _move(direction.normalized() * movement_speed * delta, field)
    rig.velocity = (position - before) / delta
    rig.moving = not rig.velocity.is_zero_approx()
    rig.step_visual(delta)
    if _spin_elapsed >= 0.0:
        # 终止相位保留到本步命中队列读取后，下一物理步再清除。
        _spin_elapsed = minf(_spin_elapsed + delta, SPIN_DURATION)
    _update_sweep_visual()
    var edge: PackedVector2Array = bone_sweep.blade_edge_world()
    var cutting: bool = _spin_elapsed >= SPIN_WINDUP and _spin_elapsed <= SPIN_WINDUP + SPIN_REVOLUTION
    if _spin_elapsed < 0.0 and rig.attack_time > 0.0:
        cutting = get_sweep_phase() >= SweepRig.CUT_START and get_sweep_phase() <= SweepRig.CUT_END
    blade_trail.advance(delta, edge[0], edge[1], cutting)
    if attacking and not _is_attacking():
        attack_finished.emit()

func _move(offset: Vector2, field: LegionBattlefield) -> void:
    var horizontal: Vector2 = position + Vector2(offset.x, 0.0)
    if field.terrain_open(horizontal):
        position = horizontal
    var vertical: Vector2 = position + Vector2(0.0, offset.y)
    if field.terrain_open(vertical):
        position = vertical
    if not is_zero_approx(offset.x):
        _regiment.facing = Vector2.LEFT if offset.x < 0.0 else Vector2.RIGHT

func swing_toward(point: Vector2) -> bool:
    if _is_attacking():
        return false
    if absf(point.x - position.x) > 1.0:
        _regiment.facing = Vector2.LEFT if point.x < position.x else Vector2.RIGHT
    _spin_elapsed = -1.0
    # 试斩按挥砍方向筛选目标，由横扫时间轴的接触键触发一次。
    rig.begin_attack(null, 0.0, false)
    _update_sweep_visual()
    return true

func begin_whirlwind() -> bool:
    if _is_attacking():
        return false
    _spin_elapsed = 0.0
    _update_sweep_visual()
    return true

func whirlwind_contact_phase(offset: Vector2) -> float:
    var local_offset: Vector2 = Vector2(-offset.x if _regiment.facing.x < 0.0 else offset.x, offset.y)
    var turn: float = fposmod(local_offset.angle() - bone_sweep.ready_blade_angle(), TAU) / TAU
    return SPIN_WINDUP + turn * SPIN_REVOLUTION

func get_attack_phase() -> float:
    return _spin_elapsed if _spin_elapsed >= 0.0 else get_sweep_phase()

func get_sweep_phase() -> float:
    return rig.animation.current_animation_position

func _is_attacking() -> bool:
    var spinning: bool = _spin_elapsed >= 0.0 and _spin_elapsed < SPIN_DURATION
    return spinning or rig.attack_time > 0.0

func _update_sweep_visual() -> void:
    var facing_left: bool = _regiment.facing.x < 0.0
    if _spin_elapsed >= 0.0:
        var turn: float = clampf((_spin_elapsed - SPIN_WINDUP) / SPIN_REVOLUTION, 0.0, 1.0)
        var stance: float = smoothstep(0.0, SPIN_WINDUP, _spin_elapsed) * (1.0 - smoothstep(SPIN_WINDUP + SPIN_REVOLUTION, SPIN_DURATION, _spin_elapsed))
        bone_sweep.pose_whirlwind(turn, stance, facing_left)
        return
    if rig.attack_time > 0.0:
        bone_sweep.pose_at(get_sweep_phase(), facing_left)
        return
    var walk_phase: float = rig.stride_phase if rig.moving else -1.0
    bone_sweep.pose_locomotion(facing_left, source_body.transform, source_head.transform, walk_phase)

func _on_strike_ready(_strike: LegionStrike) -> void:
    sweep_contact.emit(position, _regiment.facing)

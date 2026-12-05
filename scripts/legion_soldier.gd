class_name LegionSoldier
extends Node2D

signal strike_ready(strike: LegionStrike)

## 项目新作独立Hit，原20动作库和Stun曲线不改；时长以Animation资源为准。
const HIT_REACTION_CLIP: StringName = &"reactions/Hit"

class HitResult:
    var blocked: bool = false
    var broken: bool = false
    var killed: bool = false
    var flank: bool = false

var regiment: LegionRegiment
var health: float = 100.0
var shield: float = 0.0
var alive: bool = true
var cooldown: float = 0.0
var attack_time: float = 0.0
var hit_time: float = 0.0
var moving: bool = false
var slot_index: int = 0
var velocity: Vector2 = Vector2.ZERO
var simulation_position: Vector2 = Vector2.ZERO
var phase: float = 0.0
var tower_height: float = 0.0
var rhythm: float = 0.0
var stride_phase: float = 0.0
var melee_focus: LegionSoldier
var melee_scan_delay: float = 0.0
var melee_windup: float = 0.0
var melee_in_contact: bool = false
var melee_charge: bool = false
var incoming_melee: int = 0
var path: PackedVector2Array = PackedVector2Array()
var path_goal: Vector2 = Vector2.INF
var repath_time: float = 0.0
var attack_target: LegionSoldier
var _pending_strike: LegionStrike
var _state: StringName = &""
var _death_finished: bool = false
var _outcome_clip: StringName = &""
@onready var visual: Node2D = $Visual
@onready var animation: AnimationPlayer = $AnimationPlayer
@onready var hit_reaction: Animation = animation.get_animation(HIT_REACTION_CLIP)
@onready var shield_sprite: Sprite2D = $Visual/HandLeft/Shield
@onready var cape: Sprite2D = $Visual/Body/Chest

func initialize(owner_regiment: LegionRegiment, point: Vector2, index: int) -> void:
    slot_index = index
    regiment = owner_regiment
    health = regiment.stats.health
    shield = regiment.stats.shield
    position = point
    phase = float(index) * 0.41
    rhythm = fposmod(float(index + 1) * 0.618034 + float(owner_regiment.id + 1) * 0.414214,1.0)
    stride_phase = rhythm
    cooldown = fmod(phase, 1.3)
    _play_native(&"Idle")
    animation.advance(rhythm * animation.current_animation_length)

func _apply_appearance() -> void:
    # RESET restores Unity's write-defaults pose; equipment selection stays role-specific.
    for child: Node in visual.find_children("*", "Sprite2D", true, false):
        var sprite: Sprite2D = child
        sprite.visible = sprite.texture != null
    shield_sprite.visible = shield > 0.0 and shield_sprite.texture != null
    $Visual/Mount.visible = false
    $Visual/Tool_Fishing_Point.visible = false
    $Visual/Body.self_modulate = Color(1, 0.81, 0.61, 1)
    $Visual/Body/Head.self_modulate = Color(1, 0.81, 0.61, 1)
    $Visual/Body/Head/Hair.self_modulate = Color(0.46, 0.24, 0.09, 1)
    cape.modulate = Color("a9dfff") if regiment.team == 0 else Color("ffa590")

func _play_native(clip: StringName) -> void:
    animation.play(&"RESET")
    animation.advance(0.0)
    _apply_appearance()
    animation.play(clip)
    animation.advance(0.0)
    _state = clip

func set_melee_focus(target: LegionSoldier) -> void:
    if melee_focus == target:
        return
    if is_instance_valid(melee_focus):
        melee_focus.incoming_melee = maxi(0,melee_focus.incoming_melee - 1)
    melee_focus = target
    melee_in_contact = false
    melee_charge = false
    melee_windup = 0.065 + fposmod(rhythm * 2.89 + 0.31,1.0) * 0.43
    if is_instance_valid(melee_focus):
        melee_focus.incoming_melee += 1

func cancel_attack() -> void:
    attack_time = 0.0
    attack_target = null
    _pending_strike = null
    cooldown = minf(cooldown,0.3)

func set_tower_height(height: float) -> void:
    tower_height = height
    visual.position.y = -height
    z_index = 2 if height > 0.0 else 0
    queue_redraw()

func torso_position() -> Vector2:
    return position + Vector2(0,-23-tower_height)

func begin_attack(target: LegionSoldier, amount: float, ranged: bool, charge: bool = false) -> void:
    if not alive or attack_time > 0.0:
        return
    attack_target = target
    _pending_strike = LegionStrike.new(self, target, amount, ranged, charge)
    var clip: StringName = &"Jump Attack" if charge and not ranged else &"Attack"
    _play_native(clip)
    attack_time = animation.current_animation_length
    cooldown = maxf(attack_time + lerpf(0.08,0.36,rhythm), 1.8 if ranged else 1.15)

func on_native_event(event_name: String) -> void:
    if not alive or _pending_strike == null:
        return
    if (event_name == "OnProjectileRelease" and _pending_strike.ranged) or event_name == "OnAttackHit":
        var strike: LegionStrike = _pending_strike
        _pending_strike = null
        strike_ready.emit(strike)

func finish_battle(won: bool) -> void:
    if not alive:return
    attack_time = 0.0
    _pending_strike = null
    attack_target = null
    _outcome_clip = &"Victory" if won and not regiment.routing else &"Defeat"
    _play_native(_outcome_clip)

func step_visual(delta: float) -> void:
    cooldown = maxf(0.0, cooldown - delta)
    hit_time = maxf(0.0, hit_time - delta)
    if not alive:
        if not _death_finished:
            var remaining: float = animation.current_animation_length - animation.current_animation_position
            animation.advance(minf(delta, maxf(0.0, remaining - 0.00001)))
            _death_finished = remaining <= delta + 0.00002
        return
    if _outcome_clip != &"":
        animation.advance(delta)
        return
    if regiment.routing:
        attack_time = 0.0
        attack_target = null
        _pending_strike = null
        set_melee_focus(null)
    var facing_x: float = regiment.facing.x
    var look_target: LegionSoldier = attack_target if attack_time > 0.0 else melee_focus
    if is_instance_valid(look_target):
        facing_x = position.direction_to(look_target.position).x
    elif moving and velocity.length_squared() > 64.0:
        facing_x = velocity.normalized().x
    if absf(facing_x) > 0.13:
        visual.scale.x = -0.60 if facing_x < 0.0 else 0.60
    if shield_sprite != null:
        shield_sprite.visible = shield > 0.0
    var state: StringName = &"Idle"
    if attack_time > 0.0:
        var step: float = minf(delta, attack_time)
        animation.advance(minf(step, maxf(0.0, animation.current_animation_length - animation.current_animation_position - 0.00001)))
        attack_time = maxf(0.0, attack_time - delta)
        if attack_time <= 0.0:
            _pending_strike = null
        queue_redraw()
        return
    elif hit_time > 0.0:
        state = HIT_REACTION_CLIP
    elif moving:
        state = &"Run" if regiment.routing or regiment.running or regiment.order_text == "冲锋" or regiment.stats.role == TroopStats.Role.RAIDER else &"Walk"
    var gait: bool = state == &"Walk" or state == &"Run"
    if _state != state:
        _play_native(state)
        if gait:
            animation.advance(stride_phase * animation.current_animation_length)
        elif state == &"Idle":
            animation.advance(rhythm * animation.current_animation_length)
    if gait:
        var reference_speed: float = regiment.stats.speed * (1.24 if state == &"Run" else 0.81)
        var playback: float = clampf(velocity.length()/reference_speed * lerpf(0.91,1.09,rhythm),0.69,1.30)
        animation.advance(delta * playback)
        stride_phase = animation.current_animation_position / animation.current_animation_length
    else:
        animation.advance(delta * lerpf(0.92,1.08,rhythm) if state == &"Idle" else delta)
    queue_redraw()

func receive_hit(amount: float, source: Vector2, ranged: bool = false) -> HitResult:
    var result: HitResult = HitResult.new()
    if not alive:
        return result
    var front: bool = regiment.facing.dot(position.direction_to(source)) > 0.45
    var resolved: CombatDamage.Resolution = CombatDamage.resolve(health, shield, amount, front, ranged)
    health = resolved.health
    shield = resolved.shield
    result.flank = resolved.flank
    result.blocked = resolved.blocked
    result.broken = resolved.broken
    if resolved.impact_morale_loss > 0.0:
        regiment.lose_morale(resolved.impact_morale_loss)
    hit_time = hit_reaction.length
    if health <= 0.0:
        alive = false
        set_melee_focus(null)
        attack_target = null
        _pending_strike = null
        _play_native(&"Dead2" if regiment.stats.role == TroopStats.Role.RAIDER else &"Dead1")
        regiment.lose_morale(90.0 / float(regiment.initial_count))
    elif _state == HIT_REACTION_CLIP and attack_time <= 0.0:
        _play_native(HIT_REACTION_CLIP)
    queue_redraw()
    result.killed = not alive
    return result

func _draw() -> void:
    if regiment == null or not alive:
        return
    var color: Color = Color("68d9ee") if regiment.team == 0 else Color("ef977a")
    color.a = 0.85 if regiment.selected else 0.43
    draw_arc(Vector2(0,-tower_height), 12.5, 0.0, TAU, 20, color, 2.0 if regiment.selected else 1.0, true)
    if shield <= 0.0 and regiment.stats.shield > 0.0:
        draw_line(Vector2(7, -13), Vector2(14, -6), Color("ffcc79"), 2.0, true)
        draw_line(Vector2(7, -6), Vector2(14, -13), Color("ffcc79"), 2.0, true)
    if regiment.routing:
        draw_line(Vector2(0, -48), Vector2(0, -72), Color("333a35"), 2.0)
        draw_polygon(PackedVector2Array([Vector2(0, -72), Vector2(17, -68), Vector2(0, -60)]), PackedColorArray([Color.WHITE]))
    if health < regiment.stats.health:
        draw_line(Vector2(-12, -53), Vector2(12, -53), Color("29342c"), 3.0)
        draw_line(Vector2(-12, -53), Vector2(-12 + 24 * maxf(health, 0) / regiment.stats.health, -53), color, 3.0)

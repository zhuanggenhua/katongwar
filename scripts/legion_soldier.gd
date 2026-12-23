class_name LegionSoldier
extends Node2D

signal strike_ready(strike: LegionStrike)

## 项目新作独立Hit，原20动作库和Stun曲线不改；时长以Animation资源为准。
const HIT_REACTION_CLIP: StringName = &"reactions/Hit"

@export_group("Directional attack presentation")
@export var directional_attack_weapon: Node2D
## 可选功能轴挂点；组合武器用实际箭轴/枪管，省略时使用整件贴图的+X轴。
@export var directional_attack_axis: Node2D
@export var directional_attack_event: StringName = &"OnAttackHit"
## 原贴图的既有握点，使用Sprite2D局部坐标；长枪原枢轴即握点。
@export var directional_attack_grip: Vector2 = Vector2.ZERO
## Visual坐标中的纵向架枪偏移，不继承原HandRight准备动作的转动。
@export var directional_attack_vertical_offset: Vector2 = Vector2.ZERO

const CombatState := preload("res://scripts/soldier_combat.gd")
const HitResult := CombatDamage.Resolution

var regiment: LegionRegiment
var combat_state := CombatState.new()
# 共享的 2D、东门和角色预览入口都读取同一份状态。
var health: float:
    get: return combat_state.health
    set(value): combat_state.health = value
var shield: float:
    get: return combat_state.shield
    set(value): combat_state.shield = value
var alive: bool:
    get: return combat_state.alive
var cooldown: float:
    get: return combat_state.cooldown
    set(value): combat_state.cooldown = value
var attack_time: float:
    get: return combat_state.attack_time
    set(value): combat_state.attack_time = value
var hit_time: float:
    get: return combat_state.hit_time
var phase: float:
    get: return combat_state.phase
var rhythm: float:
    get: return combat_state.rhythm
var moving: bool = false
var slot_index: int = 0
var velocity: Vector2 = Vector2.ZERO
var simulation_position: Vector2 = Vector2.ZERO
var tower_height: float = 0.0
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
var _state: StringName = &""
var _death_finished: bool = false
var _outcome_clip: StringName = &""
var _weapon_direction: WeaponDirection2D = WeaponDirection2D.new()
var _directional_rest_grip: Vector2:
    get: return _weapon_direction.rest_grip
var _directional_applied: bool:
    get: return _weapon_direction.applied
@onready var visual: Node2D = $Visual
@onready var animation: AnimationPlayer = $AnimationPlayer
@onready var hit_reaction: Animation = animation.get_animation(HIT_REACTION_CLIP)
@onready var shield_sprite: Sprite2D = $Visual/HandLeft/Shield
@onready var cape: Sprite2D = $Visual/Body/Chest

func initialize(owner_regiment: LegionRegiment, point: Vector2, index: int, initial_health := INF) -> void:
    slot_index = index
    regiment = owner_regiment
    var hp := clampf(initial_health, 0.0, regiment.stats.health)
    combat_state.reset(hp, regiment.stats.shield, regiment.id, index)
    position = point
    attack_target = null
    _death_finished = not alive
    _outcome_clip = &""
    stride_phase = rhythm
    visible = alive
    if not alive:
        return
    _configure_attack_directions()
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
    restore_attack_direction()
    animation.play(&"RESET")
    animation.advance(0.0)
    _apply_appearance()
    animation.play(clip)
    animation.advance(0.0)
    _state = clip

func _configure_attack_directions() -> void:
    if directional_attack_weapon == null:
        return
    _weapon_direction.bind(directional_attack_weapon, visual, directional_attack_grip)
    for clip_name: StringName in animation.get_animation_list():
        var clip: Animation = animation.get_animation(clip_name)
        # 原普通攻击以OnAttackHit结算箭矢，跳跃源动作另有OnProjectileRelease。
        var contact: float = WeaponDirection2D.contact_time(clip, directional_attack_event, &"OnAttackHit")
        if contact < 0.0:
            continue # 没有实际结算事件的源动作，不伪造接触相位。
        _play_native(clip_name)
        animation.seek(contact, true)
        var axis: Vector2 = Vector2.RIGHT if directional_attack_axis == null else directional_attack_weapon.global_transform.affine_inverse().basis_xform(directional_attack_axis.global_transform.x)
        _weapon_direction.register_pose(clip_name, axis)

func supports_attack_direction(clip_name: StringName) -> bool:
    return _weapon_direction.supports(clip_name)

func restore_attack_direction() -> void:
    _weapon_direction.restore()

## 在原动画求值之后调用；再次seek原动画前先restore，保持可逆且不叠加旋转。
func apply_attack_direction(world_direction: Vector2) -> void:
    restore_attack_direction()
    if alive:
        _weapon_direction.vertical_offset = directional_attack_vertical_offset
        _weapon_direction.apply(world_direction, _state)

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
    restore_attack_direction()
    combat_state.stop_attack(true)
    attack_target = null

func set_tower_height(height: float) -> void:
    tower_height = height
    visual.position.y = -height
    z_index = 2 if height > 0.0 else 0
    queue_redraw()

func torso_position() -> Vector2:
    return position + Vector2(0,-23-tower_height)

func begin_attack(target: LegionSoldier, amount: float, ranged: bool, charge: bool = false) -> void:
    var clip: StringName = &"Jump Attack" if charge and not ranged else &"Attack"
    if not combat_state.start_attack(animation.get_animation(clip).length, ranged, true, amount, charge):
        return
    attack_target = target
    _play_native(clip)
    if is_instance_valid(target):
        apply_attack_direction(global_position.direction_to(target.global_position))

func begin_structure_attack(ranged: bool) -> bool:
    if not combat_state.start_attack(animation.get_animation(&"Attack").length, ranged, false):
        return false
    attack_target = null
    _play_native(&"Attack")
    return true

func on_native_event(event_name: String) -> void:
    if event_name not in ["OnProjectileRelease", "OnAttackHit"]:
        return
    if combat_state.take_contact(event_name == "OnProjectileRelease"):
        strike_ready.emit(LegionStrike.new(self, attack_target, combat_state.damage, combat_state.ranged, combat_state.charge))

func finish_battle(won: bool) -> void:
    if not alive:return
    combat_state.stop_attack()
    attack_target = null
    _outcome_clip = &"Victory" if won and not regiment.routing else &"Defeat"
    _play_native(_outcome_clip)

func step_battle(delta: float) -> void:
    if regiment.routing:
        combat_state.stop_attack()
        attack_target = null
        set_melee_focus(null)
    combat_state.tick(delta)
    _present(delta, minf(delta, attack_time))
    combat_state.finish_step(delta)

## 预览、村民和终局只更新姿势，不能推进攻击或触发结算。
func step_visual(delta: float) -> void:
    _present(delta, 0.0)

func _present(delta: float, attack_step: float) -> void:
    restore_attack_direction()
    if not alive:
        if not _death_finished:
            var remaining: float = animation.current_animation_length - animation.current_animation_position
            animation.advance(minf(delta, maxf(0.0, remaining - 0.00001)))
            _death_finished = remaining <= delta + 0.00002
        return
    if _outcome_clip != &"":
        animation.advance(delta)
        return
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
        if attack_step > 0.0:
            animation.advance(minf(attack_step, maxf(0.0, animation.current_animation_length - animation.current_animation_position - 0.00001)))
        if attack_time > attack_step and is_instance_valid(attack_target):
            apply_attack_direction(global_position.direction_to(attack_target.global_position))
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
    var result := combat_state.receive_hit(amount, regiment.facing, position.direction_to(source), ranged,
            hit_reaction.length, regiment.initial_count)
    if not alive and not result.killed:
        return result
    if result.impact_morale_loss > 0.0:
        regiment.lose_morale(result.impact_morale_loss)
    if result.killed:
        set_melee_focus(null)
        attack_target = null
        _play_native(&"Dead2" if regiment.stats.role == TroopStats.Role.RAIDER else &"Dead1")
    elif _state == HIT_REACTION_CLIP and attack_time <= 0.0:
        _play_native(HIT_REACTION_CLIP)
    queue_redraw()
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

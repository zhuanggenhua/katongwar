class_name Full3dUnit
extends CharacterBody3D
## 真正的3D单位：导航和碰撞控制位移，Visual只播放作者原动画。

const BODY_RADIUS: float = 0.34
const BODY_HEIGHT: float = 1.70
const GRAVITY: float = 9.8
const GOAL_EPSILON: float = 0.16

var squad: Full3dSquad
var profile: Full3dUnitProfile
var world: Full3dWorld
var health: float = 100.0
var shield: float = 0.0
var alive: bool = true
var visual: Full3dVisual
var navigator: NavigationAgent3D
var slot_index: int = 0
var phase: float = 0.0
var facing: Vector3 = Vector3.RIGHT
var cooldown: float = 0.0
var attacking: bool = false
var combat_target: Full3dUnit
var _pending_target: Full3dUnit
var _goal: Vector3 = Vector3.INF
var _navigation_revision: int = -1
var _scan_time: float = 0.0
var _repath_time: float = 0.0
var _contact_delay: float = 0.0
var _ring: MeshInstance3D
var _ring_material: StandardMaterial3D

func _ready() -> void:
    assert(squad != null and profile != null and world != null,"3D单位缺少所属编队、内容或会战")
    health = profile.stats.health
    shield = profile.stats.shield
    collision_layer = 2
    collision_mask = 1
    floor_snap_length = 0.4
    var capsule: CapsuleShape3D = CapsuleShape3D.new()
    capsule.radius = BODY_RADIUS
    capsule.height = BODY_HEIGHT
    var collision: CollisionShape3D = CollisionShape3D.new()
    collision.name = "BodyCollision"
    collision.shape = capsule
    collision.position.y = BODY_HEIGHT*0.5
    add_child(collision)
    navigator = NavigationAgent3D.new()
    navigator.name = "NavigationAgent3D"
    navigator.path_desired_distance = GOAL_EPSILON
    navigator.target_desired_distance = GOAL_EPSILON
    navigator.path_max_distance = 2.5
    navigator.radius = BODY_RADIUS
    navigator.height = BODY_HEIGHT
    # 位移由CharacterBody处理；温和分离由World统一计算，避免两套避让互相拉扯。
    navigator.avoidance_enabled = false
    add_child(navigator)
    visual = Full3dSpriteVisual.new() if profile.native_scene != null else Full3dVisual.new()
    visual.name = "Visual"
    visual.profile = profile
    add_child(visual)
    visual.configure(squad.team,phase)
    facing = squad.front
    visual.face_direction(squad.front,TAU)
    visual.set_shield_active(shield > 0.0)
    visual.attack_contact.connect(_on_attack_contact)
    visual.attack_finished.connect(_on_attack_finished)
    _build_selection_ring()
    world.changed.connect(_refresh_ring)
    cooldown = phase*0.8
    _scan_time = phase*0.28

func march_speed() -> float:
    if profile.native_scene != null:
        return profile.stats.speed*1.24*Full3dSquad.WORLD_SCALE
    # 使用原跑步动作的实测脚速，避免把2D像素速度直接移入米制空间造成滑步。
    return profile.run_reference_speed*profile.model_scale*(profile.stats.speed/78.0)

func step(delta: float, navigation_ready: bool, combat_enabled: bool) -> void:
    if not alive:
        velocity.x = 0.0
        velocity.z = 0.0
        _apply_gravity(delta)
        move_and_slide()
        visual.advance(delta)
        return
    if squad.withdrawn:
        hide()
        velocity = Vector3.ZERO
        return
    cooldown = maxf(0.0,cooldown-delta)
    if not combat_enabled or not navigation_ready:
        _move(Vector3.ZERO,delta)
        visual.set_motion(Vector3.ZERO,false)
        _face_toward(squad.front,delta)
        visual.advance(delta)
        return
    if squad.routing:
        combat_target = null
        _pending_target = null
        attacking = false
        visual.cancel_attack()
    elif squad.force_move:
        combat_target = null
    elif not attacking:
        _scan_time -= delta
        var stale: bool = not is_instance_valid(combat_target) or not combat_target.alive or combat_target.squad.withdrawn
        if not stale:
            stale = _flat_distance(global_position,combat_target.global_position) > (attack_reach() if profile.stats.role == TroopStats.Role.ARCHER else world.melee_search_radius)*1.25
        if stale and _scan_time <= 0.0:
            var previous: Full3dUnit = combat_target
            combat_target = world.find_target(self)
            if combat_target != previous:
                _contact_delay = 0.06+phase*0.31
            _scan_time = 0.22+phase*0.19
    if attacking:
        _move(Vector3.ZERO,delta)
        if is_instance_valid(combat_target):
            _face_toward(combat_target.global_position-global_position,delta)
        visual.set_motion(Vector3.ZERO,false)
        visual.advance(delta)
        return
    if is_instance_valid(combat_target) and combat_target.alive and not squad.routing:
        var reach: float = attack_reach()
        if _flat_distance(global_position,combat_target.global_position) <= reach and world.clear_sight(self,combat_target):
            _face_toward(combat_target.global_position-global_position,delta)
            _contact_delay = maxf(0.0,_contact_delay-delta)
            var direction: Vector3 = combat_target.global_position-global_position
            direction.y = 0.0
            var aligned: bool = facing.dot(direction.normalized()) >= 0.65
            if cooldown <= 0.0 and _contact_delay <= 0.0 and aligned:
                _begin_attack(combat_target)
            _move(Vector3.ZERO,delta)
            visual.set_motion(Vector3.ZERO,false)
            visual.advance(delta)
            return
    var goal: Vector3 = squad.slot(slot_index)
    if is_instance_valid(combat_target) and combat_target.alive and profile.stats.role != TroopStats.Role.ARCHER and not squad.routing:
        var to_enemy: Vector3 = combat_target.global_position-global_position
        to_enemy.y = 0.0
        if to_enemy.length() <= world.melee_search_radius:
            goal = combat_target.global_position-to_enemy.normalized()*attack_reach()*0.8
    _follow(goal,delta)
    visual.set_motion(Vector3(velocity.x,0.0,velocity.z),true)
    var heading: Vector3 = Vector3(velocity.x,0.0,velocity.z)
    _face_toward(heading if heading.length_squared() > 0.05 else squad.front,delta)
    visual.advance(delta)

func attack_reach() -> float:
    return profile.stats.reach*Full3dSquad.WORLD_SCALE

func _follow(goal: Vector3,delta: float) -> void:
    var nav_map: RID = navigator.get_navigation_map()
    _repath_time -= delta
    var moved_goal: bool = _goal != Vector3.INF and _goal.distance_to(goal) > 0.7
    var finish_correction: bool = _goal != Vector3.INF and navigator.is_navigation_finished() and _flat_distance(_goal,goal) > GOAL_EPSILON*0.5
    if _goal == Vector3.INF or _navigation_revision != world.navigation_revision or (_repath_time <= 0.0 and (moved_goal or finish_correction)):
        _goal = goal
        _navigation_revision = world.navigation_revision
        _repath_time = 0.30+phase*0.18
        # Recast体素顶面与脚底不一定同高。官方offset把路径点还原到角色脚底，
        # 否则起点的垂直误差会大于path_desired_distance，单位永远无法越过首点。
        var surface: Vector3 = NavigationServer3D.map_get_closest_point(nav_map,global_position)
        navigator.path_height_offset = surface.y-global_position.y
        var target_surface: Vector3 = NavigationServer3D.map_get_closest_point(nav_map,goal)
        navigator.target_position = target_surface
    var desired: Vector3 = Vector3.ZERO
    if not navigator.is_navigation_finished():
        var next: Vector3 = navigator.get_next_path_position()
        var direction: Vector3 = next-global_position
        direction.y = 0.0
        if direction.length_squared() > 0.008:
            var speed: float = march_speed()*(1.15 if squad.routing else 1.0)
            desired = direction.normalized()*speed
            desired += world.separation_velocity(self)*speed*0.45
            # 终点/折点接近时按剩余距离限速；倍速的大物理步长也不会越点往返。
            desired = desired.limit_length(minf(speed,direction.length()/maxf(delta,0.001)))
    if _flat_distance(global_position,goal) <= GOAL_EPSILON:
        desired = Vector3.ZERO
    _move(desired,delta)

func _move(desired: Vector3,delta: float) -> void:
    velocity.x = desired.x
    velocity.z = desired.z
    _apply_gravity(delta)
    move_and_slide()

func _face_toward(direction: Vector3,delta: float) -> void:
    var flat: Vector3 = Vector3(direction.x,0.0,direction.z)
    if flat.length_squared() < 0.0001:
        return
    var yaw: float = rotate_toward(atan2(facing.x,facing.z),atan2(flat.x,flat.z),delta*8.0)
    facing = Vector3(sin(yaw),0.0,cos(yaw))
    visual.face_direction(facing,delta)

func _apply_gravity(delta: float) -> void:
    velocity.y = -0.2 if is_on_floor() else maxf(-12.0,velocity.y-GRAVITY*delta)

func _begin_attack(target: Full3dUnit) -> void:
    _pending_target = target
    attacking = true
    var clip_index: int = (slot_index+world.attack_sequence)%profile.attack_clips.size()
    world.attack_sequence += 1
    var duration: float = visual.play_attack(clip_index)
    cooldown = maxf(duration+0.10+phase*0.27,1.8 if profile.stats.role == TroopStats.Role.ARCHER else 1.15)

func _on_attack_contact() -> void:
    if alive and is_instance_valid(_pending_target) and _pending_target.alive and not squad.routing:
        world.release_strike(self,_pending_target)
    _pending_target = null

func _on_attack_finished() -> void:
    attacking = false

func receive_hit(amount: float,source: Vector3,ranged: bool) -> CombatDamage.Resolution:
    var incoming: Vector3 = source-global_position
    incoming.y = 0.0
    var front: bool = squad.front.dot(incoming.normalized()) > 0.45
    var result: CombatDamage.Resolution = CombatDamage.resolve(health,shield,amount,front,ranged)
    if not alive:
        return result
    health = result.health
    shield = result.shield
    visual.set_shield_active(shield > 0.0)
    squad.lose_morale(result.impact_morale_loss)
    if result.killed:
        alive = false
        attacking = false
        combat_target = null
        _pending_target = null
        collision_layer = 0
        visual.play_death()
        _refresh_ring()
        squad.lose_morale(90.0/float(maxi(1,squad.units.size())))
    elif not attacking:
        visual.play_hit()
    return result

func stop_attack() -> void:
    attacking = false
    _pending_target = null
    combat_target = null
    if is_instance_valid(visual):
        visual.cancel_attack()

func invalidate_move() -> void:
    stop_attack()
    _goal = Vector3.INF
    _scan_time = 0.20+phase*0.15

func _build_selection_ring() -> void:
    _ring = MeshInstance3D.new()
    _ring.name = "SelectionRing"
    var ring_mesh: TorusMesh = TorusMesh.new()
    ring_mesh.inner_radius = 0.43
    ring_mesh.outer_radius = 0.47
    ring_mesh.rings = 16
    ring_mesh.ring_segments = 6
    _ring.mesh = ring_mesh
    _ring.position.y = 0.045
    _ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    _ring_material = StandardMaterial3D.new()
    _ring_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    _ring_material.albedo_color = Color("69d4f4") if squad.team == 0 else Color("ec8f73")
    _ring.material_override = _ring_material
    add_child(_ring)

func _refresh_ring() -> void:
    _ring.visible = alive and not squad.withdrawn
    _ring.scale = Vector3.ONE*(1.13 if squad.selected else 0.86)

static func _flat_distance(a: Vector3,b: Vector3) -> float:
    return Vector2(a.x,a.z).distance_to(Vector2(b.x,b.z))

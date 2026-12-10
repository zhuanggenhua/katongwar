class_name LegionBattle
extends Node2D

signal battle_finished(outcome: Dictionary)

const ArrowTower = preload("res://scripts/arrow_tower.gd")
const TROOPS: Array[TroopStats] = [preload("res://data/shield_guard.tres"), preload("res://data/spears.tres"), preload("res://data/archers.tres"), preload("res://data/raiders.tres")]
const REGIMENT_SIZE: int = 9
const STARTING_FILES: int = 3
const CAMERA_SPEED: float = 720.0
const CAMERA_MAX_ZOOM: float = 1.5

@export var encounter_config: BattleEncounterConfig
@export var battlefield_scene: PackedScene
@export var show_objective_caption: bool = true

var player_team: int = 0
var field: LegionBattlefield
var regiments: Array[LegionRegiment] = []
var soldiers: Array[LegionSoldier] = []
var started: bool = false
var tactical_pause: bool = false
var speed: float = 1.0
var elapsed: float = 0.0
var village_capture_elapsed: float = 0.0
var ai_timer: float = 0.0
var combat_timer: float = 0.0
var ui_timer: float = 0.0
var ended: bool = false
var spell_ready: float = 0.0
var spell_targeting: bool = false
var spell_point: Vector2 = Vector2.ZERO
var spell_flash: float = 0.0
var left_down: bool = false
var right_down: bool = false
var drag_start: Vector2 = Vector2.ZERO
var drag_screen: Vector2 = Vector2.ZERO
var mouse_world: Vector2 = Vector2.ZERO
var mouse_screen: Vector2 = Vector2.INF
var panning: bool = false
var allegiance: BattleAllegiances = BattleAllegiances.new()
var camera_keys: Dictionary[int, bool] = {}
var combat: BattleCombat
var siege_structures: Array[SiegeStructure] = []
var siege_ram: SiegeRam
var structure_orders: Dictionary = {}
var arrow_towers: Array[ArrowTower] = []
var control_groups: Dictionary[int, Array] = {}
var right_append: bool = false
var right_run: bool = false
var last_right_ms: int = -1000
var last_right_point: Vector2 = Vector2.INF
var selection_append: bool = false
var selection_same_type: bool = false
var order_flash: float = 0.0
var order_point: Vector2 = Vector2.ZERO
var order_attack: bool = false
var hover_regiment: LegionRegiment
const UI_FONT: Font = preload("res://assets/fonts/ui.ttc")
var statistics: Dictionary[String, int] = {"attacks": 0, "blocks": 0, "breaks": 0, "flanks": 0, "charges": 0, "arrows": 0, "spells": 0}
@onready var audio: BattleAudio = $BattleAudio
@onready var units: Node2D = $Units
@onready var camera: Camera2D = $Camera2D
@onready var hud: LegionBattleHUD = $HUD
@onready var overlay: LegionTacticalOverlay = $TacticalOverlay

func _ready() -> void:
    if encounter_config != null:
        player_team = encounter_config.player_team
        if encounter_config.battlefield_scene != null:
            battlefield_scene = encounter_config.battlefield_scene
    assert(battlefield_scene != null, "会战缺少战场场景")
    field = battlefield_scene.instantiate() as LegionBattlefield
    assert(field != null, "战场场景必须使用 LegionBattlefield")
    add_child(field)
    move_child(field,0)
    get_viewport().size_changed.connect(_reframe_camera)
    _reframe_camera()
    allegiance.set_relation(0, 1, BattleAllegiances.Relation.HOSTILE)
    combat = BattleCombat.new(field)
    combat.arrow_released.connect(_on_arrow_released)
    combat.hit_resolved.connect(_on_hit_resolved)
    combat.charge_resolved.connect(_on_charge_resolved)
    _spawn_armies()
    for node: Node in get_tree().get_nodes_in_group(&"siege_structure"):
        if node is SiegeStructure and field.is_ancestor_of(node):
            siege_structures.append(node)
            node.bind_field(field)
    if encounter_config != null and encounter_config.has_siege_ram:
        siege_ram = SiegeRam.new()
        siege_ram.name = "SiegeRam"
        units.add_child(siege_ram)
        siege_ram.position = field.layout.spawn_points[4] + Vector2(150, 0)
        siege_ram.configure(field, combat, siege_structures)
    for node: Node in get_tree().get_nodes_in_group(&"arrow_tower"):
        if node is ArrowTower and field.is_ancestor_of(node):
            arrow_towers.append(node)
    hud.start_requested.connect(_start_or_restart)
    hud.pause_requested.connect(_toggle_pause)
    hud.rally_requested.connect(_rally)
    hud.spell_requested.connect(_target_spell)
    hud.regiment_selected.connect(_select_card)
    _select_card(0)
    _announce("部署阶段 · 准备攻城" if encounter_config != null else "部署阶段 · 守住村心，留意上游浅滩", 8.0)
    _refresh_ui()

func _spawn_armies() -> void:
    for team: int in range(2):
        var roster: Array[Dictionary] = []
        if encounter_config != null:
            roster = encounter_config.defender_roster if team == 0 else encounter_config.attacker_roster
        var count: int = roster.size() if not roster.is_empty() else TROOPS.size()
        for kind: int in range(count):
            var entry: Dictionary = roster[kind] if not roster.is_empty() else {}
            var r: LegionRegiment = LegionRegiment.new()
            r.id = regiments.size()
            r.team = team
            r.faction_id = team
            r.controller_id = 0 if team == player_team else 1
            r.stats = entry.get("stats", TROOPS[kind % TROOPS.size()]) as TroopStats
            r.initial_count = int(entry.get("count", REGIMENT_SIZE))
            r.columns = STARTING_FILES
            r.travel_columns = STARTING_FILES
            r.facing = (Vector2.RIGHT if team == 0 else Vector2.LEFT) if encounter_config != null else (Vector2.LEFT if team == 0 else Vector2.RIGHT)
            var start: Vector2 = field.layout.spawn_points[team * TROOPS.size() + (kind % TROOPS.size())]
            r.center = field.deployment_point(team, start, r.facing, r.columns, r.initial_count)
            assert(r.center.is_finite(), "部署区内找不到可用的编队出生位")
            r.desired_facing = r.facing
            r.destination = r.center
            regiments.append(r)
            for i: int in range(r.initial_count):
                var soldier: LegionSoldier = r.stats.visual_scene.instantiate()
                soldier.name = "Soldier_%d_%02d" % [r.id, i]
                units.add_child(soldier)
                r.soldiers.append(soldier)
                # Complete population before querying slot rows.
                soldier.initialize(r, r.center, i)
                var healths: Array = entry.get("health", [])
                if i < healths.size():
                    soldier.health = clampf(float(healths[i]), 0.0, r.stats.health)
                soldier.strike_ready.connect(combat.queue_strike)
                soldiers.append(soldier)
            for i: int in r.soldiers.size():
                r.soldiers[i].position = field.closest_formation_slot(r.slot(i))

func _physics_process(delta: float) -> void:
    _move_camera(delta)
    hud.advance_notice(delta)
    order_flash = maxf(0.0, order_flash - delta)
    hover_regiment = _regiment_at(mouse_world, -1)
    var dt: float = delta * speed if not tactical_pause and not ended else 0.0
    if started:
        elapsed += dt
        spell_ready = maxf(0.0, spell_ready - dt)
        ai_timer -= dt
        if ai_timer <= 0.0:
            _enemy_orders()
            ai_timer = 2.0
    if dt > 0.0:
        for soldier: LegionSoldier in soldiers:soldier.simulation_position=soldier.position
        for r: LegionRegiment in regiments:
            _advance_regiment(r, dt)
        for r: LegionRegiment in regiments:
            _advance_soldiers(r, dt)
        if started:
            if is_instance_valid(siege_ram): siege_ram.step(dt)
            _advance_structure_attacks(dt)
            for tower: ArrowTower in arrow_towers:tower.step(dt)
            combat.advance_projectiles(dt)
            combat.apply_ready_strikes()
            combat_timer -= dt
            if combat_timer <= 0.0:
                _resolve_combat()
                combat_timer = 0.12
            _check_victory(dt)
        spell_flash = maxf(0.0, spell_flash - dt)
        overlay.advance_effects(dt)
    elif ended and not tactical_pause:
        # Combat has stopped, but the last death and the source victory/defeat poses must finish.
        for soldier: LegionSoldier in soldiers:
            if not soldier.regiment.withdrawn:soldier.step_visual(delta * speed)
    ui_timer -= delta
    if ui_timer <= 0.0:
        _refresh_ui()
        ui_timer = 0.12
    queue_redraw()

func _advance_regiment(r: LegionRegiment, dt: float) -> void:
    if r.withdrawn or r.living_count() == 0:return
    var tower: ArrowTower = _tower_for(r)
    if tower != null and (tower.departing or r.routing) and tower.has_members_above_ground():
        r.order_text = "下塔"
        return
    r.charge_cooldown = maxf(0.0, r.charge_cooldown - dt)
    r.repath_time -= dt
    var goal: Vector2 = r.destination
    var speed_factor: float = 1.0
    if r.routing:
        r.rout_time += dt
        r.morale = minf(45.0, r.morale + dt * (2.2 + r.stats.training))
        var exit_zone: Rect2 = field.layout.retreat_zones[r.team]
        goal = exit_zone.get_center()
        speed_factor = 1.3
        if exit_zone.has_point(r.center):
            r.withdrawn = true
            for soldier: LegionSoldier in r.soldiers:
                soldier.set_melee_focus(null)
                soldier.visible = false
            return
        if r.team == 1 and r.rout_time >= 8.0:r.rally()
    elif r.target != null:
        if r.target.withdrawn or r.target.routing or r.target.living_count() == 0:
            r.target = null
            r.destination = r.center
            r.next_command()
        else:
            var own_depth: float = float(ceili(float(maxi(r.layout_count,r.living_count())) / float(maxi(1, r.actual_columns()))) - 1) * 16.0
            var enemy_depth: float = float(ceili(float(maxi(r.target.layout_count,r.target.living_count())) / float(maxi(1, r.target.actual_columns()))) - 1) * 16.0
            var attack_distance: float = 215.0 if r.stats.role == TroopStats.Role.ARCHER else own_depth + enemy_depth + r.stats.reach * 0.50
            var to_enemy: Vector2 = r.center.direction_to(r.target.center)
            goal = r.target.center - to_enemy * attack_distance
            r.desired_facing = to_enemy
            if r.center.distance_to(r.target.center) < attack_distance + 8.0:goal = r.center
            r.order_text = "齐射" if r.stats.role == TroopStats.Role.ARCHER else "接敌"
    var bank_edge: float = field.layout.crossing_margin()
    CrossingNavigation.finish_if_clear(r, bank_edge)
    goal = _route_goal(r,goal)
    CrossingNavigation.prepare(r,field,goal)
    var river_goal: Vector2 = CrossingNavigation.steering_goal(r,regiments,goal,bank_edge)
    var march_goal: Vector2 = _passage_goal(r,river_goal) if r.crossing_phase == 0 else river_goal
    var distance: float = r.center.distance_to(march_goal)
    if not r.routing and not (r.running and r.target==null) and r.engaged_count>0:
        var front_pressure: float = float(r.engaged_count) / float(r.actual_columns())
        speed_factor *= 1.0 - smoothstep(0.0,0.80,front_pressure)
    if r.target != null and r.stats.role != TroopStats.Role.ARCHER and distance>15.0 and distance<180.0 and r.charge_distance>100.0 and r.charge_cooldown<=0.0:
        speed_factor *= 1.3
        r.order_text = "冲锋"
    var movement: float = 0.0
    if distance > 10.0:
        if r.terrain_revision != field.obstruction_revision or r.repath_time <= 0.0 or r.path.is_empty():
            r.path = field.path_to(r.center, march_goal)
            r.repath_time = 0.8
            r.terrain_revision = field.obstruction_revision
        while not r.path.is_empty() and r.center.distance_to(r.path[0]) < 10.0:r.path.remove_at(0)
        if not r.path.is_empty():
            var heading: Vector2 = r.center.direction_to(r.path[0])
            var march_front: Vector2 = heading if distance>60.0 or r.routing else r.desired_facing
            if r.crossing_phase>0:
                var radius: float = Vector2(float(r.actual_columns()-1)*19.0,CrossingNavigation.half_depth(r)).length()
                if r.crossing_phase==2 or distance<75.0 or absf(r.center.x-r.crossing_x)<bank_edge+radius+10.0:march_front=r.crossing_front
            r.facing = r.facing.rotated(clampf(r.facing.angle_to(march_front), -2.3*dt, 2.3*dt)).normalized()
            r.travel_columns = r.crossing_files if r.crossing_phase>0 else _passage_files(r)
            var fatigue: float = 0.65 if r.stamina < 8.0 else 1.0
            var pace: float = (1.40 if r.running else 1.0) * fatigue
            var turning: float = lerpf(0.35,1.0,maxf(0.0,r.facing.dot(heading)))
            var previous: Vector2 = r.center
            var proposed: Vector2 = r.center.move_toward(r.path[0],r.stats.speed*0.78*speed_factor*pace*turning*field.speed_at(r.center)*dt)
            var body: Vector2 = Vector2.ZERO
            var layout_offset: Vector2 = Vector2.ZERO
            for member: LegionSoldier in r.soldiers:
                if member.alive:
                    body+=member.position
                    layout_offset+=r.slot(member.slot_index)-r.center
            body/=float(maxi(1,r.living_count()))
            layout_offset/=float(maxi(1,r.living_count()))
            if (proposed+layout_offset).distance_to(body)<48.0 and field.terrain_open(proposed) and not _yield_narrow_passage(r, proposed, heading):r.center=proposed
            movement = r.center.distance_to(previous)
            r.stamina = maxf(0.0,r.stamina-dt*3.2) if r.running else minf(100.0,r.stamina+dt*1.0)
            if not r.routing and r.target == null:r.order_text = "收窄过隘" if r.travel_columns < r.columns else ("奔跑" if r.running else "行军")
        r.charge_distance += movement
    else:
        var end_front: Vector2 = r.crossing_front if r.crossing_phase>0 else r.desired_facing
        r.facing=r.facing.rotated(clampf(r.facing.angle_to(end_front),-2.6*dt,2.6*dt)).normalized()
        r.travel_columns=r.crossing_files if r.crossing_phase>0 else _passage_files(r)
        r.stamina = minf(100.0,r.stamina+dt*4.0)
        if r.target == null and not r.routing:
            r.order_text = "整队" if not r.settled else "坚守"
            if r.settled and started and r.center.distance_to(r.destination)<14.0:r.next_command()
    if not r.routing and r.charge_cooldown <= 0.0 and movement <= 0.01:
        r.charge_distance = maxf(0.0, r.charge_distance - dt * 12.0)
    r.assign_slots()

func _route_goal(_regiment: LegionRegiment, goal: Vector2) -> Vector2:
    return goal

func _yield_narrow_passage(regiment: LegionRegiment, proposed: Vector2, heading: Vector2) -> bool:
    # 仅在真实障碍构成的窄通道中，让同向友军按前后顺序通过；不记录第二份占用状态。
    var nearby: Array[LegionRegiment] = []
    for other: LegionRegiment in regiments:
        if other == regiment or other.team != regiment.team or other.withdrawn or other.living_count() == 0:
            continue
        if other.center.distance_to(regiment.center) > 135.0 or other.center.distance_to(other.destination) < 20.0:
            continue
        if other.center.direction_to(other.destination).dot(heading) > 0.7:
            nearby.append(other)
    if nearby.is_empty():
        return false
    var sample: Vector2 = proposed + heading * 45.0
    if not field.terrain_open(sample):
        return false
    var side: Vector2 = heading.orthogonal()
    var width: float = 0.0
    for sign: int in [-1, 1]:
        for step: int in range(1, 9):
            if not field.terrain_open(sample + side * float(sign * step * 16)):
                break
            width += 16.0
    if width >= 208.0:
        return false
    for other: LegionRegiment in nearby:
        var lead: float = (other.center - regiment.center).dot(heading)
        if lead > 8.0 or (absf(lead) <= 8.0 and other.id < regiment.id):
            return true
    return false

func _passage_goal(_regiment: LegionRegiment, goal: Vector2) -> Vector2:
    return goal

func _passage_files(regiment: LegionRegiment) -> int:
    return regiment.columns

func _advance_soldiers(r: LegionRegiment, dt: float) -> void:
    var tower: ArrowTower = _tower_for(r)
    var unsettled: int = 0
    r.engaged_count = 0
    for member: LegionSoldier in r.soldiers:member.simulation_position=member.position
    for soldier: LegionSoldier in r.soldiers:
        if not soldier.alive or r.withdrawn:
            if not r.withdrawn:soldier.step_visual(dt)
            continue
        if soldier.tower_height > 0.0:
            soldier.moving = false
            soldier.step_visual(dt)
            continue
        var slot: Vector2 = r.slot(soldier.slot_index)
        var goal: Vector2 = field.closest_formation_slot(tower.approach(soldier,slot) if tower != null else slot)
        if soldier.position.distance_to(goal)>18.0:unsettled+=1
        goal = _local_melee(soldier,r,goal,dt)
        var held: bool = soldier.melee_in_contact or soldier.attack_time>0.0
        var to_goal: float = soldier.position.distance_to(goal)
        soldier.repath_time-=dt
        var desired: Vector2 = Vector2.ZERO
        if not held and to_goal>4.0:
            if soldier.repath_time<=0.0 or soldier.path_goal.distance_to(goal)>20.0:
                soldier.path_goal=goal
                soldier.path=field.path_to(soldier.position,goal)
                soldier.repath_time=0.6+fmod(soldier.phase,0.3)
            while not soldier.path.is_empty():
                var waypoint_distance: float = soldier.position.distance_to(soldier.path[0])
                if waypoint_distance >= 5.0:
                    # Nearby soldiers can share an AStar corner. Move on when the next leg is already clear.
                    if waypoint_distance >= 18.0 or soldier.path.size() < 2 or not field.walk_segment(soldier.position,soldier.path[1],2.0):
                        break
                soldier.path.remove_at(0)
            var next: Vector2 = soldier.path[0] if not soldier.path.is_empty() else goal
            var pace: float = 1.35 if r.routing else (1.40 if r.running and r.stamina>8.0 else 1.0)
            desired=soldier.position.direction_to(next)*minf(r.stats.speed*pace*field.speed_at(soldier.position),soldier.position.distance_to(next)*4.0)
        else:
            soldier.path.clear()
        var separation: Vector2 = Vector2.ZERO
        for other: LegionSoldier in soldiers:
            if other==soldier or not other.alive or other.regiment.withdrawn or other.tower_height>0.0:continue
            var offset: Vector2 = soldier.simulation_position-other.simulation_position
            var distance: float = offset.length()
            if distance>0.01 and distance<23.0:separation+=offset/distance*(23.0-distance)*3.0
        desired+=separation
        soldier.velocity=soldier.velocity.lerp(desired,1.0-exp(-12.0*dt))
        if desired.length()<2.0 and soldier.velocity.length()<3.0:soldier.velocity=Vector2.ZERO
        var previous: Vector2 = soldier.position
        var proposed: Vector2 = previous+soldier.velocity*dt
        if field.terrain_open(proposed):soldier.position=proposed
        else:
            soldier.velocity=Vector2.ZERO
            soldier.repath_time=0.0
        var actual_speed: float = soldier.position.distance_to(previous)/maxf(dt,0.0001)
        soldier.moving=actual_speed>(5.0 if soldier.moving else 15.0)
        soldier.step_visual(dt)
    r.settled=unsettled<=1

func _local_melee(soldier: LegionSoldier, regiment: LegionRegiment, slot: Vector2, dt: float) -> Vector2:
    if not started or regiment.routing or regiment.stats.role == TroopStats.Role.ARCHER or (regiment.running and regiment.target == null):
        soldier.set_melee_focus(null)
        return slot

    var reach: float = regiment.stats.reach
    var attacking: bool = regiment.target != null
    var front_rank: bool = soldier.slot_index < regiment.actual_columns()
    var leash: float = 33.0 if attacking else 13.0
    if not front_rank:
        leash = minf(leash,16.0)
    if regiment.crossing_phase > 0:
        leash = minf(leash,22.0)
    elif attacking:
        # Only the open-field approach loosens the ranks. Corridor slots stay exact.
        var proximity: float = 1.0-smoothstep(135.0,265.0,regiment.center.distance_to(regiment.target.center))
        var depth: float = lerpf(-11.0,11.0,soldier.rhythm)
        var width: float = lerpf(-7.0,7.0,fposmod(soldier.rhythm*1.73+0.42,1.0))
        var offset: Vector2 = regiment.facing*depth + regiment.facing.orthogonal()*width
        var loose_slot: Vector2 = slot + offset*proximity
        if field.terrain_open(loose_slot):
            slot = loose_slot
    var origin: Vector2 = soldier.simulation_position
    var focus: LegionSoldier = soldier.melee_focus
    if not _usable_melee_target(focus,origin,slot,reach,leash):
        soldier.set_melee_focus(null)
        soldier.melee_scan_delay -= dt
        if soldier.attack_time <= 0.0 and soldier.melee_scan_delay <= 0.0:
            focus = _find_melee_target(soldier,slot,reach,leash)
            soldier.set_melee_focus(focus)
            soldier.melee_scan_delay = 0.05 + soldier.rhythm * 0.085
        else:
            focus = null
    if focus == null:
        return slot

    var target_position: Vector2 = focus.simulation_position
    var distance: float = origin.distance_to(target_position)
    if distance <= reach and field.walk_segment(origin,target_position,0.0):
        if not soldier.melee_in_contact:
            # Only a soldier that actually carried momentum into reach can start a charge.
            var drive: float = soldier.velocity.dot(origin.direction_to(target_position))
            soldier.melee_charge = drive >= regiment.stats.speed * 0.50 and regiment.charge_distance > 120.0
        soldier.melee_in_contact = true
        soldier.melee_windup -= dt
        regiment.engaged_count += 1
        if soldier.attack_time <= 0.0 and soldier.cooldown <= 0.0 and soldier.hit_time <= 0.0 and soldier.melee_windup <= 0.0:
            var charge: bool = soldier.melee_charge and not regiment.charge_spent and regiment.charge_cooldown <= 0.0
            soldier.begin_attack(focus,regiment.stats.damage,false,charge)
            soldier.melee_charge = false
        return origin

    soldier.melee_in_contact = false
    var approach: Vector2 = target_position + target_position.direction_to(origin) * maxf(reach * 0.81,22.0)
    var adjustment: Vector2 = (approach-slot).limit_length(leash)
    if not front_rank:
        # A rear file may support sideways. It closes forward as slots open after losses.
        adjustment -= regiment.facing * maxf(0.0,adjustment.dot(regiment.facing)-8.0)
    var aim: Vector2 = slot + adjustment
    if aim.distance_squared_to(target_position) < slot.distance_squared_to(target_position) and field.terrain_open(aim):
        return aim
    return slot

func _usable_melee_target(target: LegionSoldier, origin: Vector2, slot: Vector2, reach: float, leash: float) -> bool:
    if not is_instance_valid(target) or not target.alive or target.regiment.withdrawn or target.tower_height>0.0:
        return false
    var to_target: Vector2 = target.simulation_position
    var distance: float = origin.distance_squared_to(to_target)
    return distance <= reach * reach or (distance <= (reach+leash) * (reach+leash) and slot.distance_squared_to(to_target) < (reach+leash) * (reach+leash))

func _find_melee_target(soldier: LegionSoldier, slot: Vector2, reach: float, leash: float) -> LegionSoldier:
    var chosen: LegionSoldier
    var best: float = INF
    var origin: Vector2 = soldier.simulation_position
    for other: LegionSoldier in soldiers:
        if not allegiance.hostile(soldier.regiment,other.regiment) or not _usable_melee_target(other,origin,slot,reach,leash):
            continue
        var distance: float = origin.distance_squared_to(other.simulation_position)
        var score: float = distance + float(other.incoming_melee * other.incoming_melee) * 110.0
        if distance > reach*reach:
            score += 480.0
        if score < best and field.walk_segment(origin,other.simulation_position,0.0):
            chosen = other
            best = score
    return chosen

func _nearest_enemy(soldier: LegionSoldier, distance: float, needs_sight: bool = false, origin_cover: Rect2 = Rect2()) -> LegionSoldier:
    var result: LegionSoldier = null
    var best: float = distance * distance
    for other: LegionSoldier in soldiers:
        if not other.alive or not other.visible or not allegiance.hostile(soldier.regiment, other.regiment) or other.regiment.withdrawn:
            continue
        var d: float = soldier.position.distance_squared_to(other.position)
        if d >= best:
            continue
        if needs_sight:
            var target_tower: ArrowTower = _tower_for(other.regiment) if other.tower_height > 0.0 else null
            var target_cover: Rect2 = field.obstacle_footprint(target_tower) if target_tower != null else Rect2()
            if not field.clear_shot(soldier.position,other.position,origin_cover,target_cover):
                continue
        best = d
        result = other
    return result

func _resolve_combat() -> void:
    # The ranged volleys retain their group cadence. Melee starts on individual contact.
    for attacker: LegionSoldier in soldiers:
        var regiment: LegionRegiment = attacker.regiment
        if not attacker.alive or regiment.routing or regiment.withdrawn or attacker.cooldown > 0.0 or attacker.attack_time > 0.0:
            continue
        if regiment.stats.role != TroopStats.Role.ARCHER:
            if is_instance_valid(siege_ram) and attacker.melee_focus == null:
                combat.attack_ram(attacker, siege_ram, false)
            continue
        if regiment.target == null and regiment.center.distance_to(regiment.destination) > 18.0:
            continue
        var tower: ArrowTower = _tower_for(regiment)
        if attacker.tower_height > 0.0 and (tower == null or not tower.on_deck(attacker)):
            continue
        if tower != null and tower.boarding(attacker):
            continue
        var from_deck: bool = tower != null and tower.on_deck(attacker)
        var reach: float = regiment.stats.reach+70.0 if from_deck else regiment.stats.reach
        var cover: Rect2 = field.obstacle_footprint(tower) if from_deck else Rect2()
        var target: LegionSoldier = _nearest_enemy(attacker,reach,true,cover)
        if target == null:
            if is_instance_valid(siege_ram): combat.attack_ram(attacker, siege_ram, true, cover)
            continue
        var damage: float = regiment.stats.damage * (0.45 if attacker.position.distance_to(target.position) < 65.0 and not from_deck else 1.0)
        attacker.begin_attack(target,damage,true)

func _tower_for(regiment: LegionRegiment) -> ArrowTower:
    for tower: ArrowTower in arrow_towers:
        if not tower.destroyed and tower.group == regiment:
            return tower
    return null

func _request_occupation(tower: ArrowTower) -> void:
    if tower.destroyed:
        return
    var place: String = tower.fortification_name()
    if not started or ended:
        _announce("开战后可命令弓箭手登%s" % place)
        return
    if tower.group != null:
        _announce("该%s已有编队驻守" % place)
        return
    for regiment: LegionRegiment in selected_regiments():
        if regiment.stats.role != TroopStats.Role.ARCHER:
            continue
        var previous: ArrowTower = _tower_for(regiment)
        if previous != null:
            previous.leave()
            _announce("待弓箭手返回地面后可重新驻守")
            return
        var point: Vector2 = field.closest_formation_slot(tower.staging_point())
        regiment.submit(LegionCommand.create(point,point.direction_to(tower.entrance_point()),regiment.columns))
        tower.begin_occupation(regiment)
        audio.cue(&"order",point)
        _announce("弓箭手前往%s · 容量 %d 人" % [place,tower.capacity()], 2.2)
        return
    _announce("选中弓箭手，再右键%s" % place,2.0)

func _tower_at(point: Vector2) -> ArrowTower:
    for tower: ArrowTower in arrow_towers:
        if tower.hit_test(point):
            return tower
    return null

func _on_arrow_released(origin: Vector2, target: Vector2, flight_time: float, from_tower: bool, ground_origin: Vector2) -> void:
    audio.cue(&"arrow", ground_origin)
    overlay.show_arrow(origin, target, flight_time, from_tower)

func _on_hit_resolved(source: Vector2, impact: Vector2, ranged: bool, result: LegionSoldier.HitResult) -> void:
    audio.cue(&"steel" if result.blocked else &"hit", impact)
    statistics["attacks"] += 1
    if result.blocked:
        statistics["blocks"] += 1
    if result.broken:
        statistics["breaks"] += 1
    if result.flank:
        statistics["flanks"] += 1
    if ranged:
        statistics["arrows"] += 1
    overlay.show_hit(source, impact, result.blocked)

func _on_charge_resolved(defender_title: String, flank: bool) -> void:
    statistics["charges"] += 1
    _announce(("侧背冲锋！" if flank else "正面接战") + " · " + defender_title + " 士气下降", 2.0)

func _enemy_orders() -> void:
    if not siege_structures.is_empty():
        SiegeAI.update(self)
    else:
        preload("res://scripts/enemy_tactics_2d.gd").update(regiments,allegiance,field)

func _structure_at(point: Vector2) -> SiegeStructure:
    for structure: SiegeStructure in siege_structures:
        if not structure.destroyed and structure.hit_test(point): return structure
    return null

func _order_structure(structure: SiegeStructure) -> void:
    if is_instance_valid(siege_ram) and siege_ram.selected and siege_ram.team != structure.team:
        siege_ram.order_attack(structure)
    for regiment: LegionRegiment in selected_regiments():
        if regiment.team == structure.team or regiment.stats.role == TroopStats.Role.ARCHER: continue
        structure_orders[regiment] = structure
        var direction: Vector2 = structure.position.direction_to(regiment.center)
        if direction.is_zero_approx(): direction = Vector2.RIGHT
        var point: Vector2 = field.closest_open(structure.position + direction * (structure.obstacle_size.x * 0.5 + 55.0))
        regiment.submit(LegionCommand.create(point, point.direction_to(structure.position), regiment.columns))

func _advance_structure_attacks(_dt: float) -> void:
    for regiment: LegionRegiment in structure_orders.keys():
        var structure: SiegeStructure = structure_orders[regiment]
        if not is_instance_valid(structure) or structure.destroyed or regiment.routing or regiment.withdrawn:
            structure_orders.erase(regiment)
            continue
        var center: Vector2 = field.to_local(structure.global_position)
        var half: Vector2 = structure.obstacle_size * 0.5
        var multiplier: float = 1.0 if structure.kind == SiegeStructure.Kind.BARRICADE else 0.35
        for soldier: LegionSoldier in regiment.soldiers:
            if not soldier.alive or soldier.cooldown > 0.0 or soldier.attack_time > 0.0 or soldier.tower_height > 0.0:
                continue
            var nearest: Vector2 = center + (soldier.position - center).clamp(-half, half)
            if soldier.position.distance_to(nearest) > regiment.stats.reach + 10.0:
                continue
            combat.damage_structure(structure, regiment.stats.damage * multiplier, regiment.team)
            soldier._play_native(&"Attack")
            soldier.attack_time = soldier.animation.current_animation_length
            soldier.cooldown = maxf(soldier.attack_time + lerpf(0.08, 0.36, soldier.rhythm), 1.15)
            if structure.destroyed: break

func issue_order(point: Vector2, front: Vector2, width: int = 0, attack: LegionRegiment = null, append: bool = false, run: bool = false) -> void:
    var selection: Array[LegionRegiment] = selected_regiments()
    var plan: Array[LegionCommand] = FormationPlanner.translate(selection,point,front,append)
    if width > 0:
        for command: LegionCommand in plan:command.columns = width
    _commit_orders(selection,plan,attack,append,run)

func _commit_orders(selection: Array[LegionRegiment], plan: Array[LegionCommand], attack: LegionRegiment, append: bool, run: bool) -> void:
    if ended:return
    var first_point: Vector2 = Vector2.INF
    for i: int in selection.size():
        var r: LegionRegiment = selection[i]
        var command: LegionCommand = plan[i]
        structure_orders.erase(r)
        command.point = _order_point(r, command, append or attack != null)
        if not command.point.is_finite():
            continue
        if not first_point.is_finite():
            first_point = command.point
        var tower: ArrowTower = _tower_for(r)
        if tower != null and not tower.departing:tower.leave()
        command.target = attack
        command.running = run
        if not started and (append or attack != null):
            if not append:r.commands.clear()
            if r.commands.size()<12:r.commands.append(command)
        else:r.submit(command,append)
    if first_point.is_finite():
        audio.cue(&"order",first_point)
        order_point = first_point
        order_flash = 0.8
        order_attack = attack != null
        _announce(("攻击 · " + attack.stats.title) if attack != null else ("追加路点 · Shift 连续规划" if append else ("奔跑命令 · 注意体力" if run else "编队命令已确认")), 1.8)
    elif not selection.is_empty() and not started:
        _announce("编队放不进部署区，请缩短阵宽", 2.0)

func _order_point(regiment: LegionRegiment, command: LegionCommand, queued: bool) -> Vector2:
    if not started and not queued:
        return field.deployment_point(regiment.team, command.point, command.front, command.columns, regiment.living_count())
    return field.closest_open(command.point)

func _drag_plan() -> Array[LegionCommand]:
    return FormationPlanner.line(selected_regiments(),drag_start,mouse_world)

func selected_regiments() -> Array[LegionRegiment]:
    var selection: Array[LegionRegiment] = []
    for r: LegionRegiment in regiments:
        if r.selected and r.controller_id == 0 and not r.routing and not r.withdrawn and r.living_count() > 0:
            selection.append(r)
    return selection

func _select_card(index: int, append: bool = false) -> void:
    if not append and not (DisplayServer.window_is_focused() and Input.is_key_pressed(KEY_SHIFT)):
        for r: LegionRegiment in regiments: r.selected = false
    var owned: Array[LegionRegiment] = []
    for regiment: LegionRegiment in regiments:
        if regiment.controller_id == 0: owned.append(regiment)
    if index >= 0 and index < owned.size(): owned[index].selected = true
    _refresh_ui()

func _unhandled_input(event: InputEvent) -> void:
    if event is InputEventKey and event.pressed and not event.echo:
        if event.ctrl_pressed and event.keycode == KEY_A:
            for r: LegionRegiment in regiments:r.selected = r.controller_id == 0 and not r.routing and not r.withdrawn
            _refresh_ui()
            return
        if event.keycode >= KEY_1 and event.keycode <= KEY_9:
            var number: int = event.keycode - KEY_0
            if event.ctrl_pressed:
                var ids: Array[int] = []
                for r: LegionRegiment in selected_regiments():ids.append(r.id)
                control_groups[number] = ids
                _announce("编组 %d 已保存 · %d 支部队" % [number,ids.size()],2.0)
            elif control_groups.has(number):
                if not event.shift_pressed:
                    for r: LegionRegiment in regiments:r.selected = false
                for id: int in control_groups[number]:
                    if not regiments[id].routing and not regiments[id].withdrawn:regiments[id].selected = true
            elif number <= 4:_select_card(number-1,event.shift_pressed)
            _refresh_ui()
            return
        match event.keycode:
            KEY_SPACE: _toggle_pause()
            KEY_ENTER: _start_or_restart()
            KEY_R: get_tree().reload_current_scene()
            KEY_Q: _target_spell()
            KEY_F: _rally()
            KEY_TAB: speed = 0.35 if speed == 1.0 else 1.0
            KEY_HOME: _focus_selection()
            KEY_ESCAPE:
                spell_targeting = false
                left_down = false
                right_down = false
            KEY_H:
                for r: LegionRegiment in selected_regiments():
                    var tower: ArrowTower = _tower_for(r)
                    if tower != null and tower.occupied_slots() == 0:tower.leave()
                    r.stop()
        return
    if event is InputEventMouseButton:
        var pointer: Vector2 = get_canvas_transform().affine_inverse() * event.position
        if event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
            _zoom_camera(event.position,1.1)
        elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
            _zoom_camera(event.position,1.0/1.1)
        elif event.button_index == MOUSE_BUTTON_MIDDLE:
            panning = event.pressed
        elif event.button_index == MOUSE_BUTTON_LEFT:
            if event.pressed:
                if spell_targeting:
                    cast_spell(pointer)
                    return
                selection_append = event.shift_pressed
                selection_same_type = event.double_click
                left_down = true
                drag_start = pointer
                drag_screen = event.position
            elif left_down:
                _finish_selection(pointer)
                left_down = false
        elif event.button_index == MOUSE_BUTTON_RIGHT:
            if event.pressed:
                if spell_targeting:
                    spell_targeting = false
                    return
                if selected_regiments().is_empty() and not (is_instance_valid(siege_ram) and siege_ram.selected):return
                right_append = event.shift_pressed
                right_run = Time.get_ticks_msec()-last_right_ms < 320 and pointer.distance_to(last_right_point) < 35.0
                last_right_ms = Time.get_ticks_msec()
                last_right_point = pointer
                right_down = true
                drag_start = pointer
                drag_screen = event.position
            elif right_down:
                var end: Vector2 = pointer
                mouse_world = end
                if end.distance_to(drag_start) > 28.0 and not selected_regiments().is_empty():
                    _commit_orders(selected_regiments(),_drag_plan(),null,right_append,right_run)
                else:
                    var structure: SiegeStructure = _structure_at(end)
                    if structure != null:
                        if structure.team != player_team:
                            _order_structure(structure)
                        elif structure is SiegeGate:
                            structure.toggle(field, soldiers)
                        right_down = false
                        return
                    var tower: ArrowTower = _tower_at(end)
                    if tower != null:
                        _request_occupation(tower)
                        right_down = false
                        return
                    var enemy: LegionRegiment = _regiment_at(end,1 - player_team)
                    var selection: Array[LegionRegiment] = selected_regiments()
                    var front: Vector2 = Vector2.RIGHT
                    if not selection.is_empty():front = selection[0].last_order_point().direction_to(end) if right_append else selection[0].center.direction_to(end)
                    issue_order(end,front,0,enemy,right_append,right_run)
                right_down = false
    elif event is InputEventMouseMotion and panning:
        _move_camera_to(camera.position-event.relative/camera.zoom)

func _input(event: InputEvent) -> void:
    # A background review window must not react to the user's work in other apps.
    # The review driver tags its own synthetic events; normal focused play is unchanged.
    if DisplayServer.window_get_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS) and event.device != 99:
        get_viewport().set_input_as_handled()
        return
    if event is InputEventKey:
        var key: int = event.physical_keycode if event.physical_keycode != 0 else event.keycode
        if key in [KEY_W,KEY_A,KEY_S,KEY_D]:camera_keys[key] = event.pressed and not event.ctrl_pressed
    if event is InputEventMouse:
        mouse_screen = event.position
        mouse_world = get_canvas_transform().affine_inverse() * mouse_screen
    # Finish a drag even when the pointer was released over a HUD panel.
    if event is InputEventMouseButton and not event.pressed:
        if (left_down and event.button_index == MOUSE_BUTTON_LEFT) or (right_down and event.button_index == MOUSE_BUTTON_RIGHT) or (panning and event.button_index == MOUSE_BUTTON_MIDDLE):
            _unhandled_input(event)
            get_viewport().set_input_as_handled()

func _finish_selection(end: Vector2) -> void:
    if not selection_append:
        for r: LegionRegiment in regiments:r.selected = false
    if is_instance_valid(siege_ram) and end.distance_to(drag_start) < 15.0 and siege_ram.team == player_team and siege_ram.hit_test(end):
        siege_ram.selected = not siege_ram.selected if selection_append else true
        return
    if is_instance_valid(siege_ram) and not selection_append: siege_ram.selected = false
    if end.distance_to(drag_start) < 15.0:
        var r: LegionRegiment = _regiment_at(end, player_team)
        if r != null:
            r.selected = not r.selected if selection_append else true
            if selection_same_type:
                for candidate: LegionRegiment in regiments:
                    if candidate.controller_id == 0 and candidate.stats.role == r.stats.role and not candidate.routing:candidate.selected = true
    else:
        var area: Rect2 = Rect2(drag_start, end - drag_start).abs()
        for r: LegionRegiment in regiments:
            if r.controller_id != 0 or r.routing or r.withdrawn:continue
            for soldier: LegionSoldier in r.soldiers:
                if soldier.alive and soldier.visible and area.has_point(soldier.position-Vector2(0,soldier.tower_height)):
                    r.selected = true
                    break

func _regiment_at(point: Vector2, team: int) -> LegionRegiment:
    var result: LegionRegiment = null
    var best: float = 40.0 * 40.0
    for soldier: LegionSoldier in soldiers:
        if soldier.alive and soldier.visible and (team < 0 or soldier.regiment.team == team) and not soldier.regiment.withdrawn:
            var distance: float = soldier.torso_position().distance_squared_to(point)
            if distance < best:
                best = distance
                result = soldier.regiment
    return result

func _move_camera(dt: float) -> void:
    var movement: Vector2 = Vector2(float(camera_keys.get(KEY_D,false))-float(camera_keys.get(KEY_A,false)),float(camera_keys.get(KEY_S,false))-float(camera_keys.get(KEY_W,false)))
    if not movement.is_zero_approx():
        _move_camera_to(camera.position+movement.normalized()*dt*CAMERA_SPEED/camera.zoom.x)

func _minimum_camera_zoom() -> float:
    var ratios: Vector2 = get_viewport_rect().size / field.layout.bounds.size
    return maxf(ratios.x,ratios.y)

func _reframe_camera() -> void:
    camera.zoom = Vector2.ONE*maxf(camera.zoom.x,_minimum_camera_zoom())
    _move_camera_to(camera.position)

func _move_camera_to(point: Vector2) -> void:
    var bounds: Rect2 = field.layout.bounds
    var viewport_half: Vector2 = (get_viewport_rect().size*0.5/camera.zoom).min(bounds.size*0.5)
    camera.position = point.clamp(bounds.position+viewport_half,bounds.end-viewport_half)
    camera.force_update_scroll()
    if mouse_screen.is_finite():
        mouse_world = get_canvas_transform().affine_inverse() * mouse_screen

func _zoom_camera(pointer: Vector2, multiplier: float) -> void:
    var world_anchor: Vector2 = get_canvas_transform().affine_inverse()*pointer
    var next: float = clampf(camera.zoom.x*multiplier,_minimum_camera_zoom(),maxf(CAMERA_MAX_ZOOM,_minimum_camera_zoom()))
    if is_equal_approx(next,camera.zoom.x):
        return
    camera.zoom = Vector2.ONE*next
    camera.force_update_scroll()
    var changed_anchor: Vector2 = get_canvas_transform().affine_inverse()*pointer
    _move_camera_to(camera.position+world_anchor-changed_anchor)

func _focus_selection() -> void:
    var selection: Array[LegionRegiment] = selected_regiments()
    if selection.is_empty():return
    var center: Vector2 = Vector2.ZERO
    for regiment: LegionRegiment in selection:
        var tower: ArrowTower = _tower_for(regiment)
        center += tower.position + tower.interaction_area.get_center() if tower != null and tower.occupied_slots() > 0 else regiment.center
    _move_camera_to(center/float(selection.size()))

func _start_or_restart() -> void:
    if started:
        get_tree().reload_current_scene()
    else:
        started = true
        audio.cue(&"horn")
        _enemy_orders()
        _announce("攻占内城旗台" if player_team == 1 and encounter_config != null else ("守住内城旗台" if encounter_config != null else "守住村心 · 敌军可从石桥和上游浅滩进攻"), 5.0)

func _toggle_pause() -> void:
    tactical_pause = not tactical_pause
    _refresh_ui()

func _rally() -> void:
    var rallied: int = 0
    for r: LegionRegiment in regiments:
        if r.team == player_team and r.rally():rallied += 1
    _announce("重整 %d 支部队" % rallied if rallied > 0 else "溃逃至少 5 秒、士气恢复到 30 后可重整；离场部队不能返回", 4.0)

func _target_spell() -> void:
    if started and spell_ready <= 0.0 and not ended:
        spell_targeting = not spell_targeting
        _announce("震慑冲击 · 左键选择地面，右键取消", 4.0)

func cast_spell(point: Vector2) -> void:
    if not started or spell_ready > 0.0 or not spell_targeting or tactical_pause or ended:
        return
    spell_targeting = false
    spell_ready = 20.0
    spell_point = point
    spell_flash = 0.7
    audio.cue(&"spell",point)
    statistics["spells"] += 1
    var affected: Array[LegionRegiment] = []
    for soldier: LegionSoldier in soldiers:
        if soldier.alive and allegiance.relation(player_team,soldier.regiment.faction_id) == BattleAllegiances.Relation.HOSTILE and not soldier.regiment.withdrawn and soldier.position.distance_to(point) < 110.0:
            soldier.receive_hit(32.0, point)
            if not soldier.regiment in affected:affected.append(soldier.regiment)
    for r: LegionRegiment in affected:r.lose_morale(15.0)
    _announce("震慑冲击 · 范围伤害与士气打击", 3.0)

func _check_victory(dt: float = 0.0) -> void:
    var forces: Array[int] = [0, 0]
    var inside_square: Array[bool] = [false, false]
    for r: LegionRegiment in regiments:
        if r.routing or r.withdrawn or r.living_count() == 0:
            continue
        forces[r.team] += r.living_count()
        if field.layout.village_square.has_point(r.center):
            inside_square[r.team] = true
    if forces[0] == 0 or forces[1] == 0:
        if forces[0] == 0 and forces[1] == 0:
            _finish_battle(-1, "双方均失去战斗能力 · 平局")
        elif forces[1] == 0:
            _finish_battle(0, "村庄守住了 · 敌军已被击溃")
        else:
            _finish_battle(1, "村庄失守 · 守军已被击溃")
        return
    village_capture_elapsed = village_capture_elapsed + dt if inside_square[1] and not inside_square[0] else 0.0
    if village_capture_elapsed >= field.layout.capture_seconds:
        _finish_battle(1, "据点失守 · 敌军已占领%s" % field.layout.objective_name)

func _finish_battle(winner: int, message: String) -> void:
    ended = true
    for soldier: LegionSoldier in soldiers:
        soldier.finish_battle(soldier.regiment.team == winner)
    _announce(message, 9999.0)
    var survivors: Array[Dictionary] = []
    for regiment: LegionRegiment in regiments:
        var healths: Array[float] = []
        for soldier: LegionSoldier in regiment.soldiers:
            if soldier.alive: healths.append(soldier.health)
        survivors.append({"team": regiment.team, "stats": regiment.stats, "count": healths.size(), "health": healths})
    var breached: Array[StringName] = []
    for node: Node in get_tree().get_nodes_in_group(&"siege_structure"):
        if field.is_ancestor_of(node) and node.destroyed:
            breached.append(node.id)
    var reason: String = "capture" if village_capture_elapsed >= field.layout.capture_seconds else "defeat"
    battle_finished.emit({"winner_team": winner, "reason": reason, "survivors": survivors, "breached_structures": breached})

func village_objective_text() -> String:
    if encounter_config != null and player_team == 1:
        if village_capture_elapsed > 0.0:
            return "正在占领%s · %.0f 秒" % [field.layout.objective_name, maxf(0.0, field.layout.capture_seconds - village_capture_elapsed)]
        return "突破城防 · 占领%s" % field.layout.objective_name
    if village_capture_elapsed >= field.layout.capture_seconds:
        return "%s已失守" % field.layout.objective_name
    if village_capture_elapsed > 0.0:
        return "敌军占领%s · %.0f 秒" % [field.layout.objective_name,ceilf(field.layout.capture_seconds - village_capture_elapsed)]
    return "守住%s  ·  击溃进攻军" % field.layout.objective_name

func _announce(text: String, duration: float = 3.0) -> void:
    hud.show_notice(text, duration)

func _refresh_ui() -> void:
    hud.refresh(self)

func _draw() -> void:
    if not started:
        var zone: Rect2 = field.layout.deployment_zones[player_team]
        draw_rect(zone,Color(0.43,0.78,0.88,0.07))
        draw_rect(zone,Color(0.51,0.83,0.88,0.55),false,2.0,true)
    var square: Rect2 = field.layout.village_square
    var square_color: Color = Color("e58b70") if village_capture_elapsed > 0.0 else Color("e9cc89")
    draw_rect(square,Color(square_color,0.64),false,2.0,true)
    if show_objective_caption:
        var sign_position: Vector2 = square.position + Vector2(0,-31)
        draw_rect(Rect2(sign_position,Vector2(62,27)),Color(0.13,0.17,0.13,0.89))
        draw_string(UI_FONT,sign_position + Vector2(11,21),field.layout.objective_name,HORIZONTAL_ALIGNMENT_LEFT,-1,20,square_color)
    for r: LegionRegiment in regiments:
        if r.withdrawn or r.living_count() <= 0:continue
        var tower: ArrowTower = _tower_for(r)
        if tower != null and not tower.departing and tower.occupied_slots() == r.living_count():continue
        var color: Color = Color("75dcef") if r.team == 0 else Color("f6ab87")
        if r.routing:color = Color("e9e5d4")
        if r.selected or hover_regiment == r:
            _draw_formation(r.center,r.facing,r.actual_columns(),r.living_count(),Color(color,0.65))
        if r.selected:
            var path: PackedVector2Array = PackedVector2Array([r.center])
            path.append_array(r.path)
            if path.size()>1:draw_polyline(path,Color(color,0.45),1.5,true)
            var cursor: Vector2 = r.center
            _draw_formation(r.destination,r.desired_facing,r.columns,r.living_count(),Color(color,0.4))
            for command: LegionCommand in r.commands:
                draw_dashed_line(cursor,command.point,Color(color,0.6),1.8,9.0,true)
                draw_circle(command.point,7.0,Color(color,0.8),false,1.5,true)
                _draw_formation(command.point,command.front,command.columns,r.living_count(),Color(color,0.3))
                cursor = command.point
            if r.target != null:
                draw_dashed_line(r.center,r.target.center,Color("f8a77d"),2.0,10.0,true)
                draw_arc(r.target.center,28,0,TAU,24,Color("f8a77d"),2.0,true)
    if left_down:
        draw_rect(Rect2(drag_start,mouse_world-drag_start).abs(),Color(0.5,0.9,1,0.08))
        draw_rect(Rect2(drag_start,mouse_world-drag_start).abs(),Color("9cdfe9"),false,1.5)
    if right_down and not selected_regiments().is_empty():
        var selection: Array[LegionRegiment] = selected_regiments()
        var plan: Array[LegionCommand] = _drag_plan() if drag_start.distance_to(mouse_world)>28.0 else FormationPlanner.translate(selection,mouse_world,selection[0].center.direction_to(mouse_world),right_append)
        for i: int in plan.size():
            var command: LegionCommand = plan[i]
            var attack_preview: bool = drag_start.distance_to(mouse_world) <= 28.0 and _regiment_at(mouse_world,1 - player_team) != null
            command.point = _order_point(selection[i],command,right_append or attack_preview)
            if not command.point.is_finite():
                continue
            var count: int = selection[i].living_count()
            _draw_formation(command.point,command.front,command.columns,count,Color("ffdf9c"))
            for j: int in count:
                var slot: Vector2 = command.point+FormationPlanner.offset(j,command.columns,count,command.front)
                var valid: bool = field.terrain_open(slot)
                draw_arc(slot,10,0,TAU,16,Color("ffe7ab") if valid else Color("ec8a70"),2.0,true)
            draw_dashed_line(selection[i].last_order_point() if right_append else selection[i].center,command.point,Color(1,0.87,0.55,0.45),1.5,12.0,true)
    if order_flash>0.0:
        var color: Color = Color("ffac85") if order_attack else Color("a3eddb")
        color.a = order_flash/0.8
        draw_arc(order_point,12+(0.8-order_flash)*30,0,TAU,32,color,3.0,true)
    if spell_targeting:
        draw_circle(mouse_world,110,Color(0.55,0.78,1,0.12))
        draw_arc(mouse_world,110,0,TAU,64,Color("b6ebff"),2,true)
    if spell_flash>0.0:
        draw_arc(spell_point,110*(1.0-spell_flash/0.7),0,TAU,64,Color(0.7,0.9,1,spell_flash/0.7),8,true)

func _draw_formation(point: Vector2, front: Vector2, columns: int, count: int, color: Color) -> void:
    columns = mini(columns, maxi(count,1))
    var side: Vector2 = front.orthogonal()
    var half_width: float = float(columns) * 19.0
    var depth: float = float(ceili(float(count)/float(columns))) * 16.0
    var outline: PackedVector2Array = PackedVector2Array([point+side*half_width+front*depth, point-side*half_width+front*depth,point-side*half_width-front*depth,point+side*half_width-front*depth,point+side*half_width+front*depth])
    draw_polyline(outline,Color(color,0.8),2,true)
    var tip: Vector2 = point+front*(depth+38.0)
    draw_line(point+front*depth,tip,color,3,true)
    draw_line(tip,tip-front*14+side*9,color,3,true)
    draw_line(tip,tip-front*14-side*9,color,3,true)

func _notification(what: int) -> void:
    if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
        camera_keys.clear()
        panning = false

func _exit_tree() -> void:
    if combat != null:
        combat.clear()
    for r: LegionRegiment in regiments:
        r.target = null
        for command: LegionCommand in r.commands:command.target = null
        r.commands.clear()
        r.soldiers.clear()
    for soldier: LegionSoldier in soldiers:
        if is_instance_valid(soldier):soldier.regiment = null
    soldiers.clear()
    regiments.clear()

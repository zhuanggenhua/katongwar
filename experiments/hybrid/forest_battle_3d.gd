class_name ForestBattle3D
extends Node3D

const TROOPS: Array[TroopStats] = [preload("res://data/shield_guard.tres"),preload("res://data/spears.tres"),preload("res://data/archers.tres"),preload("res://data/raiders.tres")]
const COUNTS: Array[int] = [12,12,8,8]
const ROLE_NAMES: Array[String] = ["盾剑","长枪","林弓","战斧"]
const TACTICS: Script = preload("res://experiments/hybrid/enemy_3d.gd")
const STARTS: Array[Vector2] = [Vector2(-385,126),Vector2(-550,253),Vector2(-591,40),Vector2(-440,-309)]

const ARROW_FLIGHT_TIME: float = 0.33

class ShotFlight:
    var strike: LegionStrike
    var begin: float
    var finish: float
    var origin: Vector2
    var destination: Vector2

    func _init(released_strike: LegionStrike, start_time: float) -> void:
        strike = released_strike
        begin = start_time
        finish = start_time + ForestBattle3D.ARROW_FLIGHT_TIME
        origin = strike.attacker.position
        destination = strike.target.position

class RouteState:
    var lane: int = -1
    var preference: int = -1
    var visual_goal: Vector2
    var tracked_goal: Vector2 = Vector2.INF
    var started_across: bool = false
    var destination_side: float = 1.0

var ground: ForestGround3D = ForestGround3D.new()
var regiments: Array[LegionRegiment] = []
var soldiers: Array[LegionSoldier] = []
var routes: Array[RouteState] = []
var keys: Dictionary[int,bool] = {}
var pointer: Vector2
var pointer_world: Vector2
var drag_screen: Vector2
var drag_ground: Vector2
var selection_drag: bool = false
var order_drag: bool = false
var orbit_drag: bool = false
var started: bool = false
var paused: bool = false
var ended: bool = false
var elapsed: float = 0.0
var effect_clock: float = 0.0
var ai_timer: float = 0.0
var combat_timer: float = 0.0
var hud_timer: float = 0.0
var pose_timer: float = 0.0
var shots: Array[ShotFlight] = []
var landed_hits: int = 0
var banner: String = "部署阶段 · 拖阵调整位置，回车开战"
var banner_until: float = 3.6

@onready var camera: ForestBattleCamera = $World/Camera3D
@onready var units: Node2D = $AnimatedSource
@onready var detail: Label = $HUD/Interface/Bottom/Selection
@onready var scoreboard: Label = $HUD/Interface/Top/Score
@onready var start_button: Button = $HUD/Interface/Bottom/Start
@onready var pause_button: Button = $HUD/Interface/Bottom/Pause
@onready var cards: Array[Button] = [$HUD/Interface/Bottom/Card1,$HUD/Interface/Bottom/Card2,$HUD/Interface/Bottom/Card3,$HUD/Interface/Bottom/Card4]

func _ready() -> void:
    $World/Terrain.build(ground)
    camera.bind(ground)
    _spawn()
    $World/Actors.bind(soldiers,ground)
    start_button.pressed.connect(_start)
    pause_button.pressed.connect(_pause)
    for index: int in cards.size():
        cards[index].pressed.connect(_select_card.bind(index))
    _select_card(0)
    _refresh_hud()

func _spawn() -> void:
    for side: int in 2:
        for role: int in TROOPS.size():
            var regiment: LegionRegiment = LegionRegiment.new()
            regiment.id = regiments.size()
            regiment.team = side
            regiment.faction_id = side
            regiment.controller_id = side
            regiment.stats = TROOPS[role]
            regiment.initial_count = COUNTS[role]
            regiment.center = STARTS[role]*Vector2(1 if side == 0 else -1,1)
            if side == 1 and role == TroopStats.Role.SPEAR:
                regiment.center = Vector2(362,-108)
            regiment.destination = regiment.center
            regiment.facing = Vector2.RIGHT if side == 0 else Vector2.LEFT
            regiment.desired_facing = regiment.facing
            regiments.append(regiment)
            routes.append(RouteState.new())
            for index: int in regiment.initial_count:
                var soldier: LegionSoldier = regiment.stats.visual_scene.instantiate()
                units.add_child(soldier)
                soldier.initialize(regiment,regiment.center,index)
                soldier.strike_ready.connect(_native_hit)
                regiment.soldiers.append(soldier)
                soldiers.append(soldier)
            for soldier: LegionSoldier in regiment.soldiers:
                soldier.position = ground.nearest_walkable(regiment.slot(soldier.slot_index))

func _process(delta: float) -> void:
    var axes: Vector2 = Vector2(float(keys.get(KEY_D,false))-float(keys.get(KEY_A,false)),float(keys.get(KEY_S,false))-float(keys.get(KEY_W,false)))
    if not axes.is_zero_approx():
        camera.pan(axes.normalized(),delta)
    pointer_world = camera.pick_ground(pointer)
    $TacticalCanvas/Tactics.queue_redraw()
    pose_timer -= delta
    if pose_timer <= 0.0001:
        $World/Actors.update_pose(camera.basis)
        pose_timer = maxf(0.0,pose_timer+1.0/30.0)

func _physics_process(dt: float) -> void:
    if paused:
        return
    effect_clock += dt
    if started and not ended:
        elapsed += dt
        ai_timer -= dt
        if ai_timer <= 0.0:
            _plan_enemy()
            ai_timer = 1.20
    for soldier: LegionSoldier in soldiers:
        soldier.simulation_position = soldier.position
    if not ended:
        for regiment: LegionRegiment in regiments:
            _advance_formation(regiment,dt)
        _advance_soldiers(dt)
    else:
        for soldier: LegionSoldier in soldiers:
            if not soldier.regiment.withdrawn:
                soldier.step_visual(dt)
    for index: int in range(shots.size()-1,-1,-1):
        var shot: ShotFlight = shots[index]
        if effect_clock >= shot.finish:
            _land_strike(shot.strike)
            shots.remove_at(index)
    if started and not ended:
        combat_timer -= dt
        if combat_timer <= 0.0:
            _start_attacks()
            combat_timer = 0.14
        _check_victory()
    hud_timer -= dt
    if hud_timer <= 0.0:
        _refresh_hud()
        hud_timer = 0.18

func submit(regiment: LegionRegiment, point: Vector2, facing: Vector2, files: int, enemy: LegionRegiment = null, lane: int = -1) -> void:
    var state: RouteState = routes[regiment.id]
    var formation: LegionCommand = LegionCommand.create(ground.nearest_walkable(point),facing,files,enemy)
    regiment.submit(formation)
    state.preference = lane
    state.tracked_goal = Vector2.INF
    state.visual_goal = formation.point

func _plan_enemy() -> void:
    for order: Dictionary in TACTICS.plan(regiments,ground,elapsed):
        var regiment: LegionRegiment = order["group"]
        var target: LegionRegiment = order["enemy"]
        var point: Vector2 = order["point"]
        var lane: int = order["lane"]
        if regiment.target == target and (target != null or regiment.destination.distance_to(point)<42.0):
            continue
        if regiment.target != null and target != null:
            regiment.target = target
            routes[regiment.id].preference = lane
            routes[regiment.id].tracked_goal = Vector2.INF
        else:
            submit(regiment,point,regiment.center.direction_to(point),regiment.columns,target,lane)

func _advance_formation(regiment: LegionRegiment, dt: float) -> void:
    if regiment.withdrawn or regiment.living_count() == 0:
        return
    var state: RouteState = routes[regiment.id]
    var goal: Vector2 = regiment.destination
    if regiment.routing:
        regiment.rout_time += dt
        regiment.morale = minf(regiment.morale+2.2*dt,42.0)
        goal = Vector2(-954 if regiment.team == 0 else 954,regiment.center.y)
        if regiment.center.distance_to(goal)<37.0:
            regiment.withdrawn = true
            return
    elif regiment.target != null:
        var enemy: LegionRegiment = regiment.target
        if enemy.withdrawn or enemy.routing or enemy.living_count() == 0:
            regiment.target = null
            regiment.destination = regiment.center
            goal = regiment.center
        else:
            var to_enemy: Vector2 = regiment.center.direction_to(enemy.center)
            var own_rows: float = ceilf(float(regiment.living_count())/float(regiment.actual_columns()))
            var enemy_rows: float = ceilf(float(enemy.living_count())/float(enemy.actual_columns()))
            var reach: float = (own_rows+enemy_rows-2.0)*16.0+regiment.stats.reach*0.45
            if regiment.stats.role == TroopStats.Role.ARCHER:
                reach = regiment.stats.reach-52.0
            goal = regiment.center if regiment.center.distance_to(enemy.center)<=reach+12.0 else enemy.center-to_enemy*reach
            regiment.desired_facing = to_enemy
    var goal_side: float = -1.0 if goal.x<0.0 else 1.0
    var relocate: bool = state.tracked_goal.distance_to(goal)>35.0 or goal.distance_to(regiment.center)<10.0 and not regiment.path.is_empty()
    if relocate and state.started_across and (absf(regiment.center.x)<145.0 or absf(goal.x)<149.0):
        goal_side = state.destination_side
    if relocate:
        var lane: int = -1
        if absf(regiment.center.x)<ForestGround3D.BANK and regiment.center.distance_to(goal)>13.0:
            lane = ground.lane_here(regiment.center)
        elif regiment.center.x*goal_side<0.0:
            lane = state.preference if state.preference >= 0 else ground.shortest_lane(regiment.center,goal)
        if not state.started_across:
            state.lane = lane
        if state.started_across and goal_side != state.destination_side:
            # Keep the crossing while the tail clears before switching shores.
            goal = Vector2(state.destination_side*250.0,ForestGround3D.LANES[state.lane])
        state.destination_side = goal_side
        state.tracked_goal = goal
        var destination: Vector2 = ground.nearest_walkable(goal)
        state.visual_goal = destination
        regiment.path = ground.route(regiment.center,destination,state.lane if state.started_across else lane)
    var facing: Vector2 = regiment.desired_facing
    while not regiment.path.is_empty() and regiment.center.distance_to(regiment.path[0])<7.0:
        regiment.path.remove_at(0)
    if state.lane >= 0:
        var y: float = ForestGround3D.LANES[state.lane]
        if absf(regiment.center.x)<236.0 and absf(regiment.center.y-y)<50.0:
            state.started_across = true
        if state.started_across:
            var clear: bool = regiment.center.x*state.destination_side>196.0
            for soldier: LegionSoldier in regiment.soldiers:
                if soldier.alive and soldier.position.x*state.destination_side<159.0:
                    clear = false
                    break
            if clear:
                state.started_across = false
                state.lane = -1
    regiment.travel_columns = mini(regiment.columns,2 if state.lane == ForestGround3D.FORD else 4) if state.started_across else regiment.columns
    if state.started_across:
        facing = Vector2(state.destination_side,0)
    elif not regiment.path.is_empty():
        facing = regiment.center.direction_to(regiment.path[0])
    if not facing.is_zero_approx():
        regiment.facing = regiment.facing.rotated(clampf(regiment.facing.angle_to(facing),-2.5*dt,2.5*dt)).normalized()
    regiment.assign_slots()
    if not regiment.path.is_empty() and (not started or regiment.routing or regiment.target == null or regiment.engaged_count<2):
        var distance: float = regiment.stats.speed*0.78*ground.pace_at(regiment.center)*dt
        var proposed: Vector2 = regiment.center.move_toward(regiment.path[0],distance)
        var errors: float = 0.0
        for soldier: LegionSoldier in regiment.soldiers:
            if soldier.alive:
                errors += soldier.position.distance_to(regiment.slot(soldier.slot_index))
        if errors/float(regiment.living_count())<57.0 and ground.walkable(proposed):
            regiment.center = proposed
    if regiment.routing:
        regiment.order_text = "溃逃"
    elif regiment.engaged_count>0:
        regiment.order_text = "接敌"
    elif state.started_across:
        regiment.order_text = "涉水 · 两列" if state.lane == ForestGround3D.FORD else "通过石桥"
    else:
        regiment.order_text = "坚守" if regiment.path.is_empty() else "推进"

func _advance_soldiers(dt: float) -> void:
    for regiment: LegionRegiment in regiments:
        regiment.engaged_count = 0
    for actor: LegionSoldier in soldiers:
        var regiment: LegionRegiment = actor.regiment
        if regiment.withdrawn:
            continue
        if not actor.alive:
            actor.step_visual(dt)
            continue
        var destination: Vector2 = ground.nearest_walkable(regiment.slot(actor.slot_index))
        var separation: Vector2 = Vector2.ZERO
        var contact: bool = false
        for other: LegionSoldier in soldiers:
            if other == actor or not other.alive or other.regiment.withdrawn:
                continue
            var offset: Vector2 = actor.simulation_position-other.simulation_position
            var squared: float = offset.length_squared()
            if squared > 0.00001 and squared < 22.0*22.0:
                var distance: float = sqrt(squared)
                separation += offset/distance*(22.0-distance)*2.8
            if started and other.regiment.team != regiment.team and squared<regiment.stats.reach*regiment.stats.reach:
                contact = contact or regiment.stats.role != TroopStats.Role.ARCHER
        if contact:
            regiment.engaged_count += 1
        var held: bool = not regiment.routing and (contact or actor.attack_time>0.0)
        var desired: Vector2 = separation
        var pace: float = regiment.stats.speed*ground.pace_at(actor.position)*(1.33 if regiment.routing else 1.0)
        if not held:
            if not ground.walk_line(actor.position,destination):
                actor.repath_time -= dt
                if actor.repath_time<=0.0 or actor.path_goal.distance_to(destination)>34.0:
                    actor.path = ground.route(actor.position,destination,-1)
                    actor.path_goal = destination
                    actor.repath_time = 0.46
                if not actor.path.is_empty():
                    if actor.position.distance_to(actor.path[0])<8.0:
                        actor.path.remove_at(0)
                    if not actor.path.is_empty():
                        destination = actor.path[0]
            var delta_goal: Vector2 = destination-actor.position
            desired += delta_goal.limit_length(pace*0.27)*3.7
        actor.velocity = actor.velocity.lerp(desired,1.0-exp(-12.0*dt))
        var next: Vector2 = actor.position+actor.velocity*dt
        if ground.walkable(next):
            actor.position = next
        else:
            actor.velocity = Vector2.ZERO
        actor.moving = actor.position.distance_to(actor.simulation_position)>6.0*dt
        actor.step_visual(dt)

func _start_attacks() -> void:
    for actor: LegionSoldier in soldiers:
        if not actor.alive or actor.regiment.routing or actor.regiment.withdrawn or actor.cooldown>0.0 or actor.attack_time>0.0:
            continue
        var ranged: bool = actor.regiment.stats.role == TroopStats.Role.ARCHER
        var near: float = actor.regiment.stats.reach*actor.regiment.stats.reach
        var target: LegionSoldier
        for enemy: LegionSoldier in soldiers:
            if not enemy.alive or enemy.regiment.team==actor.regiment.team or enemy.regiment.withdrawn:
                continue
            var d: float = actor.position.distance_squared_to(enemy.position)
            if d<near and (not ranged or ground.shot_clear(actor.position,enemy.position)):
                near = d
                target = enemy
        if target != null:
            var damage: float = actor.regiment.stats.damage
            if ranged and near<62.0*62.0:
                damage *= 0.48
            actor.begin_attack(target,damage,ranged)

func _native_hit(strike: LegionStrike) -> void:
    if strike.ranged:
        shots.append(ShotFlight.new(strike, effect_clock))
    else:
        _land_strike(strike)

func _land_strike(strike: LegionStrike) -> void:
    var source: LegionSoldier = strike.attacker
    var target: LegionSoldier = strike.target
    if not target.alive or target.regiment.withdrawn:
        return
    if not strike.ranged and source.position.distance_to(target.position) > source.regiment.stats.reach + 19.0:
        return
    var damage: float = strike.damage
    if strike.ranged and ground.height_at(source.position) - ground.height_at(target.position) > 0.25:
        damage *= 1.15
    target.receive_hit(damage, source.position, strike.ranged)
    landed_hits += 1

func _check_victory() -> void:
    for side: int in 2:
        var able: bool = false
        for regiment: LegionRegiment in regiments:
            if regiment.team == side and not regiment.routing and not regiment.withdrawn and regiment.living_count()>0:
                able = true
                break
        if not able:
            ended = true
            banner = "蓝方获胜" if side == 1 else "红方获胜"
            banner_until = INF
            for actor: LegionSoldier in soldiers:
                actor.finish_battle(actor.regiment.team!=side)
            return

func _input(event: InputEvent) -> void:
    if DisplayServer.window_get_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS) and event.device != 99:
        get_viewport().set_input_as_handled()
        return
    if event is InputEventKey:
        if event.keycode in [KEY_W,KEY_A,KEY_S,KEY_D]:
            keys[event.keycode] = event.pressed
    if event is InputEventMouse:
        pointer = event.position
        pointer_world = camera.pick_ground(pointer)
    if event is InputEventMouseButton and not event.pressed:
        if (selection_drag and event.button_index == MOUSE_BUTTON_LEFT) or (order_drag and event.button_index == MOUSE_BUTTON_RIGHT) or (orbit_drag and event.button_index == MOUSE_BUTTON_MIDDLE):
            _unhandled_input(event)
            get_viewport().set_input_as_handled()

func _unhandled_input(event: InputEvent) -> void:
    if event is InputEventKey and event.pressed and not event.echo:
        if event.keycode>=KEY_1 and event.keycode<=KEY_4:
            _select_card(event.keycode-KEY_1)
        match event.keycode:
            KEY_ENTER: _start()
            KEY_SPACE: _pause()
            KEY_R: get_tree().reload_current_scene()
            KEY_H:
                for regiment: LegionRegiment in selected_regiments(): submit(regiment,regiment.center,regiment.facing,regiment.columns)
            KEY_F:
                for regiment: LegionRegiment in regiments:
                    if regiment.team==0: regiment.rally()
    elif event is InputEventMouseMotion and orbit_drag:
        camera.orbit(event.relative)
    elif event is InputEventMouseButton:
        match event.button_index:
            MOUSE_BUTTON_WHEEL_UP:
                if event.pressed: camera.zoom(0.91)
            MOUSE_BUTTON_WHEEL_DOWN:
                if event.pressed: camera.zoom(1.10)
            MOUSE_BUTTON_MIDDLE: orbit_drag = event.pressed
            MOUSE_BUTTON_LEFT:
                if event.pressed:
                    selection_drag = true
                    drag_screen = pointer
                elif selection_drag:
                    selection_drag = false
                    _select_screen(event.shift_pressed)
            MOUSE_BUTTON_RIGHT:
                if event.pressed:
                    order_drag = not selected_regiments().is_empty()
                    drag_screen = pointer
                    drag_ground = pointer_world
                elif order_drag:
                    var selection: Array[LegionRegiment] = selected_regiments()
                    var plan: Array[LegionCommand] = preview_orders()
                    var target: LegionRegiment = null if drag_screen.distance_to(pointer)>17.0 or not started else _pick_enemy(pointer,1)
                    for i: int in plan.size():
                        var order: LegionCommand = plan[i]
                        submit(selection[i],order.point,order.front,order.columns,target)
                    order_drag = false

func preview_orders() -> Array[LegionCommand]:
    var selection: Array[LegionRegiment] = selected_regiments()
    if selection.is_empty():
        return []
    var orders: Array[LegionCommand]
    if drag_screen.distance_to(pointer)>17.0:
        orders = FormationPlanner.line(selection,drag_ground,pointer_world)
    else:
        orders = FormationPlanner.translate(selection,pointer_world,selection[0].center.direction_to(pointer_world),false)
    for order: LegionCommand in orders:
        if not started:
            order.point.x = minf(order.point.x,-205.0)
        order.point = ground.nearest_walkable(order.point)
    return orders

func selected_regiments() -> Array[LegionRegiment]:
    var selection: Array[LegionRegiment] = []
    for regiment: LegionRegiment in regiments:
        if regiment.team==0 and regiment.selected and not regiment.routing and not regiment.withdrawn and regiment.living_count()>0:
            selection.append(regiment)
    return selection

func _pick_enemy(screen: Vector2,side: int) -> LegionRegiment:
    var best: float = 28.0*28.0
    var result: LegionRegiment
    for actor: LegionSoldier in soldiers:
        if not actor.alive or actor.regiment.team!=side or actor.regiment.routing or actor.regiment.withdrawn:
            continue
        var distance: float = camera.screen_torso(actor).distance_squared_to(screen)
        if distance<best:
            best = distance
            result = actor.regiment
    return result

func _select_screen(append: bool) -> void:
    if not append:
        for regiment: LegionRegiment in regiments: regiment.selected = false
    if pointer.distance_to(drag_screen)<=12.0:
        var group: LegionRegiment = _pick_enemy(pointer,0)
        if group != null: group.selected = not group.selected if append else true
    else:
        var area: Rect2 = Rect2(drag_screen,pointer-drag_screen).abs()
        for actor: LegionSoldier in soldiers:
            if actor.alive and actor.regiment.team==0 and not actor.regiment.routing and not actor.regiment.withdrawn and area.has_point(camera.screen_torso(actor)):
                actor.regiment.selected = true
    _refresh_hud()

func _select_card(index: int) -> void:
    for regiment: LegionRegiment in regiments:
        regiment.selected = regiment.id==index and not regiment.routing and not regiment.withdrawn
    _refresh_hud()

func _start() -> void:
    if started:
        get_tree().reload_current_scene()
        return
    started = true
    paused = false
    banner = "会战开始 · 争夺高桥与浅滩"
    banner_until = effect_clock+2.5
    _refresh_hud()

func _pause() -> void:
    paused = not paused
    _refresh_hud()

func _refresh_hud() -> void:
    var counts: Array[int] = [0,0]
    for regiment: LegionRegiment in regiments:
        if not regiment.withdrawn: counts[regiment.team] += regiment.living_count()
    var phase: String = "已暂停" if paused else ("交战中" if started else "部署中")
    scoreboard.text = "蓝方 %d   /   %d 红方      %s  %02d:%02d" % [counts[0],counts[1],phase,int(elapsed/60.0),int(elapsed)%60]
    var selection: Array[LegionRegiment] = selected_regiments()
    detail.text = "已选 %d 队" % selection.size()
    if selection.size()==1:
        detail.text = "%s · %s" % [selection[0].stats.title,selection[0].order_text]
    for index: int in cards.size():
        var group: LegionRegiment = regiments[index]
        cards[index].set_pressed_no_signal(group.selected)
        cards[index].text = "%d  %s  %d/%d\n士气 %d" % [index+1,ROLE_NAMES[index],group.living_count(),group.initial_count,roundi(group.morale)]
    start_button.text = "重开 [R]" if started else "开战 [Enter]"
    pause_button.text = "继续 [Space]" if paused else "暂停 [Space]"
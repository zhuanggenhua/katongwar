extends LegionBattle
## Same formation simulation and selectable soldiers as the main 2D encounter.
const VIEWS := [Vector3(104,0,.712),Vector3(-1140,-39,.80),Vector3(1210,0,.74),Vector3(305,0,.365),Vector3(45,-174,1.4)]
var command_view := false

func _ready() -> void:
	encounter_config=BattleEncounterConfig.new()
	# Both side roads bend away from the wall. Use a local roster so this encounter's
	# distances do not change the shared archers or the opposing expedition.
	var guard := TROOPS[2].duplicate() as TroopStats
	guard.reach=492.
	encounter_config.defender_roster=[{"stats":TROOPS[0]},{"stats":TROOPS[1]},{"stats":guard},{"stats":guard}]
	super._ready()
	var dyes: Array[ShaderMaterial]=[]
	for color: Color in [Color("2683ce"),Color("d13824")]:
		var dye := ShaderMaterial.new()
		dye.shader=preload("res://scripts/elm_livery.gdshader")
		dye.set_shader_parameter("dye",Vector3(color.r,color.g,color.b))
		dyes.append(dye)
	for s in soldiers:
		s.visual.scale=Vector2.ONE*.402
		s.visual.get_node("Shadow").modulate=Color(.28,.30,.42,.94)
		for node: String in ["Body/Head/Helmet","Body/Chest"]:
			s.visual.get_node(node).material=dyes[s.regiment.team]
	for i in 2:
		var deck: ArrowTower=field.decks[i*2]
		var r := regiments[i+2]
		r.center=deck.staging_point()
		r.destination=r.center
		deck.begin_occupation(r)
		# Start with the real garrisons in their slots, using normal transit and ownership.
		for soldier in r.soldiers:
			soldier.position=deck.entrance_point()
		deck.step(0.)
		for i_slot in r.soldiers.size():
			deck.step(ArrowTower.DOOR_TRANSIT_TIME)
		for soldier in r.soldiers: soldier.simulation_position=soldier.position
	for r in regiments:r.selected=false
	get_window().title="榆林关 · 纯 2D 守城战    |    Enter 开战    F1 指挥    F2–F6 切换视角    G 城门"
	_announce("部署阶段 · 守卫东门",5.)
	_interface(false)
	visit(0)

func _interface(enabled: bool) -> void:
	command_view=enabled
	hud.visible=enabled
	queue_redraw()

func visit(index: int) -> void:
	var preset: Vector3=VIEWS[index]
	camera.zoom=Vector2.ONE*maxf(_minimum_camera_zoom(),preset.z)
	_move_camera_to(Vector2(preset.x,preset.y))

func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	# Native clips restore the facing scale each tick. Keep floor, selection ring and wall offsets in world units.
	for s in soldiers:
		s.visual.scale.x=signf(s.visual.scale.x)*s.visual.scale.y

func _process(delta: float) -> void:
	_update_canopy(delta)
	if not tactical_pause and is_instance_valid(field.mill):
		field.mill.rotation+=delta*.36

func _draw() -> void:
	if command_view: super._draw()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode==KEY_F1:
			_interface(not command_view)
			return
		if event.keycode>=KEY_F2 and event.keycode<=KEY_F6:
			visit(event.keycode-KEY_F2)
			return
		if event.keycode==KEY_G:
			if not field.gate.toggle(field,soldiers):
				_announce("城门已破" if field.gate.destroyed else "门内有人，暂时无法关闭")
			return
		if event.keycode==KEY_ENTER and not started: _interface(true)
	super._unhandled_input(event)

func _start_or_restart() -> void:
	var opening := not started
	if opening: _interface(true)
	super._start_or_restart()
	if opening: _announce("守住风车广场 · 谨防敌军破门",5.)

func _enemy_orders() -> void:
	# This map has a single gate. Route both flanks to it, including during a sortie.
	var gate: SiegeGate=field.gate
	if gate.destroyed:
		super._enemy_orders()
		return
	for r in regiments:
		if r.team==player_team or r.routing or r.withdrawn or r.living_count()==0: continue
		var lane: float=[0.,-68.,45.,68.][r.id%4]
		var goal := Vector2(152,lane)
		if r.stats.role==TroopStats.Role.ARCHER:
			goal=Vector2(348,32)
		elif gate.is_open or r.center.x<0:
			structure_orders.erase(r)
			goal=field.layout.village_square.get_center()+Vector2(0,lane)
		else:
			structure_orders[r]=gate
		goal=field.closest_open(goal)
		if r.destination.distance_to(goal)>12.: r.submit(LegionCommand.create(goal,Vector2.LEFT,3))


# Reveal soldiers behind the crowns, while keeping trunks and shadows anchored.
var _occlusion_timer := 0.
var _faded: Array[Sprite2D]=[]
func _update_canopy(delta: float) -> void:
	_occlusion_timer-=delta
	if _occlusion_timer<=0.:
		_occlusion_timer=.12
		var visible_region := Rect2(camera.position-get_viewport_rect().size*.5/camera.zoom,get_viewport_rect().size/camera.zoom).grow(300)
		var heads := PackedVector2Array()
		for unit in soldiers:
			if unit.visible and unit.alive and visible_region.has_point(unit.position):
				heads.append(unit.torso_position())
		for tree: Sprite2D in field.canopy:
			if not visible_region.has_point(tree.position):
				if _faded.has(tree):
					_faded.erase(tree)
					tree.modulate.a=1.
				continue
			var crown: Rect2=tree.transform*tree.get_rect()
			crown.size.y*=.84
			var covered:=false
			for p in heads:
				if crown.has_point(p):
					covered=true
					break
			if covered and not _faded.has(tree): _faded.append(tree)
			if not covered and _faded.has(tree):
				_faded.erase(tree)
				tree.modulate.a=1.
	for tree in _faded: tree.modulate.a=move_toward(tree.modulate.a,.34,delta*6.)


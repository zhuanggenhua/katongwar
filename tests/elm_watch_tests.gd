extends SceneTree
## Godot --headless --path . --script res://tests/elm_watch_tests.gd -- --no-mcp
var failures := 0

func _initialize() -> void:
	call_deferred("_go")

func check(passed: bool, detail: String) -> void:
	if not passed:
		failures+=1
		push_error(detail)

func press(k: Key) -> void:
	var event := InputEventKey.new()
	event.keycode=k
	event.pressed=true
	root.push_input(event,true)
	event.pressed=false
	root.push_input(event,true)

func _go() -> void:
	var level = load("res://scenes/elm_watch.tscn").instantiate()
	root.add_child(level)
	current_scene=level
	await process_frame
	level.set_physics_process(false)
	var map = level.field
	check(level.soldiers.size()==72 and level.regiments.size()==8,"Roster size")
	check(map.decks[0].occupied_slots()==9 and map.decks[2].occupied_slots()==9,"Missing garrison")
	for unit in level.soldiers:
		if unit.tower_height>0:
			var y := absf(unit.position.y-unit.tower_height)
			check(y>390 and y<750,"Wall slot overlaps a roof")
	var seen := {}
	for key in [KEY_F2,KEY_F3,KEY_F4,KEY_F5,KEY_F6]:
		press(key)
		seen[level.camera.position]=true
	check(seen.size()==5,"Camera presets")
	press(KEY_F2)
	press(KEY_F1)
	check(level.hud.visible and level.overlay.visible,"Missing command HUD")
	press(KEY_F1)
	check(not level.hud.visible and level.overlay.visible,"Keep combat effects when hiding the HUD")
	var unit: LegionSoldier=level.soldiers[0]
	var old := unit.position
	var tree: Sprite2D=map.canopy[0]
	level.camera.position=tree.position
	unit.position=tree.position-Vector2(0,tree.texture.get_height()*tree.scale.y*.4)
	level._update_canopy(.25)
	check(tree.modulate.a<.5,"Crown hides a unit")
	check(level._regiment_at(unit.torso_position(),0)==unit.regiment,"Unit selection beneath crown")
	unit.position=old
	level._update_canopy(.25)
	check(is_equal_approx(tree.modulate.a,1.),"Crown should recover")
	press(KEY_F2)
	check(not map.terrain_open(Vector2.ZERO),"Gate initially open")
	press(KEY_G)
	check(map.gate.is_open and map.walk_segment(Vector2(-200,0),Vector2(200,0)),"Cannot cross open gate")
	check(not map.terrain_open(Vector2(0,-95)) and not map.terrain_open(Vector2(0,95)),"Gate posts should block movement")
	unit.position=Vector2.ZERO
	press(KEY_G)
	check(map.gate.is_open,"Gate closed on a unit")
	unit.position=old
	press(KEY_G)
	check(not map.gate.is_open and not map.terrain_open(Vector2.ZERO),"Gate failed to close")
	press(KEY_1)
	check(unit.regiment.selected,"Keyboard selection")
	level.issue_order(Vector2(-405,-35),Vector2.RIGHT)
	for i in 100: level._physics_process(1./60.)
	check(unit.position.distance_to(old)>24.,"Failed to deploy the guards")
	press(KEY_ENTER)
	check(level.started and level.hud.visible,"Enter should start the encounter")
	press(KEY_SPACE)
	level._physics_process(1./30.)
	check(level.elapsed==0.,"Pause failed")
	press(KEY_SPACE)
	var volleys := [0,0]
	level.combat.arrow_released.connect(func(_a, _b, _t, above, origin):
		if above: volleys[0 if origin.y<0 else 1]+=1)
	var crossed := false
	for i in 2700:
		level._physics_process(1./30.)
		if map.gate.destroyed:
			for attacker in level.soldiers:
				if attacker.regiment.team==1 and attacker.alive and attacker.position.x < -180:
					crossed=true
					break
		if crossed or level.ended: break
	check(map.gate.destroyed and map.terrain_open(Vector2.ZERO),"No passable breach")
	print("Wall volleys ",volleys)
	check(volleys[0]>0 and volleys[1]>0,"Idle garrison")
	check(crossed,"Attackers did not advance through the breach")
	print("Elm Watch | failures=",failures," elapsed=",level.elapsed," gate=",map.gate.hp," crossed=",crossed)
	quit(1 if failures else 0)

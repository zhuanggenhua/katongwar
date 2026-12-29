extends Node3D
## F4 攻城实验。保留游览现场，退出恢复同一批驻军、闸门、器械与视角。
const Assault := preload("res://scripts/siege/assault.gd")
const Cast := preload("res://scripts/siege/cast.gd")
const Fx := preload("res://scripts/siege/effects.gd")
const Interface := preload("res://scripts/siege/command.gd")
const Orders := preload("res://scenes/siege_command.tscn")
const Plan := preload("res://scripts/march_approach.gd")
var runtime := GFArchitecture.new()
var battle := Assault.new()
var cast := Cast.new()
var effects := Fx.new()
var hud: Interface = Orders.instantiate()
var level: Node3D
var ready_for_input := false
var last_time := 0.
var saved: Array

func start(host: Node3D) -> void:
	level = host
	saved = [host.target,host.yaw,host.zoom,host.goal]
	host.dragging = false
	host.units.hide()
	host.units.set_process(false)
	host.get_node("SiegeTrain").show()
	if not await runtime.register_system(Assault,battle) or not await runtime.init():
		push_error("东门攻城初始化失败")
		return
	battle.deploy(host.wall,host.get_node("SiegeTrain"),host.units,host.terrain.surface_y)
	add_child(cast)
	add_child(effects)
	var layer := CanvasLayer.new()
	add_child(layer)
	layer.add_child(hud)
	hud.battle = battle
	hud.camera = host.lens
	frame(9)
	cast.bind(battle,host.units,host.lens,host.column[0].body.material_override)
	effects.attach(battle.combat)
	ready_for_input = true

func frame(slot: int) -> void:
	var poses := [
		Vector4(72.,0.,0.,.92),Vector4(8.,-Plan.WALL_GAP,21.,.34),
		Vector4(8.,Plan.WALL_GAP,21.,.34),Vector4(7.,0.,33.,.42),
		Vector4(47.,6.,0.,level.OVERVIEW_ZOOM)]
	var p: Vector4 = poses[slot-5]
	level.target = Vector3(p.x,0,p.y)
	level.yaw = p.z
	level.zoom = p.w
	level.goal = p.w
	level._camera()

func input(event: InputEvent) -> bool:
	if not ready_for_input: return true
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode>=KEY_5 and event.keycode<=KEY_9:
			frame(event.keycode-KEY_0)
			return true
		if event.keycode==KEY_G: return true
	if battle.winner>=0 and event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT and event.pressed and hud.start_box().has_point(event.position):
		level.call_deferred("_start_siege")
		return true
	if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_RIGHT and event.pressed and event.shift_pressed:
		return true
	if event is InputEventMouseMotion and event.button_mask&MOUSE_BUTTON_MASK_RIGHT and not event.shift_pressed:
		return true
	return hud.input(event)

func _physics_process(dt: float) -> void:
	if ready_for_input:
		runtime.physics_tick(dt)

func _process(dt: float) -> void:
	if not ready_for_input: return
	cast.refresh()
	effects.refresh(battle.time-last_time)
	last_time = battle.time
	hud.refresh(dt)

func _exit_tree() -> void:
	if not ready_for_input: return
	ready_for_input = false
	runtime.dispose()
	level.units.show()
	level.units.set_process(true)
	level._show_train(level.show_attack)
	level.target = saved[0]
	level.yaw = saved[1]
	level.zoom = saved[2]
	level.goal = saved[3]
	if level.is_inside_tree():
		level._camera()

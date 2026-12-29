extends Node3D
## 透视观战，不写战术状态。交战方向为 X 轴，长阵线沿 Z 轴。
const Encounter := preload("res://scripts/field_line/encounter.gd")
const Garrison := preload("res://scripts/march_garrison.gd")
const Cast := preload("res://scripts/siege/cast.gd")
const Overview := preload("res://scripts/field_line/overview.gd")
const TacticsPanel := preload("res://scripts/field_line/tactics_panel.gd")
const CommandPanel := preload("res://scripts/field_line/command_panel.gd")
@export_group("战术表")
@export var doctrine: Encounter.Command.Doctrine
@export_group("第二梯队")
@export var reserves: Encounter.Roster
@onready var lens: Camera3D = $View
@onready var library: Garrison = $Library
@onready var cast: Cast = $Ranks
@onready var hud: Overview = $Overlay/Overview
var battle := Encounter.new()
var orders := preload("res://scripts/field_line/order_overlay.gd").new()
var panel := TacticsPanel.new()
var command_panel: CommandPanel = CommandPanel.new()
var halted := false
var scale_view := 1.
var pan := Vector2.ZERO
var _front_focus := Vector2.ZERO
var _tail := 0.
var _previous_scale: float

func _ready() -> void:
	_previous_scale = get_viewport().scaling_3d_scale
	if get_viewport().size.x<=1600: get_viewport().scaling_3d_scale = 1.75
	var tiles: TileMapLayer = $GrassAtlas/MeadowTiles
	for j in 4:
		for i in 4: tiles.set_cell(Vector2i(i,j),0,Vector2i(4,3))
	var mat: ShaderMaterial = $Ground.material_override
	mat.set_shader_parameter("meadow",$GrassAtlas.get_texture())
	if not doctrine or not doctrine.valid():
		push_error("战术表缺失或无效，每类命令必须且只能有一条")
		process_mode = Node.PROCESS_MODE_DISABLED
		return
	var args := OS.get_cmdline_user_args()
	# 后台取帧由记录器独占固定步，首次场景切换也不能抢跑。
	if "--background-viewport" in args and OS.get_environment("GAME_PLAYER_BACKGROUND_SCENE")==scene_file_path: halted = true
	var seed_value := 7349
	for arg in args:
		if arg.begins_with("--seed="): seed_value = arg.get_slice("=",1).to_int()
	# 对照演练可预先完成双方部署；正常启动仍由场景资源及命令行创建会战。
	var prepared := not battle.army.is_empty()
	if not prepared:
		if reserves and not reserves.valid():
			push_error("第二梯队配置无效，请检查位置 0–7、兵种数据、角色场景和攻击动作")
			process_mode = Node.PROCESS_MODE_DISABLED
			return
		battle.deploy(library.guard,library.raider,doctrine,not "--no-wing" in args,
			Encounter.WING_TIME,seed_value,"--breach" in args,reserves)
	if "--no-reserves" in args: battle.command.doctrine.dispatch = false
	hud.bind(battle)
	$Overlay.add_child(orders)
	orders.bind(battle,lens)
	hud.show_orders = "--orders" in OS.get_cmdline_user_args()
	$Overlay.add_child(panel)
	panel.bind(battle.command.doctrine)
	panel.close_requested.connect(_toggle_orders)
	$Overlay.add_child(command_panel)
	command_panel.bind(battle.command)
	command_panel.close_requested.connect(_toggle_command)
	_camera()
	cast.bind_army(battle.army,library,lens)
	if reserves and not prepared:
		var mounted := 0
		for man in battle.army:
			if man.profile.stats.is_mounted(): mounted += 1
		print("field_line roster ",reserves.resource_path," mounted=",mounted)
	print("field_line ready ",battle.alive," width=",battle.line_length," drill=",battle.breach_drill,
		" preconfigured" if prepared else " seed=%d"%seed_value)

func _physics_process(_dt: float) -> void:
	if halted or panel.visible or command_panel.visible: return
	if not battle.finished:
		battle.advance()
		if battle.tick_count%15==1: _follow_front()
		if battle.finished: print("field_line end ",battle.time," ",battle.alive," ",battle.combat.melee_hits)
	elif _tail<1.5:
		_tail += Encounter.STEP
		for m in battle.army:
			m.advance_time(Encounter.STEP)
			m.finish_motion(Encounter.STEP)

func _process(delta: float) -> void:
	orders.visible = hud.visible and not (panel.visible or command_panel.visible)
	orders.expanded_hud = hud.show_orders
	orders.queue_redraw()
	if panel.visible or command_panel.visible: return
	var offset := Input.get_vector("ui_left","ui_right","ui_up","ui_down")
	pan = (pan+offset*delta*32.*scale_view).limit_length(70.)
	_camera()
	cast.refresh()
	hud.halted = halted
	hud.queue_redraw()

# 持续撤离会使实际接战点远离中线。只跟随仍在交锋的主群，忽略已溃散的尾兵。
func _follow_front() -> void:
	var weight := 0.
	var centre := Vector2.ZERO
	for s in battle.command.sections:
		if s.members.is_empty() or s.duty==Encounter.Contact.Duty.EXIT: continue
		var w := float(s.engaged)+.05*s.members.size()
		centre += s.centre*w
		weight += w
	if weight>0.:
		_front_focus = _front_focus.move_toward(_front_focus.lerp(centre/weight,.18),1.15)

func _camera() -> void:
	var t := battle.time
	var length := battle.line_length
	var advance := smoothstep(3.,10.,t)
	var tight := smoothstep(29.,33.,t)*(1.-smoothstep(36.,42.,t))
	var late := smoothstep(46.,56.,t)
	var yaw := deg_to_rad(lerpf(-8.,-14.,advance))
	var pitch := deg_to_rad(48.+advance+5.*tight+6.*late)
	var focus := Vector3(2.*advance+3.*tight-3.*late,.87,length*.13+4.*tight-14.*late)
	focus += Vector3(_front_focus.x,0.,_front_focus.y+6.)*late
	focus += Vector3(pan.x,0.,pan.y)
	var dist := length*(1.29-.04*advance-.19*tight-.23*late)*scale_view
	# 角色的头和眼只相隔 1 毫米。近裁面随镜头距离变化，远景仍能分清各层。
	lens.near = dist * 0.125
	lens.position = focus+Vector3(sin(yaw)*cos(pitch),sin(pitch),cos(yaw)*cos(pitch))*dist
	lens.look_at(focus)

func _toggle_orders() -> void:
	command_panel.hide()
	panel.visible = not panel.visible
	if panel.visible: panel.refresh()

func _toggle_command() -> void:
	panel.hide()
	command_panel.visible = not command_panel.visible
	if command_panel.visible: command_panel.inspect_section(orders.selected)

func _unhandled_input(event: InputEvent) -> void:
	if orders.visible and not panel.visible and not command_panel.visible and orders.input_order(event):
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_F2 or (event.keycode == KEY_ESCAPE and panel.visible):
			_toggle_orders()
			get_viewport().set_input_as_handled()
			return
		if event.keycode == KEY_F4 or (event.keycode == KEY_ESCAPE and command_panel.visible):
			_toggle_command()
			get_viewport().set_input_as_handled()
			return
		if panel.visible or command_panel.visible: return
		match event.keycode:
			KEY_SPACE: halted = not halted
			KEY_F3: hud.show_orders = not hud.show_orders
			KEY_R: get_tree().reload_current_scene()
			KEY_H: hud.visible = not hud.visible
			KEY_HOME:
				scale_view = 1.
				pan = Vector2.ZERO
	elif event is InputEventMouseButton and event.pressed:
		if panel.visible or command_panel.visible: return
		match event.button_index:
			MOUSE_BUTTON_WHEEL_UP: scale_view = maxf(.25,scale_view/1.125)
			MOUSE_BUTTON_WHEEL_DOWN: scale_view = minf(1.4,scale_view*1.125)

func _exit_tree() -> void:
	get_viewport().scaling_3d_scale = _previous_scale
	battle.close()

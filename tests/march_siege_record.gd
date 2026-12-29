extends SceneTree
## 只向真实视口送指令、调整观察机位和取帧。战斗照常由 F4 会战系统更新。
const FPS := 30
const SHOTS := [
	[0.,47.,6.,0.,1.24],
	[1.82,68.,20.,20.,.405],
	[3.7,67.,20.,20.,.40],
	[5.,34.,29.,17.,.68],
	[6.44,4.,38.,41.,.38],
	[7.9,2.,38.,48.,.35],
	[8.6,-4.,29.,6.,.66],
	[11.7,-6.,32.,1.,.60],
	[13.4,3.,38.,62.,.35],
	[15.2,4.,38.,61.,.46],
	[15.21,10.,-38.,28.,.32],
	[15.35,10.,-38.,28.,.32],
	[15.36,6.5,22.7,0.,.82],
	[18.7,6.5,22.7,0.,.81],
	[22.5,6.5,29.,0.,.73],
	[24.8,6.5,34.,6.,.68],
	[27.,4.,37.,9.,.62],
	[30.,1.,38.,23.,.35],
	[32.1,0.,38.,41.,.31],
	[32.11,-5.,-30.,-46.,.59],
	[34.8,-5.,-29.,-39.,.50],
	[34.81,15.,0.,44.,.53],
	[35.2,15.,0.,44.,.53],
	[38.,7.,0.,33.,.36],
	[41.5,6.,0.,20.,.25],
	[42.5,4.,-1.,26.,.36],
	[42.51,-6.,36.,-42.,.51],
	[45.8,-9.,30.,-58.,.48],
	[49.,-7.,19.,-63.,.44],
	[52.5,-6.,11.,-66.,.41],
	[55.,-4.,11.,-50.,.34],
	[56.,-4.,13.,-56.,.36],
	[56.01,-4.,-36.,-32.,.52],
	[58.9,2.,-37.,8.,.42],
	[58.91,5.,0.,20.,.34],
	[61.5,-6.,0.,-45.,.48],
	[64.,-10.,1.,-62.,.52],
	[66.5,-5.,1.,-26.,.64],
	[69.5,2.,0.,18.,.31],
	[74.6,1.,1.,26.,.305],
	[76.4,2.,1.,16.,.28],
	[80.,2.,0.,-10.,.27],
	[86.,1.,0.,-22.,.28],
	[91.,1.,0.,-26.,.30],
	[96.,.5,0.,-23.,.32],
	[99.,-10.,1.,-37.,.85],
	[130.,-10.,1.,-37.,.85]
]
# 接敌镜头不改变输入或时间步。通过 --contact 重放同一场战斗。
const CONTACT := [
	[15.36,6.5,22.7,0.,.82],
	[17.65,6.5,28.,4.,.69],
	[19.8,2.,38.,13.,.25],
	[22.,1.5,38.,16.,.155],
	[26.,1.5,38.,17.,.155],
	[29.,1.5,38.,22.,.17],
	[32.,1.,38.,26.,.17],
	[34.4,1.,38.,30.,.25],
	[34.41,12.,0.,38.,.52],
	[36.1,9.,0.,37.,.45],
	[38.,7.,0.,33.,.36],
	[39.4,6.,0.,33.,.28],
	[42.8,6.,0.,33.,.245],
	[46.,5.,0.,40.,.26],
	[48.,4.,0.,42.,.27],
	[50.,4.,0.,50.,.32],
	[53.,4.,0.,57.,.34],
	[54.5,4.,0.,58.,.42],
	[54.51,-7.,0.,-48.,.44],
	[58.,-9.,0.,-51.,.45],
	[61.,-11.,0.,-50.,.5],
	[64.,-10.,1.,-62.,.52]
]
var detail := false
var elevation := 0.
var scene: Node3D
var session: Node3D
var pointer := Vector2(390,911)
var destination := ""
var record := false
var serial := 0
var post := 0
var waiting := true
var snapshots := [0.,1.5,2.8,3.1,4.,6.55,6.7,6.9,7.8,8.53,10.,11.56,11.87,12.55,13.12,13.45,13.85,14.25,15.,15.5,16.5,17.,18.4,19.,20.5,21.7,22.5,23.5,24.,26.35,27.5,28.3,29.5,30.,31.,32.2,33.,34.,34.8,36.,38.,39.5,41.,42.,43.,44.,45.8,47.5,49.,51.,53.,55.,58.,61.5,64.,66.,69.5,72.,74.5,76.5,78.,81.,85.,89.,93.,96.,99.,102.,105.,108.]
func _initialize() -> void:
	call_deferred("_run")

func key(code: Key) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.pressed = true
	root.push_input(e,true)
	e.pressed = false
	root.push_input(e,true)

func mouse(p: Vector2,button := 0,stage := false) -> void:
	var m := InputEventMouseMotion.new()
	m.position = p
	root.push_input(m,true)
	if not button: return
	var e := InputEventMouseButton.new()
	e.position = p
	e.button_index = button
	e.ctrl_pressed = stage
	e.pressed = true
	root.push_input(e,true)
	e.pressed = false
	root.push_input(e,true)

func _frame(label: String) -> void:
	scene._camera()
	# 保留实际视口、场景和角色。近看坡面时，只沿原相机轨道抬高观察角度。
	if elevation>0.:
		var camera: Camera3D = scene.lens
		var pivot: Vector3 = scene.target+Vector3.UP*lerpf(4.98,0.,smoothstep(.34,1.,scene.zoom))
		camera.global_position = pivot+(camera.global_position-pivot).rotated(camera.global_basis.x,-deg_to_rad(elevation))
		camera.look_at(pivot)
	session._process(1./FPS)
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var path := destination.path_join(("f%05d.jpg"%serial) if record else (label+".png"))
	var err := image.save_jpg(path,.96) if record else image.save_png(path)
	if err!=OK:
		printerr("录制无法保存 ",path," ",error_string(err))
		quit(3)
		return
	if serial%180==0: print("frames ",serial," battle ",session.battle.time," size ",image.get_size())
	serial += 1

func _move(p: Vector2,button: int,frames: int,hold: int,label: String) -> void:
	var from := pointer
	for i in frames:
		pointer = from.lerp(p,smoothstep(0.,1.,float(i+1)/frames))
		mouse(pointer)
		if record: await _frame(label)
	mouse(p,button,label=="order0")
	for i in hold:
		if record or i==0: await _frame(label)

func _view(t: float) -> void:
	var last: Array = SHOTS[0]
	elevation = 0.
	var close := detail and t>=15.36 and t<64.
	for a: Array in (CONTACT if close else SHOTS):
		if t<=a[0]:
			var f := smoothstep(last[0],a[0],t)
			var raised := 12.*smoothstep(3.76,5.,t)*(1.-smoothstep(5.,6.44,t))
			raised += 4.25*smoothstep(66.,69.5,t)*(1.-smoothstep(96.,99.,t))
			if close:
				elevation = 31.*smoothstep(17.65,19.8,t)*(1.-smoothstep(34.4,34.41,t))
				elevation += 13.*smoothstep(38.,39.4,t)*(1.-smoothstep(50.,54.5,t))
				raised -= 2.85*smoothstep(17.65,19.8,t)*(1.-smoothstep(34.4,34.41,t))
				raised -= 2.7*smoothstep(38.,39.4,t)*(1.-smoothstep(53.,54.5,t))
			scene.target = Vector3(lerpf(last[1],a[1],f),raised,lerpf(last[2],a[2],f))
			scene.yaw = lerpf(last[3],a[3],f)
			scene.zoom = lerpf(last[4],a[4],f)
			scene.goal = scene.zoom
			break
		last = a

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty() or not args[0].is_absolute_path():
		printerr("需要指定项目外的绝对输出目录")
		quit(3)
		return
	destination = args[0].replace("\\","/").simplify_path()
	var project := ProjectSettings.globalize_path("res://").replace("\\","/").trim_suffix("/")
	if (destination.to_lower()+"/").begins_with(project.to_lower()+"/") or not DirAccess.dir_exists_absolute(destination):
		printerr("输出目录必须已存在并位于项目外")
		quit(3)
		return
	detail = "--contact" in args
	record = "--film" in args
	var pinned := "--pin" in args
	change_scene_to_file("res://scenes/east_march.tscn")
	await scene_changed
	scene = current_scene
	scene.set_process(false)
	key(KEY_F4)
	session = scene.siege
	if not session or not session.ready_for_input:
		quit(1)
		return
	session.set_process(false)
	session.set_physics_process(false)
	var hud: Control = session.hud
	hud.show_pointer = true
	await RenderingServer.frame_post_draw
	var sim = session.battle
	for i in (40 if record else 1):
		await _frame("plan")
	for i in [0,3,1,2]:
		await _move(hud.card(i).get_center(),1,14,8,"pick%d"%i)
		if i==2 and pinned:
			key(KEY_P)
			if not sim.columns[2].pinned:
				quit(2)
				return
		if i==3:
			key(KEY_Q)
			if not sim.blasting(3):
				quit(2)
				return
			for j in (22 if record else 1): await _frame("bombard")
		var p: Vector2 = hud.marker([-1,0,0,1][i])
		await _move(p,2,22,16,"order%d"%i)
	if sim.orders!=4:
		printerr("orders missed ",sim.orders)
		quit(1)
		return
	await _move(hud.start_box().get_center(),1,20,1,"launch")
	hud.show_pointer = false
	if not sim.started:
		quit(1)
		return
	for n in 3900:
		for k in 2:
			session._physics_process(1./60.)
		var time: float = sim.time
		_view(time)
		if time>=15.3 and waiting:
			waiting = false
			if not sim.columns[0].open or not sim.columns[0].staging_only or sim.columns[0].admitted:
				quit(2)
				return
			scene._camera()
			key(KEY_SPACE)
			hud.show_pointer = true
			await _move(hud.card(0).get_center(),1,22,16,"select_north")
			await _move(hud.marker(-1),2,32,32,"climb")
			if sim.columns[0].staging_only or sim.orders!=5:
				quit(2)
				return
			await _move(hud.start_box().get_center(),1,22,1,"resume")
			hud.show_pointer = false
			if sim.paused:
				quit(2)
				return
		var save := false
		if not snapshots.is_empty() and time>=snapshots[0]:
			snapshots.pop_front()
			save = true
		if sim.winner>=0: post+=1
		if record or save or post==1:
			await _frame("t%05d"%roundi(time*100))
		else:
			hud.refresh(1./FPS)
			session.effects.refresh(time-session.last_time)
			session.last_time = time
		if post>=85: break
	print("battle duration ",sim.time," winner ",sim.winner," hits ",sim.combat.melee_hits," missile ",sim.combat.rocks," shots ",sim.combat.volleys," encoded ",serial)
	for col in sim.columns:
		print(col.title," ",col.first_entry," ",col.taken,"/",col.alive)
	for sector in sim.tactics.sectors:
		print("side ",sector.side," patrol ",sector.patrol.sent_at," gate guards ",sector.rear.sent_at,
			" to gate ",sector.rear.to_gate," diverted ",sector.relief.units.size()," at ",sector.relief_time," joined ",sector.join_time)
	var south = sim.gear.lanes[1]
	print("south ",south.hits," opened ",south.flow.released," gate bows ",sim.gate_bows)
	var ok: bool = sim.winner==0 and south.passable and sim.gear.bridge[1]==0.
	var transfer = sim.tactics.sectors[1]
	ok = ok and transfer.rear.arrived and transfer.patrol.arrived and transfer.rear.to_gate==pinned
	ok = ok and (transfer.relief_time<0. if pinned else transfer.joined)
	key(KEY_ESCAPE)
	quit(0 if ok else 1)

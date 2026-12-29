extends Node
## 六场均从第零拍重放，同一段 A 和 B 固定时间窗、机位、观察的队号。字幕不发令。
const Session := preload("res://scripts/field_line/session.gd")
const Setup := preload("res://tests/field_battle_setup.gd")
const Variants := preload("res://tests/field_variants.gd")
const Observer := preload("res://tests/field_observer.gd")
const STAGE := "res://scenes/field_line.tscn"
const FPS := 30
enum Programme { ORDERS, TACTICS, REINFORCED, MANOEUVRES, SUPPORT, RESERVES, PASSAGE, DISPATCH }
const DISPATCH_SHOTS := [
	["base","常规长阵  ·  正面增援",2,25,0,6,53,30,37],
	["units","交换兵种  ·  前排交接",9,21,-10,-3,38,27,5],
	["plans","交换战术  ·  外翼转向",11,24,0,44,47,31,23],
	["delay","交换动员  ·  接应先锋",39,49,1,12,40,37,38],
	["slots","交换部署  ·  侧翼交锋",11,23,-1,-44,47,24,12],
	["mirror","四项互换  ·  接应撤令",24,35,-2,9,48,36,38],
]
const PASSAGE_SHOTS := [
	["base","常规长阵  ·  右军接替",13,24,5.,-11.,40.,34,16],
	["units","交换兵种  ·  左军开列",10,19,-10.,-4.,36.,27,5],
	["plans","交换战术  ·  外线拦截",10,21,2.,-47.,53.,24,32],
	["delay","交换动员  ·  前排交班",15,25,4.,-12.,36.,34,16],
	["slots","交换部署  ·  侧翼回切",11,23,-5.,-46.,49.,24,12],
	["mirror","四项互换  ·  接替与撤离",13,23,-5.,19.,41.,30,8],
]
const RESERVE_SHOTS := [
	["base","常规长阵",43,53,13.,16.,49.,37,9],
	["units","交换兵种",3,24,0.,4.,158.,35,37],
	["plans","交换军团战术",46,57,16.,12.,66.,39,28],
	["delay","交换动员时刻",51,60,-2.,6.,48.,28,5],
	["slots","交换待命布置",37,47,4.,-31.,48.,32,34],
	["mirror","四项互换",51,69,5.,14.,100.,34,39],
]
const REINFORCED := [["reinforced","侧翼增援",46,58,5.,-6.,46.,35,28]]
const SUPPORT := [
	["base","接应队与先锋",19,28,5.,16.,66.,38,20],
	["base","接应队与对手",22,28,5.,16.,38.,38,7],
]
const SHOTS := [
	["base","常规长阵",3,20,0.,12.,162.,24,31],
	["units","交换兵种",10,20,0.,44.,66.,31,23],
	["plans","交换军团战术",12,23,0.,45.,61.,31,23],
	["delay","交换动员时刻",10,21,0.,43.,67.,39,11],
	["slots","交换待命布置",20,31,3.,13.,62.,37,19],
	["mirror","四项互换",17,29,0.,12.,161.,32,39],
]
const COLORS := [Color("54f3db"),Color("ffcd68")]
const INK := Color("091c2ef2")
var font := SystemFont.new()
var frames := 0
var scene: Session
var shot: Array
var title: String
var label: Control
var show_stock := false
var show_passage := false

func _track(s: Session.Encounter.Command.Sector, tint: Color) -> void:
	for b in s.members:
		if b.man.hp<=0. or not b.man.deployed or scene.lens.is_position_behind(b.man.pos): continue
		var at := scene.lens.unproject_position(b.man.pos)+Vector2.DOWN*2.
		var r := clampf(at.distance_to(scene.lens.unproject_position(b.man.pos+scene.lens.global_basis.x*scene.battle.pitch*.36)),4.,20.)
		var offset := Vector2.RIGHT*r
		label.draw_line(at-offset,at+offset,INK,6.,true)
		label.draw_line(at-offset,at+offset,tint,3.5,true)

func _caption() -> void:
	var b := scene.battle
	if show_passage:
		var count := 0
		for foot in b.field.soldiers:
			if foot.passage_for!=shot[7] or foot.contact or foot.man.hp<=0. or not foot.man.deployed: continue
			var pos := scene.lens.unproject_position(foot.man.pos)+Vector2.DOWN*9.
			label.draw_circle(pos,6.,INK)
			label.draw_circle(pos,4.,Color.WHITE)
			count += 1
		if count>0:
			label.draw_rect(Rect2(1244,22,332,52),INK)
			label.draw_string(font,Vector2(1252,57),"白点    正为 #%02d 让位的友军"%shot[7],HORIZONTAL_ALIGNMENT_CENTER,316,21,Color.WHITE)
	if show_stock:
		var stock := "可调预备队     左军 %d     右军 %d"%[b.command.directors[0].spare,b.command.directors[1].spare]
		label.draw_rect(Rect2(1190,22,386,52),INK)
		label.draw_string(font,Vector2(1204,57),stock,HORIZONTAL_ALIGNMENT_CENTER,358,21,Color.WHITE)
	label.draw_rect(Rect2(24,22,430,86),INK)
	label.draw_rect(Rect2(24,22,5,86),COLORS[0])
	label.draw_string(font,Vector2(46,57),title,HORIZONTAL_ALIGNMENT_LEFT,385,24,Color.WHITE)
	label.draw_string(font,Vector2(46,91),"局内 %05.2f 秒     可战   %03d  /  %03d"%[b.time,b.capable[0],b.capable[1]],HORIZONTAL_ALIGNMENT_LEFT,380,20,Color("b9d7e9"))
	for k in 2:
		var index: int = shot[7+k]
		var s := b.command.sections[index]
		_track(s,COLORS[k])
		var x := 24.+k*376.
		label.draw_rect(Rect2(x,924.,368,52),INK)
		label.draw_rect(Rect2(x,924.,5,52),COLORS[k])
		var msg := s.decision if not s.members.is_empty() else "已离场"
		var army := ("左 " if s.team==0 else "右 ") if show_stock or show_passage else ""
		label.draw_string(font,Vector2(x+18,958),army+"#%02d   %s"%[index,msg],HORIZONTAL_ALIGNMENT_LEFT,235,21,COLORS[k])
		label.draw_string(font,Vector2(x+236,958),"接敌 %d 人"%s.engaged,HORIZONTAL_ALIGNMENT_RIGHT,113,18,Color.WHITE)

func _new_scene(value: int, variant: String) -> bool:
	var tree := get_tree()
	tree.unload_current_scene()
	await tree.process_frame
	scene = (load(STAGE) as PackedScene).instantiate() as Session
	scene.battle = Setup.deploy(shot[0],value)
	if not Variants.apply(scene.battle,variant): return false
	tree.root.add_child(scene)
	tree.current_scene = scene
	scene.set_physics_process(false)
	scene.set_process(false)
	scene.hud.hide()
	scene.orders.hide()
	label = Control.new()
	scene.get_node("Overlay").add_child(label)
	label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	label.draw.connect(_caption)
	_frame_line(Vector3(shot[4],.8,shot[5]),shot[6])
	var initial := [360,360+4*Setup.Battle.WING] if shot[0]=="reinforced" else [360,360]
	return scene.halted and scene.battle.tick_count==0 and scene.battle.alive==initial and not scene.battle.breach_drill

func _frame_line(focus: Vector3, distance: float) -> void:
	scene.lens.near = distance*.12
	scene.lens.position = focus+Vector3(-.11,.84,.53).normalized()*distance
	scene.lens.look_at(focus)

func start(original: Session, dst: String, programme: Programme) -> void:
	var reinforced := programme==Programme.REINFORCED
	var manoeuvres := programme==Programme.MANOEUVRES
	var support := programme==Programme.SUPPORT
	var seed_value := -1
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--seed="): seed_value = arg.get_slice("=",1).to_int()
	if original.scene_file_path!=STAGE or seed_value!=7356 or not "--no-wing" in OS.get_cmdline_user_args():
		_fail("长阵入口与对照配置不一致")
		return
	font.font_names = PackedStringArray(["Microsoft YaHei UI","Microsoft YaHei","Noto Sans CJK SC"])
	font.font_weight = 650
	var chapters: Array[Dictionary] = []
	var runs: Array[Dictionary] = []
	var root := get_tree().root
	var list := REINFORCED if reinforced else SHOTS
	var variants := ["current","together"] if reinforced else ["off","together"]
	if manoeuvres: variants = ["together"]
	show_stock = programme==Programme.RESERVES
	var dispatch := programme==Programme.DISPATCH
	show_passage = programme==Programme.PASSAGE or dispatch
	if show_passage:
		list = DISPATCH_SHOTS if dispatch else PASSAGE_SHOTS
		variants = ["current"]
	if show_stock:
		list = RESERVE_SHOTS
		variants = ["current"]
	if support:
		list = SUPPORT
		variants = ["push"]
	# 后台入口校验后，补充战例从零部署带右侧增援的 7349。清单记录战例本身的种子。
	if reinforced: seed_value = 7349
	for index in list.size():
		shot = list[index]
		if not reinforced and not support: chapters.append({"name":shot[1],"start":frames})
		for variant in variants:
			title = "%s   %02d    %s"%["A  关闭三项" if variant=="off" else "B  开启三项",index+1,shot[1]]
			if manoeuvres: title = "新路线   %02d    %s"%[index+1,shot[1]]
			if show_stock: title = "第二梯队   %02d    %s"%[index+1,shot[1]]
			if show_passage: title = "%02d    %s"%[index+1,shot[1]]
			if support:
				title = "仅开接应  ·  "+shot[1]
				var cuts := [[19,"待命"],[22.5,"接令"],[25.5,"撤令"]] if index==0 else [[22,"接近"],[24.75,"接触"],[25.5,"转补线"]]
				for cut in cuts:
					chapters.append({"name":shot[1]+" · "+cut[1],"start":frames+roundi((cut[0]-shot[2])*FPS)})
			if reinforced:
				title = "7349   侧翼增援   "+("A  接防关" if variant=="current" else "B  接防开")
				for mark in [[0,"交战区"],[75,"敌队前压"],[150,"局部接战"]]:
					chapters.append({"name":title+" · "+mark[1],"start":frames+mark[0]})
			if not await _new_scene(seed_value,variant):
				_fail("未从相同部署开始")
				return
			var b := scene.battle
			var first := frames
			var probe := Observer.new()
			print("compare start ",title," ",frames," simulation seed=",seed_value," initial=",b.alive)
			while b.tick_count<shot[3]*60:
				if b.finished:
					_fail("所选片段超出战斗")
					return
				b.advance()
				probe.sample(b)
				if b.tick_count<=shot[2]*60 or b.tick_count%2!=0: continue
				# 先交代梯队纵深，再顺着第二梯队的行程拉近。仅移动录制镜头。
				if dispatch and index==0:
					var zoom := smoothstep(5.,14.,b.time)
					_frame_line(Vector3(0.,.8,0.).lerp(Vector3(shot[4],.8,shot[5]),zoom),lerpf(164.,shot[6],zoom))
				if show_stock and shot[0]=="units":
					var zoom := smoothstep(8.,20.,b.time)
					_frame_line(Vector3(0.,.8,4.),lerpf(158.,59.,zoom))
				if show_stock and shot[0]=="mirror":
					var zoom := smoothstep(53.,67.,b.time)
					_frame_line(Vector3(5.,.8,lerpf(14.,2.,zoom)),lerpf(100.,61.,zoom))
				scene.cast.refresh()
				label.queue_redraw()
				await RenderingServer.frame_post_draw
				var pixels := root.get_texture().get_image()
				if not pixels or pixels.save_jpg(dst.path_join("%05d.jpg"%frames),.95)!=OK:
					_fail("保存失败")
					return
				frames+=1
			runs.append({"case":shot[0],"variant":variant,"start":first,"frames":frames-first,
				"from":shot[2],"to":shot[3],"track":[shot[7],shot[8]],"trace":probe.trace})
			if not reinforced and index==0 and variant=="together":
				label.hide()
				scene._toggle_command()
				scene.command_panel._select_page(scene.command_panel.Page.AUTHORITY)
				await RenderingServer.frame_post_draw
				if root.get_texture().get_image().save_png(dst.path_join("authority.png"))!=OK:
					_fail("面板截图失败")
					return
	var report := {"pid":OS.get_process_id(),"project":ProjectSettings.globalize_path("res://"),
		"scene":scene.scene_file_path,"engine":Engine.get_version_info().string,"seed":seed_value,
		"renderer":RenderingServer.get_current_rendering_method(),"fps":FPS,"frames":frames,"chapters":chapters,"runs":runs}
	var file := FileAccess.open(dst.path_join("report.json"),FileAccess.WRITE)
	if not file:
		_fail("写入清单失败")
		return
	file.store_string(JSON.stringify(report))
	file.close()
	get_tree().quit()

func _fail(why: String) -> void:
	push_error(why)
	get_tree().quit(1)

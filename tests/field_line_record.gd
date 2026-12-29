extends SceneTree
## 在物理时钟的整步间取真实视口，不传入任何单位坐标或预录事件。
const Session := preload("res://scripts/field_line/session.gd")
const FPS := 30
const STILLS := [0,87,180,360,645,765,900,951,1002,1110,1230,1455,1590,1755]

# 对照录像在同一块地面上固定机位。标记只读实机脚点，目标离场后不追随其他人。
class Track extends Control:
	var battle_view: Session.Encounter
	var unit: Session.Encounter.Man
	var company: Array[Session.Encounter.Man] = []
	var follow: Array[Session.Encounter.Man] = []
	var rear := -1
	var span: float
	var view: Camera3D
	var font := SystemFont.new()
	var wing := false
	var side := 0
	var detail := false
	var exchange := false
	var number: int
	var clock: float
	var path := PackedVector2Array()

	func _ready() -> void:
		font.font_names = PackedStringArray(["Microsoft YaHei UI","Microsoft YaHei","Noto Sans CJK SC"])
		font.font_weight = 650

	func _draw() -> void:
		if exchange:
			_draw_exchange()
			return
		if not company.is_empty():
			_draw_company()
			return
		var label := "有近翼增援" if wing else "无近翼增援"
		var fg := Color("ffba89") if wing else Color("b4e2ff")
		var ink := Color("112335ed")
		var time := "%05.2f s"%clock
		draw_rect(Rect2(0,0,size.x,74),ink)
		if detail: label = "局部观察"
		draw_string(font,Vector2(34,50),label,HORIZONTAL_ALIGNMENT_LEFT,360,34,fg)
		draw_string(font,Vector2(size.x-244,50),time,HORIZONTAL_ALIGNMENT_RIGHT,205,32,Color.WHITE)
		var status := ("盾剑" if side==0 else "战斧")+"  #%d"%number
		if unit.hp<=0.:
			status += "    已阵亡"
		else:
			var p := view.unproject_position(unit.pos)
			path.append(p)
			if path.size()>FPS: path.remove_at(0)
			if path.size()>1: draw_polyline(path,Color("aeffffbf"),4.,true)
			var head := p+Vector2.UP*72.
			draw_circle(head,10.,ink,true,-1.,true)
			draw_circle(head,7.,Color("82fcff"),true,-1.,true)
			draw_arc(p-Vector2(0,26),37.,0.,TAU,48,ink,7.,true)
			draw_arc(p-Vector2(0,26),37.,0.,TAU,48,Color("82fcff"),4.,true)
		draw_string(font,Vector2(0,50),status,HORIZONTAL_ALIGNMENT_CENTER,size.x,32,Color("82fcff"))

	func _draw_exchange() -> void:
		Session.Overview.Marks.paint(self,battle_view,view)
		var fight := battle_view.combat
		var title := "盾剑   /   战斧      %05.2f 秒" % clock
		draw_rect(Rect2(28,25,469,200),Color("0c2136ed"))
		draw_string(font,Vector2(52,62),title,HORIZONTAL_ALIGNMENT_LEFT,425,28,Color.WHITE)
		draw_string(font,Vector2(52,100),"弧线   格挡     %d  /  %d" % fight.blocks,HORIZONTAL_ALIGNMENT_LEFT,425,24,Session.Overview.Marks.GUARD)
		draw_string(font,Vector2(52,135),"交叉   合击     %d  /  %d" % fight.assists,HORIZONTAL_ALIGNMENT_LEFT,425,24,Session.Overview.Marks.PAIR)
		draw_string(font,Vector2(52,170),"协防连线  %d    补位短线  %d" % [fight.cover[0],battle_view.command.ranks.replacements[0]],HORIZONTAL_ALIGNMENT_LEFT,425,23,Session.Overview.Marks.LINK)
		draw_string(font,Vector2(52,205),"绕侧短线     侧击命中  %d" % fight.hook_hits[1],HORIZONTAL_ALIGNMENT_LEFT,425,23,Session.Overview.Marks.FLANK)

	# 开战时锁定原编制。即使后续调令有变，也不把临时加入的邻兵算入这支队伍。
	func bind_company(battle: Session.Encounter, id: int) -> bool:
		battle_view = battle
		number = id
		span = battle.pitch*.255
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--rear="): rear = arg.get_slice("=",1).to_int()
		for b in battle.field.soldiers:
			if b.company==rear: follow.append(b.man)
			if b.company!=number: continue
			company.append(b.man)
			side = b.team
		if company.is_empty(): return false
		return true

	func _tags(members: Array[Session.Encounter.Man], color: Color) -> int:
		var living := 0
		for m in members:
			if m.hp<=0. or not m.deployed: continue
			living += 1
			if view.is_position_behind(m.pos): continue
			var a := view.unproject_position(m.pos-Vector3.RIGHT*span)
			var b := view.unproject_position(m.pos+Vector3.RIGHT*span)
			draw_line(a,b,Color("06192b"),7.,true)
			draw_line(a,b,color,4.,true)
		return living

	func _row(idx: int, members: Array[Session.Encounter.Man], color: Color, y: int) -> void:
		var s := battle_view.command.sections[idx]
		var alive := _tags(members,color)
		var name := "盾剑" if s.team==0 else "战斧"
		var order := s.decision
		if s.nerve.covering>=0: order += " #%d"%s.nerve.covering
		if s.action==Session.Encounter.Command.Director.Kind.WHEEL:
			order = ["外移","绕进","内切","侧压"][s.flank_stage]+" 目标 #%d"%s.flank_mark
		var txt := "%s #%d     %s"%[name,idx,order]
		draw_rect(Rect2(20,y,772,47),Color("0a2332ed"))
		draw_rect(Rect2(20,y,5,47),color)
		draw_string(font,Vector2(39,y+32),txt,HORIZONTAL_ALIGNMENT_LEFT,279,22,color)
		var info := "在场 %d/%d     接敌 %d     士气 %d     主群 %d%%"%[alive,members.size(),s.engaged,roundi(s.nerve.morale),roundi(s.nerve.cohesion)]
		if s.absorbed_by>=0:
			info = "原队在场 %d/%d    已移交指挥权"%[alive,members.size()]
		elif s.merged_from>=0:
			info = "原队 %d/%d   合编 %d 人    接敌 %d    主群 %d%%"%[alive,members.size(),s.members.size(),s.engaged,roundi(s.nerve.cohesion)]
		draw_string(font,Vector2(315,y+32),info,HORIZONTAL_ALIGNMENT_LEFT,464,21,Color.WHITE)

	func _draw_company() -> void:
		_row(number,company,Color("66f7ff"),20)
		if not follow.is_empty(): _row(rear,follow,Color("ffcc5b"),72)
		draw_rect(Rect2(size.x-177,20,157,47),Color("0a2332ed"))
		draw_string(font,Vector2(size.x-177,52),"%05.2f 秒"%clock,HORIZONTAL_ALIGNMENT_CENTER,157,22,Color.WHITE)

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.size() or not args[0].is_absolute_path():
		quit(2)
		return
	var folder := args[0].replace("\\","/").simplify_path()
	var project := ProjectSettings.globalize_path("res://").replace("\\","/").trim_suffix("/")
	if (folder.to_lower()+"/").begins_with(project.to_lower()+"/") or not DirAccess.dir_exists_absolute(folder):
		quit(2)
		return
	var film := "--film" in args
	var evidence: FileAccess
	var originals := PackedInt32Array()
	if "--witness" in args:
		evidence = FileAccess.open(folder.path_join("recorded.csv"),FileAccess.WRITE)
		if not evidence:
			quit(2)
			return
		evidence.store_line("t,id,team,group,x,z,company,pitch")
	change_scene_to_file("res://scenes/field_line.tscn")
	await scene_changed
	var scene := current_scene as Session
	if evidence:
		for soldier in scene.battle.field.soldiers: originals.append(soldier.company)
	scene.set_physics_process(false)
	scene.set_process(false)
	var mark: Track
	var centre := Vector3(13.,.86,10.)
	var start := 27.
	var finish := 39.
	var height := 40.
	for arg in args:
		if arg.begins_with("--height="):
			height = arg.get_slice("=",1).to_float()
			if not is_finite(height) or height<=0.:
				quit(2)
				return
		if not arg.begins_with("--detail="): continue
		var values := arg.get_slice("=",1).split_floats(",")
		if values.size()!=4 or values[2]<0. or values[3]<=values[2]:
			quit(2)
			return
		centre = Vector3(values[0],.86,values[1])
		start = values[2]
		finish = values[3]
	for arg in args:
		var by_company := arg.begins_with("--company=")
		var exchange := arg=="--exchange"
		if not exchange and not by_company and not arg.begins_with("--watch="): continue
		if mark or (not exchange and not arg.get_slice("=",1).is_valid_int()):
			quit(2)
			return
		var id := 0 if exchange else arg.get_slice("=",1).to_int()
		mark = Track.new()
		mark.view = scene.lens
		if exchange:
			mark.exchange = true
			mark.battle_view = scene.battle
			scene.lens.position = centre+Vector3(0.,height,height*.36)
		elif by_company:
			if not mark.bind_company(scene.battle,id):
				mark.free()
				quit(2)
				return
			scene.lens.position = centre+Vector3(0.,height,height*.36)
		else:
			if id<0 or id>=scene.battle.army.size():
				mark.free()
				quit(2)
				return
			mark.unit = scene.battle.army[id]
			mark.number = id
			mark.side = scene.battle.field.soldiers[id].team
			mark.detail = Array(args).any(func(a: String)->bool: return a.begins_with("--detail="))
			mark.wing = not "--no-wing" in args
			scene.lens.position = centre+(Vector3(-2.,27.,12.) if mark.detail else Vector3(-4.,36.,21.))
		scene.hud.hide()
		scene.get_node("Overlay").add_child(mark)
		mark.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		scene.lens.near = scene.lens.position.distance_to(centre)*.125
		scene.lens.look_at(centre)
	# 录制可选的 F4 观察段，调用正式面板，保持同一物理时钟，关闭后从原步继续。
	var inspect := not mark and "--inspect" in args
	var shown := [false,false]
	var morale := "--morale" in args
	var after := 0
	var n := 0
	while after<43:
		if mark and n>=FPS*finish: break
		var capture := n>=FPS*start if mark else film or n in STILLS or scene.battle.finished
		if inspect and not scene.command_panel.visible:
			for i in range(scene.battle.command.sections.size()-1,-1,-1):
				var squad := scene.battle.command.sections[i]
				if shown[squad.team] or squad.members.is_empty(): continue
				var desired := Session.Encounter.Command.Director.Kind.RELIEF if squad.team==0 else Session.Encounter.Command.Director.Kind.WHEEL
				if morale:
					if squad.duty!=Session.Encounter.Contact.Duty.FALL or squad.nerve.escort<0 or squad.engaged<1: continue
					if scene.battle.time-squad.ordered_at<.4: continue
				elif squad.action!=desired or scene.battle.time-squad.ordered_at<.75: continue
				scene._process(1./FPS)
				scene._toggle_command()
				scene.command_panel._select_team(squad.team)
				scene.command_panel._select_section(i)
				if morale: scene.command_panel._select_morale()
				shown[squad.team] = true
				print("inspect ",n," t=",scene.battle.time," company=",i," action=",squad.decision)
				break
		if inspect and not film: capture = scene.command_panel.visible
		if capture:
			if mark:
				mark.clock = scene.battle.time
				mark.queue_redraw()
				scene.cast.refresh()
			else:
				scene._process(1./FPS)
			await RenderingServer.frame_post_draw
			var image := root.get_texture().get_image()
			var path := folder.path_join("f%05d."%n+("jpg" if film else "png"))
			var error := image.save_jpg(path,.96) if film else image.save_png(path)
			if error!=OK:
				printerr("无法保存录像 ",error_string(error))
				quit(3)
				return
			if scene.command_panel.visible:
				var shot := folder.path_join("inspect_%05d.png"%n)
				if image.save_png(shot)!=OK:
					quit(3)
					return
				if not film:
					scene._toggle_command()
					if not false in shown: break
					continue
				for j in range(1,4*FPS):
					var copy := folder.path_join("f%05d.jpg"%(n+j))
					if DirAccess.copy_absolute(path,copy)!=OK:
						quit(3)
						return
				n += 4*FPS
				scene._toggle_command()
				continue
			if n%150==0 or not film: print("frame ",n," t=",scene.battle.time," size ",image.get_size())
		if not film and scene.battle.finished: break
		if scene.battle.finished: after += 1
		for i in 2:
			var before := scene.battle.tick_count
			scene._physics_process(Session.Encounter.STEP)
			if evidence and before!=scene.battle.tick_count and (not mark or n>=FPS*start):
				var row := ""
				for b in scene.battle.field.soldiers:
					if b.man.hp<=0. or not b.man.deployed: continue
					row += "%.5f,%d,%d,%d,%.4f,%.4f,%d,%.6f\n"%[scene.battle.time,b.id,b.team,b.group,b.man.pos.x,b.man.pos.z,originals[b.id],scene.battle.pitch]
				evidence.store_string(row)
		n += 1
		if n%12==0 and not capture: await process_frame
	if evidence: evidence.close()
	print("recorded ",n," ",scene.battle.time," ",scene.battle.alive," ",scene.battle.combat.melee_hits)
	quit()

extends Node
## 由 game_player_background 挂入。固定每帧两个真实物理步，逐章重载正式长阵场景。
const Session := preload("res://scripts/field_line/session.gd")
const Drill := preload("res://tests/field_drills.gd")
const FPS := 30
## 切换录制清单。保留六项手动军令演练，战术对照使用同一后台视口。
const Tactics := preload("res://tests/field_tactics_record.gd")
const Programme := Tactics.Programme
const RECORD := Programme.ORDERS
var frames: int = 0
var chapters: Array[Dictionary] = []

func start(session: Node, dst: String) -> void:
	if RECORD!=Programme.ORDERS:
		var recording := Tactics.new()
		add_child(recording)
		await recording.start(session,dst,RECORD)
		return
	var scene := session as Session
	var tree := get_tree()
	var root := tree.root
	# 第一章用同一机位、种子与命令时刻对照单队和全线，其余章节各跑一次。
	for run in Drill.NAMES.size()+1:
		var index := maxi(0,run-1)
		var whole_line := run==1
		if run>0:
			if tree.reload_current_scene()!=OK:
				_fail("重开失败")
				return
			await tree.scene_changed
			scene = tree.current_scene as Session
		scene.set_physics_process(false)
		scene.set_process(false)
		scene.hud.hide()
		var battle := scene.battle
		if battle.tick_count!=0 or battle.alive!=[360,360] or battle.breach_drill:
			_fail("布阵或起始物理步错误 %d"%battle.tick_count)
			return
		var section := battle.command.sections[Drill.UNITS[index]]
		scene.orders.selected = Drill.UNITS[index]
		scene.orders.chapter = "%02d / 06    %s"%[index+1,Drill.NAMES[index]]
		if index==0:
			scene.orders.chapter = "01B    全线原地坚守" if whole_line else "01A    单队原地坚守"
			scene.orders.chapter_scope = "主阵 12 队" if whole_line else "只令 #00 停步"
		if not whole_line:
			chapters.append({"name":"单队与全线坚守" if index==0 else Drill.NAMES[index],"start":frames})
		var focus := Vector3(-8. if index==5 else 0.,.8,-39.)
		scene.lens.near = 3.
		scene.lens.position = focus+Vector3(-4.,36.,20.)
		scene.lens.look_at(focus)
		print("drill chapter ",index+1," frame ",frames)
		# 撤退从交战前开始展示，快进部分也完整执行决策。
		while battle.tick_count<Drill.END[index]:
			if battle.finished:
				_fail("提前结束")
				return
			if battle.tick_count==Drill.ISSUE[index]:
				var accepted := Drill.hold_line(battle) if whole_line else Drill.order(battle,index)
				if not accepted:
					_fail("军令被拒")
					return
			battle.advance()
			if battle.tick_count%2!=0 or (index==5 and battle.tick_count<=150): continue
			scene.cast.refresh()
			scene.orders.queue_redraw()
			await RenderingServer.frame_post_draw
			var pixels := root.get_texture().get_image()
			if pixels==null or pixels.is_empty() or pixels.save_jpg(dst.path_join("%05d.jpg"%frames),.95)!=OK:
				_fail("保存视口失败")
				return
			frames+=1
		print("drill end ",index+1," #",scene.orders.selected," ",section.decision," ",section.centre," peak=",section.mission.peak," side=",section.mission.side_peak)
	var report: Dictionary = {"pid":OS.get_process_id(),"project":ProjectSettings.globalize_path("res://"),
		"scene":scene.scene_file_path,"engine":Engine.get_version_info().string,
		"renderer":RenderingServer.get_current_rendering_method(),"fps":FPS,"frames":frames,"chapters":chapters}
	var file := FileAccess.open(dst.path_join("report.json"),FileAccess.WRITE)
	if not file:
		_fail("不能写入录像清单")
		return
	file.store_string(JSON.stringify(report))
	file.close()
	tree.quit()

func _fail(reason: String) -> void:
	push_error(reason)
	get_tree().quit(1)

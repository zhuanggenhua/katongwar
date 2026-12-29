extends Control
## 整场只读命令和战斗计数，不根据时间编排突破或包围的提示。
const ValleyUI := preload("res://scripts/atlas/valley_ui.gd")
const Encounter := preload("res://scripts/field_line/encounter.gd")
const Marks := preload("res://scripts/field_line/melee_marks.gd")
const BLUE := Color("9fdcff")
const RED := Color("ffb18c")
const GOLD := Color("ffdc93")
const WHITE := Color("fff6e4")
const PANEL := Color("073e43f5")
var battle: Encounter
var halted := false
var font := SystemFont.new()
var initial: Array[int] = []
var show_orders := false
const Kind := Encounter.Command.Director.Kind
const Duty := Encounter.Contact.Duty
const INK := [Color("7cebff"),Color("ffd061"),Color("ff85b0"),Color("97ffa3")]

func _ready() -> void:
	font.font_names = PackedStringArray(["Microsoft YaHei UI","Microsoft YaHei","Noto Sans CJK SC"])
	font.font_weight = 650

func _plate(rect: Rect2) -> void:
	ValleyUI.panel(self,rect,PANEL,Color("4c9488"))

func bind(value: Encounter) -> void:
	battle = value
	initial.assign(battle.alive)
	queue_redraw()

func _label(at: Vector2,text: String,color: Color,px: int,width: int,alignment := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	draw_string(font,at,text,alignment,width,px,color)

func _orders() -> void:
	var view := get_viewport().get_camera_3d()
	if not view: return
	var tally := PackedInt32Array([0,0,0,0])
	for b in battle.field.soldiers:
		if b.job<0 or not b.man.deployed or b.man.hp<=0. or view.is_position_behind(b.man.pos): continue
		tally[b.job] += 1
		var at := view.unproject_position(b.man.pos)
		if not get_rect().has_point(at): continue
		var span := clampf(at.distance_to(view.unproject_position(b.man.pos+view.global_basis.x*battle.pitch*.34)),4.,15.)
		var back := at+Vector2.DOWN*1.5
		var edge := Vector2.RIGHT*span
		draw_line(back-edge,back+edge,Color("121a31"),5.,true)
		draw_line(back-edge,back+edge,INK[b.job],2.6,true)
	var left := (size.x-580.)*.5
	_plate(Rect2(left,23,580,45))
	for i in 4:
		var title := "%s  %d"%[("正面拦截" if i==2 else Encounter.Command.NAMES[i]),tally[i]]
		_label(Vector2(left+145.*i,53),title,INK[i],19,145,HORIZONTAL_ALIGNMENT_CENTER)

	# 只显示正在执行的任务，闭合与否交给独立脚点分析。
	for op in battle.command.threats:
		if op.tasks.is_empty(): continue
		var team := "盾剑" if op.source.team==0 else "战斧"
		var info := "应对 %s #%d    %s    已派 %d 队"%[team,op.company,op.phase,op.tasks.size()]
		_plate(Rect2(left+56,76,468,38))
		_label(Vector2(left+56,102),info,GOLD,18,468,HORIZONTAL_ALIGNMENT_CENTER)
		break

# 标出执行机动任务的分队中心。已接敌时让出画面，避免军令遮住近战。
func _formations() -> void:
	var view := get_viewport().get_camera_3d()
	if not view: return
	var used: Array[Rect2] = []
	var candidates: Array[int] = []
	var sections := battle.command.sections
	for i in sections.size():
		var s := sections[i]
		if s.members.is_empty() or s.action!=Kind.PURSUE or s.chase_id<0: continue
		candidates.append(i)
		var source := view.unproject_position(Vector3(s.centre.x,0.,s.centre.y))
		var target := view.unproject_position(Vector3(s.pursuit_target.x,0.,s.pursuit_target.y))
		draw_dashed_line(source,target,BLUE if s.team==0 else RED,2.,7.)
		draw_arc(target,7.,0.,TAU,20,BLUE if s.team==0 else RED,2.,true)
	# 轮换由两支分队共同完成，未交班的一方仍在守阵。
	for i in sections.size():
		var s := sections[i]
		if s.members.is_empty(): continue
		if battle.time-s.merged_at<3. or s.action==Kind.WHEEL: candidates.push_front(i)
		elif s.nerve.replacing or s.nerve.planned:
			candidates.push_front(i)
		elif s.action==Encounter.Command.OrdersTree.ANCHOR and s.discipline in ["护翼","缩线","会合"]:
			candidates.append(i)
			var start := view.unproject_position(Vector3(s.centre.x,0.,s.centre.y))
			var end := view.unproject_position(Vector3(s.bearing.x,0.,s.bearing.y))
			var ink := BLUE if s.team==0 else RED
			if start.distance_to(end)>16.: draw_dashed_line(start,end,ink,1.8,6.)
			var tangent := Vector3(-s.normal.y,0.,s.normal.x)*battle.pitch*2.
			var pos := Vector3(s.bearing.x,0.,s.bearing.y)
			draw_line(view.unproject_position(pos-tangent),view.unproject_position(pos+tangent),ink,3.,true)
	# 每军各标一个正在交接的组合，再显示溃退、集结和其他机动队。
	for team in 2:
		for i in sections.size():
			var n := sections[i].nerve
			if sections[i].team!=team or sections[i].members.is_empty() or n.escort<0: continue
			candidates.append(i)
			candidates.append(n.escort)
			break
	for i in sections.size():
		if sections[i].action==Encounter.Command.OrdersTree.ANCHOR and not sections[i].members.is_empty(): candidates.append(i)
	for duty in [Duty.FLEE,Duty.FORM,Duty.FALL,Duty.COVER,Duty.RESCUE,-1]:
		for i in sections.size():
			var s := sections[i]
			if s.members.is_empty() or s.duty!=duty or i in candidates: continue
			if duty<0 and (s.action not in [Encounter.Command.Director.Kind.RELIEF,Encounter.Command.Director.Kind.WHEEL,Encounter.Command.Director.Kind.MASS] or s.engaged>0): continue
			candidates.append(i)
	for i in candidates:
		if used.size()>=6: break
		var s := battle.command.sections[i]
		var pos := Vector3(s.centre.x,0.,s.centre.y)
		if view.is_position_behind(pos): continue
		var at := view.unproject_position(pos)
		var box := Rect2(at-Vector2(74,60),Vector2(148,30))
		if box.position.y<182. or box.end.y>size.y-90. or box.position.x<6. or box.end.x>size.x-6.: continue
		if used.any(func(r: Rect2)->bool: return r.grow(3.).intersects(box)): continue
		used.append(box)
		var tint := BLUE if s.team==0 else RED
		var label: String
		if battle.time-s.merged_at<3.:
			label = "#%d + #%d 合编"%[i,s.merged_from]
		elif s.mission.ride.active():
			label = "#%d  %s"%[i,s.mission.ride.label()]
		elif s.mission.local_control():
			label = "#%d  %s"%[i,s.decision]
		elif s.action==Kind.WHEEL:
			label = "#%d %s #%d"%[i,["外移","绕进","内切","侧压"][s.flank_stage],s.flank_mark]
		elif s.action==Kind.PURSUE:
			label = "#%d  追击 #%d"%[i,s.chase_id]
		elif s.action==Encounter.Command.OrdersTree.ANCHOR:
			label = "#%d  %s"%[i,s.decision]
		elif s.nerve.escort>=0 and s.duty<0:
			label = "#%d 待换 #%d"%[i,s.nerve.escort]
		elif s.duty>=0:
			var target := " #%d"%s.nerve.covering if s.nerve.covering>=0 else " 士气%d"%roundi(s.nerve.morale)
			label = "#%d %s%s"%[i,s.nerve.label(),target]
		else:
			label = "#%d  %s"%[i,["增援","迂回","突击"][s.action]]
		draw_line(box.get_center()+Vector2.DOWN*15.,at,tint,1.5,true)
		draw_circle(at,3.,tint)
		_plate(box)
		_label(box.position+Vector2(0,21),label,tint,16,148,HORIZONTAL_ALIGNMENT_CENTER)

func _draw() -> void:
	if not battle: return
	if show_orders and not battle.finished:
		Marks.paint(self,battle,get_viewport().get_camera_3d())
		_orders()
		_formations()
	var clock := int(battle.time)
	for i in 2:
		var x := 24. if i==0 else size.x-272.
		var color := BLUE if i==0 else RED
		_plate(Rect2(x,23,248,149 if show_orders else 61))
		ValleyUI.icon(self,"flag" if i==0 else "axe",Rect2(x+10,31,32,32))
		_label(Vector2(x+48,55),"盾剑卫队" if i==0 else "战斧军团",color,19,84)
		_label(Vector2(x+132,55),"%d / %d"%[battle.alive[i],initial[i]],WHITE,18,102,HORIZONTAL_ALIGNMENT_RIGHT)
		if show_orders:
			var director := battle.command.directors[i]
			var strategy := "全线溃散" if battle.finished and battle.capable[i]==0 else director.title
			if director.recovery.contracting and not battle.finished: strategy += " · 收缩"
			_label(Vector2(x+16,98),strategy,color,18,225)
			_label(Vector2(x+16,125),"预备 %d   追击 %d/%d   协同 %d"%[director.spare,director.chasing,battle.command.doctrine.plans[i].hunters,director.checking],WHITE,16,224)
			var retreat := 0
			var form := 0
			var panic := 0
			for s in battle.command.sections:
				if s.team!=i or s.members.is_empty(): continue
				match s.duty:
					Duty.FALL: retreat += 1
					Duty.FORM: form += 1
					Duty.FLEE,Duty.EXIT: panic += 1
			_label(Vector2(x+16,152),"撤 %d   溃 %d   集 %d   离场 %d 人"%[retreat,panic,form,battle.escaped[i]],GOLD,16,224)
		draw_rect(Rect2(x+16,67,216,4),Color("35455a"))
		draw_rect(Rect2(x+16,67,216.*battle.alive[i]/initial[i],4),color)
	_plate(Rect2(size.x-146,size.y-69,122,44))
	_label(Vector2(size.x-145,size.y-39),"%02d : %02d"%[clock/60,clock%60],WHITE,21,120,HORIZONTAL_ALIGNMENT_CENTER)
	var message := ""
	var tone := GOLD
	_plate(Rect2(size.x-423,size.y-69,264,44))
	_label(Vector2(size.x-423,size.y-40),"F2 战术   F3 标记   F4 指挥",WHITE,17,264,HORIZONTAL_ALIGNMENT_CENTER)
	if battle.finished:
		message = "观察结束" if battle.capable.min()>0 else ("双方均已溃散" if battle.capable.max()==0 else "盾剑卫队胜出" if battle.capable[0]>0 else "战斧军团胜出")
		message += "    ·    R  重演"
	elif halted: message = "已暂停    ·    空格继续"
	elif battle.dispatched>0 and battle.time-battle.orders[battle.dispatched-1]<3.4:
		match battle.dispatched-1:
			Encounter.Unit.RIGHT: message = "原野会战    /    主阵推进"
			Encounter.Unit.LEFT_SUPPORT:
				tone = BLUE
				message = "盾剑卫队    /    第二梯队到场"
			Encounter.Unit.RIGHT_SUPPORT:
				tone = RED
				message = "战斧军团    /    先锋与后援向中央突进" if battle.breach_drill else "战斧军团    /    第二梯队到场"
			Encounter.Unit.RIGHT_WING:
				tone = RED
				message = "战斧军团    /    近翼增援到场"
	if message.is_empty() and battle.time-battle.command.changed<2.8 and not battle.command.last.is_empty():
		message = "命令   " + battle.command.last
	if not message.is_empty():
		var w := ceilf(font.get_string_size(message,HORIZONTAL_ALIGNMENT_LEFT,-1,19).x)+40.
		_plate(Rect2(24,size.y-72.,w,47.))
		_label(Vector2(44,size.y-41.),message,tone,19,roundi(w)-38)

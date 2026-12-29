extends Control
## 操作和标识共用真实军令。点选按可见脚点和身体之间的距离排序，近战可在暂停时选队。
const Battle := preload("res://scripts/field_line/encounter.gd")
const Mode := Battle.Command.Mode
const Sector := Battle.Command.Sector
const CYAN := Color("58f4e2")
const AMBER := Color("ffbd61")
const INK := Color("091e2ae8")
var selected: int = -1
var waiting: int = Mode.AUTO
var battle: Battle
var view: Camera3D
var notice: String = ""
var font := SystemFont.new()
var chapter: String = ""
var chapter_scope: String = ""
var expanded_hud := false

func bind(value: Battle, camera: Camera3D) -> void:
	battle = value
	view = camera
	font.font_names = PackedStringArray(["Microsoft YaHei UI","Microsoft YaHei","Noto Sans CJK SC"])
	font.font_weight = 640
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func pick(at: Vector2, excluded_team: int = -1) -> int:
	var nearest: float = INF
	var result: int = -1
	for b in battle.field.soldiers:
		if b.team==excluded_team or b.man.hp<=0. or not b.man.deployed or view.is_position_behind(b.man.pos): continue
		var foot := view.unproject_position(b.man.pos)
		var head := view.unproject_position(b.man.pos+Vector3.UP*battle.pitch)
		var d := at.distance_to(Geometry2D.get_closest_point_to_segment(at,foot,head))
		if d<nearest and d<maxf(9.,head.distance_to(foot)*.65):
			nearest = d
			result = b.company
	return result

func input_order(event: InputEvent) -> bool:
	if battle.finished: return false
	if event is InputEventMouseButton and event.pressed:
		if event.button_index==MOUSE_BUTTON_LEFT:
			selected = pick(event.position)
			waiting = Mode.AUTO
			notice = ""
			return true
		if event.button_index!=MOUSE_BUTTON_RIGHT or selected<0 or waiting==Mode.AUTO: return false
		if waiting==Mode.WITHDRAW:
			var hit: Variant = Plane(Vector3.UP,0.).intersects_ray(view.project_ray_origin(event.position),view.project_ray_normal(event.position))
			if hit!=null: submit(waiting,-1,Vector2(hit.x,hit.z))
		else:
			submit(waiting,pick(event.position,battle.command.sections[selected].team))
		return true
	if selected<0 or not (event is InputEventKey and event.pressed and not event.echo): return false
	if event.keycode==KEY_ESCAPE:
		if waiting==Mode.AUTO: selected = -1
		waiting = Mode.AUTO
		notice = ""
		return true
	if event.keycode<KEY_0 or event.keycode>KEY_6: return false
	var mode: int = event.keycode-KEY_0
	if mode>=Mode.ATTACK:
		waiting = mode
		notice = "右键指定身后撤退点" if mode==Mode.WITHDRAW else "右键指定敌方分队"
	else: submit(mode)
	return true

func submit(mode: int, target: int = -1, point: Vector2 = Vector2.INF) -> bool:
	if not battle.issue(selected,mode,target,point):
		notice = "军令未变，请检查分队状态或目标"
		return false
	waiting = Mode.AUTO
	notice = ""
	return true

func _mark(s: Sector, tint: Color) -> void:
	for b in s.members:
		if b.man.hp<=0. or not b.man.deployed or view.is_position_behind(b.man.pos): continue
		var pt := view.unproject_position(b.man.pos)+Vector2.DOWN*2.
		var radius := clampf(pt.distance_to(view.unproject_position(b.man.pos+view.global_basis.x*battle.pitch*.37)),4.,22.)
		var edge := Vector2.RIGHT*radius
		draw_line(pt-edge,pt+edge,INK,6.,true)
		draw_line(pt-edge,pt+edge,tint,3.,true)

func _draw() -> void:
	if selected<0:
		var hint_y := 183. if expanded_hud else 96.
		draw_rect(Rect2(23,hint_y,238,36),INK)
		draw_string(font,Vector2(38,hint_y+25.),"左键选队   ·   空格暂停下令",HORIZONTAL_ALIGNMENT_LEFT,216,16,Color.WHITE)
		return
	var s := battle.command.sections[selected]
	var order := s.mission
	_mark(s,CYAN)
	if s.controlled() and order.mark>=0: _mark(battle.command.sections[order.mark],AMBER)
	var demo := not chapter.is_empty()
	var top: float = 24. if demo else size.y-184.
	var title := chapter if demo else "分队指挥"
	if not demo and not s.members.is_empty() and s.members[0].man.profile.stats.is_mounted():
		title = "骑兵指挥"
	var state: String = order.caption() if s.controlled() else s.decision
	if demo and not chapter_scope.is_empty() and not s.controlled(): state = "推进中，等待停步令"
	if not notice.is_empty(): state = notice
	if demo and s.controlled() and order.phase==order.Phase.CONTACT: state += "  ·  已接战"
	var centre := Vector2(26,top)
	if demo:
		draw_rect(Rect2(centre+Vector2(0,104),Vector2(490,42)),INK)
		var focus := "青色  观察分队" if not chapter_scope.is_empty() or not s.controlled() else "青色  受令分队"
		var objective := "金色  指定目标" if s.controlled() and order.mark>=0 else "无侧援"
		if not chapter_scope.is_empty(): objective = chapter_scope if s.controlled() else "尚未下令"
		draw_string(font,centre+Vector2(18,132),focus,HORIZONTAL_ALIGNMENT_LEFT,150,17,CYAN)
		draw_string(font,centre+Vector2(166,132),objective,HORIZONTAL_ALIGNMENT_LEFT,150,17,AMBER)
		draw_string(font,centre+Vector2(315,132),"360  对  360",HORIZONTAL_ALIGNMENT_RIGHT,155,17,Color.WHITE)
	var width: float = 490. if demo else 672.
	draw_rect(Rect2(centre,Vector2(width,100)),INK)
	draw_rect(Rect2(centre,Vector2(5,100)),CYAN)
	draw_string(font,centre+Vector2(19,37),title,HORIZONTAL_ALIGNMENT_LEFT,305,24,Color.WHITE)
	draw_string(font,centre+Vector2(width-179,36),"#%02d  %d人  %05.2fs"%[selected,s.members.size(),battle.time],HORIZONTAL_ALIGNMENT_RIGHT,163,18,CYAN)
	draw_string(font,centre+Vector2(19,78),state,HORIZONTAL_ALIGNMENT_LEFT,width-148.,21,AMBER)
	draw_string(font,centre+Vector2(width-126,78),"接敌 %d 人"%s.engaged,HORIZONTAL_ALIGNMENT_RIGHT,110,18,Color.WHITE)
	if not demo:
		draw_string(font,centre+Vector2(150,36),"1 守  2 接敌  3 冲锋  4 攻  5 绕侧  6 撤  0 托管",HORIZONTAL_ALIGNMENT_LEFT,354,15,CYAN)

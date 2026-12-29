extends Control
## 战术视图的点选、目标标注和队伍卡。真实鼠标和录制输入共用同一条命令路径。
const ValleyUI := preload("res://scripts/atlas/valley_ui.gd")
const Assault := preload("res://scripts/siege/assault.gd")
const Column := preload("res://scripts/siege/column.gd")
const Plan := preload("res://scripts/march_approach.gd")
const GOLD := Color("ffce4a")
const LIGHT := Color("fff7de")
const SOFT := Color("c0d0d4")
const JADE := Color("73eed2")
const INK := Color("073e43f4")
const RIM := Color("6ba49a")
const ALERT := Color("ffac86")
const Overlay := preload("res://scripts/siege/tactical_overlay.gd")
var _overlay := Overlay.new()
var _targets_on_screen: Array[Rect2] = []
var font := SystemFont.new()
var battle: Assault
var camera: Camera3D
var selected := 0
var cursor := Vector2.ZERO
var show_pointer := false
var click_at := Vector2.ZERO
var click_time := 0.
var note := ""
var note_time := 0.
var focus_time := 0.
var pointer_color := GOLD
var clock := 0.

func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	font.font_names = PackedStringArray(["Microsoft YaHei UI","Microsoft YaHei","Noto Sans CJK SC"])
	font.font_weight = 650

func refresh(dt: float) -> void:
	clock += dt
	click_time = maxf(0.,click_time-dt)
	focus_time = maxf(0.,focus_time-dt)
	note_time = maxf(0.,note_time-dt)
	queue_redraw()

func card(i: int) -> Rect2:
	return Rect2(size.x*.5-487.+i*201.,size.y-92.,192.,72.)

func start_box() -> Rect2:
	return Rect2(size.x*.5+318.,size.y-92.,170.,72.)

func screen(at: Vector3) -> Vector2:
	return camera.unproject_position(at)

func target(site: int) -> Vector2:
	return screen(Vector3(1.8,2.9,0) if site==0 else Vector3(.5,7.,site*Plan.WALL_GAP))

func marker(site: int) -> Vector2:
	return target(site)+Vector2(6.,-41. if site>=0 else 43.)

func _toast(msg: String) -> void:
	note = msg
	note_time = 1.7

func _pick(i: int) -> void:
	selected = i
	focus_time = 2.
	note_time = 0.

func _go() -> void:
	if not battle.toggle():
		_toast("先选部队，再右键指定攻城目标")

func _pin() -> void:
	var team := battle.columns[selected]
	if team.wing:
		_toast("选中左中军或右中军后，按 P 切换分兵")
	elif battle.pin(selected):
		var wing := "北翼" if selected==1 else "南翼"
		_toast(team.title+("固定进攻城门" if team.pinned else "可向"+wing+"缺口分兵"))
	else:
		_toast("中军已经分兵或进入门道，无法更改路线")

func _objective(p: Vector2) -> int:
	for s: int in [-1,0,1]:
		if Rect2(marker(s)-Vector2(75,25),Vector2(150,50)).has_point(p) or target(s).distance_to(p)<52.:
			return s
		if s!=0 and battle.blasting(0 if s<0 else 3): continue
		var machine := battle.gear.ram.position if s==0 else battle.gear.ladders[0 if s<0 else 1].position
		if p.distance_to(screen(machine+Vector3.UP*2.))<45.:
			return s
	return 9

func input(e: InputEvent) -> bool:
	if e is InputEventKey and e.pressed and not e.echo:
		if e.keycode>=KEY_1 and e.keycode<=KEY_4:
			_pick(e.keycode-KEY_1)
		elif e.keycode==KEY_TAB: _pick((selected+1)%4)
		elif e.keycode==KEY_P: _pin()
		elif e.keycode==KEY_Q:
			if battle.set_bombardment(selected,not battle.blasting(selected)):
				_toast("已改用投石机   ·   右键墙段下令破墙" if battle.blasting(selected) else "已改用梯车   ·   右键墙段下令架梯")
			else: _toast("部署时选中北翼或南翼，可切换攻城方式")
		elif e.keycode==KEY_SPACE: _go()
		elif e.keycode==KEY_X: battle.halt(selected)
		else: return false
		return true
	if e is InputEventMouseMotion:
		cursor = e.position
		return false
	if not e is InputEventMouseButton or not e.pressed: return false
	if e.button_index not in [MOUSE_BUTTON_LEFT,MOUSE_BUTTON_RIGHT]: return false
	cursor = e.position
	click_at = cursor
	click_time = .4
	pointer_color = JADE if e.button_index==MOUSE_BUTTON_RIGHT else GOLD
	if e.button_index==MOUSE_BUTTON_LEFT:
		if start_box().has_point(cursor):
			_go()
			return true
		for i in 4:
			if card(i).has_point(cursor):
				_pick(i)
				return true
		var best := 29.
		var found := -1
		for i in 4:
			for man in battle.columns[i].members:
				if man.hp<=0. or camera.is_position_behind(man.pos): continue
				var d := screen(man.pos+Vector3.UP*.8).distance_to(cursor)
				if d<best:
					found = i
					best = d
		if found>=0: _pick(found)
		return true
	var sector := _objective(cursor)
	if battle.order(selected,sector,e.ctrl_pressed):
		focus_time = 2.0
		var col := battle.columns[selected]
		var action: String = ["北墙登梯","冲车破门","南墙登梯"][sector+1]
		if battle.blasting(selected): action = "集中轰击，缺口通行后突击"
		if col.staging_only: action = "仅架梯，桥头待命"
		_toast(col.title+"   ›   "+action)
	else:
		var site: String = ["北侧梯车","中路冲车","中路冲车","南侧梯车"][selected]
		if battle.blasting(selected): site = "北墙投石机" if selected==0 else "南墙投石机"
		_toast("本队配属"+site+"，右键标记下令")
	return true

func _box(rect: Rect2,fill: Color,border: Color,width := 1) -> void:
	ValleyUI.panel(self,rect,fill,border)
	if width>1: ValleyUI.patch(self,"edge",rect.grow(-2),Color(border,.62))

func _text(p: Vector2,label: String,ink: Color,px := 17,center := false) -> void:
	if center: p.x -= font.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x*.5
	draw_string(font,p.round(),label,HORIZONTAL_ALIGNMENT_LEFT,-1,px,ink)

func _route(col: Column) -> void:
	var first := Vector3(col.center.x,0,col.center.y)
	var count := 0
	var lo := Vector3.INF
	var hi := -Vector3.INF
	for man in col.members:
		if man.hp<=0.: continue
		if count==0: first = man.pos
		count += 1
		lo = lo.min(man.pos)
		hi = hi.max(man.pos)
	if count==0 or camera.is_position_behind(first): return
	if not col.open:
		var corners := PackedVector2Array()
		for pair: Vector2 in [Vector2(-1,-1),Vector2(1,-1),Vector2(1,1),Vector2(-1,1)]:
			var pos := (lo+hi)*.5+(hi-lo)*.5*Vector3(pair.x,0,pair.y)+Vector3(pair.x,0,pair.y)*.92
			corners.append(screen(pos))
		draw_colored_polygon(corners,Color("ffdf8122"))
		for i in 4:
			var corner := corners[i]
			for k in [-1,1]:
				draw_line(corner,corner.lerp(corners[(i+k+4)%4],.22),GOLD,3.,true)
	if not col.ordered or col.hold or col.admitted>0: return
	if battle.started and not battle.paused and focus_time<=0.: return
	var line := PackedVector2Array([screen(first),screen(col.staging)])
	if battle.blasting(selected):
		line.append(screen(Vector3(0,3.,col.staging.z)))
	elif col.wing and col.open:
		for p in battle.gear.ladders[0 if col.sign_z<0. else 1].route(0.):
			line.append(screen(p+Vector3.UP*.32))
	else:
		line.append(screen(col.goal))
	for j in line.size()-1:
		var a := line[j]
		var b := line[j+1]
		var n := a.direction_to(b)
		var d := fposmod(clock*39.,23.)
		while d<a.distance_to(b)-2.:
			var at := a+d*n
			var pts := PackedVector2Array([at-n*5.+n.orthogonal()*4.,at,at-n*5.-n.orthogonal()*4.])
			draw_polyline(pts,INK,5.,true)
			draw_polyline(pts,JADE,2.5,true)
			d += 23.

func _targets() -> void:
	for site: int in [-1,0,1]:
		var spot := marker(site)
		var id: int = 0 if site<0 else (3 if site>0 else 1)
		var c := battle.columns[id]
		if battle.started and not battle.paused and focus_time<=0. and not (c.staging_only and c.open): continue
		var active: bool = selected==id or (site==0 and selected==2)
		var issued: bool = c.ordered or (site==0 and battle.columns[2].ordered)
		var ink := JADE if issued else (GOLD if active else SOFT)
		draw_line(target(site),spot,INK,4.,true)
		draw_line(target(site),spot,ink,2.,true)
		draw_circle(target(site),6.,INK)
		draw_circle(target(site),3.6,ink)
		var rect := Rect2(spot-Vector2(65,18),Vector2(130,36))
		_targets_on_screen.append(rect.expand(target(site)).grow(5.))
		_box(rect,INK,ink,2 if active else 1)
		var label: String = ["北墙 · 架梯","中门 · 冲车","南墙 · 架梯"][site+1]
		if c.open: label = ["北墙 · 登墙","中门 · 突入","南墙 · 登墙"][site+1]
		if battle.blasting(id):
			label = ("北墙" if id==0 else "南墙")+(" · 缺口" if c.open else " · 轰击")
		_text(spot+Vector2(0,6),label,ink,17,true)

func _progress(team: int) -> String:
	if not battle.blasting(team):
		return "%02d"%battle.columns[team].taken
	var lane := battle.gear.lanes[0 if team==0 else 1]
	if lane.passable: return "%02d"%lane.column.taken
	if lane.falling>=0.: return "坍塌"
	return "%d%%"%roundi(100.-100.*lane.hits/lane.LIMIT)

func _draw() -> void:
	if not battle: return
	var team := battle.columns[selected]
	var planning := not battle.started
	var ended := battle.winner>=0
	var ready_team := ""
	for c in battle.columns:
		if c.staging_only and c.ordered and c.open: ready_team = c.title
	var message_visible := ended or planning or note_time>0. or battle.paused or ready_team!=""
	_targets_on_screen.clear()
	if not ended and (planning or battle.paused or focus_time>0. or ready_team!=""):
		_route(team)
		_targets()
	if not planning and not ended:
		_overlay.paint(self,camera,font,battle.tactics,battle.army,_targets_on_screen,message_visible)
	_box(Rect2(22,20,228,61),INK,RIM)
	ValleyUI.icon(self,"castle",Rect2(35,30,41,41))
	_text(Vector2(89,46),"东门攻城战",GOLD,21)
	var sec := floori(battle.time)
	var title := "部署" if planning else ("暂停" if battle.paused else "攻城")
	if ended: title = "战斗结束"
	_text(Vector2(89,69),title+"    %02d : %02d" % [sec/60,sec%60],LIGHT,15)
	var gear := battle.gear
	var header := "突破两翼，攻入正门"
	if not planning:
		header = "北墙  %s     /     %s     /     南墙  %s" % [_progress(0),
			("入城  %02d" % (battle.columns[1].taken+battle.columns[2].taken)) if gear.damage>=1. else "闸门  %d%%" % roundi(100.*(1.-gear.damage)),_progress(3)]
	_box(Rect2(size.x*.5-200.,20,400,42),INK,RIM)
	_text(Vector2(size.x*.5,48),header,LIGHT,18,true)
	var living := 0
	for c in battle.columns: living += c.alive
	_box(Rect2(size.x-230.,20,208,61),INK,RIM)
	_text(Vector2(size.x-215.,46),"突击队    %d / 192" % living,LIGHT,18)
	var goal := "突破进度    %d / 4 队" % battle.tally
	if battle.flanks[0].assigned+battle.flanks[1].assigned>0:
		goal = "门楼弓手    %d 名" % battle.gate_bows if battle.gate_bows>0 else "门楼已肃清"
	_text(Vector2(size.x-215.,69),goal,SOFT,15)
	for i in 4:
		var col := battle.columns[i]
		var bounds := card(i)
		var p := bounds.position
		var edge := JADE if col.ordered and not col.hold else SOFT
		_box(bounds,Color("157570fa") if i==selected else INK,GOLD if i==selected else RIM,2 if i==selected else 1)
		ValleyUI.icon(self,"orb",Rect2(p+Vector2(10,11),Vector2(26,26)),GOLD if i==selected else Color("387978"))
		_text(p+Vector2(23,30),str(i+1),INK if i==selected else LIGHT,16,true)
		_text(p+Vector2(45,30),col.title,LIGHT,19)
		var sector := battle.tactics.sectors[0 if i<2 else 1]
		var tag := ""
		var ink := SOFT
		if sector.relief_time>=0.:
			if not col.wing:
				tag = "调出 %d"%sector.relief.units.size()
			elif not sector.joined:
				tag = "增援中"
			ink = Overlay.ATTACK
		elif not col.wing and col.admitted==0:
			tag = "P 固定" if col.pinned else "P 可分兵"
			ink = GOLD if col.pinned else SOFT
		if tag!="": _text(p+Vector2(130,29),tag,ink,13,true)
		_text(p+Vector2(171,29),str(col.alive),GOLD,18,true)
		var state := col.status()
		if col.wing:
			var flank := battle.flanks[0 if i==0 else 1]
			if flank.engaged: state = "夹攻门楼"
		var gear_name := "梯车" if col.wing else "冲车"
		if battle.blasting(i):
			gear_name = "投石"
			if col.ordered and not col.hold:
				var detachment := battle.flanks[0 if i==0 else 1]
				state = "破墙" if not col.open else ("缺口突击" if not col.captured else "已突破")
				if detachment.engaged: state = "夹攻门楼"
				elif detachment.remaining>0 and battle.gate_bows>0: state = "绕行内梯"
		_text(p+Vector2(14,54),gear_name+"   ·   "+state,edge,15)
		var capacity := maxi(Plan.FILES*Plan.RANKS,col.members.size())
		draw_rect(Rect2(p+Vector2(12,62),Vector2(168.*clampf(float(col.alive)/capacity,0.,1.),3.)),edge)
	ValleyUI.button(self,start_box(),GOLD,start_box().has_point(get_local_mouse_position()))
	_text(start_box().get_center()+Vector2(0,6),"空格  "+("出击" if planning else ("继续" if battle.paused else "暂停")) if not ended else "R   重新部署",INK,19,true)
	if message_visible:
		var message := "左键选队    Q 架梯或破墙    P 中军固定或分兵    右键进攻    Ctrl + 右键仅架梯    X 撤单"
		if battle.paused: message = "右键续攻    P 中军固定或分兵    X 停止跟进    5–9 切换机位"
		if ready_team!="": message = "搭桥就绪    选中"+ready_team+"，右键墙头标记登墙"
		if note_time>0.: message = note
		if ended: message = "两翼突破   ·   中军入城   ·   攻城成功" if battle.winner==0 else "进攻受阻   ·   攻城失败"
		var span := font.get_string_size(message,HORIZONTAL_ALIGNMENT_LEFT,-1,19).x+48.
		_box(Rect2((size.x-span)*.5,size.y-150.,span,42),INK,JADE if ended else RIM)
		_text(Vector2(size.x*.5,size.y-122.),message,GOLD if ended else LIGHT,19,true)
	if click_time>0.:
		draw_arc(click_at,8.+(.4-click_time)*84.,0,TAU,40,pointer_color,3.,true)
	if show_pointer:
		var hint := ("右键下令" if pointer_color==JADE else "左键") if click_time>0. else ""
		if hint!="" and team.staging_only and pointer_color==JADE: hint = "Ctrl + 右键"
		if hint!="":
			_text(cursor+Vector2(33,24),hint,INK,18)
			_text(cursor+Vector2(32,22),hint,LIGHT,18)
		var arrow := PackedVector2Array()
		for pt in [Vector2.ZERO,Vector2(3,25),Vector2(9,18),Vector2(15,29),Vector2(20,26),Vector2(14,16),Vector2(24,15)]:
			arrow.append(cursor+pt)
		draw_colored_polygon(arrow,LIGHT)
		arrow.append(cursor)
		draw_polyline(arrow,INK,2.5,true)

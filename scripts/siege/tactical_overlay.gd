extends RefCounted
## 只标出实际在途的分队。位置取自本帧活人的脚点，方向取自队员的行进方向。
const ValleyUI := preload("res://scripts/atlas/valley_ui.gd")
const Tactics := preload("res://scripts/siege/tactics.gd")
const Man := preload("res://scripts/siege/fighter.gd")
const ATTACK := Color("ffb262")
const DEFEND := Color("74d9ff")
const INK := Color("073e43ed")
const LIGHT := Color("fff7de")

class Group:
	var color: Color
	var label: String
	var count := 0
	var bounds := Rect2()
	var direction := Vector2.ZERO
	var points := PackedVector2Array()

var _groups: Array[Group] = []
var _blocked: Array[Rect2] = []
var _safe: Rect2
var _view: Camera3D
var _canvas: Control
var _font: Font

func paint(canvas: Control,view: Camera3D,font: Font,tactics: Tactics,army: Array[Man],targets: Array[Rect2],message: bool) -> void:
	_canvas = canvas
	_view = view
	_font = font
	_groups.clear()
	_blocked.assign(targets)
	_safe = Rect2(10.,90.,canvas.size.x-20.,canvas.size.y-90.-(160. if message else 102.))
	for sector in tactics.sectors:
		var end := "北缺口" if sector.side<0. else "南缺口"
		if sector.relief_time>=0. and not sector.joined:
			_collect(sector.relief.units,sector.centre.title,end,ATTACK)
		for guard in [sector.patrol,sector.rear]:
			if guard.sent_at<0. or guard.arrived: continue
			var source := "巡防" if guard==sector.patrol else "门卫"
			_collect(guard.units,source,"城门" if guard.to_gate else end,DEFEND)
	if _groups.is_empty(): return
	# 避让相邻阵线和门楼上的士兵，特别是从中军刚剥离的几排人。
	for man in army:
		if man.hp<=0. or not man.deployed or view.is_position_behind(man.pos): continue
		var foot := view.unproject_position(man.pos)
		if not _safe.grow(64.).has_point(foot): continue
		var head := view.unproject_position(man.pos+Vector3.UP*1.9)
		var radius := maxf(5.,foot.distance_to(view.unproject_position(man.pos+view.global_basis.x*.67)))
		_blocked.append(Rect2(foot,Vector2.ZERO).expand(head).grow(radius))
	for group in _groups:
		_arrow(group)
	for group in _groups:
		_tag(group)

func _collect(units: Array[Man],source: String,destination: String,color: Color) -> void:
	var group := Group.new()
	group.color = color
	group.label = source+" → "+destination
	for man in units:
		if not man.deployed or man.hp<=0.: continue
		group.count += 1
		if _view.is_position_behind(man.pos): continue
		var foot := _view.unproject_position(man.pos)
		if not _safe.has_point(foot): continue
		var head := _view.unproject_position(man.pos+Vector3.UP*1.9)
		var radius := clampf(foot.distance_to(_view.unproject_position(man.pos+_view.global_basis.x*.61)),3.,18.)
		var rect := Rect2(foot,Vector2.ZERO).expand(head).grow(radius)
		group.bounds = rect if group.points.is_empty() else group.bounds.merge(rect)
		group.points.append(foot)
		if man.traveling:
			group.direction += foot.direction_to(_view.unproject_position(man.pos+man.forward))
		if _safe.encloses(Rect2(foot-Vector2.ONE*radius,Vector2.ONE*radius*2.)):
			_mark(foot,radius,color)
	if group.points.is_empty(): return
	_blocked.append(group.bounds)
	_groups.append(group)

func _mark(foot: Vector2,radius: float,color: Color) -> void:
	var ring := PackedVector2Array()
	for i in 17:
		var a := TAU*i/16.
		ring.append(foot+Vector2(cos(a),sin(a)*.56)*radius)
	_canvas.draw_polyline(ring,Color(INK,.65),3.,true)
	_canvas.draw_polyline(ring,Color(color,.86),1.6,true)

# 短箭头跟随前沿拐向，邻队与目标牌前不画穿线。
func _arrow(g: Group) -> void:
	if g.direction.is_zero_approx(): return
	var n := g.direction.normalized()
	var lead := g.bounds.get_center()
	var a := lead+n*(n.abs().dot(g.bounds.size)*.5+7.)
	var b := a+n*31.
	var span := Rect2(a,Vector2.ZERO).expand(b).grow(6.)
	if not _safe.encloses(span): return
	for rect in _blocked:
		if rect!=g.bounds and rect.intersects(span): return
	var wing := n.orthogonal()*4.4
	var tip := PackedVector2Array([b-n*7.+wing,b,b-n*7.-wing])
	for tint: Color in [INK,g.color]:
		var width := 4.8 if tint==INK else 2.4
		if g.color==ATTACK: _canvas.draw_line(a,b,tint,width,true)
		else: _canvas.draw_dashed_line(a,b,tint,width,6.)
		_canvas.draw_polyline(tip,tint,width,true)
	_blocked.append(span)

func _tag(g: Group) -> void:
	var w := ceilf(_font.get_string_size(g.label,HORIZONTAL_ALIGNMENT_LEFT,-1,14).x)+44.
	var dims := Vector2(w,26.)
	var center := g.bounds.get_center()
	var span := (g.bounds.size+dims)*.5+Vector2.ONE*6.
	for side: Vector2 in [Vector2.UP,Vector2.RIGHT,Vector2.LEFT,Vector2.DOWN,Vector2(.75,-1),Vector2(-.75,-1),Vector2(.75,1),Vector2(-.75,1)]:
		var pos := (center+side*span-dims*.5).round()
		pos = pos.clamp(_safe.position,_safe.end-dims)
		var box := Rect2(pos,dims)
		if not _safe.encloses(box): continue
		var clear := true
		for rect in _blocked:
			if box.grow(3.).intersects(rect):
				clear = false
				break
		if not clear: continue
		_blocked.append(box)
		ValleyUI.panel(_canvas,box,INK,g.color)
		_canvas.draw_string(_font,pos+Vector2(8,18),g.label,HORIZONTAL_ALIGNMENT_LEFT,-1,14,LIGHT)
		_canvas.draw_string(_font,pos+Vector2(w-30.,18),str(g.count),HORIZONTAL_ALIGNMENT_CENTER,26,15,g.color)
		return

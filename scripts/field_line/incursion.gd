extends RefCounted
## 一个突破事件对应一个原编制。状态机共享的是战况读数，不持有战士或战场的反向引用。
const Field := preload("res://scripts/field_line/open_contact.gd")
const Sector := preload("res://scripts/field_line/sector.gd")
const Doctrine := preload("res://scripts/field_line/doctrine.gd")
const WATCH := &"观察通路"
const BLOCK := &"正面拦截"
const CLOSE := &"截后夹击"
const RELEASE := &"撤销任务"
const ADVANCE := .05

# 仅保留已结束预警的空间边界，不持有原任务、分队或岗位。
class Exit:
	var throat: Vector2
	var forward: Vector2
	var depth: float
	var rear: float

	func cleared(centre: Vector2, book: Doctrine, pitch: float) -> bool:
		var d := forward.dot(centre-throat)/pitch
		return d>=depth+ADVANCE or outside(d,(centre.y-throat.y)/pitch,rear,book)

	static func outside(d: float, lateral: float, back: float, book: Doctrine) -> bool:
		return d<back or d>book.reserve_depth+6. or absf(lateral)>book.shoulder_span

class Approach extends GFState:
	func update(_delta: float) -> void:
		var bb := get_blackboard()
		if bb.lost or bb.elapsed>bb.timeout or bb.stalled>1.5:
			change_state(RELEASE)
		elif bb.depth>=bb.trigger and bb.crossed>=bb.minimum:
			change_state(BLOCK)

class Intercept extends GFState:
	func enter(_msg: Dictionary = {}) -> void:
		get_blackboard().elapsed = 0.
	func update(_delta: float) -> void:
		var bb := get_blackboard()
		if bb.lost or bb.elapsed>bb.timeout:
			change_state(RELEASE)
		elif bb.passed>=ceili(bb.size*.65) and (bb.stopped or bb.depth>=bb.line-3.):
			change_state(CLOSE)

class Pincer extends GFState:
	func enter(_msg: Dictionary = {}) -> void:
		get_blackboard().elapsed = 0.
	func update(_delta: float) -> void:
		var bb := get_blackboard()
		if bb.lost or bb.size<2 or (bb.elapsed>bb.timeout and not bb.stopped):
			change_state(RELEASE)
		elif bb.depth<1. and not bb.stopped:
			change_state(RELEASE)

var fsm := GFStateMachine.new()
var company: int
var source: Sector
var throat: Vector2
var forward: Vector2
var pitch: float
var depth := 0.
var priority := 0.
var open_lane := false
var tasks := {}
var locked := {}
var phase: StringName:
	get: return fsm.current_state_name

# 两肩近身交战已有侧敌时，仍能从同行士兵的速度、队形和两侧脚点识别正在通过的敌队。
static func entered(s: Sector, guards: Array, p: float, book: Doctrine) -> Vector2:
	if not s.fought and not s.mobile: return Vector2.INF
	if s.members.size()<book.minimum_column or s.dispersion>3. or s.engaged*2>s.members.size(): return Vector2.INF
	var dir := s.members[0].dir
	var moving := 0
	for b in s.members:
		if b.man.velocity.x*dir>b.pace*.55: moving += 1
	if moving<book.minimum_column or moving*2<s.members.size(): return Vector2.INF
	var left := Vector2.INF
	var right := Vector2.INF
	for g: Field.Foot in guards:
		if not g.contact: continue
		var d := (g.p-s.centre)/p
		if absf(d.y)>book.shoulder_span or absf(d.x)>4.: continue
		if absf(d.y)<1.5 and absf(d.x)<4.: return Vector2.INF
		if d.y<=-1.5 and d.length_squared()<left.length_squared(): left = d
		if d.y>=1.5 and d.length_squared()<right.length_squared(): right = d
	if not left.is_finite() or not right.is_finite(): return Vector2.INF
	if absf(left.x-right.x)>4. or right.y-left.y<4.: return Vector2.INF
	if (left.x+right.x)*dir>4.: return Vector2.INF
	return s.centre+Vector2(lerpf(left.x,right.x,-left.y/(right.y-left.y))*p,0.)

# 从真实交战点推断两肩。拥挤的接触区不能被当成通道。
static func crossing(squad: Sector, guards: Array, width: float, book: Doctrine, field: Array = []) -> Vector2:
	if squad.members.size()<book.minimum_column or squad.engaged*3>squad.members.size() or squad.dispersion>4.:
		return Vector2.INF
	var dir := squad.members[0].dir
	var costs := [INF,INF]
	var shoulders := [Vector2.ZERO,Vector2.ZERO]
	for g: Field.Foot in guards:
		var delta := (g.p-squad.centre)/width
		if absf(delta.x)>maxf(book.shoulder_span,book.reserve_depth+1.) or absf(delta.y)>book.shoulder_span: continue
		if absf(delta.y)<1.95 and absf(delta.x)<4.5: return Vector2.INF
		if absf(delta.y)<2.: continue
		var side := int(delta.y>0.)
		var score := absf(delta.y)+absf(delta.x)*.35
		if score<costs[side]:
			costs[side] = score
			shoulders[side] = g.p
	if INF in costs: return Vector2.INF
	# 斜阵的两肩在纵深上可以错开。以夹角限制跨段误配，按纵队实际横坐标插值。
	var span: Vector2 = shoulders[1]-shoulders[0]
	if absf(span.x)>maxf(5.*width,.68*span.y): return Vector2.INF
	var x: float = shoulders[0].x+span.x*(squad.centre.y-shoulders[0].y)/span.y
	var d := (squad.centre.x-x)*dir/width
	if d< -book.response_radius or d>book.reserve_depth: return Vector2.INF
	# 远距离预警只看真实空走廊，不能把隔着己方步兵的支援队当成前锋。
	if d< -3.:
		if span.y<7.*width or field.is_empty() or squad.engaged>0: return Vector2.INF
		for army in field:
			for b: Field.Foot in army:
				if not b.active or (b.team==squad.team and b.company==squad.members[0].company): continue
				var dz := absf(b.p.y-squad.centre.y)/width
				var dx := (b.p.x-x)*dir/width
				if dz<2.6 and dx>d and dx<1.5: return Vector2.INF
	# 尚未越过两肩时只响应实际前冲的大多数，排除缺人的僵持接触面。
	if d<1.:
		var moving := 0
		for b in squad.members:
			if b.man.velocity.x*dir>b.pace*.35: moving += 1
		if moving*2<squad.members.size(): return Vector2.INF
	return Vector2(x,squad.centre.y)

func begin(id: int, squad: Sector, at: Vector2, width: float) -> void:
	company = id
	source = squad
	throat = at
	pitch = width
	forward = Vector2(squad.members[0].dir,0.)
	open_lane = forward.dot(squad.centre-at)< -3.*pitch
	fsm.add_state(WATCH,Approach.new())
	fsm.add_state(BLOCK,Intercept.new())
	fsm.add_state(CLOSE,Pincer.new())
	fsm.add_state(RELEASE,GFState.new())
	fsm.blackboard.elapsed = 0.
	fsm.blackboard.approach = forward.dot(squad.centre-at)/pitch
	fsm.start(WATCH)

func exit_point() -> Exit:
	var mark := Exit.new()
	mark.throat = throat
	mark.forward = forward
	mark.depth = depth
	mark.rear = fsm.blackboard.rear
	return mark

func observe(book: Doctrine, trigger: float, dt: float) -> void:
	var bb := fsm.blackboard
	bb.minimum = book.minimum_column
	bb.trigger = trigger
	bb.line = book.reserve_depth-2.
	bb.elapsed += dt
	bb.timeout = book.pursuit
	bb.stopped = source.engaged>=2
	bb.crossed = 0
	bb.passed = 0
	bb.size = source.members.size()
	for b in source.members:
		var x := forward.dot(b.p-throat)/pitch
		if x>=trigger: bb.crossed += 1
		if x>1.: bb.passed += 1
	depth = forward.dot(source.centre-throat)/pitch
	bb.stalled = float(bb.get("stalled",0.))+dt if depth<float(bb.get("peak",depth))+ADVANCE else 0.
	bb.depth = depth
	bb.peak = maxf(bb.get("peak",-INF),depth)
	bb.rear = -book.response_radius-1. if open_lane and bb.peak< -3. else -4.
	bb.lost = source.members.is_empty() or Exit.outside(depth,(source.centre.y-throat.y)/pitch,bb.rear,book)
	priority = source.members.size()*(1.+clampf(depth,0.,10.)*.15)
	fsm.update(dt)

func close() -> void:
	fsm.dispose()
	tasks.clear()
	locked.clear()

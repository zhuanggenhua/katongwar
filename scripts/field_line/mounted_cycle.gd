extends RefCounted
## 只管理一版侧击令内的运动。任务层保有指挥权、目标和截止时间。
const Front := preload("res://scripts/field_line/engagement_front.gd")
const Reform := preload("res://scripts/field_line/mounted_reform.gd")
enum Stage { NONE, DRIVE, PULL, RALLY }
enum Result { CONTINUE, READY, BLOCKED }
const LABELS := ["", "侧翼冲锋", "冲后脱离", "重新集结"]
var stage := Stage.NONE
var mark := -1
var anchor := Vector2.INF
var axis := Vector2.ZERO
var rally_face := Vector2.ZERO
var goal := Vector2.INF
var since := -INF
var _origin := Vector2.ZERO
var _near_since := INF
var _through_since := INF
var _gathered_since := INF
var _exchanges: Dictionary[int,float] = {}
var _redirected := false
var _last_progress := 0.
var _remaining := INF

func active() -> bool:
	return stage != Stage.NONE

func recovering() -> bool:
	return stage == Stage.PULL or stage == Stage.RALLY

func reset() -> void:
	stage = Stage.NONE
	mark = -1
	anchor = Vector2.INF
	goal = Vector2.INF
	_exchanges.clear()

func label() -> String:
	return LABELS[stage]

static func valid(enemy: Variant) -> bool:
	return Front.standing(enemy) and enemy.members.size()>=4

static func staging(s: Variant, enemy: Variant, edge: Vector2, pitch: float) -> Vector2:
	if s.members.is_empty() or not s.members[0].man.profile.stats.is_mounted(): return edge
	# 以近侧阵缘和本队首排计算净助跑距离，转向前不沿步兵路线向内抄近路。
	var side := signf(edge.y)
	var run: float = s.members[0].man.profile.stats.mounted_runup*pitch
	var separation: float = run+.5*(enemy.formation.width+s.formation.depth)
	return Vector2(enemy.centre.x,side*maxf(side*edge.y,side*enemy.centre.y+separation))

static func on_flank(s: Variant, enemy: Variant) -> bool:
	# 长阵的两翼沿 Z 轴。越肩后才准转入突击，不把正面接战记为侧击。
	var approach: Vector2 = enemy.centre.direction_to(s.centre)
	var face: Vector2 = enemy.formation.forward
	return absf(approach.y)>.5 and approach.dot(face)<.5

func launch(s: Variant, enemy: Variant, target: int, now: float) -> void:
	reset()
	stage = Stage.DRIVE
	mark = target
	since = now
	_redirected = false
	_origin = s.centre
	axis = _origin.direction_to(enemy.centre)
	goal = enemy.centre+axis*(s.formation.depth+enemy.formation.width)*.5
	rally_face = axis
	_near_since = INF
	_through_since = INF
	_gathered_since = INF
	_last_progress = now
	_remaining = INF

func update(s: Variant, groups: Array, now: float, pitch: float) -> Result:
	var enemy: Variant = groups[mark]
	var stats: TroopStats = s.members[0].man.profile.stats
	if stage==Stage.DRIVE:
		if valid(enemy) and not _stop_drive(s,enemy,stats,pitch,now): return Result.CONTINUE
		stage = Stage.PULL
		since = now
		_remaining = INF
		_last_progress = now
	var distance: float = pitch*stats.mounted_runup + s.formation.depth*.5
	# 退路后来被截断且整队确实停住时才换点，不能每拍追着空位走。
	var obstructed: bool = anchor.is_finite() and now-_last_progress>=stats.mounted_melee_seconds and s.engaged>0
	if obstructed and not _redirected:
		var alternate := Reform.choose(s,groups,axis,is_finite(_through_since),distance,pitch)
		if alternate.is_finite() and anchor.distance_to(alternate)>pitch:
			anchor = alternate
			_redirected = true
			stage = Stage.PULL
			_remaining = INF
			_gathered_since = INF
	if stage==Stage.PULL:
		if not anchor.is_finite():
			anchor = Reform.choose(s,groups,axis,is_finite(_through_since),distance,pitch)
		if anchor.is_finite() and s.engaged==0 and s.centre.distance_to(anchor)<s.formation.depth+pitch:
			rally_face = anchor.direction_to(enemy.centre) if valid(enemy) else -s.centre.direction_to(anchor)
			if rally_face.is_zero_approx(): rally_face = axis
			stage = Stage.RALLY
			since = now
			_last_progress = now
			_remaining = INF
	if anchor.is_finite():
		var gap: float = s.centre.distance_to(anchor)
		if gap+pitch*.5<_remaining:
			_remaining = gap
			_last_progress = now
		if stage==Stage.RALLY and s.formation.forward.dot(rally_face)>.9 and Reform.gathered(s,anchor,pitch,stats.mounted_reform_share):
			if not is_finite(_gathered_since): _gathered_since = now
			if now-_gathered_since>=.5: return Result.READY
		else:
			_gathered_since = INF
	if now-_last_progress>=s.mission.WHEEL_CONTACT_LIMIT: return Result.BLOCKED
	return Result.CONTINUE

func _stop_drive(s: Variant, enemy: Variant, stats: TroopStats, p: float, now: float) -> bool:
	# 仅实际交换过打击的人计入缠斗，包括受击和格挡。挥击尚未落下时不算。
	var fighting := 0
	for b: Front.Field.Foot in s.members:
		# 拦截者也能令本队陷入缠斗，但不能冒领指定目标的命中或侧压。
		if not b.exchanged.is_empty(): _exchanges[b.id] = now
		if now-_exchanges.get(b.id,-INF)<=b.man.SWING_TIME: fighting += 1
	if fighting>=maxi(2,ceili(.15*s.members.size())):
		_near_since = minf(_near_since,now)
	var progress: float = (s.centre-_origin).dot(axis)
	if progress>p and (enemy.centre-s.centre).dot(axis)<=0.:
		_through_since = minf(_through_since,now)
	if now-_through_since>=.5 or now-_near_since>=stats.mounted_melee_seconds: return true
	# 被挡或落空也必须停下，不能追着移动中的敌人无限延长冲程。
	var remaining: float = (goal-s.centre).dot(axis)
	if remaining+p*.5<_remaining:
		_remaining = remaining
		_last_progress = now
	return remaining<=p*.5 or now-_last_progress>=s.mission.WHEEL_CONTACT_LIMIT

func can_repeat(s: Variant, groups: Array, p: float, now: float) -> bool:
	var enemy: Variant = groups[mark]
	if not valid(enemy) or not on_flank(s,enemy) or s.members.size()<4: return false
	var stats: TroopStats = s.members[0].man.profile.stats
	if s.body.count*2<s.strength or s.engaged>0: return false
	var run: float = s.centre.distance_to(enemy.centre) - .5*(s.formation.depth+enemy.formation.width)
	if run < stats.mounted_runup*p: return false
	if not s.controlled():
		var pin := Front.new()
		pin.read(enemy,groups,s.members[0].company)
		if not pin.confirmed(): return false
		var needed: float = run/s.members[0].pace + stats.mounted_melee_seconds + (stats.mounted_runup*p+s.formation.depth*.5)/s.members[0].pace
		if now+needed>=s.expiry: return false
	return Reform.Access.clear_path(s,groups,PackedVector2Array([enemy.centre]),p,mark)

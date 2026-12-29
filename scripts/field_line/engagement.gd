extends RefCounted
## 只记录本目标段的主体交手。原令、改派、期限与最终结论仍由分队任务持有。
const Field := preload("res://scripts/field_line/open_contact.gd")
const Front := preload("res://scripts/field_line/engagement_front.gd")
const RELEASE_TIME := 1.25
var members := PackedInt32Array()
var opponents: Dictionary[int,bool] = {}
var side := 0
var side_opponents: Dictionary[int,bool] = {}
var fighting := 0
var point := Vector2.ZERO
var normal := Vector2.ZERO
var close_point := Vector2.INF
var since := -INF
var last_pair := -INF
var last_exchange := -INF
var target := -1

func _clear_sample() -> void:
	members.clear()
	opponents.clear()
	side = 0
	side_opponents.clear()
	fighting = 0
	point = Vector2.ZERO
	normal = Vector2.ZERO
	close_point = Vector2.INF

func reset() -> void:
	_clear_sample()
	since = -INF
	last_pair = -INF
	last_exchange = -INF
	target = -1

func formed() -> bool:
	return members.size()>=2 and opponents.size()>=2

func side_formed() -> bool:
	return side_opponents.size()>=2

func retained(now: float) -> bool:
	return is_finite(last_pair) and now-maxf(last_pair,last_exchange)<=RELEASE_TIME

# 追随先锋时按交手中的敌队集合判断，不能用路过此地的无关散兵替代。
static func supporting(lead: Variant, groups: Array) -> Dictionary[int,bool]:
	var foes: Dictionary[int,bool] = {}
	if not Front.standing(lead): return foes
	for ally: Field.Foot in lead.members:
		if not lead.body.contains(ally): continue
		var foe := Front.opponent(ally)
		if not foe or foe.company<0 or foe.company>=groups.size(): continue
		if Front.standing(groups[foe.company]) and groups[foe.company].body.contains(foe):
			foes[foe.company] = true
	return foes

func read(s: Variant, groups: Array, now: float, mark: int, post := Vector2.INF, reach := INF, lead := -1) -> void:
	if mark!=target:
		reset()
		target = mark
	else: _clear_sample()
	var common: Dictionary[int,bool] = {}
	if lead>=0 and lead<groups.size(): common = supporting(groups[lead],groups)
	var nearest := INF
	for b: Field.Foot in s.members:
		if not s.body.contains(b): continue
		var foe := Front.opponent(b)
		if not foe or foe.giving_way_to(b): continue
		var id := foe.company
		if mark>=0 and id!=mark or lead>=0 and not common.has(id): continue
		if id>=0 and id<groups.size():
			if not Front.standing(groups[id]) or not groups[id].body.contains(foe): continue
		if post.is_finite() and (b.p.distance_to(post)>reach or b.p.distance_to(s.centre)>reach): continue
		if b.trading_with(foe) or foe.trading_with(b): fighting += 1
		var toward := b.p.direction_to(foe.p)
		if foe.observed_face().dot(-toward)<.5:
			side += 1
			side_opponents[foe.id] = true
			var distance: float = b.p.distance_squared_to(s.body.origin(s.centre))
			if distance<nearest:
				nearest = distance
				close_point = foe.p
		members.append(b.id)
		opponents[foe.id] = true
		point += b.p
		normal += toward
	if not members.is_empty(): point /= members.size()
	if formed():
		if not is_finite(since): since = now
		last_pair = now
	else: since = -INF
	# 一名仍在出手的士兵只能短暂维持已经投入的阵面，不能独自启动或无限延长。
	if fighting>0 and now-last_pair<=RELEASE_TIME: last_exchange = now

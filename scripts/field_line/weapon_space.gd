extends RefCounted
## 脚点之间的挥击通路与协攻意图。这里只保留接触帧之前的挥击，不占用目标的永久名额。
const Field := preload("res://scripts/field_line/open_contact.gd")
const SAME_SHOULDER := .788 # 入射方向相差约 38 度以内
const START_ARC := .34
var _claims := {}
var obstructed := 0

func clear() -> void:
	_claims.clear()

func threatened(id: int) -> bool:
	return _claims.has(id) and _claims[id].size()>=2

func claim(target: int, from: Vector2) -> void:
	if not _claims.has(target): _claims[target] = PackedVector2Array()
	_claims[target].append(from)

# 中间有人时不能隔人劈击。这里检验当前挥击路径，并不要求两者必须共用同一队列。
static func clear_lane(b: Field.Foot, target: Field.Foot, pitch: float) -> bool:
	var span := target.p-b.p
	var length_sq := span.length_squared()
	if length_sq<.001: return false
	# 肩距决定挤身半径。两人已经贴身时不可能在中间再挤进一人。
	if length_sq<2.8*pitch*pitch: return true
	var limit := .21*pitch*pitch*length_sq
	for other: Field.Foot in b.near:
		if other==target or other.man.hp<=0. or not other.man.deployed: continue
		var d := other.p-b.p
		var along := d.dot(span)
		if along<=0. or along>=length_sq: continue
		var cross := span.cross(d)
		if cross*cross<limit: return false
	return true

func select(b: Field.Foot, all: Array[Field.Foot], pitch: float) -> int:
	var best := INF
	var chosen := -1
	var preferred: bool = false
	var reach := b.man.melee_reach()
	for id in b.opposition:
		var foe := all[id]
		if foe.man.hp<=0. or not foe.man.deployed: continue
		if b.leaving_contact(foe): continue
		var d := foe.p-b.p
		if d.length_squared()>reach*reach: continue
		var length := d.length()
		if length<.001: continue
		var axis := d/length
		var forward := axis.dot(b.guard_axis)
		if forward<START_ARC: continue
		var quality := length+.45*(1.-forward)
		if b.stance==Field.Stance.ASSAULT:
			# 正面有人牵制，协攻者从另一角度集中打击露出的盾肩。
			if b.hook==id and b.turned: quality -= 1.
			if foe.contact and foe.foe!=b and foe.foe:
				var other := foe.p.direction_to(foe.foe.p)
				if other.dot(-axis)<SAME_SHOULDER:
					quality -= .62 if foe.man.armor<=0. or foe.guard_axis.dot(-axis)<.57 else .24
		if id==b.man.focus: quality -= .17
		if foe==b.foe: quality -= .15
		if foe.man.swing>=0. and not foe.man.released: quality -= .24
		# 按剩余击数选敌，避免相同受创比例因绝对血量不同而偏向某一侧。
		var remaining := foe.man.hp+foe.man.armor
		var hits := ceilf(remaining/maxf(1.,b.man.profile.stats.damage))
		quality += minf(hits,8.)*.055
		if _claims.has(id):
			var occupied := false
			for approach: Vector2 in _claims[id]:
				if approach.dot(-axis)>SAME_SHOULDER:
					occupied = true
					break
			if occupied: continue
			var count: int = _claims[id].size()
			if count==1 and hits>1.: quality -= .48
			else: quality += .72*count
		var matches: bool = b.preferred_company>=0 and foe.company==b.preferred_company
		if preferred and not matches: continue
		if matches==preferred and quality>=best: continue
		if not clear_lane(b,foe,pitch):
			obstructed += 1
			continue
		preferred = matches
		chosen = id
		best = quality
	return chosen

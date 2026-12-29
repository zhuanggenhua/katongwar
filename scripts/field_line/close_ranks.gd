extends RefCounted
## 常规接敌的局部阵位。先广播姿态，再用同一帧的脚点寻找邻肩和通路。
const Sector := preload("res://scripts/field_line/sector.gd")
const Field := Sector.Field
const Stance := Field.Stance
var replacements := [0,0]
var outflanked := [0,0]
var sorties := [0,0]

func arrange(sections: Array[Sector], pitch: float, time: float) -> void:
	for s in sections:
		for b in s.members:
			b.stance = s.stance if b.active and b.duty<0 and b.job<0 and not b.reserve else Stance.FREE
			if b.stance!=Stance.ASSAULT:
				b.hook = -1
			if b.stance!=Stance.WALL: b.filling = false
	var occupied := {}
	for s in sections:
		if s.stance==Stance.WALL:
			for b in s.members:
				if b.stance!=Stance.WALL: continue
				if not b.filling: continue
				if b.contact and b.p.distance_to(b.seam_point)<pitch*.8:
					replacements[b.team] += 1
					b.last_fill = roundi(time*60.)
					b.filling = false
				elif b.seam_until<time: b.filling = false
		elif s.stance==Stance.ASSAULT:
			_exploit(s,pitch,occupied,time)

# 每条路径只派一人，外侧有余地时允许第二人走更远的一圈。留出正面牵制兵。
func _exploit(s: Sector, pitch: float, taken: Dictionary, time: float) -> void:
	var budget := mini(3,s.members.size()/4)
	for continuing in [true,false]:
		for b in s.members:
			if (b.hook>=0)!=continuing: continue
			if budget<=0 or b.stance!=Stance.ASSAULT or b.screening:
				b.hook = -1
				continue
			if continuing:
				var anchor: Field.Foot
				for a: Field.Foot in b.near:
					if a.id==b.hook:
						anchor = a
						break
				if not anchor or (time>=b.wing_deadline and not b.turned) or not _lane(b,anchor,b.hook_side,pitch,taken):
					b.hook = -1
					b.hook_retry = time+.75
					continue
			else:
				if time<b.hook_retry or b.man.swing>=0. or b.contact or not b.foe: continue
				var anchor := b.foe as Field.Foot
				var side := signf((b.p-anchor.p).dot(b.side()))
				if is_zero_approx(side): side = 1.
				if not _lane(b,anchor,side,pitch,taken) and not _lane(b,anchor,-side,pitch,taken):
					if not _flank(b,side,pitch,taken): continue
				b.wing_deadline = time+4.25
				b.hook_retry = time+1.5
				sorties[b.team] += 1
			budget -= 1

# 第二名从同伴外侧跟进，也可以选择邻近的另一个牵制点。敌后排守在出口时取消。
func _flank(b: Field.Foot, prefer: float, pitch: float, taken: Dictionary) -> bool:
	for a: Field.Foot in b.near:
		if a.team==b.team or not a.contact: continue
		var side := signf((b.p-a.p).dot(b.side()))
		if side==0.: side = prefer
		if _lane(b,a,side,pitch,taken,true) or _lane(b,a,-side,pitch,taken,true): return true
	return false

func _lane(b: Field.Foot, anchor: Field.Foot, side: float, pitch: float, taken: Dictionary, follow := false) -> bool:
	if not anchor.contact or not anchor.foe or anchor.foe.man.hp<=0.: return false
	if b.hook<0 and (anchor.foe==b or not anchor.foe.contact): return false
	if anchor.man.hp<=0. or not anchor.man.deployed or anchor.duty>=0: return false
	var outer := b.outer if b.hook>=0 else follow
	var key := Vector2i(anchor.id,int(side)*(2 if outer else 1))
	if taken.has(key): return false
	var rel := b.project(b.p-anchor.p)/pitch
	var depth := -rel.x
	if depth>3.45 or depth< -1.4 or rel.y*side<-.4 or rel.y*side>3.: return false
	if b.hook<0 and (depth<.9 or not b.committed): return false
	# 绕到敌侧后改为就地交战。身后通道的变化不应再把已经贴身的人调回起点。
	if b.hook>=0 and b.turned:
		if rel.length_squared()>3.5 or depth>.78: return false
		taken[key] = true
		return true
	if b.hook>=0 and depth<(.05 if outer else .68) and rel.y*side>.82 and rel.length_squared()<2.78 and (b.p-b.hook_entry).dot(b.forward())>pitch*.55:
		b.turned = true
		outflanked[b.team] += 1
		taken[key] = true
		return true
	if outer and b.hook<0 and not taken.has(Vector2i(anchor.id,int(side))) and absf(rel.y)<.85: return false
	var outside := rel.y*side>=(2.13 if outer else 1.01)
	var cross := .35 if not outer else 1.15
	var lateral := 1.24 if not outer else 2.39
	if outer and depth<.05:
		cross = .72
		lateral = 1.03
		outside = true
	var point := anchor.p+(b.forward()*(cross if outside else -maxf(1.07,depth))+b.side()*side*lateral)*pitch
	var offset := point-b.p
	# 肩外出口与第一步必须都空，不能穿过盾兵或挤开友军取捷径。
	var axis := offset.normalized()
	for a: Field.Foot in anchor.near:
		if a==b or a.man.hp<=0. or not a.man.deployed: continue
		var d := b.project(a.p-anchor.p)/pitch
		if a.team==b.team: continue
		if b.hook>=0:
			# 起步时整条通道要清空。行进中只检查尚未走过的那段，允许敌人从背后封口。
			if d.x> -depth and absf(d.y*side-lateral)<.97 and d.x<cross+.8: return false
		elif d.y*side>.25 and d.y*side<(3.38 if outer else 2.07) and absf(d.x)<1.04: return false
	for a: Field.Foot in b.near:
		if a==anchor or a.man.hp<=0. or not a.man.deployed: continue
		var travel := (a.p-b.p)/pitch
		if b.hook>=0 and a.team==b.team and a.hook==anchor.id: continue
		var step := clampf(travel.dot(axis),0.,minf(1.1,offset.length()/pitch))
		if step>.05 and (travel-step*axis).length_squared()<.85: return false
	if b.hook<0:
		b.outer = outer
		b.hook_entry = b.p
		b.turned = false
	b.hook = anchor.id
	b.hook_point = point
	b.hook_side = side
	taken[key] = true
	return true

extends RefCounted
## 沿接战脚点找空肩。一个缺口只由两侧分队就近补位，交锋线可以倾斜或局部后移。
const Sector := preload("res://scripts/field_line/sector.gd")
const Field := Sector.Field
const OrdersTree := preload("res://scripts/field_line/formation_tree.gd")
const Spans := preload("res://scripts/field_line/contact_span.gd")
const Branch := preload("res://scripts/field_line/branch.gd")

static func cover(front: Array, units: Array[Sector], pitch: float, now: float) -> void:
	if front.size()<2: return
	var edge: Array[Field.Foot] = []
	for b: Field.Foot in front:
		# 正在脱离的近肩也给邻队提供短暂接防参照，撤退者本身不再被借调。
		if units[b.company].nerve.phase in [Sector.Resolve.Phase.LINE,Sector.Resolve.Phase.FALL]: edge.append(b)
	if edge.size()<2: return
	var reserved := {}
	var gaps := Spans.collect(edge,pitch)
	gaps.sort_custom(func(a: Spans.ContactGap,b: Spans.ContactGap)->bool: return a.width>b.width)
	for gap in gaps:
		var a := gap.a
		var b := gap.b
		var face := gap.face
		var d := (b.p-a.p)/pitch
		if gap.width>=3. or a.company!=b.company:
			continue
		var spans := maxi(2,roundi(d.length()/1.045))
		for j in mini(4,spans-1):
			var k := 1+floori(j*.5)
			var w := float(k)/spans
			var point := a.p.lerp(b.p,w if j%2==0 else 1.-w)
			point -= face*.18*pitch
			_plug(a,b,point,units,reserved,pitch,now)

# 主群仍然交锋时，追出正面的空手士兵回到邻兵身后。没有固定列号，也不撤走正在自卫的人。
static func regroup(s: Sector, pitch: float) -> void:
	if s.engaged<2 or s.members.size()<5 or s.action not in [OrdersTree.DEFAULT,Branch.Kind.SUPPORT]: return
	if s.assigned>=0 or s.column or s.nerve.unavailable() or s.standby or s.request>=0: return
	var front := Vector2.ZERO
	for b in s.members:
		if b.contact: front += b.p
	front /= s.engaged
	var dir := s.members[0].dir
	var half := clampf(sqrt(s.members.size())*.7,1.8,3.6)*pitch
	for b in s.free:
		if b.hook>=0 or b.screening or b.duty>=0 or b.job>=0 or b.reserve: continue
		var face := s.formation.forward if s.formation.ready else Vector2(dir,0.)
		var lateral := Vector2(-face.y,face.x)
		var lead := (b.p-front).dot(face)
		if lead<1.25*pitch and absf((b.p-s.centre).dot(lateral))<half+pitch: continue
		if lead< -2.5*pitch and absf((b.p-s.centre).dot(lateral))<half*1.6: continue
		var offset := clampf((b.p-s.centre).dot(lateral),-half,half)
		b.offer(Field.Intent.DRESS,s.centre+face*((front-s.centre).dot(face)-pitch)+lateral*offset,face)

static func _plug(a: Field.Foot,b: Field.Foot,at: Vector2,units: Array[Sector],claimed: Dictionary,pitch: float,now: float) -> void:
	var pick: Field.Foot
	var best := INF
	for flank in [a,b]:
		for other: Field.Foot in flank.near:
			if other.man.hp<=0. or not other.man.deployed: continue
			var gap := other.p.distance_to(at)
			if gap<pitch*.88 or (claimed.has(other) and other.seat.distance_to(at)<pitch*.95): return
			if other.team!=a.team or (other.company!=a.company and other.company!=b.company): continue
			if gap>pitch*2.8 or claimed.has(other) or claimed.get(other.company,0)>=2: continue
			var s := units[other.company]
			if not _free(other,s) or s.centre.distance_to(at)>4.*pitch: continue
			var lateral := absf((other.p-at).cross(other.forward()))
			if lateral>1.65*pitch or (other.p-at).dot(other.forward())>.25*pitch: continue
			var cost := gap+lateral*.45
			if other.stance==Field.Stance.WALL and other.man.armor>0.: cost -= pitch*.65
			if other.seam_until>now and other.seam_point.distance_to(at)<pitch*.8: cost -= pitch*.55
			if cost>=best or not _clear_path(other,at,pitch): continue
			best = cost
			pick = other
	if not pick: return
	if pick.stance==Field.Stance.WALL and pick.p.distance_to(at)>.88*pitch: pick.filling = true
	pick.seam_until = now+.85 if pick.stance==Field.Stance.WALL else now+.55
	pick.seam_point = at
	_place(pick,at,claimed)

static func _clear_path(b: Field.Foot, at: Vector2, pitch: float) -> bool:
	var heading := b.p.direction_to(at)
	var distance := b.p.distance_to(at)
	for other in b.near:
		if other.man.hp<=0. or not other.man.deployed: continue
		var delta := other.p-b.p
		var along := delta.dot(heading)
		if along<=0. or along>=distance: continue
		if absf(delta.cross(heading))<pitch*.85: return false
	return true

static func _free(b: Field.Foot,s: Sector) -> bool:
	if b.hook>=0 or b.contact or b.job>=0 or b.duty>=0 or not b.active or b.man.swing>=0. or b.reserve: return false
	if s.nerve.unavailable() or s.standby or s.column or s.assigned>=0 or s.members.size()<5: return false
	if s.controlled() or s.request>=0: return false
	if s.action==OrdersTree.ANCHOR: return s.discipline=="补线"
	return s.action in [OrdersTree.DEFAULT,Branch.Kind.SUPPORT]

static func _place(pick: Field.Foot,at: Vector2,claimed: Dictionary) -> void:
	pick.offer(Field.Intent.SEAM,at,pick.axis)
	claimed[pick] = true
	claimed[pick.company] = claimed.get(pick.company,0)+1

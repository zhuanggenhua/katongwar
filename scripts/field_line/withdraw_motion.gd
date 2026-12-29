extends RefCounted
## 用横向脚点顺序安排退路。战线最前一列短暂断后，脱离后在相同纵深收拢。
const Sector := preload("res://scripts/field_line/sector.gd")
const Field := Sector.Field
const Duty := Field.Duty

static func apply(s: Sector, pitch: float, now: float) -> void:
	var n := s.nerve
	var dir := s.members[0].dir
	var leaving := s.duty==Duty.EXIT
	var guard := s.duty in [Duty.COVER,Duty.RESCUE]
	var running := leaving or s.duty==Duty.FLEE
	var aim := n.intercept if guard else n.anchor
	if leaving: aim = Vector2(-dir*maxf(Sector.Resolve.EDGE+5.,-dir*s.centre.x+pitch*4.),s.centre.y)
	_move(s,pitch,now,aim,guard,running,leaving,n.onset,Vector2(dir,0.))

static func ordered(s: Sector, pitch: float, now: float) -> void:
	pull_back(s,pitch,now,s.mission.destination,s.mission.issued,s.mission.facing)

static func pull_back(s: Sector, pitch: float, now: float, aim: Vector2, onset: float, face: Vector2) -> void:
	s.duty = Duty.FALL
	_move(s,pitch,now,aim,false,false,false,onset,face)

static func _move(s: Sector,pitch: float,now: float,aim: Vector2,guard: bool,running: bool,leaving: bool,onset: float,face: Vector2) -> void:
	s.movement_goal = aim
	# 集结、掩护和接替沿用行军中的持久阵位，避免每拍重新按 X 排队换位。
	if guard and s.engaged>0:
		face = s.formation.forward if s.formation.ready else face
	s.formation.update(s,pitch,now,face)
	var lead := -INF
	for b in s.members: lead = maxf(lead,b.p.dot(face))
	for b in s.members:
		b.duty = s.duty
		b.reserve = false
		b.yielding = not guard
		# 撤退通路已被近敌截住时，受阻者先转身自卫，其余士兵仍按命令撤向集结点。
		var blocked: bool = b.contact and b.foe and (b.foe.p-b.p).dot(face)<-.45*pitch
		if s.duty==Duty.FALL and (blocked or (now-onset<.95 and b.contact and b.p.dot(face)>=lead-1.5*pitch)):
			b.yielding = false
		var point := s.formation.station(b.id,aim)
		if running: point = Vector2(aim.x,b.p.y if leaving else lerpf(b.p.y,aim.y,.25))
		b.offer(Field.Intent.SAFETY,point,face)

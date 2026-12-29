extends RefCounted
## 复用分队阵位和撤离职责，不传送、不清挥击、不改武器判定。
const Sector := preload("res://scripts/field_line/sector.gd")
const Withdrawal := preload("res://scripts/field_line/withdraw_motion.gd")

static func execute(s: Sector, pitch: float, now: float) -> void:
	var ride := s.mission.ride
	for b in s.members:
		b.release_staging()
		b.reserve = false
		b.hook = -1
	if ride.stage==ride.Stage.DRIVE:
		for b in s.members: b.preferred_company = ride.mark
		s.formation.update(s,pitch,now,ride.axis)
		s.formation.order(s,ride.goal,true)
		return
	if not ride.anchor.is_finite():
		# 无可行退路，暂守当前阵位，保留自卫。
		s.formation.update(s,pitch,now,s.formation.forward)
		s.formation.order(s,s.centre,true)
		return
	if ride.stage==ride.Stage.PULL:
		var face := ride.anchor.direction_to(s.centre)
		Withdrawal.pull_back(s,pitch,now,ride.anchor,ride.since,face)
		return
	s.formation.update(s,pitch,now,ride.rally_face)
	s.formation.order(s,ride.anchor,true)

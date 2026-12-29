extends "res://tests/field_follow_tests.gd"
## 先锋本队仍在交战时，区分受命侧、另一侧和已撤的敌人。只移动脚点，不改交战判据。
const Push := Command.Director.PushSupport

func _run() -> void:
	for team in 2:
		side = team
		dir = 1.-2.*side
		for wing: float in [-1.,1.]:
			_shoulder_lost(wing)
			_enemy_leaves(wing)
	_clear()
	print("field_follow_link ", "PASS" if failures==0 else "FAIL", " checks=",checks)
	quit(int(failures>0))

func _prepare(wing: float) -> void:
	_push()
	command.step(soldiers,NOW)
	_expect(_assigned(help,Kind.MASS,Purpose.FOLLOW),"接应队没有收到原令")
	# 两侧镜像。设一名面对先锋的敌兵站在接应队受命一侧的交锋前沿。
	help.target.y = lead.centre.y+wing*absf(help.target.y-lead.centre.y)
	for b in enemy.members: b.p = help.target+Vector2(5.*dir,-wing)
	enemy.members[0].p = help.target+Vector2(3.6*dir,-wing)
	for i in 3: _expect(not Push.released(help,command.sections,command.directors[side].front),"先锋仍在交战时接应提前结束")
	_expect(help.mission.rendezvous.is_finite() and help.mission.rendezvous.distance_to(help.target)>2.,"缺少前移的接应点")

func _shoulder_lost(wing: float) -> void:
	_prepare(wing)
	var post := help.target
	var expiry := help.expiry
	var revision := help.revision
	var near := enemy.members[0]
	near.p = post+Vector2(dir*4.25,-wing)
	var prev := help.mission.rendezvous
	var f := command.directors[side].front
	Push.released(help,command.sections,f)
	var point := help.mission.approach(post,dir,1.)
	_expect(point.distance_to(post)<prev.distance_to(post) and point.distance_to(prev)<=1.001,"超出受命区域后行军点突然退回或仍在跟进")
	_expect(help.mission.threat_left,"先锋在区域外的交锋被当作原入口仍有敌兵")
	near.p = post+Vector2(dir*3.6,-wing)
	Push.released(help,command.sections,f)
	_expect(not help.mission.threat_left and help.mission.rendezvous.distance_to(point)<=1.001,"受命侧重新接触却没有恢复原令")
	near.p = post+Vector2(-dir*.1,-wing)
	Push.released(help,command.sections,f)
	_expect(not help.mission.threat_left,"敌兵已越过路标但还在本肩，不能误判威胁撤离")
	near.p = lead.centre-Vector2(0.,wing*.1)
	for i in 4: Push.released(help,command.sections,f)
	_expect(help.mission.threat_left and not help.mission.rendezvous.is_finite(),"被先锋对侧战斗拉离原入口")
	_expect(help.revision==revision and help.target==post and help.expiry==expiry and help.mission.peak==0,"修改原军令期限、位置或虚报接战")
	help.centre = post
	help.mission.observe(help,NOW+1.,1.,command.sections)
	_expect(help.mission.outcome=="威胁离开" and help.mission.peak==0,"抵达空出的原阵段仍按有人据守处理")

func _enemy_leaves(wing: float) -> void:
	_prepare(wing)
	_fall(enemy)
	Push.released(help,command.sections,command.directors[side].front)
	_expect(help.mission.threat_left and not help.mission.rendezvous.is_finite(),"对手明确退却后仍保留追击路标")

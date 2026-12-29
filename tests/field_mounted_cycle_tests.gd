extends SceneTree
## 7370 的正常长阵可自然出现一次重新发起、途中敌队退走的侧击。只断言实际命中，不把重发算成命中。
const Setup := preload("res://tests/field_battle_setup.gd")
const Battle := Setup.Battle
const Cycle := Battle.Command.Sector.Order.Mounted
const Stage := Cycle.Stage
const Audit := preload("res://tests/field_mounted_observer.gd")
var errors := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, message: String) -> void:
	if ok: return
	errors += 1
	push_error(message)

func _run() -> void:
	var b := Setup.deploy("cavalry",7370)
	var audit := Audit.new()
	var troop := b.command.sections[31]
	var ride := troop.mission.ride
	var deadline := INF
	var stages: Array[int] = []
	var last := {}
	var advancing := false
	var released := false
	while b.time<21. and not b.finished:
		b.advance()
		audit.sample(b)
		if troop.revision!=1 or not ride.active(): continue
		if b.tick_count%15==1:
			if stages.is_empty(): deadline = troop.expiry
			_check(troop.expiry==deadline and troop.request==Battle.Command.Director.Kind.WHEEL and ride.mark==23,"重整改写了军团原令")
			if stages.is_empty() or stages.back()!=ride.stage:
				if ride.stage==Stage.DRIVE and not stages.is_empty():
					_check(stages.back()==Stage.RALLY and troop.engaged==0 and troop.body.count*2>=troop.strength,"未整队就再次冲锋")
				stages.append(ride.stage)
			if ride.recovering():
				_check(not Cycle.Front.standing(troop),"脱离途中冒充前线牵制")
			if ride.stage==Stage.RALLY and ride.anchor.is_finite():
				_check(not Cycle.Reform.gathered(troop,ride.anchor+Vector2(0.,20.),b.pitch,.75),"远离集合点却被算作集结")
			if ride.stage==Stage.DRIVE and stages.size()==1: b.command.rebuild(troop.team)
		for foot in troop.members:
			if foot.man.hp<=0.: continue
			if last.has(foot.id):
				var step: float = foot.p.distance_to(last[foot.id])
				_check(step<=foot.open_step_limit+.0001,"冲锋或脱离发生位置跳变")
			last[foot.id] = foot.p
			if ride.stage==Stage.DRIVE and Vector2(foot.man.velocity.x,foot.man.velocity.z).dot(ride.axis)>Battle.Contact.SPEED:
				advancing = true
			if ride.stage==Stage.PULL and foot.yielding:
				_check(foot.man.swing!=0.,"主动脱离者重新起手")
				released = true
	var rows := audit.runs.filter(func(r: Dictionary)->bool: return r.id==31 and r.revision==1)
	_check(advancing and released,"未观察到实际冲程与主动撤离")
	_check(stages==[Stage.DRIVE,Stage.PULL,Stage.RALLY,Stage.DRIVE,Stage.PULL,Stage.RALLY],"同一敌队的重整和再冲中断")
	if rows.size()==2:
		_check(rows[0].hits>0 and rows[0].side_hits>0 and rows[0].again,"第一冲没有对原目标造成真实侧向攻击")
		_check(rows[1].hits==0 and rows[1].reason=="骑兵已集结" and rows[1].end_contacts==0,"目标退走后没有停止追逐或算入虚假命中")
	else:
		_check(false,"冲程记录数错误")
	print("field_mounted_cycle ",rows," errors=",errors)
	b.close()
	quit(int(errors>0))

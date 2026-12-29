extends SceneTree
## 用正式兵种、军令与脚点碰撞检查伤亡后的实走补位。敌军也坚守，排除追击干扰。
const Setup := preload("res://tests/field_battle_setup.gd")
const Battle := Setup.Battle
const Field := Battle.Contact
const Mode := Battle.Command.Mode
var checks := 0
var failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _expect(ok: bool, why: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(why)

func _battle(side: int, ranks: int, distance: float = 22.) -> Battle:
	var battle := Battle.new()
	battle._rng.seed = 7349
	battle.combat.rng.seed = 7349
	battle.pitch = 2.*Setup.GUARD.stats.march_radius/Battle.Man.PX
	battle.line_length = Battle.FILES*battle.pitch*1.045
	battle.field.begin(Battle.STEP,battle.pitch,0.,0.,INF)
	battle.command.setup(Setup.ORDERS,battle.pitch)
	battle._form(Setup.GUARD,side,side,5,ranks,0.,0.)
	battle._form(Setup.AXE,1-side,1-side,5,3,distance*(1.-2.*side),0.)
	battle.advance()
	_expect(battle.issue(0,Mode.HOLD) and battle.issue(1,Mode.HOLD),"双方未能接收坚守令")
	return battle

# 不从分配器取目标位置。根据坚守落点、编制和标准间距检查每名幸存者的实际脚点。
func _settle(battle: Battle, title: String, span: int) -> bool:
	var s := battle.command.sections[0]
	var smallest := INF
	for tick in 240:
		battle.advance()
		var bodies := battle.field.bodies
		var pairs := battle.field._solver._pairs
		for i in range(0,pairs.size(),2):
			smallest = minf(smallest,bodies[pairs[i]].p.distance_squared_to(bodies[pairs[i+1]].p))
	_expect(smallest>=(.975*battle.pitch)**2,title+" 发生挤穿")
	_expect(s.controlled() and s.mission.mode==Mode.HOLD and s.formation.columns==span,title+" 失去坚守令或阵宽错误")
	var n := s.members.size()
	var depth := ceili(float(n)/span)-1
	var seen := {}
	var worst := 0.
	var front := 0.
	for b in s.members:
		var slot: int = s.formation.slots.get(b.id,-1)
		if slot<0 or slot>=n or seen.has(slot): return false
		seen[slot] = true
		var rank := floori(float(slot)/span)
		var files := mini(span,n-rank*span)
		var offset := Vector2((depth*.5-rank)*1.16,(slot%span-(files-1)*.5)*1.045)
		var at := s.mission.destination+offset*(battle.pitch*b.dir)
		var gap := b.p.distance_to(at)/battle.pitch
		worst = maxf(worst,gap)
		if rank==0: front = maxf(front,gap)
	print(title," 人数=",n," 列=",span," 前排最大偏差=",snappedf(front,.001)," 全队最大偏差=",snappedf(worst,.001))
	_expect(front<.15 and worst<.2,title+" 实际脚点未能补齐阵位")
	return true

func _loss(side: int, file: int) -> bool:
	var battle := _battle(side,4)
	var s := battle.command.sections[0]
	var old := s.formation.slots.duplicate()
	var fallen: int = old.find_key(file)
	var rear: int = old.find_key(file+5)
	var hole := battle.field.soldiers[fallen].p
	battle.army[fallen].wound(200.)
	var title := "阵营%d 单次减员 槽%d"%[side,file]
	for tick in 90: battle.advance()
	_expect(s.formation.slots.get(rear,-1)==file and battle.field.soldiers[rear].p.distance_to(hole)<.2*battle.pitch,
		title+" 正后排未就近补位")
	var ok := _settle(battle,title,5)
	battle.close()
	return ok

func _successive(side: int) -> bool:
	var battle := _battle(side,3)
	var s := battle.command.sections[0]
	# 连续伤亡发生在上一次补位还没走完时，末次由五列缩为四列。
	for slot: int in [0,2,4,1]:
		var fallen: int = s.formation.slots.find_key(slot)
		battle.army[fallen].wound(200.)
		for tick in 20: battle.advance()
	var ok := _settle(battle,"阵营%d 连续减员收窄"%side,4)
	battle.close()
	return ok

func _batch(side: int) -> bool:
	var battle := _battle(side,4)
	var s := battle.command.sections[0]
	# 两个相邻纵列同时失去前两排，另有一道空位在另一侧。全队由四排收为三排。
	for slot: int in [0,1,5,6,14]:
		var fallen: int = s.formation.slots.find_key(slot)
		battle.army[fallen].wound(200.)
	var ok := _settle(battle,"阵营%d 同时减员缩排"%side,5)
	battle.close()
	return ok

func _reform(side: int) -> bool:
	var battle := _battle(side,4)
	var s := battle.command.sections[0]
	var shape := s.formation
	var old := shape.slots.duplicate()
	var reverse := -shape.forward
	shape.track_charge(s,.25,reverse,battle.pitch)
	shape.track_charge(s,.5,Vector2.ZERO,battle.pitch)
	_expect(shape.slots.is_empty() and shape.forward==reverse,"自由冲锋沿用旧阵位或丢失最后有效方向")
	shape.update(s,battle.pitch,.75,reverse)
	# 原本的末排已经在新正面，不应再穿过其他三排去找原来的队尾。
	var correct := true
	for b in s.members:
		correct = correct and shape.slots.get(b.id,-1)==s.members.size()-1-int(old[b.id])
	battle.close()
	return correct

# 单独隔离交战面起伏。末排不足一排时居中，独兵在中列，偶数名则落在两列之间。
func _short_rank(side: int, remaining: int) -> bool:
	var battle := _battle(side,4)
	var s := battle.command.sections[0]
	var shape := s.formation
	for slot in range(15+remaining,20):
		var fallen: int = shape.slots.find_key(slot)
		battle.army[fallen].wound(200.)
	for tick in 20: battle.advance()
	var centre_id: int = shape.slots.find_key(2)
	var tip := battle.field.soldiers[centre_id]
	tip.contact = true
	tip.p = shape.station(centre_id,s.centre)+shape.forward*.6*battle.pitch
	shape.update(s,battle.pitch,.5,shape.forward)
	var expected := shape.station(centre_id,s.centre)
	if remaining==4:
		expected = shape.station(shape.slots.find_key(0),s.centre).lerp(shape.station(shape.slots.find_key(1),s.centre),.5)
	var rear := shape.station(shape.slots.find_key(15),s.centre)
	var ok := (expected-rear).is_equal_approx(shape.forward*shape.depth)
	battle.close()
	return ok

func _fighting(side: int) -> bool:
	var battle := _battle(side,4,2.)
	var s := battle.command.sections[0]
	var fallen: int = s.formation.slots.find_key(0)
	battle.army[fallen].wound(200.)
	var involved := 0
	for tick in 30:
		battle.advance()
		if battle.tick_count%15!=1: continue
		for b in s.members:
			if b.man.swing<0. and not b.contact: continue
			involved += 1
			_expect(b.intent!=Field.Intent.FORM,"阵营%d 补位打断接敌或出手"%side)
	battle.close()
	return involved>0

func _run() -> void:
	for side in 2:
		for file: int in [0,2,4]:
			_expect(_loss(side,file),"单次减员测试未执行到底或槽位重复")
		_expect(_successive(side),"连续减员测试未执行到底或槽位重复")
		_expect(_batch(side),"同时减员测试未执行到底或槽位重复")
		_expect(_reform(side),"冲锋掉头后仍按旧阵位重新列队")
		for count: int in [1,4]:
			_expect(_short_rank(side,count),"阵营%d 末排%d人没有跟随正前方的交战面"%[side,count])
		_expect(_fighting(side),"未覆盖接敌中的补位")
	print("field_slot_refill checks=",checks," failures=",failures)
	quit(int(failures>0))

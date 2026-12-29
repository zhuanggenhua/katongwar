extends SceneTree
const Drill := preload("res://tests/field_drills.gd")
const Battle := Drill.Battle
const Variants := preload("res://tests/field_variants.gd")
const Left := preload("res://data/smm_reference/shield_guard.tres")
const Right := preload("res://data/smm_reference/raiders.tres")
const Book := preload("res://data/field_orders.tres")
const Mode := Battle.Command.Mode
var errors: int = 0
var checks: int = 0

func _initialize() -> void:
	_run.call_deferred()

func expect(ok: bool, note: String) -> void:
	checks += 1
	if not ok:
		errors += 1
		push_error(note)

func _fresh(seed_value: int) -> Battle:
	var b := Battle.new()
	b.deploy(Left,Right,Book,false,Battle.WING_TIME,seed_value,false)
	expect(Variants.apply(b,Variants.read_variant()),"无效战术组合")
	return b

func _run() -> void:
	var value: int = 7356
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--seed="): value = arg.get_slice("=",1).to_int()
	print("field drills seed ",value)
	_lifecycle()
	var only: int = -1
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--case="): only = int(arg.get_slice("=",1))-1
	for index in Drill.NAMES.size():
		if only<0 or only==index: _simulate(index,value)
	print("field drills checks=",checks," errors=",errors)
	quit(int(errors>0))

func _lifecycle() -> void:
	var b := _fresh(7356)
	b.advance()
	var c := b.command
	for id in [0,12]:
		var other: int = 12-id
		var s := c.sections[id]
		expect(c.issue(id,Mode.ATTACK,other),"合法攻击令遭拒")
		var before := s.revision
		expect(not c.issue(id,Mode.ATTACK,id) and s.revision==before and s.mission.mark==other,"错误改令覆盖原任务")
		expect(c.issue(id,Mode.HOLD) and s.mission.mark<0 and s.revision>before and s.mission.previous_reason!="","改令未释放目标")
		expect(c.issue(id,Mode.AUTO) and not s.controlled() and s.mission.reason!="","撤令未释放")
		expect(c.issue(id,Mode.ATTACK,other),"无法再次领令")
		var enemy := c.sections[other]
		var previous := enemy.nerve.phase
		enemy.nerve.phase = enemy.nerve.Phase.LOST
		Battle.Command.Direct.prepare(s,c.sections,b.pitch,b.time)
		expect(s.controlled() and s.mission.mark<0 and s.mission.phase==s.mission.Phase.HOLD and s.mission.destination==s.centre,"目标离场后没有待命")
		enemy.nerve.phase = previous
		s.nerve.phase = s.nerve.Phase.ROUT
		Battle.Command.Direct.prepare(s,c.sections,b.pitch,b.time)
		expect(not s.controlled() and s.mission.reason!="","溃逃未中断指令")
		s.nerve.phase = previous
	b.close()

func _simulate(index: int, value: int) -> void:
	var b := _fresh(value)
	var c := b.command
	var id: int = Drill.UNITS[index]
	var s := c.sections[id]
	var target: int = Drill.ENEMIES[index]
	var origin := Vector2.ZERO
	var peak := 0
	var named := 0
	var other := 0
	var returning := 0
	var far := 0.
	var initial := 0
	var free := 0
	var posted := 0
	var turned := false
	var aligned := false
	var missed_turn := false
	var conflicts := 0
	var accepted := 0
	var max_error := 0.
	var seen := 0
	var order_rev := -1
	var ordered_contact := 0
	expect(b.alive==[360,360] and not b.breach_drill,"初始战例错误")
	while b.tick_count<Drill.END[index] and not b.finished:
		if b.tick_count==Drill.ISSUE[index]:
			origin = s.live_centre()
			initial = s.members.size()
			ordered_contact = s.engaged
			expect(Drill.order(b,index),"下令遭拒")
			order_rev = s.revision
			expect(is_equal_approx(s.mission.issued,b.time),"军令误用上一拍时刻")
			if index==0: expect(s.mission.destination.is_equal_approx(origin),"停步时向旧位置回拉")
		b.advance()
		if b.tick_count%15!=1 or order_rev<0: continue
		for u in c.sections:
			for man in u.members:
				if man.objective>=0 and man.objective!=u.assigned: conflicts += 1
		if not s.controlled():
			conflicts += 1
			break
		accepted += 1
		if s.revision!=order_rev or s.assigned>=0 or s.request>=0 or s.action!=c.OrdersTree.DIRECT or s.nerve.covering>=0 or s.thrust.is_finite() or not s.discipline.is_empty(): conflicts += 1
		peak = maxi(peak,s.engaged)
		turned = turned or s.flank_stage>=s.mission.Leg.TURN
		if index+1==Mode.FLANK and s.mission.phase==s.mission.Phase.CONTACT:
			if s.flank_stage!=s.mission.Leg.PRESS: missed_turn = true
			var to_mark := s.centre.direction_to(c.sections[target].centre)
			if s.formation.forward.dot(to_mark)>.8: aligned = true
		far = maxf(far,absf(s.centre.y-origin.y)/b.pitch)
		max_error = maxf(max_error,s.centre.distance_to(origin)/b.pitch)
		for man in s.members:
			if man.job>=0 or man.objective>=0 or man.company!=id: conflicts+=1
			if man.foe and man.contact:
				if man.foe.company==target: named += 1
				else: other += 1
			if man.yielding and man.duty==b.Contact.Duty.FALL: returning+=1
			if s.engaged==0 and b.time<2.:
				seen+=1
				if man.screening: posted+=1
				elif man.has_support and man.committed: free+=1
	var ordered_point := origin-Vector2.RIGHT*b.pitch*10.
	print(Drill.NAMES[index]," #",id," from=",origin," to=",s.centre," ticks=",accepted," men=",initial,"->",s.members.size()," contacts=",ordered_contact,"->",peak," named=",named," other=",other," drift=",snappedf(max_error,.01)," flank=",snappedf(far,.01)," turn=",turned," side=",s.mission.side_peak," peak=",s.mission.peak," retreat=",returning," slots=",posted," rush=",free," total=",seen," conflicts=",conflicts," end=",s.decision," ",s.mission.reason)
	expect(conflicts==0 and b.tick_count==Drill.END[index] and s.controlled() and accepted==(Drill.END[index]-Drill.ISSUE[index])/15,"分队存在双重命令或未执行")
	match index+1:
		Mode.HOLD: expect(max_error<2. and peak>0,"坚守队离开原位或全程没有受到攻击")
		Mode.ENGAGE: expect(seen>0 and posted==seen and peak>0,"未成队接敌")
		Mode.CHARGE: expect(seen>0 and free==seen and peak>0,"冲锋仍受阵位约束")
		Mode.ATTACK: expect(s.mission.peak>=2 and named>0,"没有实际接触指定队")
		Mode.FLANK:
			expect(far>3. and turned and s.mission.side_peak>=2 and named>0,"没有从翼侧接敌")
			expect(aligned and not missed_turn,"指定队侧面已接战，主体仍在追外侧路标或未转向目标")
		Mode.WITHDRAW: expect(ordered_contact>0 and returning>0 and s.engaged==0 and s.mission.phase==s.mission.Phase.HOLD and s.mission.destination.is_equal_approx(ordered_point) and s.centre.distance_to(ordered_point)<=b.pitch,"未从接敌处有序撤下")
	b.close()

extends SceneTree
## 小范围构造交战极端分布，沿正式阵线、通路、选敌与伤害系统逐步推进。
const Bank := preload("res://scripts/siege/fracture.gd")
const Man := preload("res://scripts/siege/fighter.gd")
const Column := preload("res://scripts/siege/column.gd")
const Flow := preload("res://scripts/siege/rubble_flow.gd")
const Combat := preload("res://scripts/siege/combat.gd")
const Raider := preload("res://data/smm_reference/raiders.tres")
const Shield := preload("res://data/smm_reference/shield_guard.tres")
const DT := 1./60.
var errors: Array[String] = []
var cases := 0

func _check(ok: bool,label: String) -> void:
	if not ok and label not in errors: errors.append(label)

func _body(x: float,z: float,lane: int,defense := false) -> Man:
	var m := Man.new(Vector3(x,0.,z),Shield if defense else Raider)
	m.distance = 0.
	m.lane = lane
	return m

# 正面牵制、两侧同时有空位。侧击与通行不可抢同一人，已挥出的攻击不能被撤销。
func _roles(side: float,reverse: bool) -> void:
	var team := Column.new(1 if side<0. else 2,Raider,Callable())
	team.open = true
	var pitch := team.pitch
	var z := 1.5*pitch*side
	var guard := _body(0.,z,1,true)
	var pin := _body(1.9,z,1)
	var dir := -1 if reverse else 1
	var wing := _body(.94,z+pitch*dir*side,1+dir)
	var through := _body(1.66,z-pitch*dir*side,1-dir)
	team.members.assign([through,pin,wing])
	team.defense.append(guard)
	var front := team.front
	front.read(team.members,team.defense,DT)
	var shoulder := front.lines[wing.lane]
	var route := front.lines[through.lane]
	_check(shoulder.flank==guard and route.passing,"没有给较近者侧位或放行远侧")
	var fight := Combat.new()
	fight.clash(team)
	_check(wing.swing>=0. and pin.swing>=0. and through.swing<0.,"移动与选敌的分工不一致")
	through.pos.x = .8
	front.read(team.members,team.defense,DT)
	_check(route.passing and shoulder.flank==guard,"微小距离变化抢走已分配的侧位")
	through.strike(0,guard.pos,1.)
	through.swing = Man.SWING_TIME*through.profile.attack_contact_fraction
	fight.clash(team)
	_check(through.released and fight.melee_hits[0]==1,"放行打断已锁定的挥击")
	through.passed = true
	_check(front.order(through)==null,"已经离开通道的人仍受旧列控制")
	through.passed = false
	wing.hp = 0.
	front.read(team.members,team.defense,DT)
	_check(route.flank==guard and not route.passing,"侧击者倒下后无人接替")
	guard.hp = 0.
	front.read(team.members,team.defense,DT)
	_check(route.flank==null and route.intercept==null,"守军阵亡后仍追击旧目标")
	cases += 1

# 单侧仅存一列，另一端只有一名守兵。不能相互错过，不能把过线者拉回到补位者身边。
func _isolated(index: int,attack: int,defend: int) -> void:
	var team := Column.new(index,Raider,Callable())
	var flow := Flow.new()
	flow.prepare(team,Shield)
	flow.connect_lane(team)
	team.stage = team.center.x-Flow.FORM
	var x := -7.
	var passed: Man
	for j in Flow.WIDTH:
		var file := team.files[j]
		for man in file.units:
			if j!=attack or x>16.:
				man.hp = 0.
				continue
			man.pos = Vector3(x,Bank.height_at(x),flow.front.lines[j].z)
			man.origin = Vector3(x+team.stage,0.,team.center.y+man.pos.z-team.staging.z)
			man.distance = 0.
			if not passed:
				man.passed = true
				passed = man
				x = 3.
			else: x += Flow.GAP*1.20
		for g in file.guards:
			if j!=defend: g.hp = 0.
			else: g.pos = Vector3(-.4,Bank.height_at(-.4),g.pos.z)
	var fight := Combat.new()
	fight.defenders.assign(team.defense)
	var group := team.members+team.defense
	var label := str([index,attack,defend])
	for tick in 1350:
		for m in group: m.advance_time(DT)
		var old := passed.pos.x
		fight.advance(DT)
		flow.advance(team,DT,tick*DT,true,true)
		fight.clash(team)
		for m in group:
			m.finish_motion(DT)
			if m.hp>0.: _check(m.velocity.length()<5.,"单步跳位 "+label)
		_check(passed.pos.x<=old+.0001,"越线后被拉回 "+label)
		if team.captured and team.taken==team.alive: break
	_check(fight.melee_hits.min()>0 and team.captured and team.taken==team.alive,"孤列未接战或未交接 "+label)
	cases += 1

# 两肩都有攻兵时，中间列的浮点舍入不能形成假墙。越线转上塔后不再沿用坡面命令。
func _parallel(index: int,guard_lane: int) -> void:
	var team := Column.new(index,Raider,Callable())
	var flow := Flow.new()
	flow.prepare(team,Shield)
	flow.connect_lane(team)
	team.stage = team.center.x-Flow.FORM
	var runner: Man
	var lane := 3-guard_lane
	for j in Flow.WIDTH:
		var file := team.files[j]
		for man in file.units: man.hp = 0.
		for guard in file.guards:
			if j!=guard_lane: guard.hp = 0.
			else: guard.pos = Vector3(0.,Bank.RIDGE,guard.pos.z)
		if absi(j-guard_lane)>1: continue
		var unit := file.units[0]
		unit.hp = Raider.stats.health
		var x := 1.9 if j==guard_lane else (1.64 if j==lane else .9)
		unit.pos = Vector3(x,Bank.height_at(x),flow.front.lines[j].z)
		unit.distance = 0.
		if j==lane: runner = unit
	flow.advance(team,DT,DT,true,true)
	_check(flow.front.lines[lane].passing,"中间空列没有取得通行权")
	# 固定守军站在列心，保留物理净宽，检验经过其肩部的实际位移。
	for tick in 55:
		var mark := flow.front.lines[guard_lane].guard
		mark.pos = Vector3(0.,Bank.RIDGE,flow.front.lines[guard_lane].z)
		mark.swing = -1.
		flow.advance(team,DT,(tick+2)*DT,true,true)
	_check(runner.pos.x<-.25,"空列通行被浮点误差挡住")
	cases += 1

func _corner(side: float) -> void:
	var team := Column.new(1 if side<0. else 2,Raider,Callable())
	var gate := team._gate
	var guard := _body(-.4,3.66*side,2,true)
	var inner := _body(5.07,3.69*side,2)
	var outer := _body(5.09,5.17*side,2)
	var units: Array[Man] = [outer,inner]
	gate.front.read(units,[guard],DT)
	_check(gate._wait_at_corner(outer,gate._point(outer),units),"门外两人同时抢位")
	_check(not gate._wait_at_corner(inner,gate._point(inner),units),"内侧接替者被门角锁死")
	inner.pos.x -= 1.6
	_check(not gate._wait_at_corner(outer,gate._point(outer),units),"先行者腾出肩距后未解除等待")
	cases += 1

func _initialize() -> void:
	for side in [-1.,1.]:
		_roles(side,true)
		_roles(side,false)
		_corner(side)
	for index in [0,3]:
		for guard in [1,2]: _parallel(index,guard)
		for attack in [0,3]:
			for defend in Flow.WIDTH:
				_isolated(index,attack,defend)
	for message in errors: push_error(message)
	print("march_breakthrough cases=",cases," errors=",errors.size())
	quit(int(not errors.is_empty()))

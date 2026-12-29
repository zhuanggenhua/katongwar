extends SceneTree
## 与 F6 共用入口和兵种。只测布阵、真实位移、指挥和动作分离，不要求骑兵赢。
const Session := preload("res://scripts/field_line/session.gd")
const Scene := preload("res://scenes/field_line_cavalry.tscn")
const Setup := preload("res://tests/field_battle_setup.gd")
const Pool := preload("res://scripts/field_line/reserve_pool.gd")
const Battle := Setup.Battle
const Field := Battle.Contact
const Horse := preload("res://data/field_light_cavalry.tres")
var failed := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(ok: bool, message: String) -> void:
	if ok: return
	failed += 1
	push_error(message)

func _run() -> void:
	var session := Scene.instantiate() as Session
	session.halted = true
	root.add_child(session)
	var b := session.battle
	_check(session.reserves == Setup.CAVALRY and session.reserves.valid(), "实机编制与测试配置不一致")
	var baseline := Setup.deploy("base", 7349)
	var variant := Setup.deploy("cavalry", 7349)
	var mounted := 0
	var first := -1
	var same := true
	for foot in b.field.soldiers:
		var horse := foot.company in [24,31]
		if foot.man.profile.stats.is_mounted(): mounted += 1
		if horse and first < 0: first = foot.id
		if foot.id >= baseline.army.size():
			same = same and foot.man.profile == Setup.AXE
			continue
		var old := baseline.field.soldiers[foot.id]
		var other := variant.field.soldiers[foot.id]
		var kit := Horse if horse else old.man.profile
		same = same and foot.man.profile == kit and other.man.profile == kit and not old.man.profile.stats.is_mounted()
		same = same and old.p == foot.p and old.company == foot.company and old.man.hp == foot.man.hp
		same = same and is_equal_approx(old.pace * (Horse.stats.mounted_speed_ratio if horse else 1.), foot.pace)
		same = same and foot.pace == other.pace
	_check(same and mounted == 30 and b.army.size() >= 720, "只应替换两队，原阵位和其他兵的随机行速必须相同")
	_check(Horse.stats.role == Setup.GUARD.stats.role and Horse.stats.damage == Setup.GUARD.stats.damage, "代用骑兵应保留盾剑武器")
	var bodies := session.cast.bodies
	_check(bodies[first].clips[0] != bodies[0].clips[0] and bodies[first].bare[0] != bodies[0].bare[0], "同武器的步骑采样串用")
	_check(bodies[first].clips[0] == bodies[first+1].clips[0], "同配置应共用动作")
	b.advance()
	baseline.advance()
	var s := b.command.sections[24]
	var old_s := baseline.command.sections[24]
	var goal := s.centre + Vector2(20.,0.)
	_check(is_equal_approx(Pool.arrival(s,goal) * Horse.stats.mounted_speed_ratio, Pool.arrival(old_s,goal)), "预备队估时未读取实际速度")
	var bb := b.command.trees[24].runner.blackboard
	_check(bb.mounted, "分队行为树没有读到骑兵类型")
	bb.near_line = true
	_check(not Battle.Command.OrdersTree._close(bb,TroopStats.Role.GUARD), "骑兵误入步兵盾墙")
	var roster := Battle.Roster.new()
	roster.right[2] = Horse
	roster.left[0] = null
	_check(roster.valid() and roster.profile(0,0,Setup.GUARD) == Setup.GUARD and roster.profile(1,2,Setup.AXE) == Horse, "两军配置与清空回退")
	roster.left[8] = Horse
	_check(not roster.valid(), "八个位置以外的配置必须报错")
	var foot_stats := Horse.stats.duplicate() as TroopStats
	foot_stats.mobility = TroopStats.Mobility.INFANTRY
	_check(foot_stats.field_pace(Field.SPEED) == Field.SPEED and Horse.stats.is_mounted(), "单独切回步兵不应更改源配置")
	baseline.close()
	variant.close()
	session.free()
	_speed()
	print("field_cavalry mounted=",mounted," errors=",failed)
	quit(1 if failed else 0)

func _speed() -> void:
	var field := Field.new()
	field.begin(Battle.STEP,1.,0.,0.,INF)
	for i in 4:
		var p := Vector3(-30. + (i%2)*4.1,0.,20. if i>=2 else 0.)
		var man := Battle.Man.new(p,Horse if i==0 else Setup.GUARD,Vector3.RIGHT)
		field.deploy(man,0,0,8. if i==0 else Field.SPEED)
	field._scan()
	var f := field.soldiers
	_check(f[1] in f[0].near and f[0] in f[1].near and f[2] not in f[3].near, "步骑相遇应提早感知，其他步兵不变")
	for unit in f: unit.goal = unit.p+Vector2.RIGHT
	field._solver.solve_open(field)
	_check(absf(f[0].goal.distance_to(f[0].p)/Battle.STEP-8.)<.001, "高速单位被步兵单步上限截断")
	_check(absf(f[1].goal.distance_to(f[1].p)/Battle.STEP-Field.Solver.MAX_STEP_SPEED)<.001, "混编改变步兵的让位上限")
	field.dispose()
	var open := Field.new()
	open.begin(Battle.STEP,1.,0.,0.,INF)
	var rider := Battle.Man.new(Vector3(-30.,0.,0.),Horse,Vector3.RIGHT)
	open.deploy(rider,0,0,8.)
	open.soldiers[0].active = true
	for i in 90:
		rider.advance_time(Battle.STEP)
		open.march(i)
	_check(absf(rider.velocity.x-8.)<.01, "真实移动未达到配置行速，实测 %f" % rider.velocity.x)
	open.dispose()

extends SceneTree
## 用实时脚点独立量测停步、持续守阵和解除，避免用军团的旧观测值自验。
const Drill := preload("res://tests/field_drills.gd")
const Battle := Drill.Battle
const Section := Battle.Command.Sector
const Brace := Battle.Command.Director.Kind.BRACE
var errors := 0

func _initialize() -> void:
	_run.call_deferred()

func _expect(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		errors += 1

func _new_battle() -> Battle:
	var b := Battle.new()
	b.deploy(preload("res://data/smm_reference/shield_guard.tres"),preload("res://data/smm_reference/raiders.tres"),preload("res://data/field_orders.tres"),false,Battle.WING_TIME,7356,false)
	return b

func _centre(s: Section) -> Vector2:
	var feet := Vector2.ZERO
	for m in s.members: feet += Vector2(m.man.pos.x,m.man.pos.z)
	return feet/s.members.size()

func _run() -> void:
	for whole in [false,true]: _halt(whole)
	_defend()
	print("field_hold errors=",errors)
	quit(int(errors>0))

func _halt(whole: bool) -> void:
	var b := _new_battle()
	var c := b.command
	while b.tick_count<Drill.ISSUE[0]: b.advance()
	var focus := c.sections[0]
	var neighbour := c.sections[1]
	var line := {}
	for s in c.sections:
		if s.team==focus.team and not s.mobile: line[s]=_centre(s)
	_expect(Drill.hold_line(b) if whole else Drill.order(b,0),"停步令遭拒")
	_expect(line.size()==12,"缺少主阵分队")
	for s: Section in c.sections:
		var controlled: bool = line.has(s) if whole else s==focus
		_expect(s.controlled()==controlled,"停步范围错误")
		if not controlled: continue
		_expect(s.mission.destination.is_equal_approx(line[s]) and is_equal_approx(s.mission.issued,b.time),"下令时刻或队心取自旧快照")
	while b.tick_count<180: b.advance()
	var moved: float = (_centre(focus)-line[focus]).length()/b.pitch
	var delta: float = (_centre(neighbour).x-line[neighbour].x)/b.pitch
	_expect(moved<.10,"停步后回拉到过期位置")
	_expect(absf(delta)<.10 if whole else delta>1.,"相邻分队没有遵从各自的军令")
	print("whole=",whole," stop_error=",moved," neighbour_advance=",delta," offset=",(_centre(neighbour).x-_centre(focus).x)/b.pitch)
	b.close()

func _defend() -> void:
	var b := _new_battle()
	var c := b.command
	for plan in c.doctrine.plans: plan.weights=PackedFloat32Array([2.,0.,0.,0.])
	var stable := true
	while b.tick_count<360:
		b.advance()
		if b.tick_count%15!=1: continue
		for id in [0,12]:
			var s := c.sections[id]
			stable = stable and s.action==Brace and s.members[0].screening and s.orders_issued==1
			if b.time>4.: stable = stable and _centre(s).distance_to(s.movement_goal)<.1*b.pitch
	_expect(stable,"仍在守势的两军丢弃阵位或重复领令")
	for branch in c.doctrine.plans[0].branches:
		if branch.kind==Brace: branch.enabled=false
	c.rebuild(0)
	b.advance()
	_expect(c.sections[0].action!=Brace and c.sections[12].action==Brace,"解除守阵未生效或波及对方")
	b.close()

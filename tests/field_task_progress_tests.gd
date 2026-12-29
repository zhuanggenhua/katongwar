extends SceneTree
## 使用真实分队、军令和阵位计算，左右互换后重复同一组判定。
const Sector := preload("res://scripts/field_line/sector.gd")
const Field := Sector.Field
const Task := preload("res://scripts/field_line/formation_task.gd")
const Kind := Task.Kind
const Guard := preload("res://data/smm_reference/shield_guard.tres")
var checks: int = 0
var errors: int = 0

func _expect(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		errors += 1
		push_error(message)

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	for team: int in 2:
		_progress(team)
		_detour(team)
		for kind: int in [Kind.RELIEF, Kind.MASS]:
			_contacts(team, kind)
	print("field_task_progress ", "PASS" if errors == 0 else "FAIL", " checks=", checks)
	quit(0 if errors == 0 else 1)

func _foot(team: int, index: int) -> Field.Foot:
	var b := Field.Foot.new()
	b.team = team
	b.id = index
	b.company = team
	b.active = true
	b.dir = 1. if team == 0 else -1.
	b.man = Field.Man.new(Vector3.ZERO, Guard, Vector3.RIGHT * b.dir)
	return b

func _squad(team: int, kind: int) -> Sector:
	var s := Sector.new()
	s.team = team
	for index: int in 8:
		s.members.append(_foot(team, index))
	s.formation.update(s, 1., 0., Vector2.RIGHT * s.members[0].dir)
	s.revision = 1
	s.request = kind
	s.target = Vector2(16. * s.members[0].dir, 0.)
	s.movement_goal = s.target
	return s

func _progress(team: int) -> void:
	var s := _squad(team, Kind.RELIEF)
	var face := Vector2.RIGHT * s.members[0].dir
	for i: int in 17:
		s.centre = -face * i
		s.mission.observe(s, .25 * i, 1., [])
	_expect(s.mission.phase == Task.Phase.ABORT and not s.mission.reason.is_empty(), "持续反向移动仍算作接近目的地")
	s.revision += 1
	s.request = Kind.RELIEF
	_expect(not s.mission.previous_reason.is_empty(), "换令后无法追溯上次结束原因")
	for i: int in 17:
		s.centre = Vector2.DOWN * (i % 2)
		s.mission.observe(s, 5. + .25 * i, 1., [])
	_expect(s.mission.phase == Task.Phase.ABORT, "原地横向摆动掩盖了受阻")
	s.revision += 1
	s.request = Kind.RELIEF
	for i: int in 17:
		s.centre = face * i * .15
		s.mission.observe(s, 10. + .25 * i, 1., [])
	_expect(s.mission.owns(Kind.RELIEF, s.revision), "累计接近目标的短步误判为停滞")
	s.revision += 1
	s.request = Kind.RELIEF
	_expect(s.mission.previous_reason == "重新下达", "重发同类军令未记录原因")
	for i: int in 17:
		s.target -= face * .5
		s.mission.observe(s, 15. + .25 * i, 1., [])
	_expect(s.mission.phase == Task.Phase.ABORT, "防段向本队靠近，静止分队也获得了推进进度")

func _detour(team: int) -> void:
	var s := _squad(team, Kind.WHEEL)
	var mark := _squad(1 - team, Kind.RELIEF)
	s.flank_mark = 1
	s.flank_point = s.target
	s.movement_goal = Vector2.DOWN * 10.
	for i: int in 17:
		s.centre.y = .5 * i
		s.mission.observe(s, .25 * i, 1., [s, mark])
	_expect(s.mission.owns(Kind.WHEEL, 1), "绕行外侧时用最终目标距离判断受阻")
	s.flank_stage = Task.Leg.PASS
	s.movement_goal = s.centre + s.target
	for i: int in 17:
		s.centre.x = -.5 * i * s.members[0].dir
		s.mission.observe(s, 4.25 + .25 * i, 1., [s, mark])
	_expect(s.mission.phase == Task.Phase.ABORT, "越肩路段沿反方向走却保持原令")

func _contacts(team: int, kind: int) -> void:
	var s := _squad(team, kind)
	var face := Vector2.RIGHT * s.members[0].dir
	for i: int in 3:
		var b := s.members[i]
		b.foe = _foot(1 - team, 8 + i)
		b.foe.p = face
		b.contact = true
		s.engaged += 1
		s.mission.observe(s, i * .25, 1., [])
		_expect(s.mission.phase == Task.Phase.MOVE, "途经敌兵偷换了受命接防或突击的地点")
	# 先头两排距防段足够近，但队心仍在抵达半径之外。
	s.centre = s.target - face * 1.5
	for b: Field.Foot in s.members.slice(0, 3):
		b.p = s.target
		b.foe.p += s.target
		b.contact = b.id == 0
	s.engaged = 1
	s.mission.observe(s, 1., 1., [])
	_expect(s.mission.phase == Task.Phase.MOVE, "单兵近身格挡牵引了整队")
	for i: int in 3:
		s.members[i].contact = true
	s.engaged = 3
	s.mission.observe(s, 1.25, 1., [])
	_expect(s.mission.engaged(), "指定位置实际形成接战面未识别")
	s.mission.start(kind, s.revision)
	_expect(s.mission.engaged(), "同版本军令重复投递使接战进度归零")
	for i: int in 3:
		s.members[i].contact = false
	s.engaged = 0
	s.mission.observe(s, 2.75, 1., [])
	_expect(s.mission.phase == Task.Phase.MOVE, "接战面消失后未经复核就宣告完成")
	s.centre = s.target + face * (.9 if kind == Kind.RELIEF else 2.5)
	s.mission.observe(s, 3., 1., [])
	_expect(s.mission.phase == Task.Phase.DONE and not s.mission.reason.is_empty(), "无敌军时真正抵达任务落点未完成")
	s.revision += 1
	s.request = kind
	s.centre = s.target - face * 1.5
	s.engaged = 3
	for i: int in 3:
		s.members[i].contact = true
	for i: int in 7:
		s.mission.observe(s, 4. + i * .25, 1., [])
	_expect(s.mission.phase == Task.Phase.DONE and s.mission.reason == "形成接战面", "指定位置持续交锋未交接")

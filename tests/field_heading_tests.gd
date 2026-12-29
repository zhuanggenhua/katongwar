extends SceneTree
## 两军镜像。通过正式下令和邻域采样核对分队朝向、撤退半平面与侧后压力。
const Setup := preload("res://tests/field_battle_setup.gd")
const Battle := Setup.Battle
const Field := Battle.Contact
const Mode := Battle.Command.Mode
var pitch: float = 2.*Setup.GUARD.stats.march_radius/Battle.Man.PX
var errors: int = 0

func _initialize() -> void:
	_run.call_deferred()

func _expect(ok: bool, side: int, message: String) -> void:
	if ok: return
	errors += 1
	push_error("军%d %s" % [side,message])

func _battle(side: int, at: Vector2, ranks: int, enemy_ranks: int) -> Battle:
	var b: Battle = Battle.new()
	b._rng.seed = 7349
	b.combat.rng.seed = 7349
	b.pitch = pitch
	b.line_length = Battle.FILES*pitch*1.045
	b.field.begin(Battle.STEP,pitch,0.,0.,INF)
	b.command.setup(Setup.ORDERS,pitch)
	b._form(Setup.GUARD,side,side,5,ranks,0.,0.)
	b._form(Setup.AXE,1-side,1-side,5,enemy_ranks,at.x,at.y)
	b._orders()
	return b

func _place(foot: Field.Foot, at: Vector2) -> void:
	foot.p = at
	foot.man.pos = Vector3(at.x,0.,at.y)

func _rear(side: int, enemy_depth: float, scout: float, expected: int, main: int = 15) -> void:
	var face: Vector2 = Vector2.RIGHT*(1.-2.*side)
	var b: Battle = _battle(side,face*enemy_depth*pitch,3,1)
	if scout!=0.: _place(b.field.soldiers[6],face*scout*pitch)
	b.field._scan()
	b.command.step(b.field.soldiers,.25)
	var s: Battle.Command.Sector = b.command.sections[0]
	_expect(s.nerve.foes==5,side,"局部近敌信息丢失或重复计算")
	_expect(s.nerve.behind==expected,side,"敌排纵坐标 %.1f，侧后人数 %d，预期 %d" % [enemy_depth,s.nerve.behind,expected])
	_expect((s.nerve.reason=="侧后受压")==(expected>0),side,"侧后压力原因错误")
	_expect(s.nerve.main==main and is_equal_approx(s.nerve.cohesion,100.*main/15.),side,"主群人数或凝聚力错误")
	_expect(is_equal_approx(s.nerve.pressure,expected*2.5),side,"五人敌排的侧后扣分错误")
	print("rear team=",side," depth=",enemy_depth," scout=",scout," main=",s.nerve.main," foes=",s.nerve.foes," behind=",s.nerve.behind," pressure=",s.nerve.pressure)
	# 保留侦察兵与近敌，避免击杀唯一报告者后脱战恢复抵消伤亡扣分。
	b.army[8].wound(200.)
	b.field._scan()
	b.command.step(b.field.soldiers,.5)
	_expect(s.nerve.last==14 and s.nerve.foes==5 and is_equal_approx(s.nerve.shock,125./15.) and s.nerve.morale<100.,side,"漏计减员和战损冲击")
	b.close()

func _turn(side: int) -> void:
	var aim: Vector2 = Vector2.LEFT*(1.-2.*side)
	var b: Battle = _battle(side,aim*22.,3,3)
	b.advance()
	_expect(b.issue(0,Mode.CHARGE) and b.issue(1,Mode.HOLD),side,"镜像冲锋未能下令")
	for tick: int in 105: b.advance()
	var s: Battle.Command.Sector = b.command.sections[0]
	var centre: Vector2 = s.live_centre()
	var actual: Vector2 = centre.direction_to(b.command.sections[1].live_centre())
	var mean: Vector2 = Vector2.ZERO
	for foot: Field.Foot in s.members:
		mean += foot.axis
		_expect(not foot.screening and foot.weight==0.,side,"自由冲锋受到阵位回拉")
	_expect(mean.normalized().dot(aim)>.99 and s.formation.forward.dot(actual)>.99,side,"整队掉头后仍沿旧阵轴判断")
	_expect(is_zero_approx(s.formation.lateral.dot(s.formation.forward)),side,"转身后横轴与前轴不正交")
	var toward: bool = b.issue(0,Mode.WITHDRAW,-1,centre+actual*6.)
	_expect(not toward and s.mission.mode==Mode.CHARGE,side,"面向敌人的撤退点生效或覆盖原命令")
	var away: bool = b.issue(0,Mode.WITHDRAW,-1,centre-actual*6.)
	_expect(away and s.mission.facing.dot(actual)>.99,side,"背向敌人的撤退点遭拒或撤退朝向错误")
	print("charge team=",side," forward=",s.formation.forward," mean=",mean/s.members.size()," toward=",toward," away=",away)
	for tick: int in 15: b.advance()
	_expect(s.formation.slots.size()==s.members.size() and s.members[0].step.dot(actual)<0.,side,"新令生效后没有重整并转向")
	# 减速转身时仍有前冲惯性，继续验证实际到位和停步。
	for tick: int in 225: b.advance()
	_expect(s.mission.phase==s.mission.Phase.HOLD and s.live_centre().distance_to(centre-actual*6.)<pitch,side,"冲锋后未实际撤至指定点")
	b.close()

func _split(side: int) -> void:
	var b: Battle = _battle(side,Vector2.DOWN*20.,2,2)
	b.field._scan()
	b.command.step(b.field.soldiers,0.)
	_expect(b.issue(0,Mode.CHARGE) and b.issue(1,Mode.HOLD),side,"分散演练下令失败")
	b.command.step(b.field.soldiers,.25)
	var s: Battle.Command.Sector = b.command.sections[0]
	var prior: Vector2 = s.formation.forward
	_expect(prior.dot(Vector2.DOWN)>.95 and s.body._axis.dot(prior)>.99,side,"横向冲锋后主体和行进方向不一致")
	# 两排在对称的左右两端各找到最近敌人，没人应被强行拉向中间。
	var opponents: Battle.Command.Sector = b.command.sections[1]
	for i: int in opponents.members.size():
		var soldier: Field.Foot = s.members[i]
		var sign_x: float = signf(soldier.p.x-s.centre.x)
		_place(opponents.members[i],Vector2(s.centre.x+sign_x*6.*pitch,soldier.p.y))
	b.field._scan()
	b.command.step(b.field.soldiers,.5)
	var sum: Vector2 = Vector2.ZERO
	for foot: Field.Foot in s.members: sum += foot.axis
	_expect(sum.length()<.01 and s.members[0].axis.dot(s.members[1].axis)<-.99,side,"冲锋时单兵没有各自追击")
	_expect(s.formation.forward.is_equal_approx(prior) and s.body._axis.is_equal_approx(prior),side,"分散后失去最后有效朝向")
	b.close()

func _run() -> void:
	for side: int in 2:
		_rear(side,5.,6.2,0,14)
		_rear(side,-9.2,-8.,0,14)
		_rear(side,.3,1.2,0)
		_rear(side,1.3,0.,0)
		_rear(side,-4.1,0.,5)
		_turn(side)
		_split(side)
	print("field_heading errors=",errors)
	quit(int(errors>0))

extends SceneTree
## 无界面验证军团读数、受令分队隔离和自动接防的边界。
const Sector := preload("res://scripts/field_line/sector.gd")
const Director := preload("res://scripts/field_line/army_director.gd")
const Relief := preload("res://scripts/field_line/relief.gd")
const Thrust := preload("res://scripts/field_line/thrust.gd")
const Reserve := preload("res://scripts/field_line/reserve.gd")
const Regroup := preload("res://scripts/field_line/reconstitution.gd")
const Phase := Sector.Resolve.Phase
const Field := Sector.Field
const Profile := preload("res://data/smm_reference/shield_guard.tres")
const Book := preload("res://data/field_orders.tres")
var errors: int = 0
var checks: int = 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	for side: int in 2:
		_strength(side)
		_guarded_orders(side)
		_routing(side)
		_independent(side)
	print("field_orders_cleanup ", "PASS" if errors==0 else "FAIL"," checks=",checks)
	quit(0 if errors==0 else 1)

func _expect(ok: bool, message: String) -> void:
	checks += 1
	if ok: return
	errors += 1
	push_error(message)

func _squad(side: int, number: int, count: int, point: Vector2) -> Sector:
	var s: Sector = Sector.new()
	s.team = side
	s.strength = count
	s.centre = point
	s.distance = 6.
	s.mobile = true
	for i: int in count:
		var b: Field.Foot = Field.Foot.new()
		b.id = 100*number+i
		b.company = number
		b.team = side
		b.dir = 1.-2.*side
		b.active = true
		b.p = point+Vector2(0.,i)
		b.man = Field.Man.new(Vector3(b.p.x,0.,b.p.y),Profile,Vector3.RIGHT*b.dir)
		s.members.append(b)
	return s

# 暂撤、集结、溃逃都在场。彻底溃败后不再是可恢复兵力，离场才计入减员。
func _strength(side: int) -> void:
	var d: Director = Director.new(side,1.)
	var us: Sector = _squad(side,0,20,Vector2.ZERO)
	var them: Sector = _squad(1-side,1,20,Vector2.RIGHT)
	var line: Sector = _squad(1-side,2,1,Vector2.LEFT)
	var units: Array[Sector] = [us,them,line]
	var now: float = 0.
	d.think(Book.plans[side],now,us.members,them.members+line.members,units,Vector2.INF,false,8)
	for phase: int in [Phase.FALL,Phase.FORM,Phase.ROUT]:
		them.nerve.phase = phase
		now += .5
		d.think(Book.plans[side],now,us.members,line.members,units,Vector2.INF,false,8)
		_expect(d.front.enemy_count==1 and d.front.enemy_present==21 and d.front.enemy_capable==21,"在列、在场、可集结读数混用")
		_expect(not d.scattered and is_zero_approx(d.front.enemy_loss),"临时退下触发全军溃散或折损")
	them.nerve.phase = Phase.LOST
	d.think(Book.plans[side],now+.5,us.members,line.members,units,Vector2.INF,false,8)
	_expect(d.scattered and d.front.enemy_capable==1 and d.front.enemy_present==21,"彻底溃败仍占可恢复兵力")
	them.members.clear()
	d.think(Book.plans[side],now+1.,us.members,line.members,units,Vector2.INF,false,8)
	_expect(is_equal_approx(d.front.enemy_loss,20./21.),"离场后没有更新损失")

func _guarded_orders(side: int) -> void:
	var dir: float = 1.-2.*side
	var lead: Sector = _squad(side,0,12,Vector2.RIGHT*dir*4.)
	var other: Sector = _squad(side,1,10,Vector2.ZERO)
	var foe: Sector = _squad(1-side,2,10,Vector2.RIGHT*dir*4.)
	var units: Array[Sector] = [lead,other,foe]
	var attack: Thrust = Thrust.new()
	attack.company = lead
	lead.thrust = Vector2.ZERO
	other.request = Director.Kind.RELIEF
	_expect(attack.propose(units,units,1.)==null,"接应不能提名已领令分队")
	_expect(not attack.support and other.mission.owns(Director.Kind.RELIEF,other.revision),"接应抢占驰援命令")
	other.request = -1
	var helper := attack.propose(units,units,1.)
	if helper: attack.commit(helper)
	_expect(attack.support==other,"空闲第二梯队无法正常接应")
	attack.cancel(other)
	_expect(attack.company==lead and not attack.support and not other.thrust.is_finite(),"取消接应时连带取消主攻")
	other.mission.issue(Sector.Order.Mode.HOLD,2,0.,other.centre,Vector2.RIGHT*dir,-1)
	_expect(attack.propose(units,units,1.)==null,"接应不能提名玩家分队")
	_expect(not attack.support,"接应借用受命分队")
	attack.cancel(lead)
	_expect(not attack.company and not lead.thrust.is_finite(),"主攻解令后仍有突击目标")
	var event: Reserve.Breach = Reserve.Breach.new()
	event.begin(2,foe,Vector2.ZERO,1.)
	event.open_lane = true
	var response: Reserve = Reserve.new()
	response.setup(Book,1.)
	other.standby = true
	var pool: Array[Sector] = [other]
	_expect(not response._choose(event,Reserve.Role.STOP,foe.centre,pool,15),"封口借用受命分队")
	other.mission.finish("交回军团")
	other.breach_order = "突破纵队"
	_expect(not response._choose(event,Reserve.Role.STOP,foe.centre,pool,15),"突破队同拍又被借用去封堵")
	other.breach_order = ""
	_expect(response._choose(event,Reserve.Role.STOP,foe.centre,pool,15)==other,"任务释放后未归还预备队")
	other.mission.issue(Sector.Order.Mode.HOLD,3,1.,other.centre,Vector2.RIGHT*dir,-1)
	event.close()
	other.standby = false
	other.fought = true
	other.strength = 20
	var book: Reserve.Doctrine = Book.duplicate_deep(Resource.DEEP_DUPLICATE_ALL) as Reserve.Doctrine
	_expect(not book.plans[side].consolidate,"常规会战默认开启合编")
	book.plans[side].consolidate = true
	_expect(not Regroup.new()._eligible(other,[],book),"开启合编后吞掉受命分队")
	Relief._seek(units,0,other.centre,true,1.,1.,{},0)
	_expect(other.nerve.covering<0 and other.controlled(),"救援借用受命分队")

func _routing(side: int) -> void:
	var s: Sector = _squad(side,0,1,Vector2.ZERO)
	var enemy: Sector = _squad(1-side,1,1,Vector2.UP)
	var units: Array[Sector] = [s,enemy]
	var b: Field.Foot = s.members[0]
	b.foe = enemy.members[0]
	b.near.append(b.foe)
	s.formation.ready = true
	s.formation.forward = Vector2.DOWN
	s.nerve.sense(s,1.,{},.25)
	_expect(s.nerve.behind==1,"转向后仍然使用开局方向判断后方")
	s.formation.forward = Vector2.UP
	s.nerve.sense(s,1.,{},.25)
	_expect(s.nerve.behind==0,"前方敌人被误计成背袭")
	for phase: int in [Phase.ROUT,Phase.LOST,Phase.LINE]:
		enemy.nerve.phase = phase
		_expect(Relief._contact(s,1.,units).is_finite()==(phase==Phase.LINE),"掩护读取已清空的个人职责")

func _independent(side: int) -> void:
	var d: Director = Director.new(side,1.)
	var s: Sector = _squad(side,0,10,Vector2.ZERO)
	s.fought = true
	var units: Array[Sector] = [s]
	d.front.read(s.members,[],1.-2.*side,1.,units,side)
	d.front.contact[1] = 4
	d.front.joined = 4
	d.front.line[2] = (1.-2.*side)*8.
	Director.Line.screen(side,units,d.front,false)
	_expect(s.discipline.is_empty(),"无威胁却跨段填空")

extends SceneTree
## 人工几何只用于隔离判定。会战验收从正常 360 对 360 的布阵另跑。
const Battle := preload("res://scripts/field_line/encounter.gd")
const Field := Battle.Contact
const Melee := Battle.Fight
const GUARD := preload("res://data/smm_reference/shield_guard.tres")
const AXE := preload("res://data/smm_reference/raiders.tres")
const STEP := Battle.STEP
var checks := 0
var failures := 0
var pitch := GUARD.stats.march_radius*2./Battle.Man.PX

func _initialize() -> void:
	_run.call_deferred()

func _expect(ok: bool, why: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(why)

func _add(f: Field, profile: Full3dUnitProfile, team: int, at: Vector2) -> Field.Foot:
	var face := Vector3.RIGHT if team==0 else Vector3.LEFT
	var m := Battle.Man.new(Vector3(at.x,0.,at.y),profile,face)
	f.deploy(m,team,team,Field.SPEED)
	var b := f.soldiers[-1]
	b.active = true
	f.bodies.append(b)
	for other in f.soldiers:
		if other==b: continue
		other.near.append(b)
		b.near.append(other)
		if b.team==other.team: continue
		b.opposition.append(other.id)
		other.opposition.append(b.id)
	return b

func _due(a: Field.Foot, b: Field.Foot) -> void:
	a.strike_axis = a.p.direction_to(b.p)
	a.man.strike(b.id,b.man.pos,1.)
	a.man.swing = a.man.SWING_TIME*a.man.profile.attack_contact_fraction

func _guard(side: int) -> void:
	var f := Field.new()
	var b := _add(f,GUARD,side,Vector2.ZERO)
	var forward := b.guard_axis
	var axis := forward.rotated(.8)
	var shield := b.man.armor
	_expect(Melee.Shield.intercept(b,-forward,20.,1,STEP)==0. and b.man.armor==shield,"背击消耗护盾")
	_expect(Melee.Shield.intercept(b,forward.orthogonal(),20.,1,STEP)==0.,"纯侧击被盾吸收")
	_expect(Melee.Shield.intercept(b,forward,20.,1,STEP)==20.,"正面没有格挡")
	var wear := shield-b.man.armor
	_expect(Melee.Shield.intercept(b,axis,20.,2,STEP)==0.,"一瞬间同时挡两人")
	shield = b.man.armor
	_expect(Melee.Shield.intercept(b,axis,20.,30,STEP)==20. and shield-b.man.armor>wear,"偏转未增加盾耗")
	b.man.swing = .22
	_expect(Melee.Shield.intercept(b,axis,20.,50,STEP)==0.,"出手时盾仍全开")
	b.man.swing = -1.
	b.duty = Field.Duty.FLEE
	_expect(Melee.Shield.intercept(b,forward,20.,60,STEP)==0.,"溃逃时仍举盾")
	b.duty = -1
	b.facing = -forward
	Melee.Shield.face(b,STEP)
	_expect(b.guard_axis.dot(forward)>.9,"一帧转身挡背击")
	b.man.armor = 2.
	var a := _add(f,AXE,1-side,forward*2.)
	_due(a,b)
	Melee.new().resolve(f,80,pitch,STEP)
	_expect(is_zero_approx(b.man.armor) and b.man.hp>85. and b.man.hp<89.,"破盾伤害未正确转入生命")
	f.dispose()

func _space() -> void:
	var f := Field.new()
	var a := _add(f,GUARD,0,Vector2.ZERO)
	var b := _add(f,AXE,1,Vector2(2.32,0.))
	var space := Melee.Space.new()
	_expect(space.select(a,f.soldiers,pitch)<0 and space.select(b,f.soldiers,pitch)==a.id,"长兵器未获得真实先手")
	a.p = Vector2(.3,0.)
	_expect(space.select(a,f.soldiers,pitch)==b.id,"短兵贴近后无法出手")
	space.claim(b.id,Vector2.LEFT)
	_expect(space.select(a,f.soldiers,pitch)<0,"同肩重复挥击")
	var third := _add(f,GUARD,0,b.p+Vector2(-.85,1.6))
	_expect(space.select(third,f.soldiers,pitch)==b.id,"错开肩位仍无法协攻")
	a.p = Vector2(-1.,0.)
	var middle := _add(f,GUARD,0,Vector2(.6,0.))
	_expect(not Melee.Space.clear_lane(a,b,pitch),"挥击穿过中间友军")
	middle.p.y = 2.
	_expect(Melee.Space.clear_lane(a,b,pitch),"畅通路径被挡")
	f.dispose()

func _exchange(reverse: bool) -> void:
	var f := Field.new()
	var a := _add(f,AXE,0,Vector2.ZERO)
	var b := _add(f,AXE,1,Vector2(2.,0.))
	if reverse: f.bodies.reverse()
	a.man.hp = 1.
	b.man.hp = 1.
	_due(a,b)
	_due(b,a)
	var fight := Melee.new()
	fight.resolve(f,10,pitch,STEP)
	_expect(a.man.hp==0. and b.man.hp==0. and fight.melee_hits==[1,1],"同拍出手被遍历顺序抹掉")
	f.dispose()

func _surround(reverse: bool) -> void:
	var f := Field.new()
	var b := _add(f,GUARD,0,Vector2.ZERO)
	var a := _add(f,AXE,1,Vector2(2.,0.))
	var c := _add(f,AXE,1,Vector2(0.,2.))
	if reverse: f.bodies.reverse()
	_due(c,b)
	_due(a,b)
	var fight := Melee.new()
	fight.resolve(f,1,pitch,STEP)
	_expect(fight.blocks[0]==1 and b.man.hp==85. and fight.assists[1]==1 and b.block_axis==Vector2.RIGHT,"多向夹击应挡正面、侧面受伤")
	fight.resolve(f,2,pitch,STEP)
	_expect(fight.melee_hits[1]==2,"同一攻击重复结算")
	f.dispose()

func _wall(team: int) -> void:
	var f := Field.new()
	var b := _add(f,GUARD,team,Vector2.ZERO)
	var other := _add(f,GUARD,team,Vector2.DOWN*pitch)
	var a := _add(f,AXE,1-team,Vector2(b.dir,1.)*pitch)
	b.man.armor = 0.
	b.stance = Field.Stance.WALL
	other.stance = Field.Stance.WALL
	var shield := other.man.armor
	var check := Melee.Shield
	_expect(check.neighbour(b,a,pitch,1,{})==other,"未识别掠过邻盾的斜击")
	_expect(check.neighbour(b,a,pitch,1,{other:[a]})==null,"挪用了同拍需要自保的邻盾")
	other.man.swing = .15
	_expect(check.neighbour(b,a,pitch,1,{})==null,"正在挥击的邻兵替人挡刀")
	other.man.swing = -1.
	other.duty = Field.Duty.FALL
	_expect(check.neighbour(b,a,pitch,1,{})==null,"撤退者仍被调去协防")
	other.duty = -1
	a.p.x *= -1.
	_expect(check.neighbour(b,a,pitch,1,{})==null,"协防覆盖背袭")
	a.p = Vector2(b.dir*1.08,0.)*pitch
	_expect(check.neighbour(b,a,pitch,1,{})==null,"远离盾缘的直击被邻盾拦截")
	a.p = Vector2(b.dir,1.)*pitch
	_due(a,b)
	var fight := Melee.new()
	fight.resolve(f,1,pitch,STEP)
	_expect(fight.cover[team]==1 and b.man.hp==GUARD.stats.health and other.man.armor<shield and b.man.armor==0.,"协防耐久扣错人")
	_expect(check.neighbour(b,a,pitch,2,{})==null,"邻盾没有恢复间隔")
	f.dispose()

func _turn(team: int) -> void:
	var f := Field.new()
	var b := _add(f,AXE,team,Vector2.ZERO)
	var pin := _add(f,AXE,team,Vector2.RIGHT*b.dir*pitch)
	var enemy := _add(f,GUARD,1-team,pin.p*2.)
	var ranks := preload("res://scripts/field_line/close_ranks.gd").new()
	b.committed = true
	b.stance = Field.Stance.ASSAULT
	pin.contact = true
	enemy.contact = true
	enemy.foe = b
	_expect(not ranks._lane(b,enemy,1.,pitch,{}),"无人正面牵制仍绕侧")
	enemy.foe = pin
	var blocked := _add(f,GUARD,1-team,enemy.p+Vector2.DOWN*pitch)
	_expect(not ranks._lane(b,enemy,1.,pitch,{}),"绕侧穿过敌人")
	blocked.p.y = -pitch
	var used := {}
	_expect(ranks._lane(b,enemy,1.,pitch,used) and not b.turned and b.hook_point.y>pitch,"没有先离开本阵")
	_expect(not ranks._lane(b,enemy,1.,pitch,used),"重复占用同一个绕侧位置")
	blocked.p.y = pitch*2.
	_expect(not ranks._lane(b,enemy,1.,pitch,{}),"敌军补位后仍强行走原通道")
	blocked.p.y = -pitch
	b.p = enemy.p+Vector2.DOWN*1.17*pitch
	_expect(ranks._lane(b,enemy,1.,pitch,{}) and b.turned and ranks.outflanked[team]==1,"到达侧面未转向")
	blocked.p.y = pitch*2.
	_expect(ranks._lane(b,enemy,1.,pitch,{}) and ranks.outflanked[team]==1,"已绕至侧面却掉头或重复计数")
	f.dispose()

func _run() -> void:
	for i in 2:
		_guard(i)
		_wall(i)
		_turn(i)
		_exchange(i==1)
		_surround(i==1)
	_space()
	print("field_melee checks=",checks," failures=",failures)
	quit(int(failures>0))

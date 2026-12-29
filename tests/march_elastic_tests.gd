extends SceneTree
## 同一片自由接战区。行军列号、隘口中线和脱离队形的远兵均不能决定胜负。
const Field := preload("res://scripts/siege/contact_field.gd")
const Solver := preload("res://scripts/siege/footprint_solver.gd")
const Man := preload("res://scripts/siege/fighter.gd")
const Front := preload("res://scripts/siege/front_line.gd")
const Raider := preload("res://data/smm_reference/raiders.tres")
const Shield := preload("res://data/smm_reference/shield_guard.tres")
const PITCH := 31.5/21.5
const DT := 1./60.
var errors: Array[String] = []
var field := Field.new()
var solver := Solver.new()
var line := Front.new(3,PITCH,PITCH*.5,1.,3.15)

func _check(ok: bool,msg: String) -> void:
	if not ok and not errors.has(msg): errors.append(msg)

func _man(x: float,z: float,guard := false) -> Man:
	var m := Man.new(Vector3(x,0.,z),Shield if guard else Raider)
	m.distance = 0.
	return m

func _step(attack: Array[Man],defense: Array[Man]) -> void:
	field.begin(DT,PITCH,3.15,0.,4.95)
	line.read(attack,defense,DT)
	for m in defense+attack:
		if m.hp<=0.: continue
		m.advance_time(DT)
		field.add(m,Vector2(m.pos.x,m.pos.z),m in defense,line,true)
	field.plan()
	solver.solve(field,false)
	for b in field.bodies:
		var m := b.man
		m.footwork(Vector3(b.goal.x,0.,b.goal.y),Vector3.RIGHT*b.dir,DT)
		m.finish_motion(DT)
		_check(m.velocity.length()<=5.31 and absf(m.pos.z)<=4.95-PITCH*.5+.0001,"越墙或瞬移")
		for other in field.bodies:
			if b!=other: _check(b.goal.distance_to(other.goal)>=PITCH-.002,"接敌脚点相穿")

# 两边同样的排头，只有一边得到紧贴的预备兵。交换列号不应改变脚点。
func _push(side: float,reverse: bool) -> Vector2:
	var guards: Array[Man] = [_man(0.,-2.*side,true),_man(0.,2.*side,true)]
	var troops: Array[Man] = [_man(1.86,-2.*side),_man(1.86,2.*side),
			_man(3.42,-2.*side),_man(4.99,-2.*side),_man(6.54,-2.*side)]
	for j in troops.size(): troops[j].lane = (j+int(reverse))%3
	for j in guards.size(): guards[j].lane = 2-j if reverse else j
	for i in 43:
		_step(troops,guards)
		if i==0:
			_check(field.bodies[2].force>field.bodies[3].force+.5,"援兵未通过接触链传力")
			_check(field.bodies[3].load==0.,"横向相隔过远仍在传力")
	var result := Vector2(guards[0].pos.x,guards[1].pos.x)
	_check(result.x<-.08 and result.y>.08,"同一阵线未同时出现回退和反推")
	field.clear()
	return result

func _fill(side: float) -> void:
	var guard := _man(.5,1.7*side,true)
	var troops: Array[Man] = [_man(3.,-2.*side)]
	var guards: Array[Man] = [guard]
	var cross := false
	for i in 110:
		_step(troops,guards)
		if guard.pos.z*side<0. or troops[0].pos.z*side>0.: cross = true
	_check(cross and guard.pos.distance_to(troops[0].pos)<troops[0].melee_reach(),"中线阻断可达侧位")
	field.clear()

func _close_again(side: float) -> void:
	var troops: Array[Man] = [_man(1.9,0.),_man(.88,-side*PITCH),_man(1.67,side*1.93)]
	var guards: Array[Man] = [_man(0.,0.,true)]
	_step(troops,guards)
	_check(line.order(troops[2]).passing and line.order(troops[1]).flank==guards[0],"侧位和通行冲突")
	guards.append(_man(-.24,side*1.93,true))
	_step(troops,guards)
	_check(not line.order(troops[2]).passing and line.order(troops[2]).guard==guards[1],"敌军重新封口仍继承通行")
	field.clear()

func _initialize() -> void:
	for side: float in [-1.,1.]:
		var a := _push(side,false)
		var b := _push(side,true)
		print("side ",side," pressure ",a," relabel ",b)
		_check(a.is_equal_approx(b),"换行军列号改变接战结果")
		_fill(side)
		_close_again(side)
	for message in errors: push_error(message)
	if errors.is_empty(): print("march_elastic PASS")
	quit(0 if errors.is_empty() else 1)

extends SceneTree
## 用可控邻域检验收步、局部让位和预备队待命。整场调兵另由 march_tactics_tests 覆盖。
const Man := preload("res://scripts/siege/fighter.gd")
const Support := preload("res://scripts/siege/rear_support.gd")
const Reserve := preload("res://scripts/siege/guard_reserve.gd")
const Raider := preload("res://data/smm_reference/raiders.tres")
const Combat := preload("res://scripts/siege/combat.gd")
const Gate := preload("res://scripts/siege/gate_flow.gd")
const Response := preload("res://scripts/siege/rank_response.gd")
const Shield := preload("res://data/smm_reference/shield_guard.tres")
const DT := 1./60.
var errors: Array[String] = []

func _check(ok: bool,label: String) -> void:
	if not ok: errors.append(label)

func _man(x: float,z: float) -> Man:
	return Man.new(Vector3(x,0.,z),Raider)

func _pocket(direction: float,free: bool) -> void:
	var back := _man(-10.*direction,3.)
	var ahead := _man(-8.1*direction,3.)
	var units: Array[Man] = [back,ahead,_man(-8.1*direction,1.5),_man(-6.4*direction,1.5),_man(-6.4*direction,3.)]
	var group := Support.new(1.5,direction,free)
	for j in 25: group.observe(units,true,DT)
	_check(group.contains(back) and not group.contains(units.back()),"前后排划分错误")
	var track := group.lateral(back,back.pos.z,0.)
	_check(track>back.pos.z if free else track==back.pos.z,"没有向空肩靠拢或擅自离开坡道")
	_check(group.follow(back,ahead,.22,4.,DT,false)==0.,"前面多人受阻仍往前挤")
	_check(group.follow(back,ahead,1.,4.,DT,false)>0.,"真实空位出现后未跟进")
	group.observe(units,false,DT)
	_check(not group.contains(back) and group.lateral(back,3.,0.)==3.,"脱战后仍受旧邻域约束")

func _corner() -> void:
	var group := Support.new(1.5,-1.,true)
	var blocked: Array[Man] = [_man(5.97,2.14)]
	var out := _man(5.154,4.968)
	var units: Array[Man] = [blocked[0],_man(5.509,.733),_man(5.352,3.483),out,_man(6.593,5.313)]
	var p := Vector2(out.pos.x,out.pos.z)
	group.clear_corner(blocked,units,4.5,4.217,DT)
	var q := group.yield_step(out,p,p,DT)
	_check(q.x>p.x and q.y>p.y and p.distance_to(q)<DT*1.46,"门角待命兵未小步让出外肩")
	out.swing = 0.
	_check(group.yield_step(out,p,p,DT)==p,"正在出招的人被强行挪开")
	out.swing = -1.
	blocked.clear()
	for j in 30: group.clear_corner(blocked,units,4.5,4.217,DT)
	_check(group.yield_step(out,p,p,DT)==p,"过期让位仍然生效")

func _stage(side: float) -> void:
	var team := Reserve.new()
	var units: Array[Man] = [_man(0.,0.),_man(0.,0.),_man(0.,0.)]
	team.deploy(units,side,true)
	var guard := units[0]
	team.stage(side,true)
	for j in 150:
		var start := guard.pos
		team.advance(DT,null,null)
		_check(start.distance_to(guard.pos)<=Reserve.STREET_SPEED*DT+.00001,"预备队瞬移")
	_check((guard.pos.z-guard.origin.z)*side>1. and guard.distance<0. and team.sent_at<0. and not team.arrived,"预备队未前移或提前入列")
	team.stage(side,false)
	for j in 150: team.advance(DT,null,null)
	_check(guard.pos.is_equal_approx(guard.origin),"威胁消退后未归位")

# 给一列前盾一个收回防线的行程。要求留出的排距先压缩，后排只跟身前一人的实际退步。
func _pressure(side: float) -> void:
	const PITCH := 1.5
	var gate := Gate.new(side,PITCH)
	var attackers: Array[Man] = []
	var guards: Array[Man] = []
	for lane in 2:
		for row in 3:
			var x := (-.65 if lane==0 else -1.8)-row*PITCH*(1.+Response.BRACE_ROOM)
			if row==2: x -= PITCH*(Response.REAR_ROOM-Response.BRACE_ROOM)
			var m := Man.new(Vector3(x,0.,(lane+.5)*PITCH*side),Shield,Vector3.RIGHT)
			m.lane = lane
			guards.append(m)
	var moved := [-1,-1,-1]
	var closest := INF
	for tick in 90:
		for m in guards: m.advance_time(DT)
		gate.step(DT,attackers,guards,false,false,20.)
		for m in guards: m.finish_motion(DT)
		for j in 3:
			if moved[j]<0 and guards[j].pos.x<guards[j].origin.x-.02: moved[j] = tick
			if j>0: closest = minf(closest,guards[j].pos.distance_to(guards[j-1].pos))
	_check(moved[0]>=0 and moved[1]>moved[0]+3 and moved[2]>moved[1]+3,"压缩未逐排传递 "+str(moved))
	_check(closest>=PITCH-.001,"队形退让时重叠")
	for j in range(3,6):
		_check(guards[j].pos.x>=guards[j].origin.x-.02,"相邻无压力盾列被整体拉退 "+str(guards[j].pos-guards[j].origin))

# 原行军列与实际入门列不同。穿过原来的转向分界，追踪点和横向速度都要连续。
func _turn(side: float) -> void:
	const PITCH := 31.5/21.5
	var gate := Gate.new(side,PITCH)
	var attacker := _man(6.325,side*3.181)
	attacker.lane = 1
	attacker.velocity = Vector3(-.8,0.,-1.75*side)
	var guard := _man(3.1,side*2.5*PITCH)
	guard.lane = 2
	gate.front.lines[2].guard = guard
	gate._guards = 1
	var point := Vector2(Gate.THROAT+1.8,3.181)
	var before := gate._target(attacker,point+Vector2(.001,0.))
	var after := gate._target(attacker,point-Vector2(.001,0.))
	_check(absf(before.y-after.y)<.01,"越过门角后横向目标跳变")
	var friends: Array[Man] = [attacker,_man(4.6,side*3.181)]
	var next := gate._contact_step(attacker,point,after,friends,3.,DT)
	_check(next.y<point.y,"内收中的后排无制动反向")

# 斜前方已迫近的敌兵应得到盾兵援护。离开射程后不能隔空命中或临时换目标。
func _flank(side: float) -> void:
	var fight := Combat.new()
	var guard := Man.new(Vector3(2.,0.,-.75*side),Shield,Vector3.RIGHT)
	var front := _man(3.9,-.75*side)
	var flank := _man(2.3,.75*side)
	front.hp = 7.
	flank.hp = 56.
	fight.gate_attack.assign([front,flank])
	guard.focus = 0
	fight._engage(guard,fight.gate_attack,1,true)
	_check(guard.focus==1 and guard.swing>=0.,"盾兵忽略已经压到身旁的对手")
	flank.pos.z = side*4.
	for tick in 30:
		guard.advance_time(DT)
		fight._engage(guard,fight.gate_attack,1,true)
	_check(guard.focus==1 and flank.hp==56. and front.hp==7.,"挥击临时改目标或隔空命中")

# 门洞外列有残敌，中列已有同伴接战时，内列应穿过空位。独自接敌时仍然向敌人靠拢。
func _open_file(side: float) -> void:
	const PITCH := 1.5
	var gate := Gate.new(side,PITCH)
	var attacker := _man(2.,side*.75)
	var enemy := _man(-.7,side*3.12)
	var middle := _man(1.1,side*2.25)
	gate._add(enemy,Vector2(enemy.pos.x,absf(enemy.pos.z)))
	gate._guards = 1
	enemy.lane = 2
	attacker.distance = 0.
	middle.distance = 0.
	gate.front.read([attacker,middle],[enemy],DT)
	var p := Vector2(2.,.75)
	var through := gate._target(attacker,p)
	_check(through.x<Gate.EXIT and through.y==p.y,"横穿正在交战的友军")
	gate.front.read([attacker],[enemy],DT)
	_check(gate._target(attacker,p).y>p.y,"独自突进时放弃侧翼残敌")

func _initialize() -> void:
	for side in [-1.,1.]:
		_pocket(side,true)
		_pocket(side,false)
		_stage(side)
		_pressure(side)
		_turn(side)
		_flank(side)
		_open_file(side)
	_corner()
	for message in errors: printerr(message)
	print("rear support errors=",errors.size())
	quit(0 if errors.is_empty() else 1)

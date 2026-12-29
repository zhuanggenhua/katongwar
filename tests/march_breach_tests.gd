extends SceneTree
## 直接在东门场景用部署键下令，核对命中、网格、行军、胜负与复原。
const Level := preload("res://scenes/east_march.tscn")
const March := preload("res://scripts/east_march.gd")
const Bank := preload("res://scripts/siege/fracture.gd")
const Wall := preload("res://scripts/march_masonry.gd")
var host: March
var errors: Array[String] = []

func _initialize() -> void:
	call_deferred("_run")

func _check(value: bool, message: String) -> void:
	if not value and message not in errors: errors.append(message)

func _key(code: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	root.push_input(event,true)
	event.pressed = false
	root.push_input(event,true)

func _intact(z: float) -> bool:
	var faces: PackedVector3Array = host.wall.get_node("Ramparts").mesh.get_faces()
	var a := Vector3(.31,10.,z)
	var b := Vector3(.31,3.,z)
	for i in range(0,faces.size(),3):
		if Geometry3D.segment_intersects_triangle(a,b,faces[i],faces[i+1],faces[i+2])!=null:
			return true
	return false

func _attack(both: bool) -> void:
	_key(KEY_F4)
	var sim := host.siege.battle
	_key(KEY_4)
	_key(KEY_Q)
	_check(sim.blasting(3) and not sim.blasting(0),"Q 未独立选择南翼")
	if both:
		_key(KEY_1)
		_key(KEY_Q)
	for i in [0,3,1,2]:
		_check(sim.order(i,[-1,0,0,1][i],i==0 and not both),"指令拒绝")
	_key(KEY_SPACE)
	_check(not sim.set_bombardment(3,false),"开战后可更换器械")
	var first_fall := -1.
	var corner_gap := INF
	var sampled := false
	for j in 7800:
		if j%2==0 and not both and sim.columns[0].staging_only and sim.time>=15.3:
			_check(sim.columns[0].admitted==0 and sim.columns[0].open,"登梯前未等令")
			sim.order(0,-1)
		host.siege._physics_process(1./60.)
		for k in ([0,1] if both else [1]):
			var lane = sim.gear.lanes[k]
			var team = lane.column
			_check(not sim.gear.ladders[k].visible and sim.gear.bridge[k]==0.,"梯车与破墙同占入口")
			_check(team.admitted==0 or lane.passable,"坍塌结束前已进人")
			_check((lane.hits==4)==(lane.falling>=0.),"未等落石命中即坍塌")
			if lane.falling>=0. and first_fall<0.:
				first_fall = sim.time
				var elapsed: float = lane.falling
				_key(KEY_SPACE)
				for t in 12: host.siege._physics_process(1./60.)
				_check(lane.falling==elapsed and sim.time==first_fall,"暂停未冻结坍塌")
				_key(KEY_SPACE)
			if lane.hits>0 and not lane.passable:
				for a in lane._sentries:
					for b in lane._sentries:
						if a!=b and a.hp>0. and b.hp>0.: corner_gap = minf(corner_gap,a.pos.distance_to(b.pos))
			if j%12==0:
				for man in team.members:
					if man.hp<=0.: continue
					if not lane.passable: _check(man.pos.x>=13.39,"提前穿墙")
					elif absf(man.pos.x)<Bank.FOOT and absf(man.pos.z-team.staging.z)<3.:
						_check(absf(man.pos.y-Bank.height_at(man.pos.x))<.002,"士兵悬空或陷入瓦砾")
						sampled = true
		if sim.winner>=0: break
	_check(corner_gap>=1.46 and is_finite(corner_gap),"撤离的守军在转角相互穿过")
	if not both: _check(sim.gate_bows==0,"混合路线未完成门楼夹击")
	_check(sampled and first_fall>0.,"未发生破墙通行")
	_check(not _intact(Wall.BAY_CENTER) and _intact(-Wall.BAY_CENTER)!=both,"残存墙体或误删相邻墙段")
	_check(sim.winner==0 and sim.tally==4,"攻方未完成突破")
	print("corner=",corner_gap," both=",both," collapse=",first_fall," opened=",sim.gear.lanes[1].flow.released,
			" finished=",sim.time," gate bows=",sim.gate_bows," hits=",sim.combat.melee_hits)
	for k in 2:
		var lane := sim.gear.lanes[k]
		if lane.chosen:
			_check(lane.flow.dispatched and lane.flow.deployed_at<lane.flow.released,"预备队未在缺口形成前出发")
			_check(lane.passable and lane.hits==4 and sim.flanks[k].assigned>0,"未从城内绕向门楼")
		print("flank ",k," assigned ",sim.flanks[k].assigned," left ",sim.flanks[k].remaining)
	for c in sim.columns:
		print(c.title," first=",c.first_entry," passed=",c.taken,"/",c.alive," captured=",c.captured)
		_check(c.taken==c.alive and c.captured and c.first_entry>0.,"存在未清除守军或掉队")
	_key(KEY_ESCAPE)
	_check(_intact(Wall.BAY_CENTER) and _intact(-Wall.BAY_CENTER),"退出后未恢复城墙")

func _run() -> void:
	root.size = Vector2i(1600,1000)
	host = Level.instantiate()
	root.add_child(host)
	current_scene = host
	host.set_process(false)
	_key(KEY_F4)
	var sim := host.siege.battle
	sim.set_bombardment(3,true)
	sim.order(1,0)
	sim.toggle()
	for j in 840: host.siege._physics_process(1./60.)
	_check(sim.gear.lanes[1].hits==0 and sim.columns[3].stage==0.,"未接令即出发或轰击")
	_key(KEY_ESCAPE)
	_attack(false)
	_attack(true)
	for error in errors: push_error(error)
	if errors.is_empty(): print("march_breach PASS")
	quit(0 if errors.is_empty() else 1)

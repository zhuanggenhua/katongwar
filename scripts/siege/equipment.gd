extends RefCounted
## 按实际车轴位置推进。动画只消费行程、放桥进度和冲击相位。
const Breach := preload("res://scripts/siege/breach.gd")
var lanes: Array[Breach] = []
const Ram := preload("res://scripts/march_ram.gd")
const Wall := preload("res://scripts/march_masonry.gd")
const Ladder := preload("res://scripts/march_ladder.gd")
const Trebuchet := preload("res://scripts/march_trebuchet.gd")
const Plan := preload("res://scripts/march_approach.gd")
const Fight := preload("res://scripts/siege/combat.gd")
const Man := preload("res://scripts/siege/fighter.gd")
const Column := preload("res://scripts/siege/column.gd")
const STOP := Wall.IMPACT_X+Ram.STRIKE_REACH
const RETURN_X := 23.
const BREAKS := [0.,.33,.65,1.]
const IMPACT_TIME := .80

var door: Wall
var ram: Ram
var ladders: Array[Ladder] = []
var batteries: Array[Trebuchet] = []
var crew: Array[Man] = []
var ram_x := Plan.RAM.x
var ladder_x := [Plan.LADDER_X,Plan.LADDER_X]
var bridge := [0.,0.]
var hits := 0
var damage := 0.
var stroke := 0.
var recoil := 0.
var gate_open := false
var cycles: Array[float] = []
var release := PackedVector3Array()
var _locks := PackedVector3Array()
var _sites: Array[int] = []
var _watched: Man
var _last_seen := Vector3.ZERO
var _saved_gate: Vector3

func attach(wall: Wall,train: Node3D,profile: Full3dUnitProfile) -> void:
	door = wall
	_saved_gate = Vector3(float(wall.open),float(wall.crossing),wall._hinge)
	wall.open = false
	wall.crossing = false
	wall._process(2.)
	wall.set_process(false)
	ram = train.get_node("Ram")
	for i in 2:
		ladders.append(train.get_node("Ladder%d" % i))
	for i in Plan.BATTERIES.size():
		batteries.append(train.get_node("Trebuchet%d" % i))
	batteries.append(wall.get_node("Trebuchet"))
	for i in batteries.size():
		cycles.append(-.18*i)
		release.append(batteries[i].release_point())
		_locks.append(Vector3.INF)
		_sites.append(-1)
	for p: Vector2 in train.crew_posts():
		crew.append(Man.new(Vector3(p.x,0,p.y),profile))

func restore() -> void:
	for lane in lanes: lane.reset()
	door.restore_bays()
	door.set_breach(0.)
	door.open = _saved_gate.x>0.
	door.crossing = _saved_gate.y>0.
	door._hinge = _saved_gate.z
	door._grille.position.y = smoothstep(0.,1.,_saved_gate.z)*Wall.LIFT
	door.set_process(true)
	for battery in batteries:
		battery.set_cycle(0.)
	ram.position.x = Plan.RAM.x
	ram.set_motion(0.,0.)
	for cart in ladders:
		cart.show()
		cart.position.x = Plan.LADDER_X
		cart.set_motion(0.,0.)

func _advance_ladder(i: int,col: Column,dt: float) -> void:
	if lanes[i].chosen or not col.ordered or col.hold or bridge[i]>=1.: return
	var cart := ladders[i]
	var side := col.sign_z
	if ladder_x[i]>Ladder.STOP_X:
		ladder_x[i] = move_toward(ladder_x[i],Ladder.STOP_X,3.48*dt)
		cart.position.x = ladder_x[i]
	else:
		bridge[i] = minf(1.,bridge[i]+dt/1.62)
	cart.set_motion(Plan.LADDER_X-ladder_x[i],bridge[i])
	if bridge[i]>=1.:
		col.connect_bridge(cart)
	for j in 2:
		var man := crew[4*i+2+j]
		var dz := (-1. if j==0 else 1.)*lerpf(1.52,3.58,smoothstep(0.,.66,bridge[i]))
		man.walk(Vector3(cart.position.x+6.32,0,side*Plan.WALL_GAP+dz))

func _advance_ram(fight: Fight,dt: float) -> void:
	if gate_open: return
	if damage>=1.:
		stroke = 0.
		ram_x = move_toward(ram_x,RETURN_X,3.65*dt)
		gate_open = ram_x>=RETURN_X
	elif ram_x>STOP:
		ram_x = move_toward(ram_x,STOP,1.86*dt)
	else:
		var before := stroke
		stroke += dt/Ram.CYCLE_SECONDS
		if before<Ram.CONTACT and stroke>=Ram.CONTACT:
			hits += 1
			recoil = IMPACT_TIME
			fight.impact.emit(Vector3(Wall.IMPACT_X,1.7,0),2.6 if hits==3 else 1.7)
		if recoil>0.:
			recoil = maxf(0.,recoil-dt)
			damage = lerpf(BREAKS[hits-1],BREAKS[hits],1.-recoil/IMPACT_TIME)
			door.set_breach(damage)
		if stroke>=1.:
			stroke = 0.
	ram.position.x = ram_x
	ram.set_motion(Plan.RAM.x-ram_x,stroke)
	for i in [0,1,4,5]:
		var man := crew[i]
		man.walk(man.origin+Vector3.RIGHT*(ram_x-Plan.RAM.x))

func _bombard(fight: Fight,dt: float,columns: Array[Column]) -> void:
	var step := dt/Trebuchet.CYCLE_SECONDS
	for i in batteries.size():
		var gun := batteries[i]
		var defending := i==batteries.size()-1
		var k := 0 if gun.position.z<0. else 1
		var breach := not defending and lanes[k].chosen
		var previous := cycles[i]
		var cycle := previous+step
		if cycle<0.:
			cycles[i] = cycle
			continue
		# 扳机解锁前才允许停机。没有安全落点时保持上膛，不能空甩后吞掉石弹。
		if previous<=Trebuchet.TRIGGER:
			var allowed := _can_fire(i,columns)
			if breach:
				var pending := lanes[k].hits+_sites.count(k)
				for shot in fight.missiles:
					if shot.bay==k: pending += 1
				allowed = lanes[k].column.ordered and not lanes[k].column.hold and pending<Breach.LIMIT
			if defending and allowed:
				allowed = fight.nearest(gun.position,fight.archers,4.6)>=0
			if not allowed:
				_locks[i] = Vector3.INF
				if defending:
					_watched = null
				if previous<=0.:
					cycles[i] = 0.
					continue
			elif defending and cycle+step>Trebuchet.TRIGGER:
				# 提前一帧观测，供下一帧估算目标速度。
				_locks[i] = _field_target(fight,gun.position,dt)
			elif not defending and cycle>Trebuchet.TRIGGER:
				if breach:
					_locks[i] = lanes[k].target(i)
					_sites[i] = k
				else: _locks[i] = _wall_target(fight,i)
			if cycle>Trebuchet.TRIGGER and not _locks[i].is_finite():
				cycle = Trebuchet.TRIGGER
		# 机械起摆后落点固定。即使目标已走开或阵亡，也照常飞行、按落点结算。
		if previous<Trebuchet.RELEASE_PHASE and cycle>=Trebuchet.RELEASE_PHASE:
			fight.lob(release[i],_locks[i],int(defending),_sites[i])
			_sites[i] = -1
			_locks[i] = Vector3.INF
			if defending:
				_watched = null
		cycles[i] = 0. if cycle>=1. or is_equal_approx(cycle,1.) else cycle
		if cycles[i]!=previous:
			gun.set_cycle(cycles[i])

func _wall_target(fight: Fight,i: int) -> Vector3:
	const SCATTER := 1.7
	var sector := Vector3(0,Wall.WALK,signf(batteries[i].position.z)*(20. if i<2 else 34.))
	var index := fight.nearest(sector,fight.archers,12.)
	if index<0 or fight.nearest(fight.archers[index].pos,fight.attacks,10.+SCATTER)>=0:
		return Vector3.INF
	return fight.archers[index].pos + Vector3.BACK*fight.rng.randf_range(-SCATTER,SCATTER)

func _field_target(fight: Fight,at: Vector3,dt: float) -> Vector3:
	var index := fight.nearest(at+Vector3(34.,-Wall.WALK,0),fight.attacks,28.)
	if index<0:
		_watched = null
		return Vector3.INF
	# 本帧行军尚未更新，用相邻两次观测推算提前量。停步或换目标时不沿用旧速度。
	var target := fight.attacks[index]
	var aim := target.pos
	if target==_watched and dt>0.:
		var velocity := (target.pos-_last_seen)/dt
		# 守方近射从解锁到落地约 2.2 秒，最多提前 8 米，避免转向时过度外推。
		aim += (velocity*2.2).limit_length(8.)
	_watched = target
	_last_seen = target.pos
	if aim.x<at.x+10. or fight.nearest(aim,fight.defenders,10.)>=0:
		return Vector3.INF
	return aim

func _can_fire(i: int,cols: Array[Column]) -> bool:
	var c := cols[0 if batteries[i].position.z<0. else 3]
	if i==batteries.size()-1:
		return c.taken<2
	return not c.open and (not c.ordered or c.stage<24.)

func advance(columns: Array[Column],fight: Fight,dt: float) -> void:
	for man in crew:
		man.advance_time(dt)
	_advance_ladder(0,columns[0],dt)
	_advance_ladder(1,columns[3],dt)
	if (columns[1].ordered and not columns[1].hold) or (columns[2].ordered and not columns[2].hold) or stroke>0. or recoil>0. or damage>=1.:
		_advance_ram(fight,dt)
	_bombard(fight,dt,columns)

extends RefCounted
## 一队共享一组入口。各列只消费前一个人让出的距离，桥未落稳或洞口未清空时禁止预约。
const Man := preload("res://scripts/siege/fighter.gd")
const Plan := preload("res://scripts/march_approach.gd")
const Wall := preload("res://scripts/march_masonry.gd")
const Ladder := preload("res://scripts/march_ladder.gd")
const Streets := preload("res://scripts/march_streets.gd")
const GateFlow := preload("res://scripts/siege/gate_flow.gd")
const STAND := 22.
const SEPARATION := 1.48
const STAIR := [19.94, 42.]
const WALL_X := -.77
const STAIR_X := -3.65
const RALLY_FRONT := Streets.CENTER_X+Streets.FRONT-3.5
const RALLY_FILES := 4
const CLIMB_SPEED := 3.86

class File:
	var units: Array[Man] = []
	var guards: Array[Man] = []
	var path := Curve3D.new()
	var sill := 0.
	var diversion := INF
	var stop_line := INF
	var end := 0.
	var post := 0.
	var rally_side := 0.
	var seats := 0
	func point(p: Vector3) -> void:
		path.add_point(p)
	func occupy() -> void:
		end = path.get_baked_length()
	func at(d: float) -> Vector3:
		return path.sample_baked(clampf(d,0.,end))

	# 下完楼梯后由远至近贴入四列。折角用对角线间隔放行，避免队尾抄近路撞上前排。
	func rally(man: Man, dt: float) -> float:
		if man.rally_slot<0:
			man.rally_slot = seats
			seats += 1
		var start := at(end)
		var side := (RALLY_FILES-1-man.rally_slot%RALLY_FILES)*SEPARATION
		var depth := start.x-RALLY_FRONT-floori(float(man.rally_slot)/RALLY_FILES)*SEPARATION
		man.rally_progress = minf(side+depth,man.rally_progress+CLIMB_SPEED*dt)
		var p := start+Vector3.BACK*rally_side*minf(side,man.rally_progress)
		man.walk(p+Vector3.LEFT*maxf(0.,man.rally_progress-side))
		return end+minf(0.,man.rally_progress-SEPARATION*sqrt(2.))

	# 拐角两人沿路相隔一个身位时，实际脚点可能更近。以三维弦长收紧跟进上限。
	func spaced(origin: float, gap: float) -> float:
		var near := origin+gap
		# 分岔口离上坡不足一个身位，首兵已经抬脚时，后兵仍在原路上等候。
		if origin>=0. and gap<0. and near<.5 and at(origin).distance_squared_to(at(0.))<gap*gap:
			var back := at(.1).direction_to(at(0.))
			return minf(near,_entry_limit(at(origin),back,-gap))
		if near<=0. or near>=end:
			return near
		var p := at(origin)
		if p.distance_squared_to(at(near))>=gap*gap-.0001:
			return near
		var far := clampf(near+gap,0.,end)
		for n in 8:
			var mid := (near+far)*.5
			if p.distance_squared_to(at(mid))<gap*gap:
				near = mid
			else:
				far = mid
		return far

	# 并列转纵列时，负里程分别沿各自的来路。把前兵的占地投影到本兵的来路。
	func merge(man: Man, leader: Man, next: float) -> float:
		if not leader or next<=man.distance:
			return next
		var axis := (man.approach-at(0.))/man.run_in
		return maxf(man.distance,minf(next,_entry_limit(leader.pos,axis,SEPARATION)))

	func _entry_limit(front: Vector3, axis: Vector3, space: float) -> float:
		var delta := front-at(0.)
		var along := delta.dot(axis)
		var spare := space*space-(delta-axis*along).length_squared()
		if spare<=0.:
			return INF
		return -along-sqrt(spare)

var wing: bool
var sign_z: float
var center: Vector2
var members: Array[Man] = []
var defense: Array[Man] = []
var files: Array[File] = []
var ordered := false
var pinned := false
var hold := false
var staging_only := false
var stage := 0.
var admitted := 0
var taken := 0
var alive := 0
var open := false
var goal: Vector3
var captured := false
var staging: Vector3
var pitch: float
var ground: Callable
var first_entry := -1.
var reached := 0
var title: String
var _gate: GateFlow
# 梯车独立走桥，平面入口由通路提供同一份阵线给交战判定。
var front: GateFlow.Front

func _init(i: int, profile: Full3dUnitProfile, height: Callable) -> void:
	title = ["北翼","左中军","右中军","南翼"][i]
	wing = i==0 or i==3
	sign_z = -1. if i<2 else 1.
	center = Plan.FRONT[[2,0,1,3][i]]
	pitch = profile.stats.march_spacing.x/Man.PX
	ground = height
	staging = Vector3(STAND,0,sign_z*(Plan.WALL_GAP if wing else 10.6))
	goal = Vector3(0,Wall.WALK,staging.z) if wing else Vector3(Wall.GRILLE_X,0,sign_z*2.)
	if not wing:
		_gate = GateFlow.new(sign_z,pitch)
		front = _gate.front
	for j in (2 if wing else 3):
		var file := File.new()
		file.path.bake_interval = .12
		files.append(file)
		if not wing:
			# 中军只借用纵向里程判定接敌与过门。横向位置由门洞宽度与邻兵共同决定。
			file.post = GateFlow.ENTRY-3.1
			file.sill = GateFlow.ENTRY-GateFlow.EXIT
	for row in Plan.RANKS:
		for j in Plan.FILES:
			var col := j
			if wing:
				col = (3-j/2) if j%2==0 else (4+j/2)
			else:
				# 每组由正对入口的兵领头，边兵在其身后汇合。
				col = [1,0,2,4,3,5,6,7][j]
			var at := Vector3(center.x+row*pitch,0,center.y+sign_z*(col-3.5)*pitch)
			var man := Man.new(at,profile)
			man.row = row
			man.lane = j%files.size() if wing else clampi(floori(float(j)*3./Plan.FILES),0,2)
			members.append(man)
			files[man.lane].units.append(man)
	alive = members.size()

# 仅在跳板实际放平后建立入口，桥上距离沿三维坡面计量。
func connect_bridge(cart: Ladder) -> void:
	for i in 2:
		var file := files[i]
		var side := sign_z*(-1. if i==0 else 1.)
		var path := cart.route(.74*side)
		file.point(path[0]+Vector3.RIGHT*3.6)
		for p in path:
			file.point(p)
		file.sill = file.path.get_baked_length()
		file.post = file.sill+1.65
		_wall_exit(file,i)
		file.occupy()

# 对齐 march_masonry._town_stair 的内墙缺口、转角平台、30 级台阶和横街。
# 两列落墙后向相反方向行进，分别走门侧梯和外侧梯，持续腾出梯口。
func _wall_exit(file: File, lane: int) -> void:
	var landing: float = STAIR[lane]
	if lane==0 and sign_z<0.:
		# 北侧平台的配重机占据外半侧，从内侧弧垛和底梁之间通过。
		for offset: float in [2.35,1.32,-1.32,-2.35]:
			var x := -1.34 if absf(offset)<2. else WALL_X
			file.point(Vector3(x,Wall.WALK,Wall.BATTERY_Z-offset))
	file.point(Vector3(WALL_X,Wall.WALK,sign_z*landing))
	file.point(Vector3(STAIR_X,Wall.WALK,sign_z*landing))
	file.point(Vector3(STAIR_X,Wall.WALK,sign_z*(landing-1.27)))
	file.point(Vector3(STAIR_X,0,sign_z*(landing-12.07)))
	var street := sign_z*(landing-12.88)
	file.point(Vector3(STAIR_X,0,street))
	# 越过街树的石砌树池再向两侧展开。
	file.point(Vector3(-9.,0,street))
	file.rally_side = sign_z if lane==0 else -sign_z

func man_posts(profile: Full3dUnitProfile) -> void:
	for i in files.size():
		var f := files[i]
		for row in (2 if wing else 3):
			var d := 3.35+row*SEPARATION
			var side := sign_z*(-1. if i==0 else 1.)
			var pos := Vector3(-.6,Wall.WALK,goal.z+side*(.74+d)) if wing else Vector3(-6.8-row*SEPARATION,0,sign_z*(i+.5)*pitch)
			if wing:
				var turn: float = sign_z*STAIR[i]
				pos.x = WALL_X-maxf(0.,(pos.z-turn)*side)
				if pos.x<WALL_X:
					pos.z = turn
			var guard := Man.new(pos,profile,Vector3.RIGHT)
			guard.lane = i
			guard.row = row
			defense.append(guard)
			f.guards.append(guard)

func finish_gate(field: GateFlow.Field,dt: float,time: float) -> void:
	_gate.apply(field,dt)
	_gate_count(time)

func _gate_count(time: float) -> void:
	admitted = _gate.admitted
	reached = _gate.reached
	if reached>0 and first_entry<0.:
		first_entry = time
	captured = taken>=6 and not defense.any(func(g: Man) -> bool: return g.hp>0.)

func step(dt: float, front_x: float, clear: bool, time: float,field: GateFlow.Field = null) -> void:
	open = clear
	alive = 0
	taken = 0
	var hostile := 0
	for guard in defense:
		if guard.hp>0.:
			hostile += 1
	for man in members:
		if man.hp>0.:
			alive += 1
			if man.passed:
				taken += 1
	if not ordered:
		if field and not wing: _gate.step(dt,members,defense,clear,true,front_x,field)
		return
	if not hold:
		var line := maxf(STAND,front_x+9.5) if wing else STAND
		stage = maxf(stage,minf(stage+dt*3.65,center.x-line))
	var t := smoothstep(0.,center.x-STAND,stage)
	var shift := (staging.z-center.y)*t
	if not wing:
		var ready := clear and stage>=center.x-STAND-.001
		if not ready:
			for man in members:
				if man.hp<=0.: continue
				var dest := man.origin+Vector3(-stage,0,shift)
				dest.y = ground.call(dest.x,dest.z)
				man.walk(dest)
		_gate.step(dt,members,defense,ready,hold,front_x,field)
		if not field: _gate_count(time)
		return
	for file in files:
		_move_defense(file,dt,front_x)
		var stop := file.end
		for defender in file.guards:
			if defender.hp>0. and defender.distance>=0.:
				stop = minf(stop,file.spaced(defender.distance,-1.54))
		var leader: Man
		for man in file.units:
			if man.hp<=0.:
				continue
			if man.distance>=file.end:
				stop = file.rally(man,dt)
				continue
			if man.run_in==0.:
				var dest := man.origin+Vector3(-stage,0,shift)
				dest.y = ground.call(dest.x,dest.z)
				man.walk(dest)
				if not clear or staging_only or hold or stage<center.x-STAND-.001:
					continue
				man.approach = dest
				man.run_in = dest.distance_to(file.at(0.))
				man.distance = -man.run_in
			if man.swing<0. and (not hold or man.distance>=0.):
				var next := maxf(man.distance,minf(stop,man.distance+dt*CLIMB_SPEED))
				# 梯口堵住时沿坡面依前兵收步，不让整个纵列跟着一次挥击窜动。
				if leader and hostile>0 and man.distance>=0. and leader.distance<=file.post+3.:
					var stride := man.response.follow(stop-man.distance,leader.velocity.length(),
							man.velocity.length(),CLIMB_SPEED,SEPARATION,dt,leader.swing>=0.)
					next = minf(next,man.distance+maxf(0.,stride))
				if man.distance<file.diversion:
					next = maxf(man.distance,minf(next,file.stop_line))
				if next<0.:
					next = file.merge(man,leader,next)
					man.walk(man.approach.lerp(file.at(0.),1.+next/man.run_in))
				else:
					if man.distance<0.:
						admitted += 1
					man.walk(file.at(next))
				man.distance = next
			leader = man
			stop = file.spaced(man.distance,-SEPARATION)
			if not man.passed and man.distance>=file.sill-.01:
				man.passed = true
				reached += 1
				if first_entry<0.:
					first_entry = time
	captured = hostile==0 and taken>=4

func _move_defense(file: File,dt: float,front_x: float) -> void:
	if front_x>31.:
		return
	var block := file.post
	for enemy in file.units:
		if enemy.hp>0. and enemy.distance>=0.:
			block = maxf(block,file.spaced(enemy.distance,1.54))
			break
	var ahead: Man
	for man in file.guards:
		if man.hp<=0.:
			continue
		if man.distance<0.:
			if not open:
				continue
			man.distance = file.path.get_closest_offset(man.pos)
		if man.swing<0.:
			if ahead and man.distance>=block:
				var stride := man.response.follow(man.distance-block,ahead.velocity.length(),
						man.velocity.length(),2.05,SEPARATION,dt,ahead.swing>=0.)
				man.distance -= stride
			else:
				man.distance = move_toward(man.distance,block,dt*2.05)
			man.walk(file.at(man.distance))
		ahead = man
		block = file.spaced(man.distance,SEPARATION)

func status() -> String:
	if alive==0: return "全队阵亡"
	if captured and taken==alive: return "已夺取" if wing else "已入城"
	if not ordered: return "待命"
	if hold: return "暂停跟进"
	if staging_only: return "待命登墙" if open else "仅架梯"
	if taken>0: return ("上墙 " if wing else "入城 ")+str(taken)
	if admitted>0: return "登梯" if wing else "突入"
	if open: return "接近梯口" if wing else "向门集结"
	if stage>=center.x-STAND-.01: return "等待放桥" if wing else "等待破门"
	return "推进"

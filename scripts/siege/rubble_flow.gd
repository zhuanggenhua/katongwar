extends RefCounted
## 入坡前按行军队形并入，坡上使用和门洞相同的连续接触场，出坡后再排入横街。
const Field := preload("res://scripts/siege/contact_field.gd")
const Solver := preload("res://scripts/siege/footprint_solver.gd")
var _field := Field.new()
var _physics := Solver.new()
const Man := preload("res://scripts/siege/fighter.gd")
const Column := preload("res://scripts/siege/column.gd")
const Bank := preload("res://scripts/siege/fracture.gd")
const Support := preload("res://scripts/siege/rear_support.gd")
const Front := preload("res://scripts/siege/front_line.gd")
const WIDTH := 4
const GAP := 1.52
const FORM := 13.4
const EXIT := -6.05
var reserve: Array[Man] = []
var patrol: Array[Man] = []
var _at_wall: Array[Man] = []
var _attached: Array[Man] = []
var _joining := false
var _tail := PackedFloat32Array()
var dispatched := false
var deployed_at := -1.
var released := -1.
var front: Front
var _rear := Support.new(GAP,-1.,false)
var _bank: float
var _files: Array[Column.File] = []

func prepare(c: Column,kit: Full3dUnitProfile) -> void:
	_bank = c.staging.z
	front = Front.new(WIDTH,GAP,_bank-1.5*GAP,1.,-.74)
	for j in WIDTH:
		var file := Column.File.new()
		_files.append(file)
		for row in 2:
			var p := Vector3(-11.8-row*GAP,0,_bank+(j-1.5)*GAP)
			var man := Man.new(p,kit,Vector3.RIGHT)
			man.deployed = true
			man.lane = j
			man.row = row
			man.distance = 0.
			reserve.append(man)
			if row==0:
				file.guards.append(man)
				_at_wall.append(man)
			else: patrol.append(man)

func receive_guard(g: Man) -> void:
	_files[g.lane].guards.append(g)
	_at_wall.append(g)

func receive_attack(c: Column,man: Man,j: int) -> void:
	_joining = true
	man.distance = 0.
	man.lane = j
	_attached.append(man)
	_files[j].units.append(man)
	c.admitted += 1

func connect_lane(c: Column) -> void:
	c.front = front
	c.files.assign(_files)
	c.defense = _at_wall
	for man in c.members:
		var k := roundi((man.origin.z-c.center.y)/c.pitch+3.5)
		man.lane = k/2
		var file := _files[man.lane]
		file.units.append(man)
	for file in _files:
		file.units.sort_custom(func(a: Man,b: Man) -> bool:
			if a.row!=b.row: return a.row<b.row
			return absf(a.origin.z-c.center.y)<absf(b.origin.z-c.center.y))

# 原翼从八列并入四列时，相邻列也可能占着援军入口。按两脚间的横距留出纵向净空。
func _clearance(c: Column) -> void:
	_tail.resize(WIDTH)
	_tail.fill(-INF)
	for man in c.members:
		if man.hp<=0. or man.passed or man in _attached: continue
		for j in WIDTH:
			var dz := man.pos.z-(_bank+(j-1.5)*GAP)
			if absf(dz)<GAP-.0001:
				_tail[j] = maxf(_tail[j],man.pos.x+sqrt(GAP*GAP-dz*dz))

func advance(c: Column,dt: float,time: float,threat: bool,clear: bool) -> void:
	if threat and not dispatched:
		dispatched = true
		deployed_at = time
	if clear and released<0.: released = time
	c.open = clear
	if not c.hold: c.stage = minf(c.center.x-FORM,c.stage+dt*3.6)
	if not _attached.is_empty(): _clearance(c)
	if clear:
		front.read(c.members,_at_wall,dt)
		_rear.observe(c.members,_at_wall.any(func(g: Man) -> bool: return g.hp>0.),dt,front)
	_field.begin(dt,GAP,-.74,_bank,Bank.GAP)
	var hostile := 0
	for g in _at_wall:
		if g.hp<=0.: continue
		hostile += 1
		if not dispatched: continue
		var goal := Vector2(move_toward(g.pos.x,-6.94,dt*2.74),g.pos.z)
		_field.add(g,goal,true,front,clear)
	_arrive(c,dt,clear)
	_field.plan()
	_physics.solve(_field,true)
	var crossed: Array[Man] = []
	for body in _field.bodies:
		var m := body.man
		var q := body.goal
		var foot := Vector3(q.x,Bank.height_at(q.x) if clear else 0.,q.y)
		# 并入时的横向解碰不构成转身。慢行者保持朝向，真正转上楼梯时再跟路径转向。
		if body.contact or (q.x-m.pos.x)*body.dir<=.5*dt:
			m.footwork(foot,Vector3.RIGHT*body.dir,dt)
		else: m.walk(foot)
		if body.dir>0. or m.passed or q.x>EXIT: continue
		m.passed = true
		crossed.append(m)
		c.reached += 1
		if c.first_entry<0.: c.first_entry = time
	_field.clear()
	for m in crossed: _merge_out(m)
	_joining = false
	c.alive = 0
	c.taken = 0
	for man in c.members:
		if man.hp<=0.: continue
		c.alive += 1
		if man.passed: c.taken += 1
	c.captured = hostile==0 and c.taken>=WIDTH

# 即将进入坡面的士兵仍须让开同一排的搭档。越过坡脚后不再跟随原队列的前一人。
func _arrive(c: Column,dt: float,clear: bool) -> void:
	var turn := smoothstep(0.,c.center.x-FORM,c.stage)
	for j in WIDTH:
		var line := _files[j]
		var z := _bank+(j-1.5)*GAP
		var seat := 0
		var tail: Man
		for man in line.units:
			if man.hp<=0.: continue
			var place := Vector3(man.origin.x-c.stage,0.,lerpf(man.origin.z,_bank+man.origin.z-c.center.y,turn))
			if man.distance<0.:
				if not c.hold:
					if c.ground.is_valid(): place.y = c.ground.call(place.x,place.z)
					man.walk(place)
					if clear and c.stage>=c.center.x-FORM-.001:
						man.distance = 0.
						c.admitted += 1
				if man.distance<0.: continue
			var p := Vector2(man.pos.x,man.pos.z)
			if man.passed:
				var stop := line.stop_line if is_finite(line.stop_line) else -INF
				var dest := maxf(-30.3+seat*GAP,stop)
				if tail: dest = maxf(dest,tail.pos.x+GAP)
				var goal := p.move_toward(Vector2(minf(p.x,dest),z),dt*3.95)
				_field.add(man,goal,false,front,false)
				_field.bodies.back().stop = minf(p.x,stop)
				seat += 1
				tail = man
				continue
			if p.x<=Bank.FOOT+1.2:
				_field.add(man,p,false,front,true)
				continue
			if c.hold or (_joining and man in _attached):
				_field.add(man,p,false,front,false)
				tail = man
				continue
			var limit := _tail[j] if man in _attached else -INF
			if tail: limit = maxf(limit,tail.pos.x+GAP)
			var paired := tail!=null and p.x>=FORM-.01 and man not in _attached and absf(tail.pos.z-p.y)>1.
			var x := move_toward(p.x,limit,dt*3.95)
			if paired and limit>p.x:
				_field.add(man,p,false,front,false)
			else:
				if tail and (p.x<FORM or man in _attached):
					x = p.x-_rear.follow(man,tail,p.x-limit,3.95,dt,false)
				var merge := smoothstep(FORM-(.6 if j==0 or j==3 else 0.),7.,x)
				var lateral := z if man in _attached else lerpf(place.z,z,merge)
				_field.add(man,Vector2(x,lateral),false,front,false)
			tail = man

# 按实际过线处接回最近的一条城内路，先过的人排在未过的人之前，位置不瞬移。
func _merge_out(m: Man) -> void:
	_files[m.lane].units.erase(m)
	m.lane = clampi(roundi((m.pos.z-_bank)/GAP+1.5),0,WIDTH-1)
	var list := _files[m.lane].units
	var at := 0
	while at<list.size() and list[at].passed: at += 1
	list.insert(at,m)

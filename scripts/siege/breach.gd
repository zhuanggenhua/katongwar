extends RefCounted
## 某一面城墙的攻击许可、命中记录与导航切换。仅响应锁定本段的实际落石。
const Wall := preload("res://scripts/march_masonry.gd")
const Fracture := preload("res://scripts/siege/fracture.gd")
const Man := preload("res://scripts/siege/fighter.gd")
const Fight := preload("res://scripts/siege/combat.gd")
const Route := preload("res://scripts/siege/rubble_flow.gd")
const Column := preload("res://scripts/siege/column.gd")
const LIMIT := 4
var index: int
var chosen := false
var hits := 0
var falling := -1.
var passable := false
var model: Fracture
var wall: Wall
var column: Column
var flow := Route.new()
var _combat: Fight
var _withdraw: Dictionary[Man,Vector3] = {}
var _sentries: Array[Man] = []
var _corner_lead: Man
var _dust := false
var _connected := false
var _dead_zone: float

func bind(i: int,c: Column,w: Wall,fight: Fight,guard: Full3dUnitProfile) -> void:
	index = i
	wall = w
	column = c
	_combat = fight
	_dead_zone = column.sign_z*Wall.BAY_CENTER
	_sentries.append_array(column.defense)
	flow.prepare(c,guard)
	fight.defenders.append_array(flow.reserve)
	fight.masonry_hit.connect(_strike)

func target(battery: int) -> Vector3:
	var high := battery<2
	return Vector3(2.02,(4.75 if high else 3.65)-(1.34 if hits>=2 else 0.),
			_dead_zone+column.sign_z*(-1. if high else 1.35))

func _strike(bay: int,p: Vector3) -> void:
	if bay!=index or not chosen or hits>=LIMIT: return
	if absf(p.z-_dead_zone)>Wall.BAY_EDGE or p.y<0. or p.y>Wall.WALK: return
	hits += 1
	if hits==1:
		model = Fracture.new()
		wall.add_child(model)
		model.build(wall,column.sign_z)
		_escape()
	_combat.impact.emit(p,3.)
	if hits>=LIMIT:
		falling = 0.
		wall.detach_bay(index)
		_combat.impact.emit(Vector3(0,2.3,_dead_zone),4.8)
		# 未逃出坍塌面的人失去支撑，不能继续站在原高度射击。
		for man in _combat.defenders:
			if man.deployed and man.pos.y>=Wall.WALK-.1 and absf(man.pos.z-_dead_zone)<Wall.BAY_EDGE:
				man.damage(man.hp+man.armor)
				man.deployed = false
	model.show_damage(hits,falling)

func _escape() -> void:
	# 受击后撤掉缺口上的射点，沿墙内、外两列分别撤到断面之外。
	var side := column.sign_z
	for man in _sentries:
		var direction := -1. if man.lane==0 else 1.
		# 外侧两人从楼梯平台拐回墙道，靠近转角的人先走到远端。
		if man.lane==1 and man.row==0: _corner_lead = man
		var rank := man.row if man.lane==0 else 1-man.row
		_withdraw[man] = Vector3(-.77,Wall.WALK,_dead_zone+side*direction*(6.62+rank*1.50))
	for bow in _combat.archers:
		if absf(bow.pos.z-_dead_zone)>7.2: continue
		var dz := absf(bow.pos.z)-Wall.BAY_CENTER
		var seat := -7.92 if dz< -5. else (-6.39 if dz<0. else (6.12 if dz<4. else (7.61 if dz<6. else 9.1)))
		_withdraw[bow] = Vector3(.77,Wall.WALK,_dead_zone+side*seat)
		bow.swing = -1.

func step(dt: float,time: float) -> void:
	if not column.ordered: return
	if not _connected:
		flow.connect_lane(column)
		_connected = true
	if hits>0 and not passable:
		for man: Man in _withdraw:
			if man.hp<=0.: continue
			var next := _withdraw[man]
			if man.pos.x<-.78:
				if man.lane==1 and man!=_corner_lead and _corner_lead.hp>0. and absf(_corner_lead.pos.z-man.pos.z)<Column.SEPARATION:
					continue
				next = Vector3(-.77,Wall.WALK,man.pos.z)
			man.walk(man.pos.move_toward(next,3.16*dt))
	if falling>=0. and not passable:
		falling = minf(Fracture.DURATION,falling+dt)
		model.show_damage(hits,falling)
		if not _dust and falling>=.65:
			_dust = true
			_combat.impact.emit(Vector3(-2.35,.58,_dead_zone),4.1)
		passable = falling>=Fracture.DURATION
	flow.advance(column,dt,time,hits>0,passable)

func reset() -> void:
	if is_instance_valid(model): model.free()
	if _combat.masonry_hit.is_connected(_strike): _combat.masonry_hit.disconnect(_strike)

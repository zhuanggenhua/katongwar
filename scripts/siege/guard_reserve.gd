extends RefCounted
## 整列走横街。抵达缺口或门后才能并入当地守军，出发时不改变目标的接敌前沿。
const Man := preload("res://scripts/siege/fighter.gd")
const Column := preload("res://scripts/siege/column.gd")
const Flow := preload("res://scripts/siege/rubble_flow.gd")
const Wall := preload("res://scripts/march_masonry.gd")
const STREET_SPEED := 3.74
var units: Array[Man] = []
var sent_at := -1.
var to_gate := false
var arrived := false
var _rally := PackedVector3Array()
var _destinations := PackedVector3Array()
var _lanes := PackedInt32Array()

func deploy(people: Array[Man],side: float,gate: bool) -> void:
	units.assign(people)
	var street := -17.9 if gate else -14.4
	var z := 8.4 if gate else 15.4
	for j in units.size():
		var g := units[j]
		g.pos = Vector3(street,0.,side*(z+j*Flow.GAP))
		g.origin = g.pos
		g.distance = -1.

# 墙已塌而调兵意图未明。先在横街中段待命，仍归预备队，不能参与任何一路的接战。
func stage(side: float,needed: bool) -> void:
	if sent_at>=0.: return
	if not needed and _rally.is_empty(): return
	_rally.clear()
	for j in units.size():
		var home := units[j].origin
		var post := Vector3(home.x,0.,_breach_z(j,side))
		_rally.append(home.lerp(post,.5) if needed else home)

func _breach_z(index: int,side: float) -> float:
	return side*(Wall.BAY_CENTER+(index-1.5)*Flow.GAP)

func send(time: float,gate: bool,side: float,pitch: float) -> void:
	if sent_at>=0.: return
	_rally.clear()
	sent_at = time
	to_gate = gate
	for j in units.size():
		var lane := j if side>0. else Flow.WIDTH-1-j
		var z := _breach_z(j,side)
		if to_gate:
			lane = j
			z = side*(lane+.5)*pitch
		_lanes.append(lane)
		_destinations.append(Vector3(units[j].pos.x,0,z))

func advance(dt: float,gate: Column,flow: Flow) -> void:
	if arrived: return
	if sent_at<0.:
		if not _rally.is_empty(): _walk(dt,_rally)
		return
	if not _walk(dt,_destinations): return
	_attach(gate,flow)

func _walk(dt: float,targets: PackedVector3Array) -> bool:
	var aligned := true
	for j in units.size():
		var g := units[j]
		if g.hp<=0.: continue
		if g.pos.is_equal_approx(targets[j]): continue
		g.walk(g.pos.move_toward(targets[j],dt*STREET_SPEED))
		if not g.pos.is_equal_approx(targets[j]): aligned = false
	return aligned

func _attach(gate: Column,flow: Flow) -> void:
	arrived = true
	for j in units.size():
		var g := units[j]
		if g.hp<=0.: continue
		g.lane = _lanes[j]
		g.distance = 0.
		if to_gate:
			gate.files[g.lane].guards.append(g)
			gate.defense.append(g)
		else:
			flow.receive_guard(g)

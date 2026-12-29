extends RefCounted
## 由内街向楼梯口集结。到达出口后才接入该梯的迎击队列，和正在下梯的敌人共用路程。
const Column := preload("res://scripts/siege/column.gd")
const Man := preload("res://scripts/siege/fighter.gd")
const Flow := preload("res://scripts/siege/rubble_flow.gd")
var approach := Column.File.new()
var waiting: Array[Man] = []
var sent := false
var _index: int

func mobilize(wing: Column,flow: Flow,index: int) -> void:
	sent = true
	_index = index
	for g in flow.reserve:
		if g.hp>0. and g.row==1-index: waiting.append(g)
	if waiting.is_empty(): return
	waiting.sort_custom(func(a: Man,b: Man) -> bool: return absf(a.pos.z)<absf(b.pos.z))
	var file := wing.files[index]
	var foot := file.at(file.end)
	var at := waiting.back().pos as Vector3
	approach.point(at)
	approach.point(Vector3(at.x,0,foot.z))
	approach.point(foot)
	approach.occupy()
	for g in waiting:
		g.distance = approach.path.get_closest_offset(g.pos)

func advance(wing: Column,dt: float) -> void:
	if waiting.is_empty(): return
	var file := wing.files[_index]
	var limit := approach.end
	for guard in file.guards:
		if guard.hp>0.: limit = minf(limit,approach.end+file.end-guard.distance-Column.SEPARATION)
	for unit in file.units:
		if unit.hp>0.:
			limit = minf(limit,approach.end+file.end-unit.distance-1.54)
			break
	for g in waiting:
		g.distance = maxf(g.distance,minf(limit,g.distance+dt*3.15))
		g.walk(approach.at(g.distance))
		limit = approach.spaced(g.distance,-Column.SEPARATION)
	if waiting[0].distance>=approach.end:
		var guard: Man = waiting.pop_front()
		guard.distance = file.end
		guard.lane = _index
		file.guards.append(guard)
		wing.defense.append(guard)
	wing.captured = false

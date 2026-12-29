extends RefCounted
## 中军末排原地转向外翼，先错列再合排，最后绕圆弧向城内对齐破口。
const Column := preload("res://scripts/siege/column.gd")
const Man := preload("res://scripts/siege/fighter.gd")
const Plan := preload("res://scripts/march_approach.gd")
const Flow := preload("res://scripts/siege/rubble_flow.gd")
const RADIUS := 5.5
const TURN := Vector2(25.,Plan.WALL_GAP-RADIUS)
const SPREAD := 2.
const FORM := 5.2
const WHEEL := 7.2
const END := 10.4
const SPEED := 4.4

class Slot:
	var start: Vector2
	var spread: Vector2
	var offset: Vector2
	var file: int

	func at(t: float) -> Vector2:
		if t<SPREAD: return start.lerp(spread,t/SPREAD)
		var formed := Vector2(TURN.x+RADIUS,25.)+offset
		if t<FORM: return spread.lerp(formed,inverse_lerp(SPREAD,FORM,t))
		var arm := Vector2(RADIUS,0.)+offset
		if t<WHEEL: return formed.lerp(TURN+arm,inverse_lerp(FORM,WHEEL,t))
		return TURN+arm.rotated(inverse_lerp(WHEEL,END,t)*PI*.5)

var units: Array[Man] = []
var side: float
var _slots: Dictionary[Man,Slot] = {}
var _ground: Callable
var _elapsed := 0.

func send(donor: Column,count: int) -> void:
	units.clear()
	_slots.clear()
	_elapsed = 0.
	side = donor.sign_z
	_ground = donor.ground
	var ranks := count/Plan.FILES
	var first := Plan.RANKS-ranks
	var stride := Flow.WIDTH/ranks
	# 只调一排时，原队倒数第二排还在，横移线再向后退一个身位。
	var lane := TURN.x+RADIUS+(Flow.GAP if ranks==1 else 0.)
	# 用初始站位恢复每排外侧到内侧的顺序。阵亡留空，避免同伴横穿填位。
	for man in donor.members:
		if man.row<first or man.hp<=0.: continue
		var k := roundi((Plan.FILES-1)*.5-(man.origin.z-donor.center.y)*side/donor.pitch)
		var file := (man.row-first)*stride+k%stride
		var slot := Slot.new()
		slot.file = file if side>0. else Flow.WIDTH-1-file
		slot.offset = Vector2(file-(Flow.WIDTH-1)*.5,(count/Flow.WIDTH-1)*.5-k/stride)*Flow.GAP
		slot.start = Vector2(man.pos.x,man.pos.z*side)
		slot.spread = Vector2(lane+slot.offset.x,slot.start.y+5.74)
		_slots[man] = slot
		units.append(man)
	# 转过弯后 offset.y 越大，离城墙越近。交接时同列由前至后入队。
	units.sort_custom(func(a: Man,b: Man) -> bool:
		return _slots[a].offset.y>_slots[b].offset.y)
	for man in units:
		donor.members.erase(man)
		donor.files[man.lane].units.erase(man)
		man.distance = -1.

func file_of(man: Man) -> int:
	return _slots[man].file

func advance(dt: float) -> bool:
	_elapsed = minf(END,_elapsed+dt)
	var arrived := true
	for man in units:
		if man.hp<=0.: continue
		var target := _slots[man].at(_elapsed)
		target.y *= side
		var p := Vector2(man.pos.x,man.pos.z).move_toward(target,SPEED*dt)
		var y: float = _ground.call(p.x,p.y) if _ground.is_valid() else 0.
		man.walk(Vector3(p.x,y,p.y))
		if _elapsed<END or not p.is_equal_approx(target): arrived = false
	return arrived

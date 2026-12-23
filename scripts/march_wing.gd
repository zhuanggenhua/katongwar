extends RefCounted
## 东门命令只在这里生效。旧军团的文字和移动标记仅供共享角色读取。
enum Order { ADVANCE, HOLD, FALL_BACK, MOVE, GIVE_GROUND }
const LABELS := ["进攻", "坚守", "撤回", "移动", "且战且退"]
const WITHDRAW_SPEED := 0.28

var troop := LegionRegiment.new()
var anchor: Vector2
var home: Vector2
var count := 0
var momentum := Vector2.ZERO
var contact := false
var preferred := -1
var bounds: Rect2
var withdraw_distance: float
var order: Order = Order.ADVANCE:
	set(value):
		order = value
		troop.order_text = "溃逃" if troop.routing else LABELS[value]
		troop.running = value == Order.FALL_BACK
		troop.settled = value == Order.HOLD

func _limit(point: Vector2) -> Vector2:
	return point.clamp(bounds.position, bounds.end)

func can_order() -> bool:
	return count > 0 and not troop.routing and not troop.withdrawn

func issue(action: Order, point := Vector2.ZERO, target := -1) -> void:
	# 进攻中调整追击对象，保留已经开始的交战和行军惯性。
	preferred = target if action == Order.ADVANCE else -1
	if action == Order.ADVANCE and order == Order.ADVANCE:
		return
	# 绕行转进攻时沿用已有速度，由阵型加速度限制转向。
	var continuing := order == Order.MOVE and action == Order.ADVANCE
	order = action
	anchor = troop.center
	if not continuing:
		momentum = Vector2.ZERO
	troop.destination = anchor
	match order:
		Order.MOVE: troop.destination = _limit(point)
		Order.FALL_BACK: troop.destination = home
		Order.GIVE_GROUND:
			troop.destination = _limit(anchor - troop.facing * withdraw_distance)
			return
	_cancel_contact()

func _cancel_contact() -> void:
	for a in troop.soldiers:
		a.set_melee_focus(null)
		if a.alive and a.attack_time > 0.0:
			a.cancel_attack()

func advance(wings: Array, delta: float, support_point := Vector2.INF) -> void:
	var r := troop
	if r.routing:
		if order != Order.FALL_BACK:
			_cancel_contact()
			order = Order.FALL_BACK
		r.destination = home
	var goal := anchor
	contact = false
	if order == Order.ADVANCE:
		var distance := INF
		for other in wings:
			if other.troop.team == r.team or other.count == 0 or other.troop.routing:
				continue
			var dist: float = r.center.distance_squared_to(other.troop.center)
			dist /= sqrt(float(other.count))
			if other.troop.id == preferred:
				goal = other.troop.center
				distance = dist
				break
			if dist < distance:
				distance = dist
				goal = other.troop.center
		if support_point.is_finite() and r.engaged_count == 0:
			goal = _limit(support_point)
		contact = r.engaged_count > 0
		if r.engaged_count >= maxi(1, ceili(r.columns * 0.45)):
			goal = anchor
		elif distance < INF and r.engaged_count == 0:
			var turn := r.facing.angle_to(r.center.direction_to(goal))
			r.facing = r.facing.rotated(clampf(turn, -delta, delta))
			goal -= r.facing * minf(32.0, anchor.distance_to(goal))
	elif order == Order.GIVE_GROUND:
		goal = r.destination
		if anchor.distance_to(goal) < 1.0:
			order = Order.HOLD
			momentum = Vector2.ZERO
			goal = anchor
	elif order in [Order.FALL_BACK, Order.MOVE]:
		goal = r.destination
		if not r.routing and anchor.distance_to(goal) < 3.0:
			order = Order.HOLD

	var speed := r.stats.speed * (1.16 if order == Order.FALL_BACK else 0.84)
	if order == Order.GIVE_GROUND:
		speed = r.stats.speed * WITHDRAW_SPEED
	var desired := ((goal - anchor) * 4.0).limit_length(speed)
	momentum = momentum.move_toward(desired, speed * 6.0 * delta)
	anchor = _limit(anchor + momentum * delta)
	r.engaged_count = 0


static func offset(r: LegionRegiment, slot: int) -> Vector2:
	var first := slot - slot % r.columns
	var files := mini(r.columns, r.initial_count - first)
	var lateral := float(slot % r.columns) - float(files - 1) * 0.5
	var row := floorf(float(slot) / r.columns) - (ceilf(float(r.initial_count) / r.columns) - 1.0) * 0.5
	var pitch := r.stats.march_spacing
	return r.facing.orthogonal() * lateral * pitch.x - r.facing * row * pitch.y

# 七列前排配五人后排时，居中的后排首人在前排第二列背后。
# 士兵按出生顺序从前向后收拢。没有后备的列留空，不能从另一翼瞬移过来。
static func close_files(r: LegionRegiment) -> void:
	var ranks := PackedInt32Array()
	ranks.resize(r.columns)
	for a in r.soldiers:
		if not a.alive:
			a.slot_index = -1
			continue
		var slot := a.slot_index
		var row_start := slot - slot % r.columns
		var width := mini(r.columns, r.initial_count - row_start)
		var file := slot % r.columns + floori((r.columns - width) * 0.5)
		var next := ranks[file] * r.columns
		if next < row_start:
			a.slot_index = next + file
		ranks[file] += 1

extends RefCounted
## F3 敌军每 0.2 秒观察一次。只保留值，不跨重开持有节点。
const Wing := preload("res://scripts/march_wing.gd")
const Deployment := preload("res://scripts/march_deployment.gd")
enum Plan { WAIT, SCREEN, FLANK, COMMIT, RELIEVE, RETURN, LAST, PATCH }
const PERIOD := 12
var plan := Plan.WAIT
var history: Array[Dictionary] = []
var _contact_since := -1
var _changed := 0
var waypoint := Vector2.ZERO

# 沿主阵的局部横轴统计双方前沿，以实际接触位置确定纵深。
const SECTORS := 3

# 三个观察区随阵型的实际编制宽度变化。观察带的纵深另按排距和攻击距离判断。
static func _sector_width(front: LegionRegiment) -> float:
	return front.stats.march_spacing.x * maxf(2.0, float(front.columns) / SECTORS)

const CONFIRM := 3
var _sector := -1
var _samples := 0
var _supported := -1
var support_point := Vector2.ZERO

func _observe_line(front: LegionRegiment, target: LegionRegiment) -> void:
	var axis := front.facing.orthogonal()
	var sector_width := _sector_width(front)
	var balance := [0, 0, 0]
	var pressure := [0, 0, 0]
	if front.engaged_count > 0 and not front.routing and not target.routing:
		var depth_sum := 0.0
		var contacts := 0
		for a in front.soldiers:
			if a.alive and a.melee_in_contact:
				depth_sum += (a.position - front.center).dot(front.facing)
				contacts += 1
		var contact_center := front.center + front.facing * (depth_sum / maxi(contacts, 1))
		for group: LegionRegiment in [front, target]:
			for a in group.soldiers:
				if not a.alive:
					continue
				var delta := a.position - contact_center
				var depth := delta.dot(front.facing)
				var lateral := delta.dot(axis)
				if depth < -front.stats.march_spacing.y * .75 or depth > front.stats.reach * 1.30 or absf(lateral) > 1.5 * sector_width:
					continue
				var sector := roundi(lateral / sector_width) + 1
				sector = clampi(sector, 0, 2)
				if group == front:
					balance[sector] += 1
				else:
					pressure[sector] += 1
					balance[sector] -= 1
	var weakest := -1
	for i in SECTORS:
		if pressure[i] < 2 or balance[i] > -2:
			continue
		if weakest < 0 or balance[i] < balance[weakest] or (balance[i] == balance[weakest] and i == _sector):
			weakest = i
	_samples = _samples + 1 if weakest == _sector and weakest >= 0 else int(weakest >= 0)
	_sector = weakest

func _active(w: Wing) -> bool:
	return w.can_order()

func _choose(tick: int, line: Wing, reserve: Wing, guards: Wing, spears: Wing, body: float) -> Plan:
	if not _active(line) or not _active(guards):
		return Plan.LAST
	var r: LegionRegiment = reserve.troop
	var front: LegionRegiment = line.troop
	if front.engaged_count > 0:
		if _contact_since < 0:
			_contact_since = tick
	else:
		_contact_since = -1
	# 受损部队只脱离一次，集结后掩护主阵后方。主力溃散则自行接战。
	if plan == Plan.RETURN or (plan != Plan.WAIT and r.morale < 45.0 and reserve.count * 2 <= r.initial_count):
		waypoint = front.center - front.facing * body * 3.5
		return Plan.RETURN
	var side: LegionRegiment = spears.troop
	var approaching: bool = side.center.distance_to(front.center) + body * 0.3 < spears.home.distance_to(front.center)
	var threat := _active(spears) and approaching and side.center.distance_to(front.center) < body * 8.0
	if plan == Plan.SCREEN and _active(spears) and side.engaged_count > 0:
		threat = true
	if plan != Plan.WAIT and ((r.engaged_count > 0 and plan != Plan.FLANK) or tick - _changed < 36):
		return plan
	if threat and plan != Plan.RELIEVE:
		return Plan.SCREEN
	# 绕侧已转入接战时，局部人数波动不再调离这支分队。整队告急仍可召回。
	if _samples >= CONFIRM and plan != Plan.COMMIT:
		return Plan.PATCH
	if plan == Plan.PATCH:
		return Plan.RELIEVE
	if line.count < guards.count or front.morale < 55.0:
		return Plan.RELIEVE
	if plan == Plan.FLANK:
		# 行军锚点可能先穿过人群。以实际队心判定，受阻超过五秒就近接战。
		if r.center.distance_to(waypoint) < body or tick - _changed >= 300:
			return Plan.COMMIT
		return plan
	if plan == Plan.COMMIT or plan == Plan.RELIEVE:
		return plan
	if _contact_since < 0 or tick - _contact_since < 132:
		return Plan.WAIT
	# 沿对手实际阵线，绕向远离其援军的一端。
	var target: LegionRegiment = guards.troop
	var axis := target.facing.orthogonal()
	if axis.dot(side.center - target.center) > 0:
		axis = -axis
	var extent := 0.0
	for a in target.soldiers:
		if a.alive:
			extent = maxf(extent, axis.dot(a.position - target.center))
	# 先从己方后排外侧通过，避免斜穿已经接战的队列。
	waypoint = target.center + axis * (extent + body * 1.5) - front.facing * body * 3.5
	return Plan.FLANK

func update(tick: int, roster: Deployment, arena: Rect2, body: float) -> bool:
	if tick % PERIOD != 0 or not _active(roster.reserve):
		return false
	_observe_line(roster.opposition.troop, roster.line.troop)
	var next := _choose(tick, roster.opposition, roster.reserve, roster.line, roster.support, body)
	if next == Plan.FLANK:
		var safe := arena.grow(-body * 0.55)
		waypoint = waypoint.clamp(safe.position, safe.end)
		var guards: LegionRegiment = roster.line.troop
		if absf(guards.facing.orthogonal().dot(waypoint - guards.center)) < body * 2:
			next = Plan.COMMIT
	if next == Plan.PATCH:
		if _samples < CONFIRM or roster.reserve.troop.engaged_count > 0:
			return false
		if plan == Plan.PATCH and _sector != _supported and tick - _changed < 36:
			return false
		var front: LegionRegiment = roster.opposition.troop
		# 预备队内侧列对齐主阵外侧列，先接住侧翼，避免挤入完好内列。中路仍对准队心。
		var edge := 0.5 * (front.columns - 1) * front.stats.march_spacing.x
		var relief: LegionRegiment = roster.reserve.troop
		var half_width := 0.5 * (relief.columns - 1) * relief.stats.march_spacing.x
		support_point = front.center + front.facing.orthogonal() * float(_sector - 1) * (edge + half_width)
		if plan == Plan.PATCH and _sector == _supported:
			return false
		_supported = _sector
	elif next == plan:
		return false
	plan = next
	_changed = tick
	var event := {"tick": tick, "plan": Plan.keys()[plan]}
	if plan == Plan.PATCH:
		event["sector"] = _sector
	history.append(event)
	return true

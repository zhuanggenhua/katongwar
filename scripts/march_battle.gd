extends GFSystem
## 一场东门近战。地面 X/Z 与旧战斗的 Vector2 之间只有这一处单位换算。
const Commander := preload("res://scripts/march_commander.gd")
var commander := Commander.new()
const PX := 21.5
const STEP := 1.0 / 60.0
const CENTER_Z := 2.5 # 城外独立会战的场地中线。
const ARENA := Rect2(19.0, CENTER_Z - 10.8, 29.0, 21.6)
const CELL := 135.0
# 指挥 AI 的观察区尺度与单兵半径无关。
const SECTOR_UNIT := 38.5
const Wing := preload("res://scripts/march_wing.gd")
const Deployment := preload("res://scripts/march_deployment.gd")
const Order := Wing.Order
const MODES := Deployment.MODES
const RESERVE_CONFIRM_TICKS := 22
const BOUNDS := Rect2(ARENA.position * PX, ARENA.size * PX)
var roster := Deployment.new()

class Play extends GFState:
	var simulate: Callable
	func update(_delta: float) -> void:
		simulate.call()

var phase := GFStateMachine.new()
var actors: Array[LegionSoldier] = []
var wings: Array[Wing] = []
var combat := BattleCombat.new(null)
var frame := 0
var scenario := 0
var winner := -1
var hits := [0, 0]
var blocks := 0
var first_hit := -1
var flanks := 0
var last_order := 0
var _reserve_ordered := false
var _line_contact := -1
var _postgame := 0.0
var _reservations: Array[Vector3] = [] # 预留位置 xy 和申请者半径 z
var peak_attackers := 0
var shared_hits := 0
var _accumulator := 0.0
class PendingOrder:
	var id: int
	var wing: Wing
	var order: Wing.Order
	var point: Vector2

var _pending: Array[PendingOrder] = []
var _grid := {}
var _intent: Array[Vector2] = []
var _contacts := {}

var _index := {}
var _left: Array[int] = []
var _right: Array[int] = []
var _yield: Array[float] = []
var _stride: Array[float] = []
# 同队局部动摇，独立于原有全军士气。0 稳定、1 最容易失位。
var _strain: Array[float] = []
var _shove: Array[Vector2] = []
var _serial := 0
var _side: Array[int] = []

func init() -> void:
	var battle := Play.new()
	battle.simulate = _step
	phase.add_state(&"battle", battle)
	phase.add_state(&"paused", GFState.new())
	phase.add_state(&"finished", GFState.new())
	combat.strike_resolved.connect(_resolved)

func deploy(field: Node2D, mode: int, groups: Array[Deployment.Group] = []) -> bool:
	if mode < 0 or mode >= MODES.size() or not wings.is_empty():
		return false
	if groups.is_empty():
		groups = Deployment.preset(mode)
	if not Deployment.valid(groups):
		return false
	scenario = mode
	for spec in groups:
		_deploy(field, spec)
	if roster.reserve != null:
		roster.opposition.preferred = roster.line.troop.id
	phase.start(&"battle")
	return true

func _deploy(field: Node2D, spec: Deployment.Group) -> void:
	var w := Wing.new()
	w.bounds = BOUNDS
	w.withdraw_distance = 2.0 * PX
	var r := w.troop
	r.id = wings.size()
	r.team = spec.team
	r.stats = spec.stats
	r.facing = spec.front
	r.desired_facing = spec.front
	r.columns = spec.files
	r.travel_columns = spec.files
	r.initial_count = spec.count
	r.layout_count = spec.count
	r.center = (spec.at + Vector2(0, CENTER_Z)) * PX
	r.destination = r.center
	w.home = r.center
	w.anchor = r.center
	w.count = spec.count
	w.order = spec.initial
	wings.append(w)
	roster.bind_group(spec, w)
	for i in spec.count:
		var a := r.stats.visual_scene.instantiate() as LegionSoldier
		var hp: float = spec.prepare_member.call(a, i) if spec.prepare_member.is_valid() else INF
		field.add_child(a)
		a.initialize(r, w.anchor + Wing.offset(r, i), i, hp)
		a.strike_ready.connect(_strike)
		r.soldiers.append(a)
		_index[a] = actors.size()
		_yield.append(1.0)
		_shove.append(Vector2.ZERO)
		_strain.append(0.0)
		_stride.append(0.0)
		actors.append(a)
		_intent.append(Vector2.ZERO)
		_side.append(1 if i % spec.files >= spec.files / 2.0 else -1)

func _limit(p: Vector2) -> Vector2:
	return p.clamp(ARENA.position * PX, ARENA.end * PX)

func command(index: int, order: Wing.Order, point := Vector2.ZERO) -> void:
	if index < 0 or index >= wings.size() or winner >= 0:
		return
	var w := wings[index]
	if w.troop.team != 0 or not w.can_order() or order not in Order.values() or not point.is_finite():
		return
	if w == roster.support:
		_reserve_ordered = true
	_serial += 1
	var entry := PendingOrder.new()
	entry.id = _serial
	entry.wing = w
	entry.order = order
	entry.point = point * PX
	_pending.append(entry)

func _execute(w: Wing, order: Wing.Order, point := Vector2.ZERO, preferred := -1) -> bool:
	if not w.can_order():
		return false
	w.issue(order, point, preferred)
	return true

func _direct_enemy() -> void:
	if roster.reserve == null or not commander.update(frame, roster, BOUNDS, SECTOR_UNIT):
		return
	match commander.plan:
		Commander.Plan.WAIT:
			_execute(roster.reserve, Order.HOLD)
		Commander.Plan.FLANK, Commander.Plan.RETURN:
			_execute(roster.reserve, Order.MOVE, commander.waypoint)
		_:
			var target := roster.support if commander.plan == Commander.Plan.SCREEN else roster.line
			_execute(roster.reserve, Order.ADVANCE, Vector2.ZERO, target.troop.id)

func _orders() -> void:
	# 回调中插入的指令下一步再生效。
	var batch := _pending
	_pending = []
	for entry in batch:
		if _execute(entry.wing, entry.order, entry.point):
			last_order = entry.id

func toggle_pause() -> void:
	if winner < 0:
		phase.change_state(&"paused" if phase.current_state_name == &"battle" else &"battle")

func physics_tick(delta: float) -> void:
	if phase.current_state_name == &"finished" and _postgame < 2.0:
		_postgame += delta
		for a in actors:
			a.step_visual(delta)
	if phase.current_state_name != &"battle":
		return
	_accumulator += delta
	while _accumulator + 0.0000001 >= STEP and phase.current_state_name == &"battle":
		_accumulator -= STEP
		phase.update(STEP)

func _formation(w: Wing) -> void:
	var patch := w == roster.reserve and commander.plan == Commander.Plan.PATCH
	w.advance(wings, STEP, commander.support_point if patch else Vector2.INF)

func _cell(p: Vector2) -> Vector2i:
	return Vector2i((p / CELL).floor())

func _snapshot() -> void:
	_grid.clear()
	for w in wings:
		var r := w.troop
		var sum := Vector2.ZERO
		w.count = 0
		for a in r.soldiers:
			if not a.alive:
				continue
			sum += a.position
			w.count += 1
			a.simulation_position = a.position
			var key := _cell(a.position)
			if not _grid.has(key):
				_grid[key] = []
			_grid[key].append(a)
		if w.count > 0:
			r.center = sum / w.count
		if w.count != r.layout_count:
			Wing.close_files(r)
			r.layout_count = w.count

func _neighbours(a: LegionSoldier, span := 1) -> Array[LegionSoldier]:
	var near: Array[LegionSoldier] = []
	var k := _cell(a.simulation_position)
	for x in range(k.x - span, k.x + span + 1):
		for y in range(k.y - span, k.y + span + 1):
			var cell := Vector2i(x,y)
			if _grid.has(cell):
				near.append_array(_grid[cell])
	return near

func _focus(a: LegionSoldier, w: Wing, near: Array[LegionSoldier]) -> void:
	var r := w.troop
	if w.order in [Order.FALL_BACK, Order.MOVE]:
		a.set_melee_focus(null)
		return
	var old := a.melee_focus
	var withdrawing := w.order == Order.GIVE_GROUND
	if withdrawing and old != null and r.facing.dot(old.position - a.position) < 0.0:
		a.set_melee_focus(null)
		old = null
	var reach := r.stats.reach
	var leash := CELL * 1.72 if w.order == Order.ADVANCE else reach + 6.0
	if old != null and (not old.alive or old.regiment.routing or a.position.distance_to(old.position) > leash):
		a.set_melee_focus(null)
		old = null
	if a.attack_time > 0.0 or (old != null and a.position.distance_to(old.position) <= reach + 2.0):
		return
	a.melee_scan_delay -= STEP
	if a.melee_scan_delay > 0.0:
		return
	a.melee_scan_delay = 0.08 + a.rhythm * 0.09
	var best := INF
	var chosen: LegionSoldier
	# 接敌前保持整队行进。进入武器外一排以内才允许个人脱队接近，
	# 避免索敌范围随空间网格大小改变，后排隔着队友追人。
	var radius := reach + 6.0
	if w.order == Order.ADVANCE:
		radius = minf(CELL, reach + r.stats.march_spacing.y)
	var candidates := near
	# 阵线已接触后，外翼向敌方边缘收拢。只在当前军团附近扩展搜索。
	if w.order == Order.ADVANCE and w.contact:
		radius = CELL * 1.72
		candidates = _neighbours(a, 2)
	for b in candidates:
		if not b.alive or b.regiment.team == r.team or b.regiment.routing:
			continue
		if withdrawing and r.facing.dot(b.position - a.position) < 0.0:
			continue
		var d := a.position.distance_to(b.position)
		if d > radius:
			continue
		if not w.contact and w.order == Order.ADVANCE and d > reach + 8.0 and r.facing.dot(a.position.direction_to(b.position)) < 0.56:
			continue
		if w.order != Order.ADVANCE and d > reach and b.position.distance_to(w.anchor + Wing.offset(r, a.slot_index)) > reach + 16.0:
			continue
		var crowd := maxi(0, b.incoming_melee - int(old == b))
		# 前两人可在同一目标侧面并肩接战，第三人再为拥堵让位。
		var extra := maxi(0, crowd - 1)
		var score := d + 6.0 * extra * extra - (14.0 if old == b else 0.0)
		if d <= reach:
			score -= 65.0
		if score < best:
			best = score
			chosen = b
	a.set_melee_focus(chosen)

# 坚守需要盾卫身旁仍有同阵士兵。只在起手时锁定正面的支援减伤。
func _attack_damage(a: LegionSoldier, b: LegionSoldier) -> float:
	var damage := a.base_damage
	var line := b.regiment
	if wings[line.id].order != Order.HOLD or line.stats.role != TroopStats.Role.GUARD:
		return damage
	if line.facing.dot(b.position.direction_to(a.position)) <= 0.45:
		return damage
	for ally in _neighbours(b):
		if ally == b or ally.regiment != line:
			continue
		var delta := ally.position - b.position
		var pitch := line.stats.march_spacing
		if absf(delta.cross(line.facing)) <= pitch.x * 1.35 and absf(delta.dot(line.facing)) < pitch.y * .5:
			return damage * 0.70
	return damage

static func clearance(a: LegionSoldier, b: LegionSoldier) -> float:
	return a.regiment.stats.march_radius + b.regiment.stats.march_radius

func _plan(i: int) -> Vector2:
	var a := actors[i]
	var r := a.regiment
	var wing := wings[r.id]
	var near := _neighbours(a)
	_focus(a, wing, near)
	var enemy := a.melee_focus
	var goal := wing.anchor + Wing.offset(r, a.slot_index)
	a.melee_in_contact = false

	if enemy != null and enemy.alive:
		var to_enemy := enemy.position - a.position
		var gap := to_enemy.length()
		var n := to_enemy.normalized()
		if gap <= r.stats.reach + 0.01:
			r.engaged_count += 1
			a.melee_in_contact = true
			a.melee_windup -= STEP
			if a.cooldown <= 0.0 and a.attack_time <= 0.0 and a.hit_time <= 0.0 and a.melee_windup <= 0.0:
				a.begin_attack(enemy, _attack_damage(a, enemy), false)
			goal = a.position
		elif not wing.contact or a.slot_index < 2 * r.columns:
			# 接战后仅前两排主动找攻击位。深排随原列补位，敌人进入射程时仍可直接出手。
			goal = enemy.position - n * (r.stats.reach - 3.0)
			# 沿用行军阵距。只争取有空间的真实攻击位，不把整列后排强行往两翼拨。
			if wing.order == Order.ADVANCE and gap < r.stats.reach + r.stats.march_spacing.y and gap > r.stats.reach + 9.0:
				goal = _reserve(enemy, n, a, near, i)
	var speed := r.stats.speed * a.move_scale * (1.21 if r.routing or r.running or r.team == 1 else 0.95)
	if wing.order == Order.GIVE_GROUND:
		# 全队沿原正面的反向同步移位，不追击、不换列，仍可向身前出手。
		speed = r.stats.speed * Wing.WITHDRAW_SPEED
	var desired := wing.momentum if wing.order == Order.GIVE_GROUND else ((_limit(goal) - a.position) * 6.0).limit_length(speed)
	var pressure := Vector2.ZERO
	var press := a.melee_in_contact and wing.order == Order.ADVANCE and r.stats.role != TroopStats.Role.SPEAR
	var forward := a.position.direction_to(enemy.position) if press else Vector2.ZERO
	# 在硬碰撞前减掉压向同伴的分量。既能沿切线绕行，也不会把前排推走。
	for b in near:
		if b == a or b.regiment.team != r.team:
			continue
		var offset := b.position - a.position
		if offset.length_squared() > 58.0 * 58.0:
			continue
		# 同队按阵位同步起步时，前排上一帧的静止速度不能给后排限速。
		# 仅略过同步平移的预判刹车。偏离阵位、阻挡、索敌与硬碰撞仍按原规则处理。
		if b.regiment == r and enemy == null and b.melee_focus == null and not wing.contact:
			var expected := Wing.offset(r, b.slot_index) - Wing.offset(r, a.slot_index)
			if offset.distance_squared_to(expected) < 0.01 and a.velocity.distance_squared_to(b.velocity) < 0.01:
				continue
		var axis := offset.normalized()
		var spacing := clearance(a,b)
		# 紧贴在背后的同阵士兵提供有限推进。两边支撑相当时抵消。
		if press and b.regiment == r and axis.dot(forward) < -0.70:
			pressure += forward * (1.0 - smoothstep(spacing, 58.0, offset.length())) * 9.0
		var free := maxf(0.0, offset.length() - spacing)
		var approach := (desired - b.velocity).dot(axis)
		desired -= axis * clampf(approach - free * 8.0, 0.0, maxf(0.0,desired.dot(axis)))
	if wing.order != Order.GIVE_GROUND and (a.attack_time > 0.0 or a.melee_in_contact):
		desired = pressure.limit_length(9.0) * (1.0 - _strain[i])
	if a.alive and a.hit_time > 0.0:
		desired *= 0.32
	return a.velocity.move_toward(desired, speed * 10.0 * STEP)

# 同一目标可以有多名攻击者。只有能容纳角色的接触位置才可认领。
func _reserve(enemy: LegionSoldier, heading: Vector2, a: LegionSoldier, near: Array[LegionSoldier], index: int) -> Vector2:
	# 用一个身位作为接敌圆上的弦长。枪兵伸得远，也不需要向两侧额外展开。
	var radius := maxf(clearance(a,enemy), a.regiment.stats.reach - 2.0)
	var step := 2.0 * asin(a.regiment.stats.march_radius / radius)
	for slot: int in [0, 1, -1, 2, -2, 3, -3]:
		var arc := slot * step
		if absf(arc) > PI * 0.6:
			break
		var pos := enemy.position - heading.rotated(arc * _side[index]) * radius
		if _limit(pos) != pos:
			continue
		var free := true
		for b in near:
			if b == a or b == enemy:
				continue
			var gap := clearance(a,b)
			if b.position.distance_squared_to(pos) < gap * gap * 0.96:
				free = false
				break
		if free:
			for occupied in _reservations:
				var gap := a.regiment.stats.march_radius + occupied.z
				if Vector2(occupied.x,occupied.y).distance_squared_to(pos) < gap * gap * 0.96:
					free = false
					break
		if free:
			_reservations.append(Vector3(pos.x,pos.y,a.regiment.stats.march_radius))
			return pos
	return a.position

# 用地面距离保护角色主体，武器可越过接触线。镜头不参与碰撞。
func _yield_factor(a: LegionSoldier) -> float:
	if a.regiment.routing:
		return 1.2
	if wings[a.regiment.id].order == Order.HOLD:
		return 0.20
	if a.attack_time > 0 or a.melee_in_contact:
		return 0.32
	return 1.0

func _separate() -> void:
	# 一步内复用局部配对。按出生序只收一次，补位换槽不改变处理顺序。
	_left.clear()
	_right.clear()
	for i in actors.size():
		var a := actors[i]
		if not a.alive:
			continue
		_strain[i] = maxf(0.0, _strain[i] - a.regiment.stats.cohesion_recovery * a.recovery_scale * STEP)
		_yield[i] = _yield_factor(a) * (1.0 + _strain[i]) / a.regiment.stats.body_mass
		for b in _neighbours(a):
			var j: int = _index[b]
			if j <= i or a.position.distance_squared_to(b.position) > 56.0 * 56.0:
				continue
			_left.append(i)
			_right.append(j)

	# 多轮交替处理链式挤压，让被墙边或邻兵挡住的一侧把余量还给另一侧。
	for sweep in 5:
		var worst := 0.0
		for k in _left.size():
			var pair := k if sweep % 2 == 0 else _left.size() - k - 1
			var i := _left[pair]
			var j := _right[pair]
			var a := actors[i]
			var b := actors[j]
			var d := b.position - a.position
			var gap := clearance(a,b)
			if d.length_squared() >= gap * gap:
				continue
			var distance := d.length()
			var n := d / distance if distance > 0.001 else Vector2.RIGHT
			var penetration := gap - distance
			worst = maxf(worst, penetration)
			var share := _yield[i] / (_yield[i] + _yield[j])
			var p := a.position
			var q := b.position
			a.position = _limit(p - n * penetration * share)
			b.position = _limit(q + n * (penetration - (p - a.position).dot(n)))
			var rest := penetration - (p - a.position + b.position - q).dot(n)
			if rest > 0.001:
				a.position = _limit(a.position - n * rest)
			# 消掉迎面速度，保留切向移动，下一步不再重复冲进队友身体。
			var closing := maxf(0.0, (a.velocity - b.velocity).dot(n))
			a.velocity -= n * minf(maxf(a.velocity.dot(n), 0.0), closing)
			b.velocity += n * minf(maxf(-b.velocity.dot(n), 0.0), closing)
		if worst < 0.06:
			break

func _step() -> void:
	frame += 1
	_snapshot()
	if roster.support != null and not _reserve_ordered:
		# 先确认主力交战。若玩家脱离战线，下一次接触重新计时。
		if roster.line.troop.engaged_count == 0 or roster.line.troop.routing or roster.line.count == 0:
			_line_contact = -1
		elif _line_contact >= 0 and frame - _line_contact >= RESERVE_CONFIRM_TICKS:
			command(roster.support.troop.id, Order.ADVANCE)
	_orders()
	_direct_enemy()
	_reservations.clear()
	for w in wings:
		_formation(w)
	for i in actors.size():
		if actors[i].alive:
			_intent[i] = _plan(i)
	for i in actors.size():
		var a := actors[i]
		if a.alive:
			a.velocity = _intent[i]
			a.position = _limit(a.position + (a.velocity + _shove[i]) * STEP)
			_shove[i] *= 0.83
	_separate()
	for a in actors:
		var travel := a.position - a.simulation_position
		# 冲击与被挤开的位移不触发跑步，避免贴身时快速切换朝向与动作。
		var i: int = _index[a]
		var stride := maxf(0.0, travel.dot(a.velocity.normalized())) if a.alive else 0.0
		_stride[i] = lerpf(_stride[i], stride, 0.30)
		a.moving = a.alive and _stride[i] > (0.19 if a.moving else 0.40)
		a.step_battle(STEP)
	_contacts.clear()
	for a in actors:
		if a.alive and a.attack_time > 0.0 and a.attack_target != null:
			var b := a.attack_target
			_contacts[b] = int(_contacts.get(b, 0)) + 1
			peak_attackers = maxi(peak_attackers, _contacts[b])
	combat.apply_ready_strikes()
	var active := [0, 0]
	for w in wings:
		if not w.troop.routing:
			active[w.troop.team] += w.troop.living_count()
	if active[0] == 0 or active[1] == 0:
		winner = 2 if active[0] == active[1] else int(active[0] == 0)
		for a in actors:
			a.set_melee_focus(null)
			a.finish_battle(a.regiment.team == winner)
		phase.change_state(&"finished")

func _strike(strike: LegionStrike) -> void:
	var a := strike.attacker
	var b := strike.target
	if not a.alive or a.regiment.routing or not b.alive or a.regiment.team == b.regiment.team:
		return
	if a.position.distance_to(b.position) > a.regiment.stats.reach + 5.0:
		return
	combat.queue_strike(strike)

func _braced(a: LegionSoldier, source: Vector2) -> bool:
	var r := a.regiment
	if r.routing or wings[r.id].order != Order.HOLD or r.facing.dot(a.position.direction_to(source)) < 0.6:
		return false
	for ally in _neighbours(a):
		if ally == a or not ally.alive or ally.regiment != r:
			continue
		var offset := ally.position - a.position
		var behind := -offset.dot(r.facing)
		var pitch := r.stats.march_spacing
		if behind >= pitch.y * .60 and behind <= pitch.y * 1.35 and absf(offset.cross(r.facing)) < pitch.x * .50:
			return true
	return false

func _shock(b: LegionSoldier, hit: LegionSoldier.HitResult) -> void:
	if hit.killed:
		# 只影响相邻一圈（含斜邻），阵距缩小时不能越过整排传到第二圈。
		var neighbour_sq := b.regiment.stats.march_spacing.length_squared() * 1.10
		for ally in _neighbours(b):
			if ally.alive and ally != b and ally.regiment == b.regiment and ally.position.distance_squared_to(b.position) <= neighbour_sq:
				var j: int = _index[ally]
				_strain[j] = minf(1.0, _strain[j] + 0.55)
	elif hit.flank or hit.broken:
		var i: int = _index[b]
		_strain[i] = minf(1.0, _strain[i] + 0.45)

func _resolved(strike: LegionStrike, hit: LegionSoldier.HitResult) -> void:
	hits[strike.attacker.regiment.team] += 1
	if roster.support != null and not _reserve_ordered and _line_contact < 0:
		var front := [roster.line.troop, roster.opposition.troop]
		if strike.attacker.regiment in front and strike.target.regiment in front:
			_line_contact = frame
	# 力度取决于这次结算；叠加有上限，避免群攻把纸片人弹飞。
	var b := strike.target
	_shock(b, hit)
	if b.alive:
		var i: int = _index[b]
		var force := 10.0 if hit.blocked else (46.0 if hit.flank else 32.0)
		force *= (1.0 + _strain[i]) / b.regiment.stats.body_mass * b.impact_scale
		if _braced(b, strike.attacker.position):
			force /= b.regiment.stats.brace_factor
		_shove[i] = (_shove[i] + strike.attacker.position.direction_to(b.position) * force).limit_length(52.0)
	if int(_contacts.get(strike.target, 0)) >= 2:
		shared_hits += 1
	if first_hit == -1:
		first_hit = frame
	blocks += int(hit.blocked)
	flanks += int(hit.flank)

func dispose() -> void:
	phase.dispose()
	_pending.clear()
	_contacts.clear()
	_grid.clear()
	for a in actors:
		if is_instance_valid(a):
			a.set_melee_focus(null)
			a.cancel_attack()
	for w in wings:
		w.troop.soldiers.clear()
	_index.clear()
	actors.clear()
	wings.clear()
	roster = null
	super.dispose()

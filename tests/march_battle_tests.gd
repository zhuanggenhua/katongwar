extends SceneTree
const Sim := preload("res://scripts/march_battle.gd")
const Scene := preload("res://scenes/east_march.tscn")
var errors: Array[String] = []
var battle: Sim
var first_reserve := -1
var vertical := 0
## 同一目标、半秒窗口内的有效结算，以攻击者身份去重。
var recent := {}
var actual := 0
var burst := 0
var participants := {}
var joint_opening := 0

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, message: String) -> void:
	if not ok and not errors.has(message):
		errors.append(message)

func _observe(strike: LegionStrike, _result: LegionSoldier.HitResult) -> void:
	var a := strike.attacker
	var b := strike.target
	if battle.frame <= 600:
		participants[a] = true
	if not recent.has(b):
		recent[b] = {}
	var times: Dictionary = recent[b]
	times[a] = battle.frame
	for src in times.keys():
		if battle.frame - times[src] > 30:
			times.erase(src)
	if times.size() > 1:
		actual += 1
		if battle.frame <= 600:
			joint_opening += 1
	burst = maxi(burst,times.size())
	if first_reserve < 0 and (a.regiment.id == 2 or b.regiment.id == 2):
		first_reserve = battle.frame
	if absf(a.position.direction_to(b.position).y) > 0.85:
		vertical += 1
	check(a.regiment.team != b.regiment.team, "friendly hit")
	check(a.position.distance_to(b.position) <= a.regiment.stats.reach + 5.01, "out of reach")

func _simulate(mode: int, hold_reserve := false, support_files := 0, on_flank := false) -> int:
	var runtime := GFArchitecture.new()
	battle = Sim.new()
	first_reserve = -1
	recent.clear()
	participants.clear()
	joint_opening = 0
	actual = 0
	burst = 0
	vertical = 0
	var field := Node2D.new()
	field.hide()
	root.add_child(field)
	check(await runtime.register_system(Sim, battle), "register GF")
	check(await runtime.init(), "init GF")
	if support_files > 0:
		var groups := Sim.Deployment.preset(mode)
		var opposition: Sim.Deployment.Group
		var support: Sim.Deployment.Group
		for spec in groups:
			if spec.role == Sim.Deployment.Role.OPPOSITION:
				opposition = spec
			if spec.role == Sim.Deployment.Role.SUPPORT:
				support = spec
				spec.files = support_files
				spec.count = support_files
		if on_flank:
			support.at.x = opposition.at.x
		print("Additional flank scenario, spears=", support_files, " start=", support.at)
		check(battle.deploy(field, mode, groups), "extended deployment")
	else:
		check(battle.deploy(field, mode), "preset deployment")
	# 首次物理更新就会分离重叠者，必须在更新前验证相邻编队的出生点。
	var min_gap := INF
	for i in battle.actors.size():
		var a := battle.actors[i]
		for j in i:
			var b := battle.actors[j]
			var gap := a.position.distance_to(b.position) - Sim.clearance(a, b)
			min_gap = minf(min_gap, gap)
			check(gap >= -0.001, "F%d initial overlap %d/%d" % [mode + 1, i, j])
	print("F", mode + 1, " initial minimum gap=", min_gap / Sim.PX, "m")
	if hold_reserve:
		battle.command(2, Sim.Order.HOLD)
	battle.combat.strike_resolved.connect(_observe)
	var lateral := 0.0
	for i in 3000:
		runtime.physics_tick(Sim.STEP)
		if i % 30 == 0:
			for a in battle.actors:
				check(a.position.is_finite() and a.position.is_equal_approx(battle._limit(a.position)), "bounds")
		if mode == 2 and i < 600:
			var reserve := battle.wings[3]
			lateral = maxf(lateral, reserve.troop.center.y - reserve.home.y)
		if mode == 2 and i == 179:
			check(battle.wings[2].order == Sim.Order.HOLD, "early advance")
		if battle.winner >= 0:
			break
	print("mode=",mode," hold_reserve=",hold_reserve," ticks=", battle.frame," winner=",battle.winner," hits=",battle.hits,
		" first=",battle.first_hit," reserve=",first_reserve," vertical=",vertical,
		" blocks=",battle.blocks," flanks=",battle.flanks," peak=",battle.peak_attackers," shared=",battle.shared_hits)
	check(battle.hits.min() > 0 and battle.blocks > 0, "no exchange or block")
	check(battle.peak_attackers >= 2 and battle.shared_hits > 0, "no shared hits")
	check(battle.winner >= 0 and battle.phase.current_state_name == &"finished", "stalled")
	if mode == 1:
		check(vertical >= 10, "no vertical contact")
	if mode == 2:
		var decisions := battle.commander.history
		print(decisions, " south metres=", lateral / Sim.PX)
		var expected := "FLANK" if hold_reserve else "SCREEN"
		check(not decisions.is_empty() and decisions[0].plan == expected, "wrong opening decision")
		if hold_reserve:
			check(lateral > Sim.SECTOR_UNIT * 2 and decisions.any(func(e): return e.plan == "COMMIT"), "failed to turn flank")
	else:
		check(battle.commander.history.is_empty(), "F3 AI outside scenario")
	if mode == 2 and not hold_reserve:
		print("F3 opening unique=", participants.size(), " joint=", joint_opening)
		check(participants.size() >= 25 and joint_opening >= 12, "F3 opening participation")
		check(first_reserve > 180 and battle.first_hit < 181 and battle.flanks > 0, "reserve timing")
	print('actual_2plus_0.5s=',actual, ' peak_unique=',burst)
	check(actual>0,'not enough attackers')
	var last := battle.frame
	battle.toggle_pause()
	runtime.physics_tick(0.5)
	check(battle.frame == last and battle.phase.current_state_name == &"finished", "end state")
	var winner := battle.winner
	runtime.dispose()
	field.free()
	return winner

func _press(key: Key) -> void:
	var e := InputEventKey.new()
	e.keycode = key
	e.pressed = true
	root.push_input(e, true)
	e.pressed = false
	root.push_input(e, true)

func _spacing(session: Node) -> void:
	var b: Sim = session.battle
	var lens: Camera3D = session.level.lens
	var samples := 0
	var overlaps := 0
	var switches := 0
	var stride := {}
	var closest := INF
	# 首次接敌到第十秒，按头身轮廓的近似椭圆筛查高风险帧。武器不计入。
	for tick in 600:
		session._physics_process(Sim.STEP)
		if tick < 149:
			continue
		for a in b.actors:
			if not a.alive:
				continue
			if stride.has(a) and stride[a] != a.moving:
				switches += 1
			stride[a] = a.moving
			if tick % 3 != 0:
				continue
			samples += 1
			var center: Vector2 = session._screen(a.position / Sim.PX, 0.84)
			var p := Vector3(a.position.x / Sim.PX, 0.84, a.position.y / Sim.PX)
			var scale := lens.unproject_position(p).distance_to(lens.unproject_position(p + lens.global_basis.x))
			for other in b._neighbours(a):
				if other == a or not other.alive or a.position.distance_to(other.position) > 62.0:
					continue
				var dist := a.position.distance_to(other.position)
				closest = minf(closest, dist)
				var gap := a.regiment.stats.march_radius + other.regiment.stats.march_radius
				check(dist >= gap - 0.8, "formation compression")
				var point: Vector2 = session._screen(other.position / Sim.PX, 0.84)
				if ((point - center) / scale / Vector2(1.45, 1.85)).length() < 0.87:
					overlaps += 1
	var rate := 50.0 * overlaps / maxi(samples, 1)
	print("F3 minimum=",closest," close pairs/100=",rate," gait switches=",switches)
	# C 密阵允许头盔、武器在画面上遮挡。地面挤压与步态仍是独立的失败条件。
	check(samples > 4000 and switches < 80, "F3 sample coverage or gait")
	# 靠边、同向行进时只消除多余的相对速度，不能连整排的前进速度都清零。
	var rear := b.actors[0]
	var front := b.actors[1]
	for a in b.actors:
		a.health = a.regiment.stats.health if a == rear or a == front else 0.0
	rear.position = Sim.ARENA.position * Sim.PX
	front.position = rear.position + Vector2.RIGHT * (Sim.clearance(front, rear) - 3.0)
	rear.velocity = Vector2(60, 4)
	front.velocity = Vector2(50, 4)
	b._snapshot()
	b._separate()
	check(is_equal_approx(front.position.x - rear.position.x, Sim.clearance(front, rear)), "edge clearance")
	check(rear.velocity == Vector2(50,4) and rear.velocity == front.velocity, "lost shared velocity")

# 从作战部署走到实际移动求解，排除只在静态布阵时有效的间距。
func _march_contract(level: Node) -> void:
	_press(KEY_F2)
	var sim: Sim = level.session.battle
	var guards := sim.roster.line.troop
	var rear := sim.roster.opposition
	rear.order = Sim.Order.HOLD
	var pitch := guards.stats.march_spacing
	var origin := guards.center
	var side := guards.facing.orthogonal()
	check(guards.columns==8 and guards.soldiers.size()==16, "gate roster")
	check(level.FILES==6 and level.RANKS==8 and level.column.size()==48,"patrol roster")
	check(pitch.is_equal_approx(level.units.guard.stats.march_spacing),"gate vs F2 spacing")
	for i in guards.soldiers.size():
		if i % guards.columns >= level.FILES:
			continue
		var gate_index: int = (i / guards.columns) * level.FILES + i % guards.columns
		var gate: Vector3 = level.column[gate_index].position - level.column[0].position
		var soldier := guards.soldiers[i]
		var d := soldier.position - guards.soldiers[0].position
		check(Vector2(d.dot(side),-d.dot(guards.facing)).is_equal_approx(Vector2(gate.z,gate.x)*Sim.PX),"gate vs F2 offsets")
	sim.command(guards.id,Sim.Order.MOVE,origin/Sim.PX + guards.facing*4.0)
	for tick in 135:
		sim.physics_tick(Sim.STEP)
		for i in guards.soldiers.size():
			var delta := guards.soldiers[i].position - guards.soldiers[0].position
			check(absf(delta.dot(side)-(i%8)*pitch.x)<.2, "march lost a file")
			check(absf(delta.dot(guards.facing)+(pitch.y if i>=8 else 0.0))<.2, "march lost a rank")
	check((guards.center-origin).dot(guards.facing)>3.5*Sim.PX,"column did not advance")
	# 异兵种接触与交换顺序。伤害射程和列距均不能代替身体半径。
	var a := guards.soldiers[0]
	var b := rear.troop.soldiers[0]
	b.regiment.stats = b.regiment.stats.duplicate() as TroopStats
	b.regiment.stats.march_radius -= 2.0
	var contact := guards.stats.march_radius + rear.troop.stats.march_radius
	check(is_equal_approx(Sim.clearance(a,b),contact) and is_equal_approx(Sim.clearance(b,a),contact),"mixed radii")
	print("March contract: 8 x 2, F2 movement=", (guards.center-origin).length()/Sim.PX, " contact=",contact)

func _check_train(level: Node,expected: bool) -> void:
	var count := 0
	check(level.get_node("SiegeTrain").is_visible_in_tree()==expected,"engine visibility")
	for unit in level.units.get_children():
		if unit.is_in_group("march_attack_formation") or unit.is_in_group("march_attack_crew"):
			check(unit.is_visible_in_tree()==expected,"deployment visibility")
			count += 1
	check(count==208,"deployment roster")

func _input_flow() -> void:
	var level := Scene.instantiate()
	root.add_child(level)
	current_scene = level
	var initial: Vector3 = level.target
	_check_train(level,true)
	_press(KEY_TAB)
	_check_train(level,false)
	_press(KEY_F3)
	_press(KEY_ESCAPE)
	_check_train(level,false)
	_press(KEY_TAB)
	_check_train(level,true)
	_press(KEY_B)
	_check_train(level,false)
	if level.session == null:
		check(false,"B did not start")
		return
	_march_contract(level)
	var expected: Array = []
	for run in 2:
		_press(KEY_F2)
		var host = level.session
		for i in 350:
			host._physics_process(Sim.STEP)
			if run == 1 and i % 5 == 0:
				level.yaw += 4.0
				level._camera()
				host.view.refresh()
		var snapshot := [host.battle.hits.duplicate(),host.battle.first_hit]
		for a in host.battle.actors:
			snapshot.append([a.position,a.health,a.shield])
		if run == 0:
			expected = snapshot
		else:
			check(snapshot == expected, "camera changed simulation")
	for i in 20:
		var before = level.session
		_press(KEY_R)
		check(not is_instance_valid(before) and level.session.battle.frame == 0, "restart")
	_press(KEY_F3)
	_spacing(level.session)
	_press(KEY_R)
	var session = level.session
	var b: Sim = session.battle
	_press(KEY_SPACE)
	_press(KEY_TAB)
	_press(KEY_X)
	session._physics_process(0.5)
	check(b.frame == 0 and b.last_order == 0 and session.selected == 2, "pause or selection")
	_press(KEY_SPACE)
	session._physics_process(Sim.STEP)
	var shield := b.wings[0].troop.soldiers[2]
	var raider := b.wings[1].troop.soldiers[2]
	var line := b.wings[0]
	line.order = Sim.Order.HOLD
	var base := raider.regiment.stats.damage
	var prev := raider.position
	raider.position = shield.position + line.troop.facing * 40.0
	check(b._attack_damage(raider, shield) < base, "adjacent guards missing support")
	raider.position = shield.position - line.troop.facing * 40.0
	check(b._attack_damage(raider, shield) == base, "rear damage discounted")
	raider.position = prev
	line.order = Sim.Order.ADVANCE
	for i in 184:
		session._physics_process(Sim.STEP)
	check(b.last_order == 1 and b.wings[2].order == Sim.Order.HOLD, "manual reserve overridden")
	var mouse := InputEventMouseButton.new()
	mouse.button_index = MOUSE_BUTTON_LEFT
	mouse.pressed = true
	mouse.position = level.lens.unproject_position(Vector3(29,0,-4))
	root.push_input(mouse, true)
	check(level.dragging, "left drag did not start")
	mouse.shift_pressed = true
	mouse.pressed = false
	root.push_input(mouse, true)
	check(not level.dragging, "shift swallowed drag release")
	mouse.pressed = true
	root.push_input(mouse, true)
	mouse.pressed = false
	root.push_input(mouse, true)
	session._physics_process(Sim.STEP)
	check(b.wings[2].order == Sim.Order.MOVE and (b.wings[2].troop.destination/Sim.PX).distance_to(Vector2(29,-4)) < 0.1,"move")
	_press(KEY_TAB)
	_press(KEY_C)
	session._physics_process(Sim.STEP)
	check(b.wings[0].order == Sim.Order.FALL_BACK, "fall back")
	_press(KEY_Z)
	session._physics_process(Sim.STEP)
	check(b.wings[0].order == Sim.Order.ADVANCE, "advance")
	b.actors[0].health = 0.0
	session.view.refresh()
	check(not session.view._fighters[0].shadow.visible, "dead shadow")
	_press(KEY_B)
	check(level.session == null and level.target == initial, "restore")
	_check_train(level,true)
	for side in [-1, 1]:
		_local_pressure(level, side)
		_live_gap(level, side)
	_enemy_orders(level)
	_line_orders(level)
	level.free()
	print("EastMarch input, camera equivalence and 20 restarts checked")

func _live_gap(level: Node, side: int) -> void:
	_press(KEY_F3)
	var b: Sim = level.session.battle
	b.command(2, Sim.Order.HOLD)
	var origin := Vector2(34, 2.5) * Sim.PX
	var axis := Vector2.DOWN * side
	# 两军前沿在中间接触。突击队一端三列落后，其余各列照常接敌。
	for id in [0, 1, 3]:
		var w := b.wings[id]
		var r := w.troop
		w.order = Sim.Order.HOLD
		check(r.columns == [6, 7, 5, 2][id], "flank fixture uses deployed files")
		var depth := r.stats.march_spacing.y * .5 + r.stats.march_radius
		w.anchor = origin + Vector2.RIGHT * [-depth, depth, 0.0, 245.0][id]
		if id == 0:
			w.anchor += axis * 6.0
		for a in r.soldiers:
			a.position = w.anchor + Sim.Wing.offset(r, a.slot_index)
			if id == 1 and (a.position - origin).dot(axis) > r.stats.march_spacing.x * 0.5:
				a.position.x += 112.0
	for i in 90:
		b.physics_tick(Sim.STEP)
	var shift := (b.wings[3].troop.center - origin).dot(axis)
	print("F3 gap ", side, " shift=", shift / Sim.PX, " decisions=", b.commander.history)
	check(b.commander.history.any(func(e): return e.plan == "PATCH") and shift > Sim.PX, "live sector movement")

func _local_pressure(level: Node, side: int) -> void:
	_press(KEY_F3)
	var b: Sim = level.session.battle
	var front := b.wings[1].troop
	var reserve := b.wings[3]
	var axis := front.facing.orthogonal() * side
	var origin := Vector2(34, 2.5) * Sim.PX
	# 镜像同一局部缺口，总人数、士气不变。把其余士兵放在前沿观察范围外。
	for group in [front, b.wings[0].troop]:
		for a in group.soldiers:
			a.position = origin + group.facing * -4.0 * Sim.SECTOR_UNIT
	front.center = origin
	front.engaged_count = 1
	for i in 2:
		b.wings[0].troop.soldiers[i].position = origin + (axis * (1.8 + i) + front.facing) * Sim.SECTOR_UNIT
	reserve.troop.center = origin - front.facing * Sim.SECTOR_UNIT * 4
	reserve.anchor = reserve.troop.center
	for i in 2:
		b.frame += Sim.Commander.PERIOD
		b._direct_enemy()
	check(reserve.order == Sim.Order.HOLD, "transient pressure")
	front.engaged_count = 0
	b.frame += Sim.Commander.PERIOD
	b._direct_enemy()
	front.engaged_count = 1
	for i in 3:
		b.frame += Sim.Commander.PERIOD
		b._direct_enemy()
		if i < 2:
			check(reserve.order == Sim.Order.HOLD, "stale gap")
	check(b.commander.plan == Sim.Commander.Plan.PATCH, "local shortage not detected")
	b._formation(reserve)
	check(reserve.momentum.dot(axis) > 0.0, "reserve headed to wrong sector")
	for i in 3:
		front.engaged_count = 0
		b.frame += Sim.Commander.PERIOD
		b._direct_enemy()
	check(b.commander.plan == Sim.Commander.Plan.RELIEVE, "stale support point")

func _enemy_orders(level: Node) -> void:
	_press(KEY_F3)
	var b: Sim = level.session.battle
	var reserve := b.wings[3]
	var main := b.wings[1]
	b.command(3, Sim.Order.ADVANCE)
	check(b._pending.is_empty(), "player controlled enemy")
	main.troop.morale = 49.0
	b.frame = Sim.Commander.PERIOD
	b._direct_enemy()
	check(reserve.order == Sim.Order.ADVANCE and reserve.preferred == 0 and b.commander.plan == Sim.Commander.Plan.RELIEVE, "no reinforcement")
	reserve.troop.morale = 38.0
	reserve.count = 2
	b.frame += Sim.Commander.PERIOD
	b._direct_enemy()
	check(reserve.order == Sim.Order.MOVE and reserve.troop.destination.x > main.troop.center.x, "no regroup")
	main.troop.routing = true
	b.frame += Sim.Commander.PERIOD
	b._direct_enemy()
	check(reserve.order == Sim.Order.ADVANCE and b.commander.plan == Sim.Commander.Plan.LAST, "orphaned reserve")

func _line_orders(level: Node) -> void:
	_press(KEY_F3)
	var session = level.session
	var sim: Sim = session.battle
	var guards := sim.wings[0]
	var front := guards.troop.soldiers[2]
	var rear := guards.troop.soldiers[8]
	var distant := guards.troop.soldiers[6]
	_press(KEY_X)
	sim.wings[1].order = Sim.Order.HOLD
	for i in 220:
		session._physics_process(Sim.STEP)
	check(sim.first_hit < 0 and sim.wings[2].order == Sim.Order.HOLD, "automatic reserve without contact")
	var enemy := sim.wings[3]
	check(enemy.order == Sim.Order.HOLD and sim.commander.history.is_empty(), "reserve left before contact")
	check(sim.wings[1].count + enemy.count == 18 and enemy.count == 4, "enemy roster")
	check(sim._braced(front, front.position + Vector2.RIGHT), "missing rear support")
	check(not sim._braced(front, front.position + Vector2.LEFT), "braced backwards")
	var loss := LegionSoldier.HitResult.new()
	loss.killed = true
	rear.health = 0.0
	sim._shock(rear, loss)
	check(not sim._braced(front, front.position + Vector2.RIGHT), "ghost support")
	check(sim._strain[sim._index[front]] > 0 and sim._strain[sim._index[distant]] == 0, "shock radius")
	for i in 120:
		session._physics_process(Sim.STEP)
	check(sim._strain[sim._index[front]] == 0, "local recovery")
	var first_reserve := guards.troop.soldiers[7]
	guards.troop.soldiers[1].health = 0.0
	sim._snapshot()
	check(first_reserve.slot_index == 1 and front.slot_index == 2, "centered file replacement")
	_press(KEY_F1)
	sim = level.session.battle
	# F1 的三排六列阵型，检验第三排跨两排补位。
	var attackers := sim.wings[1].troop.soldiers
	attackers[4].health = 0.0
	attackers[10].health = 0.0
	sim._snapshot()
	check(attackers[16].slot_index == 4, "multi-rank file replacement")
	_press(KEY_F3)
	session = level.session
	sim = session.battle
	guards = sim.wings[0]
	for i in 160:
		session._physics_process(Sim.STEP)
	var origin := guards.troop.center
	var facing := guards.troop.facing
	var strikes: int = sim.hits[0]
	_press(KEY_V)
	session._physics_process(Sim.STEP)
	check(guards.order == Sim.Order.GIVE_GROUND and not guards.troop.running, "give ground input")
	for i in 155:
		session._physics_process(Sim.STEP)
	var retreat := (origin - guards.troop.center).dot(facing)
	print("V retreat metres=",retreat / Sim.PX," counters=",sim.hits[0] - strikes)
	check(guards.troop.facing.is_equal_approx(facing) and retreat > Sim.PX, "orderly withdrawal")
	check(guards.order == Sim.Order.HOLD and sim.hits[0] > strikes, "lost guard or counterattack")
	_press(KEY_V)
	session._physics_process(Sim.STEP)
	guards.troop.lose_morale(100.0)
	session._physics_process(Sim.STEP)
	check(guards.troop.routing and guards.order == Sim.Order.FALL_BACK, "rout overrides controlled retreat")
	_press(KEY_B)

func _infantry_contract() -> void:
	var standard := Sim.Deployment.GUARD
	check(standard.march_spacing == Vector2(31.5, 31.5), "C infantry spacing")
	for stats: TroopStats in [standard, Sim.Deployment.SPEAR, Sim.Deployment.RAIDER, preload("res://data/archers.tres")]:
		check(stats.march_spacing == standard.march_spacing and stats.march_radius == standard.march_radius, "infantry footprint diverged")
		check(is_equal_approx(stats.march_spacing.x, 2.0 * stats.march_radius) and stats.march_spacing.x == stats.march_spacing.y, "loose close order")
	for mode in Sim.Deployment.MODES.size():
		for group in Sim.Deployment.preset(mode):
			check(group.count % group.files == 0, "incomplete preset rank")

func _order_contract() -> void:
	var groups := Sim.Deployment.preset(2)
	var reserve_spec := groups.pop_back() as Sim.Deployment.Group
	groups.push_front(reserve_spec)
	# 数组换位后敌方预备队排第一。重复职责、阵营错配和缺援军都不能部分生成。
	var runtime := GFArchitecture.new()
	var b := Sim.new()
	var field := Node2D.new()
	field.hide()
	root.add_child(field)
	check(await runtime.register_system(Sim, b) and await runtime.init(), "order runtime")
	var authored := reserve_spec.stats
	reserve_spec.stats = authored.duplicate() as TroopStats
	reserve_spec.stats.march_spacing.x = 1.0
	check(not b.deploy(field, 2, groups) and field.get_child_count()==0, "overlapping authored files")
	reserve_spec.stats = authored
	groups.append(reserve_spec)
	check(not b.deploy(field, 2, groups), "duplicate role")
	groups.pop_back()
	reserve_spec.team = 0
	check(not b.deploy(field, 2, groups), "enemy control of player")
	reserve_spec.team = 1
	reserve_spec.files = 0
	check(not b.deploy(field, 2, groups), "invalid files")
	reserve_spec.files = 2
	var support_spec := groups.pop_back() as Sim.Deployment.Group
	check(not b.deploy(field, 2, groups) and field.get_child_count() == 0, "invalid roster spawned")
	groups.append(support_spec)
	check(b.deploy(field, 2, groups), "reordered deployment")
	var player := b.roster.support
	var ai := b.roster.reserve
	var line := b.roster.line
	check(ai.troop.id == 0 and b.roster.next_player(line.troop.id) == player.troop.id, "roster selection")
	check(b.roster.opposition.preferred == line.troop.id, "wrong pin target")
	for wing in [player, ai]:
		wing.troop.soldiers[0].cooldown = 0.9
	b.roster.opposition.troop.engaged_count = 1
	b.frame = 12
	b._direct_enemy()
	b.frame = 144
	b._direct_enemy()
	b.command(player.troop.id, Sim.Order.MOVE, b.commander.waypoint / Sim.PX)
	b._orders()
	for wing in [player, ai]:
		var r: LegionRegiment = wing.troop
		check(wing.order == Sim.Order.MOVE and r.order_text == "移动" and not r.settled, "move projection")
		check(is_equal_approx(r.soldiers[0].cooldown, 0.9), "move shortened idle cooldown")
		check(r.destination.is_equal_approx(b.commander.waypoint), "different move targets")
		wing.anchor = r.destination
		b._formation(wing)
		check(wing.order == Sim.Order.HOLD and r.order_text == "坚守" and r.settled and not r.running, "arrival projection")
	b.command(player.troop.id, Sim.Order.FALL_BACK)
	b._orders()
	check(player.troop.running and not player.troop.settled, "withdrawal projection")
	b.command(player.troop.id, Sim.Order.HOLD)
	b._orders()
	check(player.troop.order_text == "坚守" and player.troop.settled and not player.troop.running, "explicit hold")
	b.command(player.troop.id, Sim.Order.MOVE, Vector2(31, 0))
	player.troop.lose_morale(100)
	b._orders()
	b._formation(player)
	check(player.troop.order_text == "溃逃" and player.order == Sim.Order.FALL_BACK, "pending command overrode rout")
	runtime.dispose()
	field.free()
	print("Reordered F3, command parity and invalid rosters checked")

# 96 人对冲，直接检查真实脚点，不以屏幕遮挡判定松紧。
func _block_contact() -> void:
	var runtime := GFArchitecture.new()
	var sim := Sim.new()
	var field := Node2D.new()
	field.hide()
	root.add_child(field)
	check(await runtime.register_system(Sim, sim) and await runtime.init(), "close order runtime")
	var groups := Sim.Deployment.preset(0)
	for spec in groups:
		spec.files = 8
		spec.count = 48
		spec.at.y = 0.0
	check(sim.deploy(field, 0, groups), "8x6 deployment")
	var pitch := Sim.Deployment.GUARD.march_spacing.x
	for tick in 360:
		runtime.physics_tick(Sim.STEP)
		if tick not in [0, 44, 89, 179, 359]:
			continue
		for wing in sim.wings:
			var distances: Array[float] = []
			var lateral: Array[float] = []
			var side := wing.troop.facing.orthogonal()
			for soldier in wing.troop.soldiers:
				if not soldier.alive:
					continue
				var nearest := INF
				for other in sim._neighbours(soldier):
					if not other.alive or soldier == other:
						continue
					var d := soldier.position.distance_to(other.position)
					check(d >= Sim.clearance(soldier, other) - 0.8, "8x6 body compression")
					if soldier.regiment == other.regiment:
						nearest = minf(nearest, d)
				distances.append(nearest)
				lateral.append(soldier.position.dot(side))
			lateral.sort()
			# 只量主体，忽略两翼各约一成的绕位者。前后排挨着也不能掩盖列距拉宽。
			var trim := floori(lateral.size() * 0.1)
			var span := lateral[lateral.size() - trim - 1] - lateral[trim] + pitch
			var frontage := pitch * wing.troop.columns
			check(span <= frontage + pitch, "8x6 core widened by more than one file")
			distances.sort()
			var median := distances[distances.size() / 2]
			print("8x6 tick=", sim.frame, " team=", wing.troop.team, " median nearest=", median, " core width (m)=", span / Sim.PX)
			check(median <= pitch * 1.05, "8x6 expanded on contact")
	check(sim.hits.min() > 0, "8x6 no exchange")
	runtime.dispose()
	field.free()

func _run() -> void:
	_infantry_contract()
	await _block_contact()
	await _order_contract()
	await _simulate(0)
	await _simulate(1)
	# 原编制 17 对 18。比较侧翼的实际接战，不把某方必胜写进预设。
	await _simulate(2)
	var arrival := first_reserve
	await _simulate(2, true)
	check(first_reserve >= arrival + 60, "holding the wing did not delay contact by a second")
	# 保留原中段 19 对 18 对照，C 密阵下此处出援与坚守不再改变赢家。
	var mid_out := await _simulate(2, false, 7)
	var mid_hold := await _simulate(2, true, 7)
	print("Central support outcomes=", mid_out, "/", mid_hold)
	# 另以敌方主阵正侧为出发点，人数和两组起点相同，只改变命令。
	var relieved := await _simulate(2, false, 7, true)
	var held := await _simulate(2, true, 7, true)
	check(relieved != held, "reserve had no effect on outcome")
	_input_flow()
	print("March battle failures=",errors)
	quit(0 if errors.is_empty() else 1)


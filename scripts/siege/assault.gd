extends GFSystem
## 东门三处突破口。器械是否就位决定通行，结算只认存活士兵实际到达的位置。
const Column := preload("res://scripts/siege/column.gd")
const Man := preload("res://scripts/siege/fighter.gd")
const Flank := preload("res://scripts/siege/gate_flank.gd")
const Breach := preload("res://scripts/siege/breach.gd")
const Gear := preload("res://scripts/siege/equipment.gd")
const Fight := preload("res://scripts/siege/combat.gd")
const Wall := preload("res://scripts/march_masonry.gd")
const Garrison := preload("res://scripts/march_garrison.gd")
const Plan := preload("res://scripts/march_approach.gd")
const STEP := 1./60.
var columns: Array[Column] = []
var _door := Column.GateFlow.Field.new()
var _contact := Column.GateFlow.Solver.new()
var army: Array[Man] = []
var flanks: Array[Flank] = []
var tactics := preload("res://scripts/siege/tactics.gd").new()
var combat := Fight.new()
var gear := Gear.new()
var started := false
var paused := false
var winner := -1
var time := 0.
var tick_count := 0
var settled := 0.
var pending := 0.
var orders := 0
var tally := 0
var gate_bows := 0

func deploy(wall: Wall,train: Node3D,units: Garrison,height: Callable) -> void:
	gear.attach(wall,train,units.raider)
	for i in 4:
		var col := Column.new(i,units.raider,height)
		columns.append(col)
		col.man_posts(units.guard)
		if col.wing: flanks.append(Flank.new(col))
		else: combat.bind_gate(col)
		combat.attacks.append_array(col.members)
		combat.defenders.append_array(col.defense)
	var radius := units.archer.stats.march_radius/Man.PX
	var posts := wall.gate_posts(radius)
	for p: Vector3 in wall.platform_posts:
		if absf(p.z)<55.: posts.append(p)
	for key: float in wall.curtain_bays:
		if absf(key)>45.: continue
		for p: Vector3 in wall.curtain_bays[key]:
			if absf(absf(p.z)-Plan.WALL_GAP)>3.:
				posts.append(p)
	for p: Vector3 in posts:
		var archer := Man.new(p,units.archer,Vector3.RIGHT)
		archer.cooldown = combat.rng.randf_range(.2,1.75)
		combat.archers.append(archer)
	combat.defenders.append_array(combat.archers)
	for i in 2:
		var lane := Breach.new()
		lane.bind(i,columns[i*3],wall,combat,units.guard)
		gear.lanes.append(lane)
	tactics.deploy(gear,columns)
	_count_bows()
	army.append_array(combat.attacks)
	army.append_array(combat.defenders)
	army.append_array(gear.crew)
	for index in army.size(): army[index].response.assign(index)

# 同一墙段的梯车与破墙互斥。切换前不得已发射石弹或让士兵登梯。
func set_bombardment(team: int,enabled: bool) -> bool:
	if started or team not in [0,3]: return false
	var k := 0 if team==0 else 1
	var lane := gear.lanes[k]
	lane.chosen = enabled
	lane.column.staging_only = false
	gear.ladders[k].visible = not enabled
	for j in 2: gear.crew[k*4+2+j].deployed = not enabled
	return true

func pin(team: int) -> bool:
	if team not in [1,2] or winner>=0 or columns[team].admitted>0: return false
	if tactics.sectors[team-1].relief_time>=0.: return false
	columns[team].pinned = not columns[team].pinned
	return true

func blasting(team: int) -> bool:
	return team in [0,3] and gear.lanes[0 if team==0 else 1].chosen

func order(team: int,sector: int,stage_only := false) -> bool:
	if team<0 or team>=columns.size() or winner>=0: return false
	var col := columns[team]
	if sector!=int(col.sign_z if col.wing else 0.) or (col.captured and col.taken==col.alive) or col.alive==0:
		return false
	if stage_only and blasting(team): return false
	col.staging_only = stage_only and col.wing and col.admitted==0
	col.ordered = true
	col.hold = false
	orders += 1
	return true

func halt(team: int) -> void:
	var col := columns[team]
	if (col.captured and col.taken==col.alive) or winner>=0: return
	if not started:
		col.ordered = false
	elif col.ordered:
		col.hold = true

func toggle() -> bool:
	if winner>=0: return false
	if started:
		paused = not paused
		return true
	for col in columns:
		if col.ordered:
			started = true
			return true
	return false

func physics_tick(dt: float) -> void:
	if not started or paused or winner>=0: return
	pending += dt
	while pending>=STEP and winner<0:
		pending -= STEP
		_tick()

func _count_bows() -> void:
	gate_bows = 0
	for bow in combat.archers:
		if bow.pos.y>=Wall.DECK and bow.hp>0.:
			gate_bows += 1

func _tick() -> void:
	tick_count += 1
	time = tick_count*STEP
	tactics.survey(tick_count,time,gear,combat.attacks)
	for man in combat.attacks: man.advance_time(STEP)
	for man in combat.defenders: man.advance_time(STEP)
	gear.advance(columns,combat,STEP)
	combat.advance(STEP)
	tactics.advance(STEP,time,gear)
	tally = 0
	_door.begin(STEP,columns[1].pitch,3.15,0.,Wall.HALF_GATE)
	for i in 4:
		var col := columns[i]
		var k := 0 if i==0 else 1
		if blasting(i):
			gear.lanes[k].step(STEP,time)
			if col.open and not flanks[k].street: flanks[k].from_street(gear.lanes[k].flow.GAP)
		else:
			col.step(STEP,gear.ladder_x[k] if col.wing else gear.ram_x,
					gear.bridge[k]>=1. if col.wing else gear.gate_open,time,null if col.wing else _door)
			if col.wing: tactics.sectors[k].guard_stairs(gear.lanes[k],STEP)
		if col.wing: flanks[k].step(STEP,combat.archers)
	_door.plan()
	_contact.solve(_door,false)
	for i in [1,2]: columns[i].finish_gate(_door,STEP,time)
	_door.clear()
	# 两翼都走完本步再处理接管。对侧未上楼或仍有后续梯队时保留中央会合点。
	if gate_bows>0:
		for k in 2:
			var other := flanks[1-k]
			if other.assigned==Flank.DETACHMENT and other.remaining==0:
				flanks[k].secure_far_tower()
	# 两半门都已完成本帧移动之后，再统一判定可触及的目标。
	combat.clash(columns[0])
	combat.clash_gate(columns[1],columns[2])
	combat.clash(columns[3])
	for col in columns:
		if col.captured: tally += 1
		if col.alive<(4 if col.wing else 6): winner = 1
	for man in army: man.finish_motion(STEP)
	combat.shoot_down()
	_count_bows()
	# 敌军失守与后队真正穿过不是同一时刻。各队最后一名幸存者越过门槛或垛口后再结算。
	var fighting := flanks.any(func(f: Flank) -> bool:
		return f.engaged or (f.advancing and gate_bows>0))
	if tally==4 and not fighting and columns.all(func(c: Column) -> bool: return c.taken==c.alive):
		settled += STEP
		if settled>=2.: winner = 0
	else:
		settled = 0.

func dispose() -> void:
	gear.restore()
	super.dispose()

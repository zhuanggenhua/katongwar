extends RefCounted
## 双方只共享客观的破坏与站位。攻军评估通道和余兵，守军只能看到实地来兵。
const Column := preload("res://scripts/siege/column.gd")
const Man := preload("res://scripts/siege/fighter.gd")
const Lane := preload("res://scripts/siege/breach.gd")
const Gear := preload("res://scripts/siege/equipment.gd")
const Stair := preload("res://scripts/siege/stair_relief.gd")
const Guard := preload("res://scripts/siege/guard_reserve.gd")
const Relief := preload("res://scripts/siege/relief_march.gd")
const Plan := preload("res://scripts/march_approach.gd")
const INTERVAL := 15

class Sector:
	var side: float
	var wing: Column
	var centre: Column
	var patrol := Guard.new()
	var rear := Guard.new()
	var relief := Relief.new()
	var stairs: Array[Stair] = [Stair.new(),Stair.new()]
	var relief_time := -1.
	var joined := false
	var join_time := -1.
	var near_wall := 0
	var crossing := 0
	var gate_pressure := 0
	var confidence := 0

	func position_guards(lane: Lane,donor: Column) -> void:
		centre = donor
		wing = lane.column
		side = wing.sign_z
		var mobile: Array[Man] = []
		for g in centre.defense:
			if g.row==2: mobile.append(g)
		for g in mobile:
			centre.defense.erase(g)
			centre.files[g.lane].guards.erase(g)
		rear.deploy(mobile,side,true)
		var men := lane.flow.patrol.duplicate()
		if side<0.: men.reverse()
		patrol.deploy(men,side,false)

	func observe(attackers: Array[Man]) -> void:
		near_wall = 0
		crossing = 0
		gate_pressure = 0
		for man in attackers:
			if man.hp<=0. or man.pos.x<0.: continue
			var z := man.pos.z*side
			if z<0.: continue
			if z<17. and man.pos.x<33.: gate_pressure += 1
			if absf(z-Plan.WALL_GAP)<7. and man.pos.x<=28.: near_wall += 1
			if z>=18. and z<31. and man.pos.x>=22. and man.pos.x<=35. and man.forward.z*side>.4 and man.traveling:
				crossing += 1

	# 前队已上梯、门洞已放行、尚未集结或玩家锁定路线时，都不得抽人。
	# 缺口四列一次至多接四排，门前给原队保留足够护卫。
	func request(lane: Lane,gear: Gear) -> int:
		if not lane.passable or wing.captured or not wing.ordered or wing.hold: return 0
		if centre.pinned or centre.hold or not centre.ordered or centre.admitted>0: return 0
		if gear.gate_open or centre.stage<centre.center.x-Column.STAND-.001: return 0
		var pressure := 0
		for g in centre.defense:
			if g.hp>0.: pressure += 1
		var keep := maxi(24,pressure*4)
		var available := centre.alive-keep
		var need := lane.flow.WIDTH*16-(wing.alive-wing.taken)
		if near_wall<4 or available<8 or need<8: return 0
		# 两段同时坍落时就给两翼分配额度。通行仍须各自等瓦砾稳定。
		var split_front := gear.lanes[0].falling>=0. and gear.lanes[1].falling>=0.
		if split_front or gear.damage>=.65 or available<16 or need<16: return 8
		return 16

	func decide(lane: Lane,gear: Gear,time: float) -> void:
		if relief_time<0.:
			var count := request(lane,gear)
			confidence = confidence+1 if count>0 else 0
			if confidence>=2:
				relief.send(centre,count)
				relief_time = time
				wing.members.append_array(relief.units)
		# 第一批沿内街增援，后一批只在亲眼看到增兵或缺口确实承压时才离开门防。
		if patrol.sent_at<0. and lane.hits>=2 and near_wall>=8:
			patrol.send(time,false,side,centre.pitch)
		if rear.sent_at>=0.: return
		var threatened := gate_pressure>=8 and gear.ram_x<29.
		# 只根据己方墙体损毁和可见兵力预置。直到确认威胁方向前，仍可撤回门防。
		rear.stage(side,lane.falling>=0. and near_wall>=16)
		var breach_pressure := lane.passable and near_wall>=16
		if breach_pressure and (crossing>=4 or near_wall>=52 or not threatened):
			rear.send(time,false,side,centre.pitch)
		elif threatened and (gear.hits>=1 or (lane.hits==0 and gear.ram_x<17.)):
			rear.send(time,true,side,centre.pitch)
		elif lane.passable and near_wall>0 and gate_pressure<4:
			rear.send(time,false,side,centre.pitch)

	func guard_stairs(lane: Lane,dt: float) -> void:
		if wing.admitted==0: return
		for i in stairs.size():
			if not stairs[i].sent: stairs[i].mobilize(wing,lane.flow,i)
			stairs[i].advance(wing,dt)

	func march(lane: Lane,dt: float,time: float) -> void:
		patrol.advance(dt,centre,lane.flow)
		rear.advance(dt,centre,lane.flow)
		if relief_time<0. or joined or wing.hold: return
		if not relief.advance(dt): return
		joined = true
		join_time = time
		for man in relief.units:
			if man.hp>0.: lane.flow.receive_attack(wing,man,relief.file_of(man))

var sectors: Array[Sector] = []

func deploy(gear: Gear,columns: Array[Column]) -> void:
	for k in 2:
		var sector := Sector.new()
		sector.position_guards(gear.lanes[k],columns[k+1])
		sectors.append(sector)

# 在清空上一物理步的行军状态之前采样，两边据同一时刻的脚点决策。
func survey(tick: int,time: float,gear: Gear,attackers: Array[Man]) -> void:
	if tick%INTERVAL!=0: return
	for sector in sectors: sector.observe(attackers)
	for k in sectors.size(): sectors[k].decide(gear.lanes[k],gear,time)

func advance(dt: float,time: float,gear: Gear) -> void:
	for k in sectors.size(): sectors[k].march(gear.lanes[k],dt,time)

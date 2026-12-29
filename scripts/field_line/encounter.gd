extends GFSystem
## 双方各一条长阵和一个独立第二梯队。右军另有一支短队，奉命后才向受压翼靠拢。
const Contact := preload("res://scripts/field_line/open_contact.gd")
const Command := preload("res://scripts/field_line/command.gd")
const Man := preload("res://scripts/siege/fighter.gd")
const Fight := preload("res://scripts/field_line/melee.gd")
const STEP := preload("res://scripts/siege/assault.gd").STEP
const Roster := preload("res://scripts/field_line/reserve_roster.gd")
const FILES := 60
const WING := 18
const SECONDS := 96
const WING_TIME := 25.
enum Unit { LEFT, RIGHT, LEFT_SUPPORT, RIGHT_SUPPORT, RIGHT_WING }
var army: Array[Man] = []
var field := Contact.new()
var command := Command.new()
var combat := Fight.new()
var tick_count := 0
var time := 0.
var pitch: float
var line_length: float
var alive := [0,0]
var escaped := [0,0]
var capable := [0,0]
var orders := [0.,0.,4.5,9.]
var dispatched := 0
var rally_z := 0.
var breach_drill := false
var finished := false
var first_hit := -1.
var _rng := RandomNumberGenerator.new()

func deploy(left: Full3dUnitProfile,right: Full3dUnitProfile,settings: Command.Doctrine,reinforce := true,wing_time := WING_TIME,seed_value := 7349,drill := false,
		reserves: Roster = null) -> void:
	breach_drill = drill
	_rng.seed = seed_value
	combat.rng.seed = seed_value
	# 整条战线使用同一碰撞间距。代用骑兵仍为步兵体型。
	var radius := maxf(left.stats.march_radius,right.stats.march_radius)
	if reserves:
		for i in Roster.COUNT:
			radius = maxf(radius, reserves.profile(0,i,left).stats.march_radius)
			radius = maxf(radius, reserves.profile(1,i,right).stats.march_radius)
	pitch = 2.*radius/Man.PX
	line_length = FILES*pitch*1.045
	field.begin(STEP,pitch,0.,0.,INF)
	command.setup(settings,pitch)
	# 对照长线不变。突进试验把中央两边让开，先锋和跟进队分别沿通路前进。
	var w := line_length/FILES
	for side in 2:
		var profile := left if side==0 else right
		var x := -11. if side==0 else 11.
		if drill:
			for sign_z in [-1.,1.]:
				_form(profile,side,side,30,4,x,sign_z*w*23.)
		else:
			_form(profile,side,side,FILES,4,x,0.)
	for i in Roster.COUNT:
		var left_kit := reserves.profile(0,i,left) if reserves else left
		var standby := i in [2,3,4,5] or (drill and i in [1,6])
		_form(left_kit,0,Unit.LEFT_SUPPORT,5,3,-30.,(i-3.5)*5.*w,standby)
	for i in Roster.COUNT:
		var right_kit := reserves.profile(1,i,right) if reserves else right
		var flank := -1. if i<4 else 1.
		var z := (i-3.5)*5.*w
		if drill: z = flank*line_length/3.+(i%4-1.5)*5.*w
		if drill and i in [3,4]:
			_form(right_kit,1,Unit.RIGHT_SUPPORT,5,3,30. if i==3 else 58.,0.,false,true)
		else:
			_form(right_kit,1,Unit.RIGHT_SUPPORT,5,3,30.,z,i in [1,2,5,6])
	if reinforce:
		orders.append(wing_time)
		_form(right,1,Unit.RIGHT_WING,WING,4,44.,22. if drill else 15.)
	_orders()

func _form(profile: Full3dUnitProfile,team: int,group: int,files: int,ranks: int,x: float,z: float,standby := false,column := false) -> void:
	var face := 1. if team==0 else -1.
	var wingspan := line_length/FILES
	var span := 6 if group==Unit.RIGHT_WING else 5
	var section := -1
	# 小队之间存在自然行速差。只有出发位置、步速和号令已知，接敌后不写目标列。
	for j in files:
		if j%span==0:
			section = command.add_section(team)
			var squad := command.sections[section]
			squad.mobile = group>=Unit.LEFT_SUPPORT
			squad.wing = group==Unit.RIGHT_WING
			squad.standby = standby
			squad.column = column
			squad.home = Vector2(x,z)
		var pace := profile.stats.field_pace(Contact.SPEED)*_rng.randf_range(.94,1.04)
		for k in ranks:
			var at := Vector3(x-face*k*pitch*1.16,0.,z+(j-(files-1)*.5)*wingspan)
			var m := Man.new(at,profile,Vector3.RIGHT*face)
			m.response.assign(army.size())
			army.append(m)
			field.deploy(m,team,group,pace*_rng.randf_range(.98,1.02))
			field.soldiers[-1].company = section
			field.soldiers[-1].reserve = not standby and not column and k==ranks-1 and group in [Unit.LEFT_SUPPORT,Unit.RIGHT_SUPPORT]
			alive[team] += 1

func _pressure_centre() -> float:
	# 短队只观察自己一翼，向越过中线较深、且有同伴跟上的敌群调动。
	var moment := 0.
	var pressure := 0.
	for b in field.soldiers:
		if b.team!=0 or not b.man.deployed or b.man.hp<=0. or b.p.y<-line_length*.16: continue
		var load := maxf(b.p.x,0.)**2
		moment += load*b.p.y
		pressure += load
	return clampf(moment/pressure,0.,line_length*.38) if pressure>.01 else 15.

func _orders() -> void:
	while dispatched<orders.size() and time>=orders[dispatched]:
		if dispatched==Unit.RIGHT_WING:
			var centre := _pressure_centre() if breach_drill else 0.
			if not breach_drill:
				var general := command.directors[1]
				centre = general.front.point(general.lane).y
			rally_z = clampf(centre,0.,line_length*.38)
		for b in field.soldiers:
			if b.group!=dispatched: continue
			b.active = true
			b.order = b.p
			if dispatched==Unit.RIGHT_WING: b.order.y += rally_z-(22. if breach_drill else 15.)
		dispatched += 1

func issue(id: int, mode: int, enemy: int = -1, point: Vector2 = Vector2.INF) -> bool:
	return not finished and command.issue(id,mode,enemy,point,time)

func advance() -> void:
	if finished: return
	_orders()
	for m in army: m.advance_time(STEP)
	if tick_count%15==0: command.step(field.soldiers,time)
	field.march(tick_count)
	combat.resolve(field,tick_count+1,pitch,STEP)
	alive.fill(0)
	capable.fill(0)
	for b: Contact.Foot in field.bodies:
		if b.man.hp<=0.: continue
		if b.duty==Contact.Duty.EXIT and -b.p.x*b.dir>=Command.Sector.Resolve.EDGE and _clear_exit(b):
			b.man.deployed = false
			escaped[b.team] += 1
			command.sections[b.company].nerve.retired += 1
			continue
		alive[b.team] += 1
		if b.duty!=Contact.Duty.EXIT: capable[b.team] += 1
	tick_count += 1
	time = tick_count*STEP
	if first_hit<0. and combat.melee_hits[0]+combat.melee_hits[1]>0: first_hit = time
	finished = tick_count>=roundi(SECONDS/STEP) or 0 in capable

# 越界时仍在交锋的士兵要完成已开始的交手，不能借越界取消伤害。
func _clear_exit(b: Contact.Foot) -> bool:
	if b.contact or b.man.swing>=0.: return false
	for index in b.opposition:
		var m := army[index]
		if m.hp>0. and m.swing>=0. and m.focus==b.id and not m.released: return false
	return true

func close() -> void:
	command.dispose()
	field.dispose()

extends SceneTree
## 检查同队伤亡空位、近侧接替、阵前接战和军令优先。完整战例由 field_line_tests 验证。
const Seams := preload("res://scripts/field_line/front_seams.gd")
const Field := Seams.Field
const Sector := Seams.Sector
const Guard := preload("res://data/smm_reference/shield_guard.tres")
const Reserve := preload("res://scripts/field_line/reserve.gd")
const Plans := preload("res://data/field_orders.tres")
var errors := 0
var checks := 0

func _initialize() -> void:
	_run.call_deferred()

func _expect(ok: bool, reason: String) -> void:
	checks += 1
	if ok: return
	errors += 1
	push_error(reason)

func _foot(p: Vector2, team: int, company: int) -> Field.Foot:
	var b := Field.Foot.new()
	b.team = team
	b.company = company
	b.active = true
	b.committed = true
	b.dir = 1. if team==0 else -1.
	b.p = p
	b.man = Field.Man.new(Vector3(p.x,0.,p.y),Guard,Vector3.RIGHT*b.dir)
	return b

func _run() -> void:
	for side in 2:
		_lateral_post(side)
		_thrust(side)
		_wide_front(side)
		_lane(side)
		_support(side)
		_detached(side)
		_consolidation(side)
		_wheel(side)
		_task(side)
		_axes(side)
		var s := Sector.new()
		s.team = side
		s.action = Seams.OrdersTree.DEFAULT
		var sections: Array[Sector] = [s]
		var dir := 1. if side==0 else -1.
		var a := _foot(Vector2(0.,-1.04),side,0)
		var b := _foot(Vector2(0.,1.04),side,0)
		var rear := _foot(Vector2(-1.24*dir,0.),side,0)
		var mate := _foot(Vector2(-2.34*dir,0.),side,0)
		var post := _foot(Vector2(-1.4*dir,1.15),side,0)
		s.members.assign([a,b,rear,mate,post])
		for f in [a,b]:
			f.contact = true
			f.near.append(rear)
			f.near.append(mate)
			f.near.append(post)
			rear.near.append(f)
		mate.near.append(rear)
		post.near.append(rear)
		s.engaged = 2
		Seams.cover([a,b],sections,1.,1.)
		_expect(rear.screening and rear.seat.distance_to(Vector2.ZERO)<.6,"同队前排空位未由最近后排承接")
		_expect(not mate.screening and not post.screening,"一人空位重复调兵")
		rear.screening = false
		s.nerve.phase = Sector.Resolve.Phase.FALL
		Seams.cover([a,b],sections,1.,1.25)
		_expect(not rear.screening,"后撤仍受旧补位牵引")
		s.nerve.phase = Sector.Resolve.Phase.LINE
		s.standby = true
		Seams.cover([a,b],sections,1.,1.5)
		_expect(not rear.screening,"占用军团预备队")
		s.standby = false
		rear.man.swing = .2
		Seams.cover([a,b],sections,1.,1.75)
		_expect(not rear.screening and not mate.screening,"挥击中被抽走或从挥击者身后穿队")
		rear.man.swing = -1.
		rear.reserve = true
		Seams.cover([a,b],sections,1.,2.)
		_expect(not rear.screening,"借走支援队留出的末排")
		rear.reserve = false
		rear.job = 0
		Seams.cover([a,b],sections,1.,2.25)
		_expect(not rear.screening,"覆盖了已有截击令")
		rear.job = -1
		var occupied := _foot(Vector2.ZERO,1-side,1)
		b.near.append(occupied)
		Seams.cover([a,b],sections,1.,2.5)
		_expect(not rear.screening,"敌兵已占住缺口仍下达穿越指令")
		b.near.erase(occupied)
		var stranger := _foot(Vector2(-1.1*dir,0.),side,1)
		var unrelated := Sector.new()
		unrelated.team = side
		unrelated.action = Seams.OrdersTree.DEFAULT
		unrelated.members.append(stranger)
		for i in 4:
			unrelated.members.append(_foot(Vector2(-2.2*dir,(i-1.5)*1.1),side,1))
		sections.append(unrelated)
		b.near.append(stranger)
		rear.p.x = -3.5*dir
		Seams.cover([a,b],sections,1.,2.75)
		_expect(not stranger.screening,"借走非缺口两侧分队的兵")
		var field := Field.new()
		field.begin(1./60.,1.,0.,0.,INF)
		var enemy := _foot(a.p+Vector2(.55*dir,1.1),1-side,1)
		enemy.contact = true
		enemy.foe = b
		a.near.append(enemy)
		a.near.append(b)
		_expect(not field._pass(a,enemy),"已有肩侧接触仍独自穿队")
		enemy.p = a.p+Vector2(1.65*dir,1.65)
		a.contact = false
		_expect(field._pass(a,enemy),"正面确实开口且目标被友军牵制时仍禁止通过")
		enemy.foe = null
		a.near.clear()
		b.near.clear()
		rear.near.clear()
		post.near.clear()
		mate.near.clear()
		field.dispose()
		_walk_to_gap(side)
	print("field_seams checks=",checks," errors=",errors)
	quit(int(errors>0))

# 让实际脚点求解器推进，不能只检查目的地。两侧都从真实兵种肩距开始。
func _walk_to_gap(side: int) -> void:
	var pitch := 2.*Guard.stats.march_radius/Field.Man.PX
	var field := Field.new()
	var dt := 1./60.
	field.begin(dt,pitch,0.,0.,INF)
	var own := Sector.new()
	var enemy := Sector.new()
	own.team = side
	enemy.team = 1-side
	own.action = Seams.OrdersTree.DEFAULT
	var groups: Array[Sector] = [own,enemy]
	var spots := [Vector2(0.,-1.04),Vector2(0.,1.04),Vector2(-1.3,0.),
		Vector2(-1.3,-1.04),Vector2(-1.3,1.04),Vector2(1.19,-1.04),Vector2(1.19,1.04)]
	for i in spots.size():
		var company := int(i>=5)
		var s := groups[company]
		var at: Vector2 = spots[i]*pitch
		if side==1: at.x = -at.x
		field.deploy(_foot(at,s.team,company).man,s.team,s.team,Field.SPEED)
		var f := field.soldiers[-1]
		f.company = company
		f.active = true
		f.order = f.p
		s.members.append(f)
	field._scan()
	own.observe(enemy.members,pitch,0.)
	Seams.cover([own.members[0],own.members[1]],groups,pitch,0.)
	var rear := own.members[2]
	var goal := rear.seat
	var before := rear.p.distance_to(goal)
	_expect(own.engaged==2 and rear.screening,"实际邻域未触发补位")
	var valid := true
	for tick in 30:
		for soldier in field.soldiers: soldier.man.advance_time(dt)
		field.march(tick)
		for other in field.soldiers:
			if rear!=other and rear.p.distance_to(other.p)<pitch-.002: valid = false
	_expect(valid and before-rear.p.distance_to(goal)>.55*pitch,"后排未实际靠近空位，或脚点与其他士兵重叠")
	field.dispose()

func _support(side: int) -> void:
	var unit := Sector.new()
	var back := Sector.new()
	unit.team = side
	back.team = side
	var dir := 1. if side==0 else -1.
	var sections: Array[Sector] = [unit,back]
	for i in 10:
		unit.members.append(_foot(Vector2(0.,i-4.5),side,0))
	for i in 5:
		back.members.append(_foot(Vector2(-10.*dir,i-2.),side,1))
	var reserve := Reserve.new()
	reserve.setup(Plans,1.)
	var op := Reserve.Breach.new()
	op.begin(0,unit,Vector2(-5.*dir,0.),1.)
	op.depth = 5.
	back.centre = Vector2(-10.*dir,0.)
	reserve.cover_advance(op,sections)
	_expect(unit.breach_order=="稳住缺口" and unit.movement_goal.x*dir<0.,"无邻队接应仍然深入")
	back.centre.x = -4.*dir
	reserve.cover_advance(op,sections)
	_expect(unit.breach_order=="突破纵队" and unit.movement_goal.x*dir>0.,"有邻队接应仍被固定在缺口")
	unit.engaged = 2
	unit.action = Seams.OrdersTree.DEFAULT
	unit.members[0].contact = true
	unit.members[1].contact = true
	var detached := unit.members[4]
	detached.screening = false
	detached.p.x = dir*2.5
	unit.free.append(detached)
	Seams.regroup(unit,1.)
	_expect(detached.screening and detached.seat.x*dir<0.,"失去目标后仍撇下交战主群")
	detached.screening = false
	detached.job = 1
	Seams.regroup(unit,1.)
	_expect(not detached.screening,"收束阵线覆盖了个人调令")

const Incursion := preload("res://scripts/field_line/incursion.gd")
const Book := preload("res://scripts/field_line/doctrine.gd")

func _detached(side: int) -> void:
	var controller := preload("res://scripts/field_line/reconstitution.gd").new()
	var plan := Plans.duplicate_deep(Resource.DEEP_DUPLICATE_ALL) as Book
	plan.plans[side].consolidate = true
	var ops: Array[Incursion] = []
	var groups: Array[Sector] = [Sector.new(),Sector.new()]
	for x in 4:
		for y in 3: groups[0].members.append(_foot(Vector2(x,y),side,0))
	for x in [1,2]:
		for y in [3,5,6]: groups[1].members.append(_foot(Vector2(x,y),side,1))
	for s in groups:
		s.team = side
		s.strength = 20
		s.fought = true
		s.observe([],1.,0.)
		s.nerve.sense(s,1.,{},0.)
	controller.combine(groups,ops,plan,2.,1.,[[],[]])
	_expect(controller.events.is_empty(),"仅掉队兵与邻队相连时错误合编")

func _consolidation(side: int) -> void:
	var controller := preload("res://scripts/field_line/reconstitution.gd").new()
	var plan := Plans.duplicate_deep(Resource.DEEP_DUPLICATE_ALL) as Book
	plan.plans[side].consolidate = true
	var ops: Array[Incursion] = []
	var groups: Array[Sector] = []
	for i in 2:
		var s := Sector.new()
		groups.append(s)
		s.team = side
		s.fought = true
		s.strength = 15
		for j in 6:
			s.members.append(_foot(Vector2(j%2,floori(j/2.)+i*6.),side,i))
		s.observe([],1.,0.)
		s.nerve.last = 6
		s.nerve.morale = 50.+i*20.
		s.nerve.shock = 10.+i*6.
		s.nerve.breaks = i
	controller.combine(groups,ops,plan,2.,1.,[[],[]])
	_expect(controller.events.is_empty(),"未实际会合就更换编制")
	var a := groups[0]
	var b := groups[1]
	for soldier in b.members: soldier.p.y -= 3.
	b.observe([],1.,0.)
	b.nerve.covering = 0
	controller.combine(groups,ops,plan,2.25,1.,[[],[]])
	_expect(controller.events.is_empty(),"掩护者被合编")
	b.nerve.covering = -1
	plan.plans[side].consolidate = false
	controller.combine(groups,ops,plan,2.5,1.,[[],[]])
	_expect(controller.events.is_empty(),"停用后仍然合编")
	plan.plans[side].consolidate = true
	controller.combine(groups,ops,plan,2.75,1.,[[],[]])
	_expect(b.absorbed_by==0 and b.members.is_empty() and a.members.size()==12 and a.merged_from==1,"合编人数或去向错误")
	_expect(a.strength==30 and a.nerve.last==12 and a.nerve.breaks==1 and a.nerve.morale==60. and a.nerve.shock==13.,"合编重置了损耗或士气")
	_expect(a.members.all(func(bf: Field.Foot)->bool: return bf.company==0) and a.nerve.main==12,"合编失去主群或存在双重归属")

func _wheel(side: int) -> void:
	const route := preload("res://scripts/field_line/flank_march.gd")
	var s := Sector.new()
	var f := route.Front.new()
	f.dir = 1. if side==0 else -1.
	f.width = 1.
	s.start = Vector2(-10.*f.dir,20.)
	s.target = Vector2(0.,30.)
	s.flank_point = Vector2(0.,24.)
	for i in 9: s.members.append(_foot(Vector2(-6.*f.dir,30.),side,0))
	s.formation.depth = 3.
	s.centre = s.start
	var early := route.waypoint(s,f)
	_expect(early.x*f.dir<=-s.formation.depth and early.y==s.target.y,"转弯未给后排行军留出纵深")
	var manual := Sector.new()
	manual.start = s.start
	manual.centre = s.start
	manual.target = s.target
	manual.members.assign(s.members)
	manual.formation.depth = s.formation.depth
	manual.mission.issue(Sector.Order.Mode.FLANK,1,0.,s.target,Vector2.RIGHT*f.dir,1)
	_expect(route.waypoint(manual,f)==Vector2(-3.*f.dir,30.) and early.x*f.dir< -3.,"自动转弯改变了手动迂回路线")
	s.centre = Vector2(-6.*f.dir,30.)
	route.waypoint(s,f)
	_expect(s.flank_stage==1,"已出外肩却没有沿翼行进")
	s.centre.x = -f.dir
	_expect(is_equal_approx(route.waypoint(s,f).y,s.target.y),"后排尚未过肩就向正面内切")
	var pinned := Sector.new()
	pinned.centre = s.flank_point
	for i in 2:
		var foot := _foot(pinned.centre+Vector2((1.-2.*i)*f.dir,0.),1-side,3)
		foot.contact = true
		foot.foe = _foot(foot.p-Vector2.RIGHT*f.dir,side,i)
		pinned.members.append(foot)
	_expect(is_equal_approx(route.outside(pinned,1.,1.,0).x,-f.dir),"自己碰到的敌人拖动了被牵制的前沿")
	s.distance = 1.
	s.centre.x = 2.*f.dir
	route.waypoint(s,f)
	_expect(s.flank_stage==1,"近敌或队心越线就提前转向")
	for i in 6: s.members[i].p.x = 2.*f.dir
	var strike := route.waypoint(s,f)
	_expect(s.flank_stage==2 and strike==s.flank_point,"整队过肩后没有内切到被牵制目标")

func _task(side: int) -> void:
	const Kind := preload("res://scripts/field_line/branch.gd").Kind
	var s := Sector.new()
	s.team = side
	s.revision = 1
	s.request = Kind.WHEEL
	s.flank_mark = 2
	s.flank_point = Vector2.DOWN
	s.flank_stage = 2
	var foe := _foot(Vector2.DOWN,1-side,1)
	foe.begin_order()
	var target := Sector.new()
	target.team = 1-side
	for i in 6: target.members.append(_foot(Vector2.DOWN,1-side,2))
	var groups := [s,Sector.new(),target]
	for i in 7:
		var b := _foot(Vector2.ZERO,side,0)
		b.id = i
		s.members.append(b)
		if i>=3: continue
		b.contact = true
		b.foe = foe
		s.engaged += 1
	s.mission.observe(s,1.,1.,groups)
	_expect(not s.mission.engaged() and s.mission.peak==0,"邻队拦截误报成包抄指定目标")
	foe.company = 2
	s.revision += 1
	s.request = Kind.WHEEL
	_expect(s.flank_stage==0 and not s.mission.owns(Kind.WHEEL,1),"新军令沿用了旧进度")
	s.flank_stage = 2
	s.mission.observe(s,2.,1.,groups)
	_expect(not s.mission.engaged() and s.mission.target_side_peak==3,"三人围住同一名散兵被误报成整队交战")
	for i in 3:
		target.members[i].id = 7+i
		target.members[i].begin_order()
		s.members[i].foe = target.members[i]
	s.mission.observe(s,2.05,1.,groups)
	_expect(s.mission.engaged() and s.flank_stage==3 and s.mission.side_peak==3,"过肩接敌后没有继续施压")
	s.revision += 1
	s.request = Kind.WHEEL
	s.flank_stage = s.mission.Leg.PASS
	s.centre.x = -3.*s.members[0].dir
	s.mission.observe(s,2.1,1.,groups)
	_expect(s.mission.engaged() and s.flank_stage==3,"先头两人已经触及目标侧面，后排拖住转向")
	target.nerve.phase = Sector.Resolve.Phase.FALL
	s.mission.observe(s,2.25,1.,groups)
	_expect(not s.mission.engaged() and s.mission.side_peak==3,"仍将退出战线的侧翼目标计入任务")
	s.request = -1
	_expect(not s.mission.engaged(),"撤令后仍保留旧接敌目标")
	s.request = Kind.RELIEF
	s.nerve.phase = Sector.Resolve.Phase.FALL
	s.mission.observe(s,3.,1.,groups)
	_expect(not s.mission.owns(Kind.RELIEF,s.revision),"撤退未打断驰援")

func _axes(side: int) -> void:
	var s := Sector.new()
	s.team = side
	var sections: Array[Sector] = [s]
	var dir := 1. if side==0 else -1.
	s.action = Seams.OrdersTree.DEFAULT
	var face := Vector2(dir,0.).rotated(PI*.5)
	var across := -face.orthogonal()*dir
	for i in 6:
		var b := _foot(across*(i-1)*1.04,side,0)
		b.id = i
		b.begin_order()
		s.members.append(b)
	s.formation.update(s,1.,0.,Vector2(dir,0.))
	var old := s.formation.slots.duplicate()
	for i in 4: s.formation.update(s,1.,(i+1)*.25,face)
	_expect(old==s.formation.slots and s.formation.forward.is_equal_approx(face),"转向重新洗牌或未转到新方向")
	var a := s.members[0]
	var c := s.members[2]
	var rear := s.members[1]
	rear.p = -face*1.24
	for shoulder in [a,c]:
		shoulder.contact = true
		shoulder.near.append(rear)
		rear.near.append(shoulder)
	Seams.cover([a,c],sections,1.,1.)
	_expect(rear.intent==Field.Intent.SEAM and rear.seat.length()<.6,"转向后补位仍按世界坐标排序")
	rear.offer(Field.Intent.SAFETY,-face*4.,face)
	rear.offer(Field.Intent.FORM,face*8.,face)
	_expect(rear.seat.is_equal_approx(-face*4.),"低优先级动作覆盖撤退")
	var field := Field.new()
	field.begin(.016,1.,0.,0.,INF)
	rear.ahead = a
	rear.room = 0.
	var wish := field._resolve(rear,face*2.+across,4.,.08)
	_expect(wish.is_equal_approx(across),"前排阻挡时未保留横移或继续前压")
	_expect(field._resolve(rear,-face,4.,.08).is_equal_approx(-face),"后退被前排错误截停")
	rear.ahead = null
	for b in s.members: b.near.clear()
	rear.begin_order()
	rear.offer(Field.Intent.POST,-face*8.,face)
	rear.foe = a
	s.request = preload("res://scripts/field_line/branch.gd").Kind.MASS
	s.action = s.request
	s.distance = 2.
	const motion := preload("res://scripts/field_line/formation_motion.gd")
	var director := motion.Director.new(side,1.)
	director.front.width = 1.
	director.front.dir = dir
	motion.execute(s,director,1.1)
	_expect(not rear.screening and rear.intent==Field.Intent.FREE,"接受突击令后近敌仍受待命点牵引")
	rear.foe = null
	s.members.assign([rear])
	s.formation.update(s,1.,1.25,face)
	_expect(s.formation.columns==1 and s.formation.slots.size()==1 and is_zero_approx(s.formation.width),"单人残队阵位越界")

func _wide_front(side: int) -> void:
	var units: Array[Sector] = []
	var dir := 1. if side==0 else -1.
	var edge := []
	for j in 2:
		var unit := Sector.new()
		units.append(unit)
		unit.action = Seams.OrdersTree.DEFAULT
		unit.team = side
		var z := -1. if j==0 else 1.
		unit.centre = Vector2(-dir,z*3.5)
		for i in 8:
			var b := _foot(Vector2(-dir*(i%3),z*(3.5+i*.25)),side,j)
			b.contact = i==0
			unit.members.append(b)
			if b.contact: edge.append(b)
		unit.members[1].duty = Field.Duty.COVER
		unit.members[2].reserve = true
	Seams.cover(edge,units,1.,1.)
	for s in units:
		var plugs := s.members.filter(func(u: Field.Foot)->bool: return u.intent==Field.Intent.SEAM)
		_expect(plugs.is_empty(),"未受命的两队被强制拉向空地")

	for unit in units:
		for foot in unit.members: foot.begin_order()
	units[0].nerve.phase = Sector.Resolve.Phase.FALL
	units[1].nerve.phase = Sector.Resolve.Phase.LINE
	edge[0].sensed_axis = Vector2.UP
	edge[1].sensed_axis = Vector2.DOWN
	Seams.cover(edge,units,1.,1.25)
	_expect(units[0].members.all(func(u: Field.Foot)->bool: return u.intent!=Field.Intent.SEAM)
		and units[1].members.all(func(u: Field.Foot)->bool: return u.intent!=Field.Intent.SEAM),"两队朝向不同或后撤时仍然跨队补线")

func _lateral_post(side: int) -> void:
	var s := Sector.new()
	s.team = side
	var dir := 1.-2.*side
	for i in 6:
		s.members.append(_foot(Vector2(i%2,floori(i/2.)),side,0))
		s.members[i].id = i
	s.bearing = Vector2(0.,4.)
	s.formation.update(s,1.,1.,Vector2.RIGHT*dir)
	s.formation.order(s,s.bearing,true,.3)
	_expect(s.movement_goal==s.bearing and s.members.all(func(b: Field.Foot)->bool:
		return b.seat.is_equal_approx(s.formation.station(b.id,Vector2(0.,.3)))),"限速整队时丢失侧向补线目的地或没有限制步幅")
	const Motion := preload("res://scripts/field_line/formation_motion.gd")
	var army := Motion.Director.new(side,1.)
	army.front.width = 1.
	army.front.dir = dir
	s.nerve.cohesion = 45.
	s.distance = 9.
	s.target = Vector2(2.*dir,9.)
	for kind in [Motion.Kind.RELIEF,Motion.Kind.MASS]:
		s.request = kind
		s.action = kind
		s.arrived = false
		Motion.execute(s,army,2.)
		var expected := s.target+Vector2(dir*(.9 if kind==Motion.Kind.RELIEF else 2.5),0.)
		_expect(not s.arrived and s.movement_goal.is_equal_approx(expected),"整队短步导致突击或驰援误报到达")
		if kind==Motion.Kind.RELIEF:
			_expect(s.members[0].seat.is_equal_approx(s.formation.station(s.members[0].id,expected.normalized()*.3)),"驰援队未向远处目标收拢")

func _lane(side: int) -> void:
	var s := Sector.new()
	s.team = side
	var dir := 1. if side==0 else -1.
	s.centre = Vector2(-6.*dir,0.)
	for j in 12:
		var b := _foot(s.centre+Vector2(-dir*(j%3),(j%4)-1.5),side,0)
		b.pace = 3.
		b.man.velocity = Vector3.RIGHT*dir*3.
		s.members.append(b)
	var guards := [_foot(Vector2(0.,-5.),1-side,1),_foot(Vector2(0.,5.),1-side,1)]
	var field := [s.members,guards]
	const Breach := Reserve.Breach
	var point := Breach.crossing(s,guards,1.,Plans,field)
	_expect(point==Vector2.ZERO,"成队向空通道前进没有预警")
	var obstruction := _foot(Vector2(-2.*dir,1.),side,2)
	field[0] = s.members.duplicate()
	field[0].append(obstruction)
	_expect(not Breach.crossing(s,guards,1.,Plans,field).is_finite(),"把被己方队列挡住的后援当成突进队")
	for b in s.members: b.man.velocity = Vector3.ZERO
	_expect(not Breach.crossing(s,guards,1.,Plans,[s.members,guards]).is_finite(),"静止队触发了封口")
	var op := Breach.new()
	op.begin(0,s,point,1.)
	var response := Reserve.new()
	response.setup(Plans,1.)
	var stop := Sector.new()
	stop.team = 1-side
	stop.standby = true
	stop.strength = 10
	for i in 10: stop.members.append(_foot(Vector2(6.*dir,i-5.),1-side,1))
	var pool: Array[Sector] = [stop]
	_expect(not response._choose(op,Reserve.Role.REAR,point,pool,15) and response._choose(op,Reserve.Role.STOP,point,pool,15)==stop,"单队预备兵力没有优先拦截")
	op.close()

func _thrust(side: int) -> void:
	var tactic := preload("res://scripts/field_line/thrust.gd").new()
	var book := Plans.duplicate_deep(Resource.DEEP_DUPLICATE_ALL) as Reserve.Doctrine
	var s := Sector.new()
	s.team = side
	s.mobile = true
	var guard := Sector.new()
	guard.team = 1-side
	var units: Array[Sector] = [s,guard]
	var dir := 1.-2.*side
	for i in 12:
		var foot := _foot(Vector2(-dir*(1.+floorf(i/4.)),(i%4)-1.5),side,0)
		s.members.append(foot)
	s.observe([],1.,0.)
	s.nerve.main = 12
	var edge := []
	for z in [-4.,-3.,3.,4.]:
		edge.append(_foot(Vector2(0.,z),1-side,1))
	tactic.plan(side,units,edge.slice(0,2),edge,book,1.,0.)
	_expect(not tactic.company,"没有两肩时不能误认内线突破")
	var blocked := edge.duplicate()
	for z in [-1.,0.,1.]: blocked.append(_foot(Vector2(0.,z),1-side,1))
	tactic.plan(side,units,edge,blocked,book,1.,.25)
	_expect(not tactic.company,"有守军堵住的路不发起穿插")
	tactic.plan(side,units,edge,edge,book,1.,.5)
	tactic.advance(1.,units,book,.5)
	_expect(tactic.company==s and s.members[0].column_move,"通道开启后整队穿插")
	_expect(Reserve.Breach.entered(s,edge,1.,book)==Vector2.INF,"收到命令不代表已经通过")
	s.centre.x = 5.*dir
	tactic.advance(1.,units,book,.6)
	_expect(s.breach_order=="稳住缺口" and s.movement_goal.x*dir<5.,"无接应时穿插命令覆盖了限深")
	var wing := Sector.new()
	wing.team = side
	wing.mobile = true
	for k in 8: wing.members.append(_foot(Vector2(0.,k%4),side,2))
	wing.observe([],1.,0.)
	units.append(wing)
	var helper := tactic.propose(units,units,1.)
	_expect(helper==wing and not tactic.support,"提名阶段应保留第二梯队可调")
	if helper: tactic.commit(helper)
	tactic.advance(1.,units,book,.7)
	_expect(tactic.support==wing and wing.breach_order=="接应突击" and s.movement_goal.x*dir>5.,"第二梯队到位后未接应")
	s.nerve.phase = Sector.Resolve.Phase.FALL
	tactic.plan(side,units,edge,edge,book,1.,.75)
	_expect(not tactic.company and not s.thrust.is_finite() and not wing.thrust.is_finite(),"士气要求撤退后停止突击")

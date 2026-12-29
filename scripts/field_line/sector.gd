extends RefCounted
## 一个初始分队的局部战况。每次下令只读取同一物理步的存活脚点。
const Field := preload("res://scripts/field_line/open_contact.gd")
const Rule := preload("res://scripts/field_line/order_rule.gd")
const Resolve := preload("res://scripts/field_line/resolve.gd")
var nerve := Resolve.new()
var body := preload("res://scripts/field_line/formation_body.gd").new()
var formation := preload("res://scripts/field_line/formation_shape.gd").new()
const Order := preload("res://scripts/field_line/field_order.gd")
var mission := Order.new()

func controlled() -> bool:
	return mission.directed()

var members: Array[Field.Foot] = []
var free: Array[Field.Foot] = []
var team: int
var mobile := false
var wing := false
# 军团分配目标，行为树决定是否采纳。前线近战仍可打断行进。
var request := -1:
	set(value):
		if controlled(): return
		if value<0 and mission.owns(mission.kind,mission.revision):
			mission.finish("军令撤销或接替")
		elif value>=0 and not mission.owns(value,revision):
			mission.start(value,revision)
		request = value
var target := Vector2.ZERO
var expiry := INF
var chosen := -1
var duty := -1
var stance := Field.Stance.FREE
var action := -1
var decision := "列阵"
var values := PackedFloat32Array()
var start := Vector2.ZERO
var ordered_at := 0.
var arrived := false
var movement_goal := Vector2.ZERO
var orders_issued := 0
var flank_stage: int:
	get: return mission.leg
	set(value): mission.leg = value
var flank_mark := -1
var flank_point := Vector2.INF
var flank_lost := 0.
# 保留原编号供面板和复盘查询，合编后只有接收队继续下令。
var absorbed_by := -1
var merged_from := -1
var merged_at := -INF
var mandate := 0.
var revision := 0
var accepted := -1
var rejected := -1
var assemble_here := false
var discipline := ""
var bearing := Vector2.INF
var normal := Vector2.RIGHT
var post := Vector2.INF
var prey := -1
var chase_id := -1
var chase_until := 0.
var pursuit_target := Vector2.INF
var standby := false
var column := false
var thrust := Vector2.INF
var breach_order := ""
var home := Vector2.ZERO
var assigned := -1
var role := -1
var strength := 0
var centre := Vector2.ZERO
var opponent := Vector2.ZERO
var heading := Vector2.ZERO
var line := Vector2.ZERO
var distance := INF
var dispersion := 0.
var engaged := 0
var fought := false
var clear_since := 0.

var peak_contact := 0
var ready := false
var rally_end := 0.
var rally_anchor := Vector2.ZERO
var rally_cooldown := 0.
var rally_direction := Vector2.ZERO

# 只说明这支队仍在支援距离内。是否守住后路由穿插任务结合落点另判。
func in_support_range(at: Vector2, side: int, pitch: float) -> bool:
	if team!=side or standby or members.size()<4 or not members[0].active: return false
	return nerve.phase==Resolve.Phase.LINE and centre.distance_to(at)<=pitch*5.7

# 纵队与穿插共用同一条纵深约束。领头队失去侧后接应时主动收住。
func supported_step(units: Array,pitch: float,depth: float,limit: float,stride: float) -> float:
	if depth<=limit-2.2: return stride
	for ally in units:
		if ally!=self and ally.in_support_range(centre,team,pitch): return stride
	return clampf(limit-1.-depth,-1.,stride)

# 指令可在两次战术评估之间到达。当场按仍在战场的成员取点，不覆盖全军上一拍的战况。
func live_centre() -> Vector2:
	var sum := Vector2.ZERO
	var count := 0
	for b in members:
		if b.man.hp<=0. or not b.man.deployed: continue
		sum += b.p
		count += 1
	return sum/count if count>0 else Vector2.INF

func departure() -> String:
	if absorbed_by>=0: return "编入 #%d"%absorbed_by
	return "已离场" if nerve.retired>0 else "已阵亡"

# 决策前收回已经终止的自动令，避免继续占着目标或机动岗位。玩家令由 Direct.prepare 单独裁决。
func review_order(now: float) -> void:
	if request>=0 and not mission.validate_order(self,now):
		request = -1

func can_redeploy(now: float) -> bool:
	if controlled() or nerve.unavailable() or engaged>0 or members.size()<4: return false
	return not fought or (now-clear_since>=2. and members.size()*2>=strength and dispersion<=3.8 and distance>=3.)

func observe(enemies: Array, pitch: float, depth: float) -> void:
	breach_order = ""
	engaged = 0
	centre = Vector2.ZERO
	distance = INF
	free.clear()
	ready = false
	var face := formation.forward if formation.ready else Vector2(1. if team==0 else -1.,0.)
	var bounds := formation.extent(members.size(),formation.frontage(members.size(),wing),pitch)
	body.capture(members,face,bounds.x,bounds.y,pitch)
	if members.is_empty(): return
	strength = maxi(strength,members.size())
	var lead := -INF
	for b in members:
		centre += b.p
		if not b.reserve: lead = maxf(lead,b.p.dot(face))
		if b.contact: engaged += 1
	peak_contact = maxi(peak_contact,engaged)
	if peak_contact>=2: fought = true
	centre /= members.size()
	dispersion = 0.
	for b in members:
		dispersion += b.p.distance_to(centre)
		if b.active and not b.contact and b.man.swing<0.: free.append(b)
	dispersion /= members.size()*pitch
	# 最近的敌群给出统一方向，附近接战的敌人优先，单个离队目标不牵动整队。
	prey = -1
	var nearest := INF
	for e: Field.Foot in enemies:
		# 已经放弃战场的散兵只引发近身自卫，不能牵着整个分队横穿战场。
		if e.duty==Field.Duty.EXIT: continue
		var d := centre.distance_squared_to(e.p)
		var cost := d*(.86 if e.contact else 1.)
		if e.duty in [Field.Duty.FLEE,Field.Duty.FALL]: cost += 24.*pitch*pitch
		if cost<nearest:
			nearest = cost
			opponent = e.p
			prey = e.company
		distance = minf(distance,d)
	distance = sqrt(distance)/pitch
	for b in members:
		b.has_support = nearest<INF
		b.support = opponent
		# 支援队末排随本段前排行进，避免所有人压在同一接触面。前列耗尽就补上。
		if b.reserve and depth>0. and lead>-INF and members.size()>=10:
			var pos := b.p+face*maxf(0.,lead-depth*pitch-b.p.dot(face))
			if formation.slots.has(b.id) and fought:
				var offset := formation.station(b.id,centre)-pos
				pos += offset-face*offset.dot(face)
			else: pos.y = b.order.y
			b.offer(Field.Intent.DEPTH,pos,face)
	ready = fought and free.size()>=3 and engaged*2<peak_contact and nearest<INF

func assemble(rule: Rule, time: float, pitch: float, candidates: Array[Field.Foot]) -> Array[Vector2]:
	var slots: Array[Vector2] = []
	var rally := rule.kind==Rule.Kind.RALLY
	if not ready or candidates.size()<3: return slots
	if rally:
		if distance<2. or (time>=rally_end and time<rally_cooldown): return slots
		if time>=rally_end:
			if dispersion<rule.threshold: return slots
			rally_anchor = centre
			rally_direction = centre.direction_to(opponent)
			rally_end = time+rule.hold
			rally_cooldown = rally_end+3.
		elif time>rally_end-.5 and dispersion<rule.threshold*.75: return slots
	elif distance<rule.threshold and not (candidates.any(func(b: Field.Foot) -> bool: return b.job==rule.kind and time<b.locked_until) and distance>1.65):
		return slots
	var next := centre.direction_to(opponent)
	if not rally:
		# 从解放的阵段斜切向敌群的侧后。以最近敌人周围仍有接战的侧翼作支点。
		var flank := opponent+Vector2(1. if team==0 else -1.,0.)*pitch*clampf(distance-2.,0.,2.)
		next = centre.direction_to(flank)
	if rally: heading = rally_direction
	elif heading==Vector2.ZERO: heading = next
	else: heading = heading.rotated(clampf(heading.angle_to(next),-.34,.34))
	line = heading.orthogonal()
	var count := mini(rule.limit,candidates.size())
	var width := mini(6,ceili(sqrt(count*1.5)))
	var offset := (ceili(float(count)/width)-1)*.5
	var anchor := rally_anchor if rally else centre+heading*2.8*pitch
	for i in count:
		var row := floori(float(i)/width)
		var rank_size := mini(width,count-row*width)
		var lateral := (i%width-(rank_size-1)*.5)*pitch*1.045
		slots.append(anchor+line*lateral+heading*(offset-row)*pitch*1.09)
	return slots

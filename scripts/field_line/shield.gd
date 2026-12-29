extends RefCounted
## 世界平面中的朝向。盾的防护宽度由持盾者此刻的动作决定，与贴图翻转、阵营无关。
const Field := preload("res://scripts/field_line/open_contact.gd")
const RAISED := .574  # 正面半角 55°
const ATTACKING := .891  # 挥击时 27°
const TURN_RATE := 4.7
const RESET := .16

static func face(b: Field.Foot, dt: float) -> void:
	var desired := b.facing
	if b.man.swing>=0.:
		desired = b.strike_axis
	if desired.is_zero_approx(): return
	var diff := b.guard_axis.angle_to(desired)
	b.guard_axis = b.guard_axis.rotated(clampf(diff,-TURN_RATE*dt,TURN_RATE*dt)).normalized()

static func under_attack(b: Field.Foot) -> bool:
	for enemy: Field.Foot in b.near:
		var m := enemy.man
		if enemy.team==b.team or m.swing<0. or m.released or m.focus!=b.id or m.hp<=0.: continue
		if m.SWING_TIME*m.profile.attack_contact_fraction-m.swing>RESET: continue
		if b.guard_axis.dot(b.p.direction_to(enemy.p))>=RAISED: return true
	return false

# 同一时间只能迎住一把武器，先处理最靠近盾心的方向，再扣耐久。侧后攻击绕过盾。
static func intercept(b: Field.Foot, axis: Vector2, force: float, tick: int, dt: float) -> float:
	if b.man.armor<=0. or tick<b.guard_ready or b.duty in [Field.Duty.FLEE,Field.Duty.EXIT]: return 0.
	var alignment := axis.dot(b.guard_axis)
	var attacking := b.man.swing>=0. and b.man.swing<.50
	if alignment<(ATTACKING if attacking else RAISED): return 0.
	# 正举盾受击比盾边接触更省耐久。挥击时仅覆盖正中心且不能借后排支撑卸力。
	var cost := 1. if attacking else lerpf(1.,.68,smoothstep(RAISED,1.,alignment))
	var stopped := minf(force,b.man.armor/cost)
	b.man.armor = maxf(0.,b.man.armor-stopped*cost)
	b.last_block = tick
	b.block_axis = axis
	b.guard_ready = tick+ceili(RESET/dt)
	return stopped

# 邻兵只能截住穿过自己盾缘的斜劈。正面自保优先，挡住后同样扣自己的盾与恢复时间。
static func neighbour(target: Field.Foot, source: Field.Foot, pitch: float, tick: int, due: Dictionary) -> Field.Foot:
	if target.stance!=Field.Stance.WALL or target.duty>=0: return null
	var ray := (source.p-target.p)/pitch
	var axis := ray.normalized()
	if axis.dot(target.axis)<RAISED: return null
	var best := .67
	var guard: Field.Foot
	for a: Field.Foot in target.near:
		if a.team!=target.team or a.stance!=Field.Stance.WALL or a.duty>=0 or due.has(a): continue
		if a.man.hp<=0. or not a.man.deployed or a.man.armor<=0. or a.man.swing>=0. or tick<a.guard_ready: continue
		if a.guard_axis.dot(target.axis)<.76 or a.guard_axis.dot(axis)<RAISED: continue
		var delta := (a.p-target.p)/pitch
		if delta.length_squared()>1.55 or absf(delta.dot(target.axis))>.48: continue
		var centre := delta+a.guard_axis*.46
		var depth := centre.dot(axis)
		if depth<=.22 or depth>=ray.length(): continue
		var offset := absf(centre.cross(axis))
		if offset>=best or under_attack(a) or a.p.direction_to(source.p).dot(a.guard_axis)<RAISED: continue
		best = offset
		guard = a
	return guard

extends RefCounted
## 独立于攻城的近战步。先收集同一拍的接触，再结算伤亡，最后才准许下一轮起手。
const Field := preload("res://scripts/field_line/open_contact.gd")
const Shield := preload("res://scripts/field_line/shield.gd")
const Space := preload("res://scripts/field_line/weapon_space.gd")
const FOLLOW_THROUGH := .24
const SWEEP := .5
var rng := RandomNumberGenerator.new()
var melee_hits := [0,0]
var damaging := [0,0]
var blocks := [0,0]
var cover := [0,0]
var hook_hits := [0,0]
var cracks := [0,0]
var stopped := [0.,0.]
var flanked := [0,0]
var assists := [0,0]
var misses := [0,0]
var simultaneous_returns := 0
var guarded_pauses := 0
var _braced := {}
var _warnings: Array[Field.Foot] = []
var space := Space.new()
var _due := {}
var _ready: Array[Field.Foot] = []

func summary() -> Dictionary:
	return {"contacts":melee_hits,"damaging":damaging,"guarded":blocks,"absorbed":stopped,"side_or_rear":flanked,
		"assists":assists,"misses":misses,"guard_steps":guarded_pauses,"same_tick_returns":simultaneous_returns,
		"obstructed_candidates":space.obstructed,"neighbour":cover,"hook_side_hits":hook_hits,"focused_hits":cracks}

func resolve(field: Field, tick: int, pitch: float, dt: float) -> void:
	_due.clear()
	_ready.clear()
	_braced.clear()
	_warnings.clear()
	space.clear()
	for b: Field.Foot in field.bodies:
		if not b.active: continue
		var man := b.man
		if man.hp<=0. or not man.deployed: continue
		Shield.face(b,dt)
		if man.swing>=0.:
			if man.released: continue
			var target := field.soldiers[man.focus]
			if target.man.hp<=0. or not target.man.deployed:
				man.contact()
				continue
			var toward := b.p.direction_to(target.p)
			if toward.dot(b.strike_axis)>=SWEEP: man.track(target.man.pos)
			if man.contact():
				_release(b,target,toward,pitch)
			else:
				space.claim(target.id,-toward)
				if target.stance==Field.Stance.WALL and man.SWING_TIME*man.profile.attack_contact_fraction-man.swing<=.12:
					_warnings.append(b)
		elif man.cooldown<=0. and not b.opposition.is_empty() and not b.pressing and (b.duty<0 or not b.yielding):
			_ready.append(b)
	# 等所有人完成转身和出手采集，避免按扫描顺序提前占盾。
	for b in _warnings:
		var target := field.soldiers[b.man.focus]
		if target.man.armor>0. and target.guard_ready<=tick and (target.man.swing<0. or target.guard_axis.dot(target.p.direction_to(b.p))>=Shield.ATTACKING): continue
		var ally := Shield.neighbour(target,b,pitch,tick,_due)
		if ally: _braced[ally.id] = true
	for target: Field.Foot in _due:
		_settle(target,_due[target],tick,dt,pitch)
	for b in _ready:
		if b.man.hp<=0.: continue
		# 只读已经起手的敌人。被夹攻且盾前有即将到达的挥击时，让出这次抢攻机会。
		if b.man.armor>0. and b.guard_ready<=tick and (_braced.has(b.id) or (space.threatened(b.id) and Shield.under_attack(b))):
			guarded_pauses += 1
			continue
		_start(b,field.soldiers,tick,pitch)

func _start(b: Field.Foot, all: Array[Field.Foot], tick: int, pitch: float) -> void:
	var man := b.man
	var observing := true
	if man.focus>=0:
		var old := all[man.focus]
		observing = not (old.man.hp>0. and old.man.deployed and old.p.distance_squared_to(b.p)<=man.melee_reach()**2)
	if observing and not man.response.observing(tick): return
	var id := space.select(b,all,pitch)
	if id<0 or (observing and not man.response.ready_to_strike(tick,man.velocity.length())): return
	b.strike_axis = b.p.direction_to(all[id].p)
	man.strike(id,all[id].man.pos,rng.randf_range(.77,1.02))
	space.claim(id,-b.strike_axis)

func _release(b: Field.Foot, target: Field.Foot, toward: Vector2, pitch: float) -> void:
	if toward.dot(b.strike_axis)<SWEEP or b.p.distance_to(target.p)>=b.man.melee_reach()+FOLLOW_THROUGH or not Space.clear_lane(b,target,pitch):
		misses[b.team] += 1
		return
	if not _due.has(target): _due[target] = []
	_due[target].append(b)

func _settle(target: Field.Foot, incoming: Array, tick: int, dt: float, pitch: float) -> void:
	# 同拍迎击最正面的威胁。等角时优先挡重击，避免先遍历的一方抢到盾位。
	var best := -INF
	var primary: Field.Foot
	for b: Field.Foot in incoming:
		var alignment := target.p.direction_to(b.p).dot(target.guard_axis)
		if alignment>best or (alignment==best and b.man.profile.stats.damage>primary.man.profile.stats.damage):
			best = alignment
			primary = b
	var total := 0.
	for b: Field.Foot in incoming:
		b.exchange(target)
		target.exchange(b)
		var power := b.man.profile.stats.damage
		var axis := target.p.direction_to(b.p)
		var absorbed := Shield.intercept(target,axis,power,tick,dt) if b==primary else 0.
		if absorbed==0. and target.stance==Field.Stance.WALL:
			var guard := Shield.neighbour(target,b,pitch,tick,_due)
			if guard:
				absorbed = Shield.intercept(guard,guard.p.direction_to(b.p),power,tick,dt)
				if absorbed>0.:
					cover[target.team] += 1
					guard.last_cover = tick
					guard.protected_id = target.id
		if absorbed>0.:
			blocks[target.team] += 1
			stopped[target.team] += absorbed
		if axis.dot(target.guard_axis)<Shield.RAISED:
			flanked[b.team] += 1
			if b.hook==target.id and b.turned:
				b.last_hook = tick
				hook_hits[b.team] += 1
		if b.stance==Field.Stance.ASSAULT and target.last_attacker!=b.id and tick-target.last_contact<=ceili(.5/dt) and axis.dot(target.last_axis)<=Space.SAME_SHOULDER:
			cracks[b.team] += 1
		if b.man.hp<=0.: simultaneous_returns += 1
		if power-absorbed>.001: damaging[b.team] += 1
		melee_hits[b.team] += 1
		total += maxf(0.,power-absorbed)
		if target.last_attacker!=b.id and tick-target.last_contact<=ceili(.25/dt) and axis.dot(target.last_axis)<=Space.SAME_SHOULDER:
			target.last_assist = tick
			assists[b.team] += 1
		target.last_contact = tick
		target.last_attacker = b.id
		target.last_axis = axis
	if total>.001: target.man.wound(total)

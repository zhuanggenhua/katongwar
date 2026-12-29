extends RefCounted
## 只搜索己方突破口周围的敌军。箭矢和石弹在发射时锁定落点，到达后按位置结算。
const Man := preload("res://scripts/siege/fighter.gd")
const Column := preload("res://scripts/siege/column.gd")
const Front := preload("res://scripts/siege/front_line.gd")
const CHEST := Vector3.UP*.94

class Flight:
	var start: Vector3
	var end: Vector3
	var age := 0.
	var duration: float
	var height: float
	var owner: int
	var power: float
	var stone: bool
	var bay := -1
	func point(offset := 0.) -> Vector3:
		var t := clampf((age+offset)/duration,0.,1.)
		return start.lerp(end,t)+Vector3.UP*(4.*height*t*(1.-t))

signal masonry_hit(bay: int, point: Vector3)
signal impact(point: Vector3, power: float)
var missiles: Array[Flight] = []
var melee_hits := [0,0]
var arrow_hits := 0
var volleys := 0
var rocks := 0
var stone_hits := 0
var simultaneous := 0
var _tick := 0
var attacks: Array[Man] = []
var defenders: Array[Man] = []
# 门洞两队的对手表一经部署保持顺序。转派只改变当前脚点和参战资格，不改变挥击锁定的索引。
var gate_guards: Array[Man] = []
var gate_attack: Array[Man] = []
# 只预占真实挥击接触前的目标，每帧按仍然存活的出手者重建。
var _claims: Dictionary[Man,int] = {}
var archers: Array[Man] = []
var rng := RandomNumberGenerator.new()

func _init() -> void:
	rng.seed = 7349

func lob(start: Vector3,at: Vector3,side: int,bay := -1) -> void:
	var shot := Flight.new()
	shot.stone = true
	shot.bay = bay
	shot.owner = side
	shot.start = start
	shot.end = at
	shot.duration = clampf(at.distance_to(start)/28.,1.35,2.9)
	# 脱钩后沿投索切线抛出，落差大时也先越过机架。
	var span := Vector2(at.x-start.x,at.z-start.z).length()
	shot.height = maxf(shot.duration*shot.duration*2.5,(span+start.y-at.y)*.25)
	shot.power = 83.
	missiles.append(shot)
	rocks += 1

func _shoot(man: Man,target: Man) -> void:
	var arrow := Flight.new()
	arrow.owner = 1
	arrow.start = man.pos+CHEST
	arrow.duration = clampf(man.pos.distance_to(target.pos)/32.,.28,1.14)
	arrow.height = arrow.duration*2.65
	arrow.end = target.pos+CHEST
	# 预判脚点运动，不能把后撤或横移误读为沿武器方向冲锋。
	arrow.end += target.velocity.limit_length(3.5)*arrow.duration
	man.aim = arrow.end-CHEST
	arrow.power = man.profile.stats.damage
	missiles.append(arrow)
	volleys += 1

func advance(dt: float) -> void:
	_tick += 1
	for i in range(missiles.size()-1,-1,-1):
		var shot := missiles[i]
		shot.age += dt
		if shot.age<shot.duration:
			continue
		missiles.remove_at(i)
		var enemies := attacks if shot.owner==1 else defenders
		if shot.stone:
			if shot.bay>=0:
				masonry_hit.emit(shot.bay,shot.end)
			else:
				impact.emit(shot.end,2.)
			for man in enemies:
				if man.hp<=0. or not man.deployed: continue
				var r := (man.pos+CHEST).distance_to(shot.end)
				if r<3.25:
					man.damage(shot.power*(1.-.6*r/3.25))
					stone_hits += 1
		else:
			var target := nearest(shot.end-CHEST,enemies,1.15)
			if target>=0:
				enemies[target].damage(shot.power)
				impact.emit(shot.end,.42)
				arrow_hits += 1

func nearest(p: Vector3,enemies: Array[Man],radius: float) -> int:
	var best := radius*radius
	var choice := -1
	for j in enemies.size():
		var other := enemies[j]
		if other.hp<=0. or not other.deployed: continue
		var d := other.pos.distance_squared_to(p)
		if d<best:
			choice = j
			best = d
	return choice

# 墙上同层接战时转身支援梯口。城楼不隔层射击，女墙下方留出死角。
func _in_view(bow: Man, man: Man) -> bool:
	if man.hp<=0.: return false
	if absf(bow.pos.y-man.pos.y)<.45:
		return absf(man.pos.z-bow.pos.z)<9. and man.pos.x>=-1.6
	return man.pos.y<4. and man.pos.x>=maxf(6.,bow.pos.x+4.)

func shoot_down() -> void:
	for bow in archers:
		if bow.hp<=0. or bow.traveling: continue
		if bow.swing>=0.:
			bow.track(attacks[bow.focus].pos)
			if bow.contact() and _in_view(bow,attacks[bow.focus]):
				_shoot(bow,attacks[bow.focus])
		elif bow.cooldown<=0.:
			var reach := bow.profile.stats.reach/Man.PX+bow.pos.y*1.7
			var index := -1
			var best := reach*reach
			for k in attacks.size():
				var man := attacks[k]
				if not _in_view(bow,man):
					continue
				var squared := man.pos.distance_squared_to(bow.pos)
				if squared<best:
					best = squared
					index = k
			if index>=0:
				bow.strike(index,attacks[index].pos,rng.randf_range(2.55,3.8))
			else:
				bow.cooldown = rng.randf_range(.17,.28)

func bind_gate(col: Column) -> void:
	gate_guards.append_array(col.defense)
	gate_attack.append_array(col.members)

func _commit(allies: Array[Man],targets: Array[Man]) -> void:
	for man in allies:
		if man.swing>=0. and not man.released and man.hp>0.:
			var victim := targets[man.focus]
			_claims[victim] = _claims.get(victim,0)+1

# 两支中军同一时刻共享预约。已转去破口的人仍有稳定编号，但不再替门口占位。
func clash_gate(left: Column,right: Column) -> void:
	if not left.open and not right.open: return
	_claims.clear()
	for col: Column in [left,right]:
		_commit(col.members,gate_guards)
		_commit(col.defense,gate_attack)
	var active := _exchange(left,gate_guards,gate_attack,true)
	active += _exchange(right,gate_guards,gate_attack,true)
	simultaneous = maxi(simultaneous,active)

func clash(col: Column) -> void:
	if not col.open: return
	var foes := defenders if col.wing else col.defense
	_claims.clear()
	# 登梯纵列仍跟随各自路线。门洞和破口在同一平面上可斜向协攻。
	var grouped := not col.wing or col.files.size()>2
	if grouped:
		_commit(col.members,foes)
		_commit(col.defense,col.members)
	simultaneous = maxi(simultaneous,_exchange(col,foes,col.members,grouped))

func _exchange(col: Column,foes: Array[Man],rivals: Array[Man],grouped: bool) -> int:
	var engaged := 0
	for man in col.members:
		if man.hp<=0. or man.distance<0.: continue
		if col.wing and man.distance<=col.files[man.lane].post-3.5: continue
		if not col.wing and man.pos.x>8.: continue
		var role := col.front.order(man) if col.front else null
		# 跨过门槛或正在穿过空列的人交还给行军。已经出手的攻击必须照常收势、验距。
		if man.swing<0. and col.front:
			# 翼队越过瓦砾后仍可改派登楼，越线计数不能代替是否还在本段行军。
			if (man.passed and not col.wing) or (role and role.passing): continue
		_engage(man,foes,0,grouped,role)
		if man.swing>=0.: engaged += 1
	for guard in col.defense:
		if guard.hp>0.:
			_engage(guard,rivals,1,grouped)
	return engaged

func _engage(man: Man,enemies: Array[Man],side: int,grouped: bool,role: Front.Strip = null) -> void:
	var reach := man.melee_reach()
	if man.swing>=0.:
		var victim := enemies[man.focus]
		if victim.hp>0.: man.track(victim.pos)
		if man.contact():
			if victim.hp>0. and victim.pos.distance_to(man.pos)<reach+.24:
				victim.damage(man.profile.stats.damage)
				impact.emit(victim.pos.lerp(man.pos,.28)+CHEST,.86)
				melee_hits[side] += 1
	elif man.cooldown<=0.:
		var observing := grouped and not (man.focus>=0 and enemies[man.focus].hp>0.
				and man.pos.distance_squared_to(enemies[man.focus].pos)<=reach*reach)
		if observing and not man.response.observing(_tick): return
		# 邻列同时接战时，优先补击盾已破或正被夹攻的对手。
		var j := -1
		var score := INF
		for i in enemies.size():
			var rival := enemies[i]
			if rival.hp<=0. or not rival.deployed or (rival.lane>=0 and rival.distance<0.): continue
			var d := man.pos.distance_to(rival.pos)
			if d>reach: continue
			if role and role.flank and role.flank.hp>0. and rival!=role.flank: continue
			var value := d+.010*(rival.hp+rival.armor)
			# 侧前方有人正在出手时，优先援护受击同伴。仍须在自己的武器范围内。
			if rival.swing>=0. and not rival.released: value -= .29
			if i==man.focus: value -= .14
			if grouped:
				var count: int = _claims.get(rival,0)
				# 门侧被突破时，已经走到肩旁的敌人比正前方的残血目标更急迫。
				# 仅影响下一次选敌，仍须在自己的攻击范围内，不能打断当前挥击。
				if side==1 and is_same(enemies,gate_attack) and absf(man.pos.z-rival.pos.z)>.72:
					var lead := rival.pos.x-man.pos.x
					value -= 1.-smoothstep(0.,reach*.60,lead)
				if count==1 and absf(man.pos.z-rival.pos.z)>.72 and rival.hp+rival.armor>man.profile.stats.damage:
					value -= .72
				elif count>=2:
					value += .65
			if value<score:
				j = i
				score = value
		if j>=0:
			if observing and not man.response.ready_to_strike(_tick,man.velocity.length()): return
			man.strike(j,enemies[j].pos,rng.randf_range(.77,1.02))
			if grouped: _claims[enemies[j]] = _claims.get(enemies[j],0)+1
		elif not grouped:
			man.cooldown = .09

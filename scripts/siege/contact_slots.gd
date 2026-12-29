extends RefCounted
## 为前沿的空位找可达落脚点。只给出短期移动意图，脚点仍由通道的接触约束求解。
const Man := preload("res://scripts/siege/fighter.gd")
const Front := preload("res://scripts/siege/front_line.gd")
const BLOCK_TIME := .14
const CLAIM_TIME := .54
const MAX_HELPERS := 2

class Claim:
	var owner: Man
	var foe: Man
	var goal: Vector2
	var lateral: Dictionary[Man,float] = {}
	var time := CLAIM_TIME
	var cost := 0.

var _claims: Array[Claim] = []
var _waiting: Dictionary[Man,float] = {}
var _targets: Dictionary[Man,float] = {}
var _owners: Dictionary[Man,Claim] = {}
var _last: Dictionary[Front.Strip,Man] = {}
var _vacant: Dictionary[Front.Strip,float] = {}
var _pitch: float
var _side: float
var _gap: float
var blocked: Array[Man] = []
var granted := 0
var relays := 0

func _init(pitch: float,side: float) -> void:
	_pitch = pitch
	_side = side
	_gap = pitch+.015

func _point(m: Man) -> Vector2:
	return Vector2(m.pos.x,m.pos.z*_side)

func _publish(c: Claim) -> void:
	_owners[c.owner] = c
	_targets[c.owner] = c.goal.y
	for ally in c.lateral:
		_targets[ally] = c.lateral[ally]

# 同一物理步只读一套位置。持有者进入攻击距离后保留很短的收步空隙，防止立即被挤出。
func plan(front: Front,allies: Array[Man],attacking: bool,bounds: Callable,dt: float) -> void:
	blocked.clear()
	_targets.clear()
	_owners.clear()
	for i in range(_claims.size()-1,-1,-1):
		var c := _claims[i]
		c.time -= dt
		if c.owner.swing>=0.: c.time = minf(c.time,.10)
		if c.time<=0. or c.owner.hp<=0. or c.owner.passed or c.foe.hp<=0. or c.foe.passed:
			_claims.remove_at(i)
		else:
			_publish(c)
	var stalled: Dictionary[Man,float] = {}
	var sign_x := -1. if attacking else 1.
	for line in front.lines:
		var m := line.lead if attacking else line.guard
		var enemy := line.guard if attacking else line.lead
		var prev := _last.get(line) as Man
		_last[line] = m
		# 缺员后才分配入口，正常列阵、双方尚未接触时都不向前拉人。
		if prev and prev.hp<=0. and enemy and absf(enemy.pos.x-prev.pos.x)<_pitch*2.:
			_vacant[line] = 2.
		if not _vacant.has(line): continue
		_vacant[line] -= dt
		if _vacant[line]<=0. or not enemy or (m and m.swing>=0.):
			_vacant.erase(line)
			continue
		if not m or _targets.has(m): continue
		var forward := (enemy.pos.x-m.pos.x)*sign_x
		if forward<_pitch or forward>_pitch*2.5: continue
		if m.pos.distance_squared_to(enemy.pos)<=m.melee_reach()*m.melee_reach(): continue
		stalled[m] = _waiting.get(m,0.)+dt
		if stalled[m]<BLOCK_TIME: continue
		# 接替者还在向前跑时，只预让即将撞上的肩位。完全停住才允许主动修正本人的横位。
		stalled[m] = 0.
		var slot := _choose(m,enemy,line.z*_side,allies,sign_x,bounds)
		if not slot:
			if absf(m.velocity.x)<.55: blocked.append(m)
			continue
		if slot.lateral.is_empty() and m.velocity.x*sign_x>.72: continue
		_claims.append(slot)
		granted += 1
		if slot.lateral.size()>1: relays += 1
		_publish(slot)
	_waiting = stalled

# 受命填补空位时优先对准该列，避免邻列的跟随引导把接替者再次带回队尾。
func filling(line: Front.Strip,man: Man) -> bool:
	return line.lead==man and _vacant.has(line)

func _choose(m: Man,enemy: Man,centre: float,allies: Array[Man],sign_x: float,bounds: Callable) -> Claim:
	var p := _point(m)
	var foe := _point(enemy)
	var best: Claim
	var x := foe.x-sign_x*_pitch*1.32
	if (x-p.x)*sign_x<.1: return null
	var interval: Vector2 = bounds.call(x)
	# 用本列中线和左右小幅偏移比较代价。每个候选都要能碰得到对手、穿得过肩隙。
	for bias: float in [0.,.035,-.035,.105,-.105,.20,-.20]:
		var z := centre+bias*_pitch
		if z<interval.x or z>interval.y or absf(z-p.y)>.32*_pitch: continue
		var goal := Vector2(x,z)
		if goal.distance_to(foe)>m.melee_reach()-.05: continue
		var c := Claim.new()
		c.owner = m
		c.foe = enemy
		c.goal = goal
		c.cost = absf(z-p.y)+.25*absf(z-foe.y)
		# 以完整扫过的路径核对两侧。一次最多请求两人，不能将一次补位传给整排。
		if not _make_space(c,m,p.x,x,z,0.,allies,bounds): continue
		if c.lateral.is_empty() and absf(p.y-z)<.12: continue
		if not best or c.cost<best.cost: best = c
	return best

func _make_space(c: Claim,m: Man,start: float,end: float,z: float,out: float,allies: Array[Man],bounds: Callable) -> bool:
	for a in allies:
		if a==m or a==c.owner or a.hp<=0. or a.passed: continue
		var q := _point(a)
		var dx := q.x-clampf(q.x,minf(start,end),maxf(start,end))
		if absf(dx)>=_gap: continue
		var direction := signf(q.y-m.pos.z*_side)
		if out!=0. and direction!=out: continue
		var room := sqrt(maxf(0.,_gap*_gap-dx*dx))
		var from: float = c.lateral.get(a,q.y)
		if (from-z)*direction>=room-.0001: continue
		if direction==0. or _targets.has(a) or (a.swing>=0. and not a.released): return false
		if c.lateral.size()>=MAX_HELPERS and not c.lateral.has(a): return false
		var to := z+direction*(room+.018)
		var limit: Vector2 = bounds.call(q.x)
		if absf(to-q.y)>.19*_pitch or to<limit.x or to>limit.y: return false
		c.lateral[a] = to
		c.cost += .10+absf(to-from)
		if not _make_space(c,a,q.x,q.x,to,direction,allies,bounds): return false
	return true

func steer(m: Man,next: Vector2,dt: float) -> Vector2:
	if not _targets.has(m) or (m.swing>=0. and not m.released): return next
	var p := _point(m)
	var z := _targets[m]
	# 邻兵只让肩。让位期间不丢失沿正面的进退，也不改变已经发出的攻击。
	var max_side := .88 if m.swing>=0. else 1.45
	next.y = move_toward(p.y,z,dt*max_side)
	return next

func aim(m: Man,normal: Vector2) -> Vector2:
	return _owners[m].goal if _owners.has(m) else normal

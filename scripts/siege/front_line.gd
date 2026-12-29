extends RefCounted
## 入口集结与转角的粗分区。进入接触区后，按人的即时任务覆盖入口引导。
const Man := preload("res://scripts/siege/fighter.gd")
class Strip:
	var lead: Man
	var guard: Man
	var edge: float
	var x: float
	var z: float
	var touching := false
	var covering := -1
	var flank: Man
	var previous: Man
	var previous_lead: Man
	var intercept: Man
	var passing := false

var lines: Array[Strip] = []
# 记录移动前的列。挤压跨过分界点要到下一步才换岗，避免同一人走一列、打一列。
var _files: Dictionary[Man,Strip] = {}
var _tasks: Dictionary[Man,Strip] = {}

func task(man: Man,role: Strip) -> void:
	_tasks[man] = role

var pitch: float
var _direction: float
var _origin: float

func _init(count: int,step: float,origin: float,direction: float,home: float) -> void:
	pitch = step
	_origin = origin
	_direction = direction
	for j in count:
		var line := Strip.new()
		line.z = origin+direction*step*j
		line.edge = home
		lines.append(line)

func _slot(man: Man) -> Strip:
	var j := roundi((man.pos.z-_origin)*_direction/pitch)
	return lines[clampi(j,0,lines.size()-1)]

func read(attack: Array[Man],guards: Array[Man],_dt: float) -> void:
	_files.clear()
	_tasks.clear()
	for line in lines:
		line.previous_lead = line.lead
		line.lead = null
		if line.guard and line.guard.hp<=0.: line.covering = -1
		line.guard = null
		line.x = INF
	for g in guards:
		if g.hp<=0.: continue
		var line := _slot(g)
		if not line.guard or g.pos.x>line.guard.pos.x: line.guard = g
	for a in attack:
		if a.hp<=0. or a.passed or a.distance<0.: continue
		var line := _slot(a)
		_files[a] = line
		if a.pos.x<line.x:
			line.lead = a
			line.x = a.pos.x
	for line in lines:
		line.touching = line.guard!=null and line.lead!=null and line.guard.pos.distance_squared_to(line.lead.pos)<6.25
		if line.guard: line.edge = line.guard.pos.x
	_assign()

# 侧击还要保留探身和回收的距离，供阵线和通行选用同一标准。
static func can_flank(man: Man,offset: float) -> bool:
	return absf(offset)<=man.melee_reach()-.18

# 开口处的共同分工。正面交战者留在本列，每个被牵制的守兵只再分一个侧位。
# 突入者不牵动原阵线。没有友军接敌时，门内最后一人仍须截住残兵。
func _assign() -> void:
	for j in lines.size():
		var line := lines[j]
		line.previous = line.flank if line.previous_lead==line.lead else null
		line.flank = null
		line.intercept = null
		line.passing = false
		if not line.lead or line.guard: continue
		var nearest: Strip
		var best := INF
		var distance := INF
		for k in lines.size():
			var peer := lines[k]
			var enemy := peer.guard
			if not enemy: continue
			var cost := enemy.pos.distance_to(line.lead.pos)
			if cost<distance:
				nearest = peer
				distance = cost
			if absi(k-j)!=1 or not can_flank(line.lead,enemy.pos.z-line.z): continue
			if line.x<enemy.pos.x-.35: continue
			if line.previous==enemy: cost -= pitch*.6
			if cost<best:
				line.flank = enemy
				best = cost
		if not line.flank and nearest:
			line.passing = _covered(j,nearest) or line.x<nearest.guard.pos.x-.35
			if not line.passing: line.intercept = nearest.guard
	# 中列两肩都空时先比较两侧，避免永远按遍历顺序选一边。
	for j in range(1,lines.size()-1):
		var mid := lines[j]
		if not _pinned(mid): continue
		var a := lines[j-1]
		var b := lines[j+1]
		if a.flank!=mid.guard or b.flank!=mid.guard: continue
		var spare := b if _bid(a,mid.guard)<=_bid(b,mid.guard) else a
		spare.flank = null
		spare.passing = true

# 无法直接侧击时，中间有友军已经能接手才放行远列。
func _covered(j: int,nearest: Strip) -> bool:
	if _pinned(nearest): return true
	var guard := nearest.guard
	for k in range(mini(j,lines.find(nearest))+1,maxi(j,lines.find(nearest))):
		var between := lines[k].lead
		if not between or absf(between.pos.x-guard.pos.x)>between.melee_reach(): continue
		if can_flank(between,lines[k].z-guard.pos.z): return true
	return false

func _pinned(line: Strip) -> bool:
	if not line.guard or not line.lead or line.x<line.guard.pos.x-.35: return false
	return line.lead.pos.distance_to(line.guard.pos)<=line.lead.melee_reach()+.16

func _bid(line: Strip,enemy: Man) -> float:
	var d := line.lead.pos.distance_to(enemy.pos)
	if line.previous==enemy: d -= pitch*.6
	if line.lead.swing>=0.: d -= pitch
	return d

func order(man: Man) -> Strip:
	if man.passed: return null
	if _tasks.has(man): return _tasks[man]
	if not _files.has(man): return null
	var line := _files[man]
	# 队尾不继承先行者的通行权。
	return line if line.lead==man else null

# 把侧位推到肩侧，留下身体净距。目标仍在同一横列，地形可再限制实际脚点。
func flank_stop(line: Strip) -> float:
	var dz := line.flank.pos.z-line.z
	var radius := minf(line.lead.melee_reach()-.06,pitch+.31-.45*step_out(line.lead))
	var along := sqrt(maxf(0.,radius*radius-dz*dz))
	return line.flank.pos.x+maxf(.62,along)

# 空列后方有守兵时，以其实际距离为准。末排被击破才允许邻列封边。
func cover(j: int,fixed_file := false) -> float:
	var line := lines[j]
	if not line.guard:
		line.covering = -1
		return 0.
	# 瓦砾坡不能从列外绕行。补兵抵达两人开始卡肩的弦距前，侧援就得让回原位。
	const SHIFT := .54
	var handoff := sqrt(pitch*pitch-(pitch-SHIFT)*(pitch-SHIFT))+.18 if fixed_file else 1.15
	var borrow := handoff+(.24 if fixed_file else 0.)
	# 已伸出的侧援等对手退出接战距离才撤，避免在同一道阈值上横跳。
	if line.covering>=0:
		var old := lines[line.covering]
		if old.lead and not old.passing and old.x<=line.guard.pos.x+2.8 and _needs_cover(old,line.guard.pos.x-handoff,fixed_file):
			return _direction*(line.covering-j)*SHIFT
		line.covering = -1
	for k in [j-1,j+1]:
		if k<0 or k>=lines.size(): continue
		var peer := lines[k]
		if not peer.lead or peer.passing or peer.x>line.guard.pos.x+2.4: continue
		if _needs_cover(peer,line.guard.pos.x-borrow,fixed_file):
			line.covering = k
			return _direction*(k-j)*SHIFT
	return 0.

# 门洞中绕到斜前的友军即便身位靠后，也可能已接住敌手。避免越过他反向堵住补位通道。
func _needs_cover(peer: Strip,behind: float,fixed: bool) -> bool:
	if not peer.guard: return true
	if peer.guard.pos.x>=behind: return false
	return fixed or not peer.touching

static func step_out(man: Man) -> float:
	if man.swing<0.: return 0.
	var contact := man.profile.attack_contact_fraction
	var phase := man.swing/Man.SWING_TIME
	return .26*clampf(minf(phase/contact,(1.-phase)/(1.-contact)),0.,1.)

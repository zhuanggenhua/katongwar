extends RefCounted
## 分队的战况记忆。与军令分离，修改战术树不会重置已经承受的战损或脱战时间。
const Policy := preload("res://scripts/field_line/resolve_policy.gd")
enum Phase { LINE, FALL, ROUT, FORM, LOST }
const NAMES := ["在列","后撤","溃退","集结","离场"]
const EDGE := 52.
const CLUSTER_LINK := 1.82
var phase := Phase.LINE
var morale := 100.
var cohesion := 100.
var reason := "编制完整"
var covering := -1
var escort := -1
var rescue := false
var intercept := Vector2.ZERO
var until := 0.
var anchor := Vector2.ZERO
var onset := 0.
var breaks := 0
var rallied := 0
var retired := 0
var planned := false
var replacing := false
var entry_side := 0.
# 交班点保持在原交锋面。敌人退出后在这里接管阵地，不跟随离开的守军或敌军。
var handoff_line := Vector2.INF
var handoff_enemy := -1
var front_time := 0.
var rotate_after := 0.
var safe := 0.
var last := 0
var shock := 0.
var immunity := 0.
var pressure := 0.
var behind := 0
var friends := 0
var foes := 0
var main := 0
var _collapse := 0.

func unavailable() -> bool:
	return phase!=Phase.LINE or covering>=0

# 对端的 escort 由持有分队编号的调用者先解绑。
func release_cover() -> void:
	covering = -1
	replacing = false
	rescue = false
	handoff_line = Vector2.INF
	handoff_enemy = -1

func label() -> String:
	if replacing and phase==Phase.LINE: return "接防"
	if planned and phase==Phase.FALL: return "轮休"
	if phase==Phase.LINE and covering>=0: return "解围" if rescue else "掩护"
	return NAMES[phase]

# 主群是脚点近邻图中最大的连通分量。两团即便关于队心对称，也不能互算支撑。
static func largest_cluster(group: Array, link: float) -> Array:
	var unseen := group.duplicate()
	var best := []
	while unseen.size()>best.size():
		var queue := [unseen.pop_back()]
		var i := 0
		while i<queue.size():
			for j in range(unseen.size()-1,-1,-1):
				if queue[i].p.distance_squared_to(unseen[j].p)<=link*link:
					queue.append(unseen[j])
					unseen.remove_at(j)
			i += 1
		if i>best.size(): best = queue
	return best

func sense(s, pitch: float, fleeing: Dictionary, dt: float) -> void:
	var n: int = s.members.size()
	var cluster: Array = largest_cluster(s.members,CLUSTER_LINK*pitch)
	main = cluster.size()
	cohesion = 100.*main/n
	var hostile := {}
	var support := {}
	var rear := {}
	var panic := {}
	var forward: Vector2 = s.formation.forward if s.formation.ready else Vector2(s.members[0].dir,0.)
	var centre: Vector2 = s.body.origin(s.centre)
	for b in s.members:
		var in_cluster: bool = main==n or cluster.has(b)
		for a in b.near:
			if a.man.hp<=0. or not a.man.deployed or not a.active: continue
			var delta: Vector2 = a.p-b.p
			if delta.length_squared()>9.*pitch*pitch: continue
			if a.team!=s.team:
				if fleeing.has(a.company): continue
				hostile[a.id] = true
				# 全员报告近敌，只有主群身边、越过队心且处在本兵后方的敌人才算整队侧后威胁。
				if in_cluster and delta.dot(forward)<-.8*pitch and (a.p-centre).dot(forward)<0.:
					rear[a.id] = true
			elif a.company!=b.company:
				if fleeing.has(a.company): panic[a.company] = true
				else: support[a.id] = true
	foes = hostile.size()
	friends = support.size()
	behind = rear.size()
	var lost := maxi(0,last-n)
	last = n
	shock = minf(55.,shock*exp(-dt/3.8)+lost*125./s.strength)
	var odds := float(foes)/maxf(1.,n+friends*.65)
	pressure = minf(24.,maxf(0.,odds-.65)*19.)+minf(15.,behind*2.5)
	pressure += minf(14.,panic.size()*7.)+maxf(0.,75.-cohesion)*.25
	var attrition: float = 1.-float(n)/s.strength
	var target := 100.-attrition*67.-shock-pressure
	if foes==0 and s.engaged==0:
		safe += dt
		target += 16.+minf(8.,friends)
	else:
		safe = 0.
		target += minf(5.,friends*.33)
	morale = move_toward(morale,clampf(target,0.,100.),dt*(8. if target>morale else 26.))
	# 行军转向时后排会暂时断开。只有前列被牵制且队伍失去支撑才整队后撤。
	var pinned: bool = s.engaged*3>=n or behind>=3 or lost>0
	_collapse = _collapse+dt if pinned and foes>0 and cohesion<45. else maxf(0.,_collapse-dt)

func _enter(next: int, now: float, why: String) -> void:
	if next!=Phase.FALL: planned = false
	phase = next
	onset = now
	reason = why

func rotate_out(s,now: float,pitch: float) -> void:
	planned = true
	rotate_after = now+14.
	anchor = s.centre-Vector2(s.members[0].dir*6.*pitch,0.)
	_enter(Phase.FALL,now,"接替队到位，撤到阵后")

func assess(s, policy: Policy, now: float, pitch: float) -> void:
	if phase==Phase.LOST: return
	var n: int = s.members.size()
	var age := now-onset
	if phase==Phase.LINE and s.engaged>0: front_time += .25
	else: front_time = maxf(0.,front_time-.5)
	var dir: float = s.members[0].dir
	var danger: bool = foes>0 or s.engaged>0
	var devastated: bool = n*4<=s.strength
	if (danger and (devastated or (morale<=policy.rout and breaks>0 and phase!=Phase.ROUT))) or (phase!=Phase.LINE and (age>14. or devastated)):
		_enter(Phase.LOST,now,"残部失去建制" if devastated else "再度崩溃或无法集结")
		return
	if danger and morale<=policy.rout and phase!=Phase.ROUT:
		breaks += 1
		anchor = s.centre-Vector2(dir*pitch*10.,0.)
		_enter(Phase.ROUT,now,"遭到夹击" if behind>0 else "士气崩溃")
		return
	match phase:
		Phase.LINE:
			if danger and now>=immunity and (morale<=policy.withdraw or _collapse>=1.5):
				# 靠近尚在接战的友军时，就近退到第二线；有追兵仍按实测敌距继续后撤。
				var fallback := 4.5 if friends>=4 and policy.contract else 7.5
				anchor = s.centre-Vector2(dir*pitch*fallback,0.)
				_enter(Phase.FALL,now,"主群断开" if _collapse>=1.5 else "侧后受压" if behind>0 else "战损与近敌压力")
			elif now>=immunity:
				reason = "侧后受压" if behind>0 else ("交战中" if danger else "维持编队")
		Phase.FALL,Phase.ROUT:
			if safe>=1. and (s.centre.x-anchor.x)*dir<2.*pitch:
				_enter(Phase.FORM,now,"已脱离追兵，等待主群到位")
			elif (s.centre.x-anchor.x)*dir<1.2*pitch and danger:
				anchor.x -= dir*3.5*pitch
			if -anchor.x*dir>=EDGE-2.:
				_enter(Phase.LOST,now,"已无集结纵深")
		Phase.FORM:
			if danger:
				anchor.x -= dir*4.*pitch
				_enter(Phase.FALL,now,"追兵迫近，继续后撤")
			elif age>=1.5 and safe>=2.5 and cohesion>=policy.minimum and morale>=policy.rally and s.centre.distance_to(anchor)<2.*pitch:
				_enter(Phase.LINE,now,"整队完毕，重新听令")
				rallied += 1
				immunity = now+3.

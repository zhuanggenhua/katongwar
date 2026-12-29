extends RefCounted
## 只读长阵复盘。军令切段后才采本帧，避免同帧改派归错敌队。
const Battle := preload("res://scripts/field_line/encounter.gd")
const Front := Battle.Command.Director.March.ContactFront
const Kind := Battle.Command.Director.Kind
const Access := Battle.Command.Director.March.Access
var posts: Array[Dictionary] = []
var _pending := {}

# 阵段令没有指定敌队。按受援队号、任务和版本核对，不以接应点的逐拍变化判成新令。
func sample_post(b: Battle, id: int) -> void:
	var s := b.command.sections[id]
	var m := s.mission
	var active := s.request in [Kind.RELIEF,Kind.MASS] and s.action==s.request and m.owns(s.request,s.revision) and not s.members.is_empty()
	if _pending.has(id):
		var event: Dictionary = _pending[id]
		var same: bool = active and s.revision==event.revision and s.request==event.kind and m.lead_id==event.lead
		event.end = b.command.last_step
		if same and m.local_control(): return
		event.resume = same and event.expiry==s.expiry and s.expiry>b.command.last_step
		event.reason = ("接上目标阵段" if m.engaged() else "恢复行军") if event.resume else (m.reason if m.revision==event.revision else m.previous_reason)
		_pending.erase(id)
	if active and m.local_control():
		var event := {"unit":id,"revision":s.revision,"kind":s.request,"lead":m.lead_id,"take":b.command.last_step,
			"expiry":s.expiry,"interceptor":m.interceptor_id,"resume":false,"reason":"未结束"}
		_pending[id] = event
		posts.append(event)

# 在指挥拍记录接管边界。对手取实际交手者，不能把拦截队号或战略目标冒充为全部交手对象。
static func _event(b: Battle, route: Dictionary, kind: String) -> void:
	var seg: Dictionary = route.segments.back()
	var control: Dictionary = seg.control
	var opponents: Dictionary[int,int] = {}
	for foot in b.command.sections[route.unit].members:
		var foe := Front.opponent(foot)
		if foe: opponents[foe.company] = opponents.get(foe.company,0)+1
	var target := b.command.sections[seg.target]
	var s := b.command.sections[route.unit]
	var blocked: int = control.interceptor
	control.events.append({"time":b.command.last_step,"kind":kind,"interceptor":control.interceptor,
		"blocker_line":blocked>=0 and blocked<b.command.sections.size() and Front.standing(b.command.sections[blocked]),
		"can_leave":Access.can_leave(s,b.command.sections,seg.target),
		"opponents":opponents,"target_line":target.nerve.phase==target.Resolve.Phase.LINE,
		"revision":route.revision,"expiry":control.expiry})

# 旧令结束时，分队上可能已经是另一版军令。只从旧段读版本、期限与主拦截队。
static func cut(b: Battle, route: Dictionary, kind: String) -> void:
	var seg: Dictionary = route.segments.back()
	if not seg.has("control") or not seg.control.local: return
	_event(b,route,kind)
	seg.control.local = false

static func _control(b: Battle, route: Dictionary) -> void:
	var seg: Dictionary = route.segments.back()
	var s := b.command.sections[route.unit]
	var m := s.mission
	if not route.has("launch_expiry"): route.launch_expiry = s.expiry
	if not seg.has("control"):
		seg.control = {"takes":0,"resumes":0,"events":[],"local":false,"interceptor":-1,
			"revision_unchanged":true,"expiry_unchanged":true}
	var c: Dictionary = seg.control
	c.expiry = s.expiry
	c.revision_unchanged = c.revision_unchanged and s.revision==route.revision and m.revision==route.revision
	c.expiry_unchanged = c.expiry_unchanged and s.expiry==route.launch_expiry
	var target := b.command.sections[seg.target]
	var in_line := target.nerve.phase==target.Resolve.Phase.LINE
	if m.local_control():
		var changed: bool = c.interceptor!=m.interceptor_id or c.get("target_line",in_line)!=in_line
		c.interceptor = m.interceptor_id
		c.target_line = in_line
		if not c.local:
			# 原令尚在近战中就换敌时，延续的接管不另记一次，也不能给新标的记一次恢复。
			c.carried = false
			if c.events.is_empty() and route.segments.size()>1:
				var previous: Array = route.segments[-2].control.events
				c.carried = not previous.is_empty() and previous.back().kind=="retarget" and previous.back().time==b.command.last_step
			if not c.carried: c.takes += 1
			_event(b,route,"carry" if c.carried else "take")
		elif changed: _event(b,route,"change")
		c.local = true
	elif c.local:
		var restored: bool = (not c.carried and c.revision_unchanged and c.expiry_unchanged and m.owns(Kind.WHEEL,route.revision) and not m.reviewing()
			and s.request==Kind.WHEEL and s.action==Kind.WHEEL and not s.members.is_empty()
			and s.flank_mark==seg.target and in_line and s.expiry>b.command.last_step)
		if restored: c.resumes += 1
		cut(b,route,"resume" if restored else "release")

static func sample(b: Battle, active: Dictionary) -> void:
	for id: int in active:
		var seg: Dictionary = active[id].segments.back()
		var s := b.command.sections[id]
		var enemy := b.command.sections[seg.target]
		if not seg.has("starts"):
			var pin := Front.new()
			pin.read(enemy,b.command.sections,id)
			seg.launch_helpers = pin.helpers.duplicate()
			seg.launch_confirmed = pin.confirmed()
			seg.live_peak = 0
			seg.starts = 0
			seg.impacts = 0
			seg.formed = 0
			seg.press = 0
		if b.tick_count%15==1: _control(b,active[id])
		if enemy.nerve.phase!=enemy.Resolve.Phase.LINE: continue
		var n := 0
		for foot in s.members:
			if not Front.live(foot): continue
			if foot.contact and Front.live(foot.foe) and foot.foe.company==seg.target: n += 1
			if foot.man.swing==0. and foot.man.focus>=0 and b.field.soldiers[foot.man.focus].company==seg.target:
				seg.starts += 1
		seg.live_peak = maxi(n,seg.live_peak)
		if b.tick_count%15==1 and s.mission.clash.formed():
			seg.formed += 1
			if s.mission.engaged() and s.mission.clash.side_formed(): seg.press += 1
	# _due 是击中判定通过、计算盾牌格挡之前的攻击，不能从此推断扣血。
	for victim: Battle.Contact.Foot in b.combat._due:
		if b.command.sections[victim.company].nerve.phase!=Battle.Command.Sector.Resolve.Phase.LINE: continue
		for attacker: Battle.Contact.Foot in b.combat._due[victim]:
			if not active.has(attacker.company): continue
			var segment: Dictionary = active[attacker.company].segments.back()
			if victim.company==segment.target: segment.impacts += 1

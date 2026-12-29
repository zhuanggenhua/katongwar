extends RefCounted
## 只读每一拍的军令。统计同一分队、同一版命令一次。抵达、接战和侧击分别记录。
const Battle := preload("res://scripts/field_line/encounter.gd")
const Purpose := Battle.Command.Sector.Order.Purpose
const Kind := Battle.Command.Director.Kind
var events: Dictionary = {}
## 两翼逐令统计。保留 events 对可选机制的原口径，避免把第一翼算成第二翼。
var wheels: Dictionary = {}
var _active_wheels: Dictionary = {}
var overlaps := 0
var active_wings := [0,0]
var paired := [0,0]
var trace := {}
var reserves := preload("res://tests/field_reserve_observer.gd").new()

func record_frame(b: Battle) -> void:
	if b.tick_count%60!=0: return
	var state := PackedFloat32Array()
	for foot in b.field.soldiers:
		state.append(foot.p.x)
		state.append(foot.p.y)
		state.append(foot.man.hp)
		state.append(foot.company)
		state.append(float(foot.man.deployed))
	trace[str(b.tick_count/60)] = hash(state)

func sample(b: Battle) -> void:
	record_frame(b)
	if b.tick_count%15!=1: return
	reserves.sample(b)
	var wings := [0,0]
	var on_side := [0,0]
	for i in b.command.sections.size():
		var s := b.command.sections[i]
		var m := s.mission
		if _active_wheels.has(i):
			var prior: Dictionary = _active_wheels[i]
			if s.revision!=prior.revision or not m.owns(Kind.WHEEL,prior.revision):
				# 完成交战可能与撤令在同一拍。保留在令统计，单列结束时的实际峰值。
				prior.closed = b.command.last_step
				if m.revision==prior.revision and m.kind==Kind.WHEEL:
					prior.terminal_flank = m.side_peak
					prior.command_side = m.target_side_peak
					prior.reason = m.reason
					prior.outcome = m.outcome
					prior.sustained = m.side_duration
					prior.actual = m.actual_side_peak
					prior.original = m.original_side_peak
				else:
					prior.reason = m.previous_reason
					if m.previous_result.get("revision",-1)==prior.revision:
						prior.terminal_flank = m.previous_result.side_peak
						prior.command_side = m.previous_result.target_side_peak
						prior.outcome = m.previous_result.outcome
						prior.sustained = m.previous_result.side_duration
						prior.actual = m.previous_result.actual_side_peak
						prior.original = m.previous_result.original_side_peak
				_active_wheels.erase(i)
		if s.members.is_empty(): continue
		if s.controlled() and (s.assigned>=0 or s.thrust.is_finite() or s.request>=0): overlaps+=1
		if s.request<0: continue
		if s.assigned>=0 or s.thrust.is_finite() or not m.owns(s.request,s.revision): overlaps+=1
		if s.action!=s.request: continue
		if s.request==Kind.WHEEL:
			var wing := 1 if s.target.y<0. else 2
			wings[s.team] |= wing
			var striking := 0
			for foot in s.members:
				if foot.contact and foot.foe and foot.foe.company==s.flank_mark and foot.foe.man.hp>0.:
					if foot.foe.observed_face().dot(foot.foe.p.direction_to(foot.p))<.5: striking += 1
			if striking>=2: on_side[s.team] |= wing
			var order := "%d/%d"%[i,s.revision]
			if not wheels.has(order):
				wheels[order] = {"unit":i,"revision":s.revision,"side":s.team,"purpose":m.purpose,
					"target":s.flank_mark,"time":b.command.last_step,"physical":0,"initial":0,"marks":[],"actual":0,"original":0,"outcome":"在途",
					"flank":0,"contact":0,"leg":0,"samples":0,"terminal_flank":-1,"closed":-1.,"reason":""}
				_active_wheels[i] = wheels[order]
			var route: Dictionary = wheels[order]
			route.end = b.command.last_step
			if route.marks.is_empty() or route.marks.back()[1]!=s.flank_mark:
				route.marks.append([route.end,s.flank_mark])
			route.leg = maxi(route.leg,s.flank_stage)
			route.contact = maxi(route.contact,m.peak)
			route.flank = maxi(route.flank,m.side_peak)
			route.physical = maxi(route.physical,striking)
			# 指挥时刻与本物理步结束可能跨过一次撤退。两个观察时刻与任务确认各自保留。
			route.command_side = m.target_side_peak
			if striking>=2: route.samples+=1
			if s.flank_mark==route.target: route.initial = maxi(route.initial,striking)
		if m.purpose==Purpose.ORDINARY: continue
		var key := "%d/%d"%[i,s.revision]
		if not events.has(key):
			events[key] = {"unit":i,"purpose":m.purpose,"target":s.flank_mark if s.request==Kind.WHEEL else m.lead_id,
				"time":b.command.last_step,"side":s.team,"x":s.centre.x,"z":s.centre.y,"tx":s.target.x,"tz":s.target.y,
				"end":b.command.last_step,"contact":0,"flank":0,"specific":0,"near":false}
		var e: Dictionary = events[key]
		e.end = b.command.last_step
		e.contact = maxi(e.contact,m.peak)
		e.flank = maxi(e.flank,m.side_peak)
		var touches := 0
		for foot in s.members:
			if not foot.contact or not foot.foe or foot.foe.man.hp<=0.: continue
			if m.purpose==Purpose.FOLLOW:
				if foot.p.distance_to(s.target)<4.*b.pitch: touches += 1
			elif foot.foe.company==e.target: touches += 1
		e.specific = maxi(e.specific,touches)
		if s.centre.distance_to(s.target)<=3.*b.pitch: e.near = true
	for k in 2:
		if wings[k]==3: active_wings[k]+=1
		if on_side[k]==3: paired[k]+=1

func summary(b: Battle) -> Dictionary:
	return {"events":events.values(),"reserves":reserves.summary(),"wheels":wheels.values(),"overlaps":overlaps,"both_orders":active_wings,"both_contact":paired,
		"merges":b.command.regroup.events.size(),"trace":trace}

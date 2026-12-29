extends RefCounted
## 逐令记录第二梯队投入后的接战。阵线穿插的后跟队只有行动身份，不冒充独立军令。
const Battle := preload("res://scripts/field_line/encounter.gd")
const Kind := Battle.Command.Director.Kind
const Purpose := Battle.Command.Sector.Order.Purpose
var orders: Dictionary = {}
var anchors: Array[Dictionary] = []
var _rear: Dictionary = {}
var stock: Array = []
var _tracking: Dictionary = {}
var exchanges: Array[Dictionary] = []
var _cover: Dictionary = {}
var giving_way := 0

func _opponents(s: Battle.Command.Sector) -> Dictionary:
	var hits := {}
	for b in s.members:
		if not b.contact or not b.foe or b.foe.man.hp<=0: continue
		var id: int = b.foe.company
		hits[id] = hits.get(id,0)+1
	return hits

# 交班前最后一秒的守队对手。交班后按同一支原敌队分组，避免把邻段交手说成接替成功。
func _handoff(e: Dictionary, helper: Battle.Command.Sector, ward: Battle.Command.Sector, now: float) -> void:
	if e.handoff<0.:
		var foes := _opponents(ward)
		if not foes.is_empty():
			e.foes = foes.keys()
			e.last_contact = now
		elif now-e.last_contact>1.: e.foes = []
	if helper.nerve.replacing: return
	if e.handoff<0. and ward.nerve.planned:
		e.handoff = now
		e.on_arrival = helper.engaged
		e.position = [helper.centre.x,helper.centre.y]
	if e.handoff<0. or now-e.handoff>3.: return
	e.peak = maxi(e.peak,helper.engaged)
	var contacts := _opponents(helper)
	var best := 0
	for id in e.foes: best = maxi(best,contacts.get(id,0))
	e.same = maxi(e.same,best)
	if best>=2: e.samples += 1

# 分开记录接替派出、原队主动撤离、接替队在场接战。救援溃兵不计入主动交班。
func _passage(b: Battle,now: float) -> void:
	var units := b.command.sections
	for i in units.size():
		var s := units[i]
		for a in s.members:
			if a.passage_for>=0: giving_way += 1
		var n := s.nerve
		if _cover.has(i):
			var current: Dictionary = _cover[i]
			if n.covering!=current.ward or s.members.is_empty():
				_cover.erase(i)
			else:
				_handoff(current,s,units[n.covering],now)
				if not n.replacing and (current.handoff<0. or now-current.handoff>3.): _cover.erase(i)
		if n.replacing and not _cover.has(i):
			var record := {"time":now,"unit":i,"ward":n.covering,"handoff":-1.,"on_arrival":0,"peak":0,
				"foes":[],"same":0,"samples":0,"last_contact":-2.}
			exchanges.append(record)
			_cover[i] = record
			_handoff(record,s,units[n.covering],now)

func sample(b: Battle) -> void:
	var c := b.command
	var now := c.last_step
	_passage(b,now)
	if b.tick_count%60==1: stock.append([now,c.directors[0].spare,c.directors[1].spare])
	for team in 2:
		var attack := c.attacks[team]
		var unit := c.sections.find(attack.support) if attack.support else -1
		var lead := c.sections.find(attack.company) if attack.company else -1
		if _rear.has(team) and (_rear[team].unit!=unit or _rear[team].lead!=lead):
			_rear[team].closed = now
			_rear.erase(team)
		if unit<0 or lead<0: continue
		var at := attack.rear_anchor(b.pitch)
		var distance := attack.support.centre.distance_to(at)/b.pitch
		if not _rear.has(team):
			var record := {"side":team,"unit":unit,"lead":lead,"time":now,"closed":-1.,
				"start_distance":distance,"closest":distance,"end_distance":distance,"peak":0}
			anchors.append(record)
			_rear[team] = record
		var rear: Dictionary = _rear[team]
		rear.closest = minf(rear.closest,distance)
		rear.end_distance = distance
		rear.peak = maxi(rear.peak,attack.support.engaged)
	for i in c.sections.size():
		var s := c.sections[i]
		var m := s.mission
		if _tracking.has(i):
			var last: Dictionary = _tracking[i]
			if last.revision!=s.revision or not m.owns(s.request,s.revision) or s.action!=s.request:
				last.reason = m.reason if last.revision==s.revision else m.previous_reason
				if last.reason.is_empty(): last.reason = "任务接替"
				last.closed = now
				if last.revision==s.revision:
					last.outcome = m.outcome
					last.terminal = m.peak
				elif m.previous_result.get("revision",-1)==last.revision:
					last.outcome = m.previous_result.outcome
					last.terminal = m.previous_result.peak
				_tracking.erase(i)
		if s.members.is_empty() or s.request not in [Kind.MASS,Kind.RELIEF] or s.action!=s.request: continue
		if not m.owns(s.request,s.revision): continue
		var key := "%d/%d"%[i,s.revision]
		if not orders.has(key):
			var job := "defend" if s.request==Kind.RELIEF else "attack"
			if m.purpose==Purpose.FOLLOW: job = "follow"
			if m.purpose==Purpose.GAP: job = "gap"
			orders[key] = {"job":job,"unit":i,"revision":s.revision,"side":s.team,"time":now,
				"lead":m.lead_id,"reserve":s.standby,"x":s.centre.x,"z":s.centre.y,
				"tx":s.target.x,"tz":s.target.y,"distance":s.centre.distance_to(s.target)/b.pitch,
				"peak":0,"first":-1.,"end":now,"spare":c.directors[s.team].spare,
				"reason":"观测结束","closed":-1.,"outcome":"在途","terminal":-1}
			_tracking[i] = orders[key]
		var e: Dictionary = orders[key]
		e.end = now
		e.peak = maxi(e.peak,m.peak)
		if e.peak>=2 and e.first<0.: e.first = now

func summary() -> Dictionary:
	return {"orders":orders.values(),"rear_guard":anchors,"stock":stock,"exchanges":exchanges,"yield_samples":giving_way}

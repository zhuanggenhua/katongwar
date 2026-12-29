extends RefCounted
## 逐次冲程记实。只取攻击者对指定目标已通过判定的出手，格挡前计数，与战例的 impacts 口径相同。
const Battle := preload("res://scripts/field_line/encounter.gd")
const Stage := Battle.Command.Sector.Order.Mounted.Stage
var runs: Array[Dictionary] = []
var _open := {}

func sample(b: Battle) -> void:
	if b.tick_count%15==1:
		for id in b.command.sections.size():
			var s := b.command.sections[id]
			var task := s.mission
			var ride := task.ride
			var last: Dictionary = _open.get(id,{})
			var now := b.command.last_step
			if not last.is_empty() and (last.revision!=s.revision or not ride.active() or (ride.stage==Stage.DRIVE and last.pull>=0.)):
				var same: bool = last.revision==s.revision
				last.end = now
				last.reason = task.reason if same else task.previous_reason
				last.again = same and ride.stage==Stage.DRIVE
				last.end_contacts = s.engaged
				last.strength = s.members.size()
				last.core = s.body.count
				_open.erase(id)
			if not ride.active(): continue
			if not _open.has(id):
				last = {"id":id,"revision":s.revision,"target":ride.mark,"drive":now,
					"hits":0,"side_hits":0,"peak_contacts":0,"pull":-1.,"rally":-1.,
					"end":-1.,"again":false,"reason":"","expiry":s.expiry}
				_open[id] = last
				runs.append(last)
			if ride.stage==Stage.DRIVE: last.peak_contacts = maxi(last.peak_contacts,s.engaged)
			if ride.stage==Stage.PULL and last.pull<0.: last.pull = now
			if ride.stage==Stage.RALLY and last.rally<0.: last.rally = now
	if _open.is_empty(): return
	for victim: Battle.Contact.Foot in b.combat._due:
		for attacker: Battle.Contact.Foot in b.combat._due[victim]:
			if not _open.has(attacker.company): continue
			var row: Dictionary = _open[attacker.company]
			if row.pull>=0. or row.target!=victim.company: continue
			row.hits += 1
			if victim.observed_face().dot(victim.p.direction_to(attacker.p))<.5: row.side_hits += 1

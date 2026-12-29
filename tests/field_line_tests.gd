extends SceneTree
## 只读物理脚点。与场景使用同一份布阵与固定步。
const Encounter := preload("res://scripts/field_line/encounter.gd")
const LEFT := preload("res://data/smm_reference/shield_guard.tres")
const RIGHT := preload("res://data/smm_reference/raiders.tres")

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out: FileAccess
	var dense := "--dense" in args
	if args.size() and args[0].is_absolute_path():
		var dir := args[0].simplify_path().replace("\\","/")
		var root_path := ProjectSettings.globalize_path("res://").replace("\\","/").trim_suffix("/")
		if (dir.to_lower()+"/").begins_with(root_path.to_lower()+"/") or not DirAccess.dir_exists_absolute(dir):
			quit(2)
			return
		out = FileAccess.open(dir.path_join("trace.csv"),FileAccess.WRITE)
		if not out:
			quit(2)
			return
		out.store_line("t,id,team,group,x,z,company,pitch")
	var battle := Encounter.new()
	var wing := not "--no-wing" in args
	var send := Encounter.WING_TIME
	for arg in args:
		if arg.begins_with("--wing-at="): send = arg.get_slice("=",1).to_float()
	if send<=battle.orders[Encounter.Unit.RIGHT_SUPPORT] or send>=battle.SECONDS:
		quit(2)
		return
	var settings := preload("res://data/field_orders.tres")
	if not settings.valid():
		quit(2)
		return
	var seed_value := 7349
	for arg in args:
		if arg.begins_with("--seed="): seed_value = arg.get_slice("=",1).to_int()
	var reserves := preload("res://data/field_cavalry.tres") if "--cavalry" in args else null
	battle.deploy(LEFT,RIGHT,settings,wing,send,seed_value,"--breach" in args,reserves)
	if "--no-contract" in args:
		for plan in battle.command.doctrine.plans: plan.resolve.contract = false
	if "--no-reserves" in args: battle.command.doctrine.dispatch = false
	for arg in args:
		if arg.begins_with("--depth="):
			battle.command.doctrine.screen_depth = arg.get_slice("=",1).to_float()
		if arg.begins_with("--disable="):
			for rule in battle.command.doctrine.rules:
				if str(rule.kind) in arg.get_slice("=",1).split(","): rule.enabled = false
	var chain: FileAccess
	var events: FileAccess
	if out:
		chain = FileAccess.open(out.get_path_absolute().get_base_dir().path_join("commands.csv"),FileAccess.WRITE)
		if not chain:
			quit(2)
			return
		chain.store_line("time,side,mode,lane,spare,company,living,contact,request,action,choice,cx,cz,goal_x,goal_z,stage,decision,morale,cohesion,phase,escort,covering,rallied,duty,main,foes,rear,safe,retired,merged_from,flank_mark,revision,task,target_contacts,flank_contacts,stance,contracting,axis_x,axis_z")
		events = FileAccess.open(out.get_path_absolute().get_base_dir().path_join("orders.csv"),FileAccess.WRITE)
		events.store_line("t,id,team,company,job,target,goal_x,goal_z")
	var start := Time.get_ticks_msec()
	var smallest := INF
	var fastest := 0.
	var held := true
	var initial := battle.army.size()
	# 脚点跟踪始终用原队号。指挥关系另记在 commands.csv，避免合编掩盖阵线空隙。
	var original := {}
	for soldier in battle.field.soldiers: original[soldier.id] = soldier.company
	while not battle.finished:
		battle.advance()
		if battle.tick_count%15==1 and not battle.command.report.is_empty(): print(battle.command.report)
		if chain and battle.tick_count%15==1:
			for i in battle.command.sections.size():
				var s := battle.command.sections[i]
				if s.members.is_empty(): continue
				var d := battle.command.directors[s.team]
				var target_contacts := 0
				var flank_contacts := 0
				if s.action==preload("res://scripts/field_line/branch.gd").Kind.WHEEL:
					for b in s.members:
						if not b.contact or not b.foe or b.foe.company!=s.flank_mark or b.foe.man.hp<=0.: continue
						target_contacts += 1
						if b.foe.axis.dot(b.foe.p.direction_to(b.p))<.5: flank_contacts += 1
				chain.store_line("%.2f,%d,%d,%d,%d,%d,%d,%d,%d,%d,%d,%.2f,%.2f,%.2f,%.2f,%d,%s,%.1f,%.1f,%d,%d,%d,%d,%d,%d,%d,%d,%.2f,%d,%d,%d,%d,%d,%d,%d,%d,%d,%.3f,%.3f"%[battle.time-Encounter.STEP,s.team,d.mode,d.lane,d.spare,i,s.members.size(),s.engaged,s.request,s.action,s.chosen,s.centre.x,s.centre.y,s.movement_goal.x,s.movement_goal.y,s.flank_stage,s.decision,s.nerve.morale,s.nerve.cohesion,s.nerve.phase,s.nerve.escort,s.nerve.covering,s.nerve.rallied,s.duty,s.nerve.main,s.nerve.foes,s.nerve.behind,s.nerve.safe,s.nerve.retired,s.merged_from,s.flank_mark,s.revision,s.mission.phase,target_contacts,flank_contacts,s.stance,int(d.recovery.contracting),s.formation.forward.x,s.formation.forward.y])
		if out:
			for b: Encounter.Contact.Foot in battle.field.bodies:
				if b.last_hook==battle.tick_count or b.last_cover==battle.tick_count:
					print("shoulder ", "hook" if b.last_hook==battle.tick_count else "guard", " t=",battle.time," id=",b.id," p=",b.p)
		if dense:
			if battle.time<12. or battle.time>34.: continue
		elif battle.tick_count%12: continue
		var text := ""
		for b: Encounter.Contact.Foot in battle.field.bodies:
			if b.man.hp<=0. or not b.man.deployed: continue
			if not b.active and b.man.origin.distance_to(b.man.pos)>.01: held = false
			fastest = maxf(fastest,b.man.velocity.length())
			for a in b.near:
				if a.index<b.index and a.man.hp>0.: smallest = minf(smallest,a.p.distance_squared_to(b.p))
			if out: text += ("%.5f,%d,%d,%d,%.4f,%.4f,%d,%.6f\n" if dense else "%.1f,%d,%d,%d,%.4f,%.4f,%d,%.6f\n")%[battle.time,b.id,b.team,b.group,b.p.x,b.p.y,original[b.id],battle.pitch]
			if events and b.job>=0 and battle.tick_count%12==0:
				events.store_line("%.1f,%d,%d,%d,%d,%d,%.3f,%.3f"%[battle.time,b.id,b.team,b.company,b.job,b.objective,b.seat.x,b.seat.y])
		if out: out.store_string(text)
		if battle.tick_count%300==0:
			print("t=",battle.time," living=",battle.alive," melee=",battle.combat.melee_hits," min=",sqrt(smallest)," speed=",fastest," rally=",battle.rally_z," ms=",Time.get_ticks_msec()-start)
	if out: out.close()
	if events: events.close()
	if chain: chain.close()
	var passed := held and battle.first_hit>0. and battle.first_hit<6. and battle.dispatched==battle.orders.size()
	passed = passed and battle.combat.melee_hits.min()>0 and battle.alive[0]+battle.alive[1]<initial
	passed = passed and battle.command.sections.size()>=40 and sqrt(smallest)>battle.pitch*.975 and fastest<=Encounter.Contact.Solver.MAX_STEP_SPEED+.005
	print("field_line ", "PASS" if passed else "FAIL"," initial=",initial," end=",battle.time," living=",battle.alive," escaped=",battle.escaped," capable=",battle.capable," first=",battle.first_hit," hits=",battle.combat.melee_hits," held=",held," min=",sqrt(smallest))
	print("merges ",JSON.stringify(battle.command.regroup.events))
	print("ranks ",JSON.stringify({"sorties":battle.command.ranks.sorties,"fills":battle.command.ranks.replacements,"rounds":battle.command.ranks.outflanked}))
	print("contact ",JSON.stringify(battle.combat.summary()))
	battle.close()
	quit(0 if passed else 1)

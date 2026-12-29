extends SceneTree
## 60 Hz 真实混合攻城，逐步采样显示层。与镜头脚本分开，避免把变换机位算成士兵翻面。
const Level := preload("res://scenes/east_march.tscn")
const March := preload("res://scripts/east_march.gd")
const Man := preload("res://scripts/siege/fighter.gd")
const Cast := preload("res://scripts/siege/cast.gd")
const Pose := preload("res://scripts/siege/motion.gd").Pose
const DT := 1./60.
var errors: Array[String] = []

func _check(valid: bool,msg: String) -> void:
	if not valid and msg not in errors: errors.append(msg)

func _initialize() -> void:
	call_deferred("_run")

func _key(code: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	root.push_input(event,true)
	event.pressed = false
	root.push_input(event,true)

func _probe() -> void:
	var unit := Man.new(Vector3.ZERO,preload("res://data/smm_reference/shield_guard.tres"))
	for i in 30:
		unit.advance_time(DT)
		unit.footwork(unit.pos+Vector3.RIGHT*.02,Vector3.LEFT,DT)
		unit.finish_motion(DT)
	_check(unit.motion.heading==Vector3.LEFT and is_equal_approx(unit.motion.walk_time,-.6/unit.profile.walk_reference_speed),"受推后退改变了朝向或步频")
	unit.damage(2.)
	for i in 13:
		unit.advance_time(DT)
		unit.finish_motion(DT)
	_check(unit.hurt==0. and unit.motion.pose(false,false,.30)==Pose.HIT,"推力计时截断受击")
	unit.strike(0,unit.pos+Vector3.LEFT,.8)
	for i in 24:
		unit.advance_time(DT)
		if unit.contact(): _check(i==22,"伤害触发步偏移")
		if i>=22:
			_check(is_equal_approx(Cast.attack_phase(unit),unit.profile.attack_contact_fraction),"30 Hz 显示跳过接触姿势")
	_check(unit.released,"未触发出手")

func _run() -> void:
	_probe()
	root.size = Vector2i(1600,1000)
	var host: March = Level.instantiate()
	root.add_child(host)
	current_scene = host
	host.set_process(false)
	_key(KEY_F4)
	_key(KEY_4)
	_key(KEY_Q)
	var sim := host.siege.battle
	var cast := host.siege.cast
	for i in [0,3,1,2]: _check(sim.order(i,[-1,0,0,1][i],i==0),"部署失败")
	_key(KEY_SPACE)
	var turns := 0
	var repeated := 0
	var drifting := 0
	var reverse_run := 0
	var hits := 0
	var retreat := 0
	var bare := 0
	var last: Dictionary[Man,int] = {}
	var old: Dictionary[Man,float] = {}
	var shields := sim.gear.lanes[1].flow._at_wall
	var closest := INF
	var passed_under_fire := {}
	var flankers := {}
	var through_steps := 0
	for frame in 7800:
		if frame%2==0 and sim.columns[0].staging_only and sim.time>=15.3:
			sim.order(0,-1)
		host.siege._physics_process(DT)
		cast.refresh()
		for k in [1,2]:
			var team := sim.columns[k]
			if not team.open: continue
			if team.taken>0 and team.defense.any(func(d: Man) -> bool: return d.hp>0.):
				passed_under_fire[k] = true
			for soldier in team.members:
				if soldier.hp<=0.: continue
				var role := team.front.order(soldier)
				if role and role.passing:
					through_steps += 1
					_check(soldier.swing!=0.,"放行列重新起手")
				if role and role.flank and soldier.swing==0.:
					var mark := sim.combat.gate_guards[soldier.focus]
					if mark==role.flank: flankers[soldier] = true
		for b in cast.bodies:
			var m := b.unit
			if not m.deployed or m.hp<=0.: continue
			if b.mode==Pose.IDLE and m.velocity.length()>.5: drifting += 1
			if b.mode==Pose.RUN and m.velocity.x*b.face<-.5 and absf(m.velocity.x)>.35*m.velocity.length():
				reverse_run += 1
			if b.mode==Pose.HIT: hits += 1
			if b.mode==Pose.WALK and m.velocity.dot(m.motion.heading)<-.5: retreat += 1
			if b.mode==Pose.IDLE and m.profile.stats.shield>0. and m.armor<=0.:
				bare += 1
				_check(not b.bare.is_empty() and b.sprite.mesh in b.bare[Pose.IDLE].frames,"破盾仍显示完整盾")
			if old.has(m) and b.face!=old[m]:
				turns += 1
				if last.has(m) and frame-last[m]<=6: repeated += 1
				last[m] = frame
			old[m] = b.face
		for j in shields.size():
			if shields[j].hp<=0.: continue
			for k in j:
				if shields[k].hp>0.:
					closest = minf(closest,shields[j].pos.distance_to(shields[k].pos))
		if sim.winner>=0: break
	print("actors=",sim.army.size()," turns=",turns," rapid=",repeated," idle_slide=",drifting," reverse_run=",reverse_run,
			" hit_frames=",hits," back_steps=",retreat," bare_idle=",bare," min_guard_gap=",closest," end=",sim.time)
	print("gate passing steps=",through_steps," flankers=",flankers.size()," live crossings=",passed_under_fire.size())
	_check(through_steps>0 and not passed_under_fire.is_empty(),"无人从接战中的空列突入")
	_check(not flankers.is_empty(),"取得侧位后未朝指派敌人出手")
	_check(sim.winner==0 and sim.blasting(3) and sim.tactics.sectors[1].joined,"未覆盖完整混合攻城")
	_check(repeated<10 and turns<300,"出现连续翻面")
	_check(drifting==0 and reverse_run==0,"待机滑行或大幅度倒跑")
	_check(closest>=1.46,"邻列守军侧援重叠")
	_check(hits>0 and retreat>0 and bare>0,"未覆盖受击、退步或破盾")
	_key(KEY_ESCAPE)
	for e in errors: push_error(e)
	if errors.is_empty(): print("march_motion PASS")
	quit(0 if errors.is_empty() else 1)

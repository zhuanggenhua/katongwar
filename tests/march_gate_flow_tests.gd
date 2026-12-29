extends SceneTree
## 以正式兵种、固定物理步和接敌规则，单独验证中军门前集结与破口后的重整。
const Column := preload("res://scripts/siege/column.gd")
const Combat := preload("res://scripts/siege/combat.gd")
const Flow := preload("res://scripts/siege/gate_flow.gd")
const Wall := preload("res://scripts/march_masonry.gd")
const Raider := preload("res://data/smm_reference/raiders.tres")
const Guard := preload("res://data/smm_reference/shield_guard.tres")
const DT := 1./60.
var errors: Array[String] = []

func _expect(ok: bool,msg: String) -> void:
	if not ok and not errors.has(msg): errors.append(msg)

func _trial(isolated: bool,variant := 0) -> void:
	var col := Column.new(1 if isolated else 2,Raider,func(_x,_z):return 0.)
	col.man_posts(Guard)
	col.ordered = true
	var fight := Combat.new()
	fight.rng.seed += variant
	# 一侧仅余内列进攻兵、外列守军。若各列互不支援，全部进城也无法结算。
	if isolated:
		for man in col.members:
			if man.lane!=0: man.hp = 0.
		for guard in col.defense:
			if guard.lane!=2 or guard.row!=2: guard.hp = 0.
	var actors := col.members+col.defense
	var nearest := INF
	var step := 0.
	var extent := 0.
	var old := PackedVector3Array()
	for index in actors.size():
		actors[index].response.assign(index)
		old.append(actors[index].pos)
	for frame in 4200:
		for man in actors: man.advance_time(DT)
		fight.advance(DT)
		col.hold = frame>=750 and frame<870
		col.step(DT,23.,frame>=720,frame*DT)
		fight.clash(col)
		for actor in actors: actor.finish_motion(DT)
		if frame<870: _expect(col.admitted==0,"门未开或暂停时擅自通过")
		for i in actors.size():
			var man := actors[i]
			if man.hp<=0.: continue
			var pos := man.pos
			step = maxf(step,pos.distance_to(old[i]))
			old[i] = pos
			if absf(pos.x)<Wall.PASSAGE_HALF:
				_expect(absf(pos.z)+col.pitch*.5<=Wall.HALF_GATE+.001,"脚点挤入门侧墙")
			if frame%3!=0: continue
			for j in i:
				if actors[j].hp>0.: nearest = minf(nearest,pos.distance_to(actors[j].pos))
			if pos.x>5. and pos.x<13. and fight.melee_hits[0]>0:
				extent = maxf(extent,absf(pos.z))
	_expect(col.captured and col.taken==col.alive,"门侧残敌未清理或有人卡住")
	_expect(step<.11 and nearest>=col.pitch-.004,"单步位移异常或队伍穿插")
	_expect(fight.melee_hits.min()>0,"双方没有实际接敌")
	if not isolated:
		_expect(extent>Wall.HALF_GATE+2. and fight.simultaneous>=3,"队尾提前压成纵列或仅单列交手")
	var slots := {}
	for man in col.members:
		if man.hp<=0.: continue
		var slot := man.rally_slot
		var ideal := Vector3(Flow.RALLY+floori(float(slot)/Flow.FILES)*col.pitch,0,
				col.sign_z*(slot%Flow.FILES+.5)*col.pitch)
		_expect(slot>=0 and not slots.has(slot) and man.pos.distance_to(ideal)<.3,"门内未恢复四列")
		slots[slot] = true
	print(col.title," in=",col.taken,"/",col.alive," min_gap=",nearest," max_step=",step," spread=",extent)

func _initialize() -> void:
	_trial(true)
	# 固定冲车与阵距，只改变攻击间隔，覆盖门角出现斜楔时的让行。
	for variant in 10: _trial(false,variant)
	for msg in errors: push_error(msg)
	if errors.is_empty(): print("march_gate_flow PASS")
	quit(0 if errors.is_empty() else 1)

extends SceneTree
## 近战队列回归。以士兵脚点、起手和实扣伤害为准，不依赖镜头、贴图帧或总胜负。
const Response := preload("res://scripts/siege/rank_response.gd")
const Man := preload("res://scripts/siege/fighter.gd")
const March := preload("res://scripts/east_march.gd")
const Scene := preload("res://scenes/east_march.tscn")
const Assault := preload("res://scripts/siege/assault.gd")
const DT := 1./60.
var errors: Array[String] = []
var first_hits := {}
var first_step := -1
var sim: Assault

func _check(ok: bool, message: String) -> void:
	if not ok and message not in errors: errors.append(message)

func _initialize() -> void:
	call_deferred("_run")

func _probe() -> void:
	var r := Response.new(.6)
	r.assign(0)
	_check(not r.ready_to_strike(22,3.8) and r.ready_to_strike(33,2.),"替补未先收步或收步后不能出手")
	_check(not r.ready_to_strike(66,3.8),"丢失接触后仍沿用已过期的判断")
	r.follow(.12,0.,0.,3.,1.52,DT,true)
	for i in 30:
		var gap := .12+.26*sin(PI*i/30.)
		_check(r.follow(gap,.79,0.,3.,1.52,DT,true)==0.,"前兵探身导致后排齐步")
	_check(r.follow(.64,1.,0.,3.,1.52,DT,true)>0.,"空位出现仍在等待")
	_check(r.follow(.045,-1.,0.,3.,1.52,DT,true)<0.,"前兵迫近没有主动让位")
	_check(r.front(1.1,3.6,4.,true,DT)<=.92*DT,"挥击时全速冲进空位")
	_check(r.front(0.,3.6,4.,false,DT)==0.,"越过阻挡")

func _impact(point: Vector3,power: float) -> void:
	if not is_equal_approx(power,.86) or point.y>3. or point.z<30.: return
	var tick: int = sim.tick_count
	if first_step<0: first_step = tick
	if tick-first_step<=30: first_hits[tick] = first_hits.get(tick,0)+1

func _run() -> void:
	_probe()
	root.size = Vector2i(1600,1000)
	var host: March = Scene.instantiate()
	root.add_child(host)
	current_scene = host
	host.set_process(false)
	var event := InputEventKey.new()
	event.keycode = KEY_F4
	event.pressed = true
	root.push_input(event,true)
	event.pressed = false
	root.push_input(event,true)
	sim = host.siege.battle
	sim.combat.impact.connect(_impact)
	_check(sim.set_bombardment(3,true),"南翼未选择破墙")
	for i in [0,3,1,2]: _check(sim.order(i,[-1,0,0,1][i],i==0),"部署失败")
	sim.toggle()
	var waiting: Dictionary[Man,bool] = {}
	var replacements: Dictionary[Man,bool] = {}
	var starts := {}
	var initial := -1
	var max_step := 0.
	var openings := {}
	for i in 7800:
		if i%2==0 and sim.columns[0].staging_only and sim.time>=15.3: sim.order(0,-1)
		host.siege._physics_process(DT)
		for k in 2:
			if sim.flanks[k].sweeping:
				var other := sim.flanks[1-k]
				_check(other.remaining==0 and other.assigned==Assault.Flank.DETACHMENT,"仍有友军在对面转向门楼时抢先过桥")
		if sim.winner>=0: break
		if sim.time>70.: continue
		for j in [1,2]:
			var team := sim.columns[j]
			for soldier in team.members:
				if soldier.hp<=0.: continue
				if soldier.pos.x>16. and soldier.pos.x<20.:
					max_step = maxf(max_step,soldier.velocity.length()*DT)
				if soldier.swing==0.:
					var lane := clampi(floori(soldier.pos.z/team.pitch),-3,2)
					if not openings.has(lane): openings[lane] = i
		var col := sim.columns[3]
		if not col.open: continue
		for group in [col.members,col.defense]:
			for m: Man in group:
				if m.hp<=0.: continue
				if m.response.duty==Response.Duty.WAIT: waiting[m] = true
				if m.swing!=0.: continue
				if initial<0: initial = i
				if i-initial<=30: starts[i] = starts.get(i,0)+1
				if waiting.has(m): replacements[m] = true
	print("first swings=",starts," hits=",first_hits," waited=",waiting.size()," replacements=",replacements.size()," turn step=",max_step)
	print("gate first by lane=",openings)
	_check(openings.size()==6 and openings.values().max()-openings.values().min()<=90,"门口开战时有整列滞后")
	_check(max_step>0. and max_step<=.09,"冲车旁的斜边放大了队尾位移")
	for events in [starts,first_hits]:
		var count := 0
		for n: int in events.values(): count += n
		_check(count>=6 and events.size()>=4 and events.values().max()<=3,"缺口首轮整体同步或无人接战")
	_check(replacements.size()>=4,"没有足够的后排从等位转入交战")
	host.queue_free()
	for e in errors: push_error(e)
	if errors.is_empty(): print("march_ranks PASS")
	quit(0 if errors.is_empty() else 1)

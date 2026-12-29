extends SceneTree
## 实机同部署。按实际近战接触事件核对跨队援护、补入前排和双方退让。
const Level := preload("res://scenes/east_march.tscn")
const March := preload("res://scripts/east_march.gd")
const Man := preload("res://scripts/siege/fighter.gd")
const Fight := preload("res://scripts/siege/combat.gd")
const Wall := preload("res://scripts/march_masonry.gd")
var host: March
var errors: Array[String] = []

func _initialize() -> void:
	call_deferred("_run")

func _check(value: bool, message: String) -> void:
	if not value and message not in errors: errors.append(message)

func _key(code: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	root.push_input(event,true)
	event.pressed = false
	root.push_input(event,true)

class Record:
	var hits := 0
	var crossed := 0
	var joint := 0
	var sources := {}
	var withdrawn := {}
	var last: Dictionary[Man,Man] = {}
	var when: Dictionary[Man,int] = {}
	var shared: Dictionary[Man,bool] = {}

	func hit(source: Man,target: Man,tick: int) -> void:
		hits += 1
		sources[source] = true
		if source.pos.z*target.pos.z<0.: crossed += 1
		var pair: bool = last.has(target) and last[target]!=source and tick-when[target]<=30
		if pair: joint += 1 if shared[target] else 2
		last[target] = source
		when[target] = tick
		shared[target] = pair

var groups: Array[Record] = [Record.new(),Record.new(),Record.new(),Record.new()]
var nearby := {}
var contacts := 0

# 接触特效由实际扣血分支发出。沿与表现层相同的插值回查当帧的命中者，排除弓箭和投石。
func _impact(point: Vector3,power: float) -> void:
	if not is_equal_approx(power,.86): return
	var sim := host.siege.battle
	var battle := sim.combat
	for units in [battle.attacks,battle.defenders]:
		var defending: bool = units==battle.defenders
		var targets := battle.attacks if defending else battle.defenders
		for source: Man in units:
			if source.swing<0. or not source.released or source.pos.distance_squared_to(point)>12.: continue
			for target in targets:
				if not (target.pos.lerp(source.pos,.28)+Fight.CHEST).is_equal_approx(point): continue
				contacts += 1
				if maxf(source.pos.y,target.pos.y)>2.: return
				var at_gate := absf(target.pos.z)<Wall.HALF_GATE+2.
				var id := (0 if at_gate else 2)+int(defending)
				groups[id].hit(source,target,sim.tick_count)
				nearby[source] = id
				nearby[target] = id^1
				return
	_check(false,"近战命中事件没有实际出手者")

func _run() -> void:
	root.size = Vector2i(1600,1000)
	host = Level.instantiate()
	root.add_child(host)
	current_scene = host
	host.set_process(false)
	_key(KEY_F4)
	_key(KEY_4)
	_key(KEY_Q)
	var sim := host.siege.battle
	sim.combat.impact.connect(_impact)
	for i in [0,3,1,2]: _check(sim.order(i,[-1,0,0,1][i],i==0),"指令失败")
	_key(KEY_SPACE)
	var samples := {}
	for j in 4200:
		if j==920: sim.order(0,-1)
		host.siege._physics_process(1./60.)
		for man: Man in nearby:
			if man.hp<=0.: continue
			if not samples.has(man): samples[man] = PackedFloat32Array()
			var history: PackedFloat32Array = samples[man]
			var id: int = nearby[man]
			var direction := 1. if id%2==0 else -1.
			if history.size()==30:
				if direction*(man.pos.x-history[0])>.30 and man.pos.y<2.:
					groups[id].withdrawn[man] = true
				history.remove_at(0)
			history.append(man.pos.x)
	_check(contacts==sim.combat.melee_hits[0]+sim.combat.melee_hits[1],"未核对全部近战事件")
	for i in groups.size():
		var group := groups[i]
		var tag: String = ["门攻","门守","缺口攻","缺口守"][i]
		print(tag," hits=",group.hits," joint=",group.joint," across=",group.crossed,
				" participants=",group.sources.size()," yield=",group.withdrawn.size())
		if i<2: _check(group.crossed>0,tag+" 两队互不支援")
		_check(group.sources.size()>(6 if i<2 else 4),tag+" 仅首排参战")
		_check(group.joint>0 and group.withdrawn.size()>0,tag+" 没有夹击或没有后退")
	_check(sim.columns[1].taken==sim.columns[1].alive and sim.columns[2].taken==sim.columns[2].alive,"清场后门口仍然卡住")
	_key(KEY_ESCAPE)
	for e in errors: push_error(e)
	if errors.is_empty(): print("march_frontage PASS")
	quit(0 if errors.is_empty() else 1)

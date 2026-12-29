extends SceneTree
## 从门柱前卡肩的实测脚点构造局部回归。镜像覆盖左右半门和攻守两种进攻方向。
const Gate := preload("res://scripts/siege/gate_flow.gd")
const Front := preload("res://scripts/siege/front_line.gd")
const Man := preload("res://scripts/siege/fighter.gd")
const Raider := preload("res://data/smm_reference/raiders.tres")
const Guard := preload("res://data/smm_reference/shield_guard.tres")
const DT := 1./60.
var errors: Array[String] = []
var pitch: float = Raider.stats.march_spacing.x/Man.PX

func _check(ok: bool,message: String) -> void:
	if not ok: errors.append(message)

func _body(x: float,z: float,attack: bool) -> Man:
	var m := Man.new(Vector3(x,0.,z),Raider if attack else Guard)
	m.distance = 0.
	m.lane = clampi(floori(absf(z)/pitch),0,2)
	return m

func _jam(side: float,attack: bool,committed: bool,blocked := false) -> void:
	var gate := Gate.new(side,pitch)
	var slots := gate.assault_slots if attack else gate.defense_slots
	var allies: Array[Man] = []
	for p: Vector2 in [Vector2(5.404,2.213),Vector2(6.088,2.175),Vector2(5.755,.733),
			Vector2(5.898,3.642),Vector2(5.620,5.096),Vector2(7.413,3.707)]:
		allies.append(_body(p.x if attack else 11.5-p.x,p.y*side,attack))
	# 后方第三人贴肩时不能继续级联，只有他先退让才有可用身位。
	if blocked:
		allies[5].pos = Vector3(7.374 if attack else 11.5-7.374,0.,3.777*side)
	var incoming := allies[1]
	var enemy := _body(3.652 if attack else 11.5-3.652,2.728*side,not attack)
	var foes: Array[Man] = [enemy]
	var a := allies if attack else foes
	var g := foes if attack else allies
	var label := "side=%d attack=%s committed=%s "%[side,attack,committed]
	if committed: allies[4].strike(0,enemy.pos,1.)
	incoming.velocity.x = -1.6 if attack else 1.6
	for tick in 24:
		gate.front.read(a,g,DT)
		slots.plan(gate.front,allies,attack,gate._bounds,DT)
	_check(slots.granted==0,label+"无人阵亡就要求邻兵让位")
	allies[0].hp = 0.
	for tick in 10:
		gate.front.read(a,g,DT)
		slots.plan(gate.front,allies,attack,gate._bounds,DT)
		if tick<8: _check(slots.granted==0,label+"短暂空隙触发让位")
	if blocked or committed:
		_check(slots.granted==0,label+("强行挤开第三人" if blocked else "拉走了正在出手的邻兵"))
		return
	_check(slots.granted==1 and slots.relays==1,label+"未预先让出双肩或重复占位")
	var aim := slots.aim(incoming,Vector2.ZERO)
	_check(aim.distance_to(gate._point(enemy))<=incoming.melee_reach(),label+"落脚点在攻击距离外")
	for i in [2,3,4,5]:
		var p := gate._point(allies[i])
		var next := slots.steer(allies[i],p,DT)
		if i==3 or i==4:
			_check(next.y>p.y and next.y-p.y<=1.451*DT and next.x==p.x,label+"未按侧移限速让位")
		else:
			_check(next==p,label+"让位扩散到无关人员")
	enemy.hp = 0.
	gate.front.read(a,g,DT)
	slots.plan(gate.front,allies,attack,gate._bounds,DT)
	_check(slots.aim(incoming,Vector2.ZERO)==Vector2.ZERO,label+"敌人死亡后仍占用阵位")

func _flank(side: float) -> void:
	var front := Gate.new(side,pitch).front
	var a: Array[Man] = [_body(5.,.5*pitch*side,true),_body(5.1,1.5*pitch*side,true)]
	var g: Array[Man] = [_body(3.,1.5*pitch*side,false)]
	front.read(a,g,DT)
	var line := front.lines[0]
	_check(line.flank==g[0],"邻列失守后未接手侧击")
	if line.flank:
		var stop := Vector3(front.flank_stop(line),0.,line.z)
		_check(stop.distance_to(g[0].pos)<=a[0].melee_reach() and stop.distance_to(a[1].pos)>=pitch-.001,"协攻挤进正面身位或无法触及")
	g.append(_body(2.8,.5*pitch*side,false))
	front.read(a,g,DT)
	_check(not line.flank,"本列接战后仍在追邻列")

func _handoff() -> void:
	var front := Front.new(2,1.52,0.,1.,0.)
	var a: Array[Man] = [_body(2.,1.52,true)]
	var g: Array[Man] = [_body(0.,0.,false),_body(-1.8,1.52,false)]
	front.read(a,g,DT)
	_check(front.cover(0,true)>.5,"坡面空位无人掩护")
	for dist: float in [1.2,1.43,1.3]:
		g[1].pos.x = -dist
		front.read(a,g,DT)
		_check(front.cover(0,true)==0.,"补位者抵近后仍卡肩或反复换位")

func _initialize() -> void:
	for side: float in [-1.,1.]:
		for attack in [true,false]:
			_jam(side,attack,false)
			_jam(side,attack,true)
			_jam(side,attack,false,true)
		_flank(side)
	_handoff()
	for message in errors: push_error(message)
	if errors.is_empty(): print("march_slots PASS")
	quit(int(not errors.is_empty()))

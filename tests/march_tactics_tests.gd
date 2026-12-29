extends SceneTree
## 同一部署只改一项命令，检验攻守两侧决策是否真的随敌情改变。
const Level := preload("res://scenes/east_march.tscn")
const March := preload("res://scripts/east_march.gd")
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

func _scenario(pin: bool, double: bool, delay: bool) -> void:
	_key(KEY_F4)
	var sim := host.siege.battle
	_key(KEY_4)
	_key(KEY_Q)
	if double:
		_key(KEY_1)
		_key(KEY_Q)
	_key(KEY_3)
	if pin: _key(KEY_P)
	var south := sim.tactics.sectors[1]
	var north := sim.tactics.sectors[0]
	_check(south.centre.pinned==pin and not north.centre.pinned,"P 应只锁定选中的中军")
	for i in [0,3,1,2]:
		_check(sim.order(i,[-1,0,0,1][i],i==0 and not double),"初始下令失败")
	_key(KEY_SPACE)
	var seen := false
	var positions := {}
	var clearance := INF
	for j in 2280:
		if j==720 and delay: sim.halt(2)
		if j==1140 and delay:
			_check(south.relief_time<0. and south.rear.sent_at<0.,"待命队擅自分兵或守方预知增援")
			_check(sim.order(2,0),"解除待命失败")
		if j==918 and not double:
			_check(not north.stairs[0].sent,"仅架梯就出动守军")
			sim.order(0,-1)
		host.siege._physics_process(1./60.)
		if south.crossing>=4: seen = true
		if j%15==0:
			var roster := {}
			for col in sim.columns:
				for man in col.members: roster[man] = true
			_check(roster.size()==192 and south.centre.members.size()+south.wing.members.size()==96,"分兵后兵员重复或丢失")
		if not sim.gear.lanes[1].passable: _check(south.relief_time<0.,"分兵早于瓦砾稳定")
		if pin or double: continue
		if not delay and j==959:
			for guard in south.rear.units:
				_check(guard.pos.z>guard.origin.z+1. and guard.distance<0. and south.rear.sent_at<0.,"缺口待命时未前移或已提前入列")
		if not delay and j==1619:
			for guard in south.rear.units:
				if guard.hp<=0.: continue
				var gap := INF
				for ally in south.wing.defense:
					if ally!=guard and ally.hp>0. and ally.lane==guard.lane:
						gap = minf(gap,ally.pos.distance_to(guard.pos))
				_check(south.rear.arrived and gap<3.,"缺口已接战，后援仍未贴近本列")
		for man in south.relief.units:
			if man.hp<=0.: continue
			if man in positions:
				_check(man.pos.distance_to(positions[man])<.09,"分兵或到达时发生瞬移")
			positions[man] = man.pos
			if not south.joined: continue
			for peer in south.wing.members:
				if peer.hp>0. and peer!=man:
					clearance = minf(clearance,man.pos.distance_to(peer.pos))
	_check(south.patrol.arrived and south.patrol.sent_at<sim.gear.lanes[1].flow.released,"巡防未及时应对连续命中")
	_check(south.rear.arrived and south.rear.to_gate==pin,"守军没有依据增援方向应对")
	if pin:
		_check(south.relief.units.is_empty() and not seen,"已锁定仍向侧面调兵")
	elif double:
		print("north opened=",sim.gear.lanes[0].flow.released," at=",north.relief_time," count=",north.relief.units.size()," joined=",north.join_time)
		_check(north.relief.units.size()==8 and south.relief.units.size()==8 and north.joined and south.joined,"双开时过度抽调或未完成增援")
		_check(not north.rear.to_gate and north.rear.arrived,"北侧未能封堵")
	else:
		_check(seen and south.rear.sent_at>south.relief_time,"守军没有等待观察到实际横移")
		_check(south.joined and south.relief.units.size()==16 and south.join_time>south.relief_time+9.,"转向缺口的队伍或路程不符")
		_check(is_finite(clearance) and clearance>1.46,"援兵与缺口原队相互穿过")
		_check(not sim.pin(2),"已经出发还允许切换")
	if not double:
		_check(north.rear.to_gate and north.rear.arrived and north.relief_time<0.,"没有缺口却调走中军")
		for stair in north.stairs: _check(stair.sent and stair.waiting.is_empty(),"北翼守军未接防楼梯")
	print("pin=",pin," double=",double," delay=",delay," patrol=",south.patrol.sent_at," relief=",south.relief.units.size(),
			" sent=",south.relief_time," joined=",south.join_time," reserve=",south.rear.sent_at,
			" to_gate=",south.rear.to_gate," clearance=",clearance)
	_key(KEY_ESCAPE)

func _run() -> void:
	root.size = Vector2i(1600,1000)
	host = Level.instantiate()
	root.add_child(host)
	current_scene = host
	host.set_process(false)
	_scenario(false,false,false)
	_scenario(true,false,false)
	_scenario(false,true,false)
	_scenario(false,false,true)
	for error in errors: push_error(error)
	if errors.is_empty(): print("march_tactics PASS")
	quit(0 if errors.is_empty() else 1)

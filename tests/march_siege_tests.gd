extends SceneTree
## Godot --headless --script res://tests/march_siege_tests.gd -- --no-mcp
## 从 F4 开始，经视口指令、GF 固定步、真实梯车和闸门，最后退出至原游览状态。
const Scene := preload("res://scenes/east_march.tscn")
const March := preload("res://scripts/east_march.gd")
const Assault := preload("res://scripts/siege/assault.gd")
const Plan := preload("res://scripts/march_approach.gd")
var host: March
var errors: Array[String] = []

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, msg: String) -> void:
	if not ok and not errors.has(msg): errors.append(msg)

func _key(code: Key) -> void:
	var k := InputEventKey.new()
	k.keycode = code
	k.pressed = true
	root.push_input(k,true)
	k.pressed = false
	root.push_input(k,true)

func _click(p: Vector2, button: MouseButton, stage := false) -> void:
	var e := InputEventMouseButton.new()
	e.position = p
	e.button_index = button
	e.ctrl_pressed = stage
	e.pressed = true
	root.push_input(e,true)
	e.pressed = false
	root.push_input(e,true)

func _order(index: int, site: int, stage := false) -> void:
	var hud := host.siege.hud
	_click(hud.card(index).get_center(),MOUSE_BUTTON_LEFT)
	_click(hud.marker(site),MOUSE_BUTTON_RIGHT,stage)

func _advance(count: int) -> void:
	for i in count:
		host.siege._physics_process(Assault.STEP)

func _independent() -> void:
	var s := host.siege.battle
	_key(KEY_SPACE)
	_check(not s.started,"无指令时开战")
	_order(0,1)
	_check(s.orders==0,"北翼误接南侧梯车")
	_order(0,-1)
	_key(KEY_X)
	_check(not s.columns[0].ordered,"未撤销部署")
	_order(0,-1,true)
	_key(KEY_SPACE)
	_advance(72)
	_key(KEY_X)
	var x: float = s.gear.ladder_x[0]
	_advance(40)
	_check(x<Plan.LADDER_X and s.gear.ladder_x[0]==x,"停止跟进后梯车仍在推进")
	_order(0,-1,true)
	_advance(975)
	_check(s.gear.bridge[0]==1. and s.columns[0].admitted==0,"未收到第二道命令就登梯")
	_check(s.gear.ladder_x[1]==Plan.LADDER_X and s.gear.ram_x==Plan.RAM.x,"未受令的器械移动")
	_key(KEY_SPACE)
	var tick := s.tick_count
	_advance(60)
	_check(s.tick_count==tick,"战术暂停未冻结物理")
	_order(0,-1)
	_key(KEY_SPACE)
	_advance(570)
	_check(s.columns[0].reached>0 and s.columns[3].reached==0,"登墙命令没有独立生效")

func _assault() -> void:
	var s := host.siege.battle
	var hud := host.siege.hud
	for i in [0,3,1,2]:
		_order(i,[-1,0,0,1][i],i==0)
	_click(hud.start_box().get_center(),MOUSE_BUTTON_LEFT)
	_check(s.started and s.orders==4 and s.combat.attacks.size()==192,"四队部署或出击失败")
	var last_damage := 0.
	var swings := 0
	var reached := PackedFloat32Array()
	# 新增内街守军走楼梯参战，两翼都登梯时也给到破墙测试相同的 130 秒上限。
	for t in 7800:
		if t==804:
			_check(s.gear.bridge[0]==1. and s.columns[0].admitted==0,"北侧提前登梯")
			_key(KEY_SPACE)
			_order(0,-1)
			_click(hud.start_box().get_center(),MOUSE_BUTTON_LEFT)
		_advance(1)
		if t%60==0: host.siege._process(Assault.STEP)
		for col in s.columns:
			_check(col.open or col.admitted==0,"桥未落稳或冲车未退即放行")
		if swings!=s.gear.hits:
			swings = s.gear.hits
			reached.append(s.time)
		_check(s.gear.damage>=last_damage and s.gear.damage<=1.,"闸门损伤回退或超限")
		last_damage = s.gear.damage
		if s.gear.gate_open:
			_check(s.gear.hits==3 and s.gear.ram_x>=s.gear.RETURN_X,"过早开门")
		if s.winner>=0: break
	_check(s.winner==0 and s.tally==4 and s.orders==5,"四队未完成目标")
	_check(reached.size()==3 and s.gear.damage==1.,"撞门次数与实际破损不符")
	_check(s.combat.rocks>0 and s.combat.stone_hits>0 and s.combat.arrow_hits>0,"远程攻防未产生实际伤害")
	_check(s.combat.melee_hits.min()>0 and s.combat.simultaneous>=3,"近战未能多列接敌")
	_check(s.gate_bows==0 and s.flanks[0].remaining>0 and s.flanks[1].remaining>0,"两翼未夹击门楼")
	for col in s.columns:
		_check(col.taken==col.alive and col.captured and col.first_entry>0.,col.title+"队尾未越过入口")
		for man in col.members:
			if man.hp<=0.: continue
			if col.wing:
				_check(man.rally_slot>=0 or man.pos.y>=host.wall.DECK,"活兵滞留在梯道")
			else:
				_check(man.pos.x<=-3.24,"中军未实际入城")
		print(col.title," first=",col.first_entry," passed=",col.taken,"/",col.alive)
	print("impact=",reached," stones=",s.combat.rocks," volleys=",s.combat.volleys,
			" melee=",s.combat.melee_hits," finished=",s.time)

func _run() -> void:
	root.size = Vector2i(1600,1000)
	host = Scene.instantiate()
	root.add_child(host)
	current_scene = host
	host.set_process(false)
	var target := host.target
	_key(KEY_F4)
	if host.siege==null or not host.siege.ready_for_input:
		push_error("F4 未启动")
		quit(1)
		return
	_check(not host.units.visible and not host.wall.is_processing(),"游览状态未隔离")
	_independent()
	_key(KEY_F1)
	await process_frame
	_check(host.siege==null and host.session!=null,"切换野战时残留攻城")
	_key(KEY_F4)
	_check(host.siege!=null and host.session==null,"从野战返回攻城失败")
	_key(KEY_R)
	_check(not host.siege.battle.started and host.siege.battle.time==0.,"战斗重开失败")
	_assault()
	_click(host.siege.hud.start_box().get_center(),MOUSE_BUTTON_LEFT)
	await process_frame
	_check(not host.siege.battle.started and host.siege.battle.gear.damage==0.,"结算后鼠标重开失败")
	_key(KEY_ESCAPE)
	_check(host.siege==null and host.units.visible and host.wall.is_processing(),"未恢复游览")
	_check(host.target==target and host.get_node("SiegeTrain/Ram").position.x==Plan.RAM.x,"机位或器械没有复位")
	for msg in errors: push_error(msg)
	if errors.is_empty(): print("march_siege PASS")
	quit(0 if errors.is_empty() else 1)

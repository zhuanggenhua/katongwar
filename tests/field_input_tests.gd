extends SceneTree
## 在实际战斗场景中按键和点击，验证点选、改令和单队交还。
const Scene := preload("res://scenes/field_line.tscn")
const Session := preload("res://scripts/field_line/session.gd")
var errors := 0

func _initialize() -> void:
	_check.call_deferred()

func _expect(value: bool, message: String) -> void:
	if value: return
	push_error(message)
	errors += 1

func _key(code: Key) -> void:
	var key := InputEventKey.new()
	key.keycode = code
	key.pressed = true
	root.push_input(key)
	key.pressed = false
	root.push_input(key)

const Mode := Session.Encounter.Command.Mode
const Kind := Session.Encounter.Command.Director.Kind

func _click(at: Vector2, button: MouseButton) -> void:
	for down in [true,false]:
		var event := InputEventMouseButton.new()
		event.button_index = button
		event.position = at
		event.pressed = down
		root.push_input(event,true)

func _check() -> void:
	change_scene_to_packed(Scene)
	await scene_changed
	await physics_frame
	await physics_frame
	var scene := current_scene as Session
	_key(KEY_SPACE)
	var c := scene.battle.command
	var s := c.sections[17]
	var enemy := c.sections[5]
	var target := scene.lens.unproject_position(enemy.members[2].man.pos+Vector3.UP*.5)
	_click(scene.lens.unproject_position(s.members[2].man.pos+Vector3.UP*.5),MOUSE_BUTTON_LEFT)
	_expect(scene.halted and scene.orders.selected==17,"暂停点选失败")
	for code in [KEY_1,KEY_2,KEY_3]:
		_key(code)
		_expect(s.mission.mode==code-KEY_0,"键盘直接命令失败")
	_key(KEY_4)
	_key(KEY_ESCAPE)
	_expect(scene.orders.waiting==Mode.AUTO and s.mission.mode==Mode.CHARGE,"取消等待改变了旧军令")
	for code in [KEY_4,KEY_5]:
		_key(code)
		_click(target,MOUSE_BUTTON_RIGHT)
		_expect(s.mission.mode==code-KEY_0 and s.mission.mark==5,"指定敌队失败")
	_key(KEY_F4)
	await process_frame
	_expect(scene.command_panel.visible and scene.command_panel._team==1 and scene.command_panel._selected[1]==17,"指挥面板没有跟随选中的战斧分队")
	_key(KEY_ESCAPE)
	await process_frame
	await process_frame
	_expect(scene.halted and scene.orders.selected==17 and s.mission.mode==Mode.FLANK,"查看指挥面板丢失军令或暂停状态")
	var point := s.centre+Vector2.RIGHT*4.
	_key(KEY_6)
	_click(scene.lens.unproject_position(Vector3(point.x,0.,point.y)),MOUSE_BUTTON_RIGHT)
	_expect(s.mission.mode==Mode.WITHDRAW and s.mission.destination.distance_to(point)<.01,"投影到撤退点失败")
	_key(KEY_SPACE)
	for i in 16: await physics_frame
	_key(KEY_SPACE)
	_expect(s.action==c.OrdersTree.DIRECT and s.controlled(),"军令未交给行为树")
	# 单独放置一条同阵营的在途 AI 任务，验证交还动作没有取消旁队的任务或重置进度。
	var ally := c.sections[18]
	ally.revision += 1
	ally.request = Kind.MASS
	ally.mandate = 9.
	ally.expiry = scene.battle.time+10.
	ally.target = ally.centre-Vector2.RIGHT*12.
	_key(KEY_SPACE)
	for i in 16: await physics_frame
	_key(KEY_SPACE)
	_expect(ally.action==Kind.MASS and ally.mission.owns(Kind.MASS,ally.revision),"邻队必须已经在执行任务")
	var since := ally.ordered_at
	var rev := ally.revision
	var goal := ally.target
	_key(KEY_0)
	_expect(not s.controlled() and s.decision.contains("交回") and not s.mission.destination.is_finite(),"交回指挥时旧指令仍在")
	_key(KEY_SPACE)
	for i in 32: await physics_frame
	_key(KEY_SPACE)
	_expect(not s.controlled() and s.action!=c.OrdersTree.DIRECT,"AI 未接手")
	_expect(ally.mission.owns(Kind.MASS,rev) and ally.target==goal and ally.revision==rev and since==ally.ordered_at,"交还单队打断了同阵营的军令")
	_click(scene.lens.unproject_position(enemy.members[2].man.pos+Vector3.UP*.5),MOUSE_BUTTON_LEFT)
	_key(KEY_1)
	_expect(scene.orders.selected==5 and enemy.mission.mode==Mode.HOLD,"另一方无法切换与指挥")
	_key(KEY_ESCAPE)
	_expect(scene.orders.selected<0 and enemy.controlled(),"取消选择时撤销了军令")
	print("field_input ", "PASS" if errors==0 else "FAIL"," errors=",errors)
	quit(int(errors>0))

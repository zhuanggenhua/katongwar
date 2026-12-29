extends Node3D
## 每场新建一个 GF 容器。东门仍是场景、相机和静态驻军的所有者。
const ValleyUI := preload("res://scripts/atlas/valley_ui.gd")
const Battle := preload("res://scripts/march_battle.gd")
const View := preload("res://scripts/march_fighter_view.gd")
var runtime := GFArchitecture.new()
var battle := Battle.new()
var view := View.new()
var audio := BattleAudio.new()
var field := Node2D.new()
var layer := CanvasLayer.new()
var hud := Control.new()
var selected := 0
var started := false
var level: Node3D
var _font := SystemFont.new()
var _signals: Array[Flash] = []
var _pool := GFRefCountedPool.new(func() -> Flash: return Flash.new())
var _marker := Vector2.ZERO
var _marker_time := 0.0

class Flash:
	var at: Vector2
	var blocked: bool
	var age: float

func open(scene: Node3D, mode: int) -> void:
	level = scene
	field.hide()
	add_child(field)
	add_child(audio)
	add_child(layer)
	layer.add_child(hud)
	hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_font.font_names = PackedStringArray(["Microsoft YaHei UI","Microsoft YaHei","Noto Sans CJK SC"])
	_font.font_weight = 600
	hud.draw.connect(_draw_hud)
	if not await runtime.register_system(Battle, battle) or not await runtime.init():
		push_error("东门战斗 GF 初始化失败")
		return
	if not is_inside_tree():
		return
	if not battle.deploy(field, mode):
		push_error("东门战斗编制无效")
		return
	selected = battle.roster.line.troop.id
	battle.combat.hit_resolved.connect(_impact)
	_pool.max_available = 32
	view.keep_front = func(actor: LegionSoldier) -> bool:
		return battle.wings[actor.regiment.id].order == Battle.Order.GIVE_GROUND
	view.setup(level, self, battle.actors, Battle.PX)
	started = true

func _exit_tree() -> void:
	started = false
	for flash in _signals:
		_pool.release(flash)
	_signals.clear()
	_pool.clear_available()
	runtime.dispose()

func _physics_process(delta: float) -> void:
	if not started:
		return
	if battle.phase.current_state_name != &"paused":
		_marker_time = maxf(0.0, _marker_time - delta)
		for i in range(_signals.size()-1, -1, -1):
			var flash := _signals[i]
			flash.age += delta
			if flash.age > 0.16:
				_signals.remove_at(i)
				_pool.release(flash)
	runtime.physics_tick(delta)

func _process(_delta: float) -> void:
	if started:
		view.refresh()
		hud.queue_redraw()

func input(event: InputEvent) -> bool:
	if not started:
		return false
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.shift_pressed and event.pressed:
		var world: Vector3 = level._point(event.position)
		var ground := Vector2(world.x, world.z)
		if Battle.ARENA.has_point(ground) and battle.winner < 0:
			_marker = ground
			_marker_time = 1.25
			battle.command(selected, Battle.Order.MOVE, ground)
		return true
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_SPACE: battle.toggle_pause()
			KEY_TAB:
				selected = battle.roster.next_player(selected)
			KEY_Z: battle.command(selected, Battle.Order.ADVANCE)
			KEY_X: battle.command(selected, Battle.Order.HOLD)
			KEY_V: battle.command(selected, Battle.Order.GIVE_GROUND)
			KEY_C: battle.command(selected, Battle.Order.FALL_BACK)
			_: return false
		return true
	return false

func _screen(at: Vector2, h: float) -> Vector2:
	return level.lens.unproject_position(Vector3(at.x, level.terrain.surface_y(at.x,at.y)+h, at.y))

func _impact(source: Vector2, dest: Vector2, _ranged: bool, hit: LegionSoldier.HitResult) -> void:
	var flash := _pool.acquire() as Flash
	flash.at = dest.lerp(source, 0.26) / Battle.PX
	flash.blocked = hit.blocked
	flash.age = 0.0
	_signals.append(flash)
	audio.cue(&"steel" if hit.blocked else &"hit", _screen(flash.at, 0.84))

func _strip(y: float, text: String, size: int, ink: Color) -> void:
	var width := _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var x := (hud.size.x - width) * 0.5
	var top := y < hud.size.y*.5
	var box := Rect2(x-58,y-9,width+(116 if top else 78),size+26)
	ValleyUI.panel(hud,box,Color("073e43f5"),ValleyUI.HONEY if top else Color("5a9b91"))
	ValleyUI.icon(hud,"flag" if top else "info",Rect2(x-46,y-3,32,32))
	if top: ValleyUI.icon(hud,"axe",Rect2(x+width+14,y-3,32,32))
	hud.draw_string(_font,Vector2(x,y+size),text,HORIZONTAL_ALIGNMENT_LEFT,-1,size,ink)

func _draw_hud() -> void:
	if not started:
		return
	for flash in _signals:
		var t := flash.age / 0.16
		var center := _screen(flash.at, 0.84)
		var color := Color("fff8c7" if flash.blocked else "ffb766")
		color.a = 1.0 - t
		for i in 5:
			var n := Vector2.from_angle(i * TAU / 5.0 + flash.at.x)
			hud.draw_line(center+n*(2+12*t),center+n*(10+9*t),color,2.5,true)
	if _marker_time > 0.0:
		hud.draw_arc(_screen(_marker,0.1),18,0,TAU,32,Color("ffe19a"),3,true)
	var live := [0,0]
	var routed := [0,0]
	for w in battle.wings:
		if w.troop.routing:
			routed[w.troop.team] += w.troop.living_count()
		else:
			live[w.troop.team] += w.troop.living_count()
	var caption: String = Battle.MODES[battle.scenario]
	if battle.winner >= 0:
		caption = ["守军获胜","突击队获胜","双方溃退"][battle.winner]
	elif battle.phase.current_state_name == &"paused":
		caption += "  ·  暂停"
	var counts := ["%02d" % live[0], "%02d" % live[1]]
	for team in 2:
		if routed[team] > 0:
			counts[team] += "  ·  溃退 %d" % routed[team]
	_strip(24,"守军  %s     /     %s    %02d:%02d     /     突击队  %s" % [counts[0],caption,floori(battle.frame/3600.0),floori(battle.frame/60.0)%60,counts[1]],19,Color("fff2ce"))
	var order: String = battle.wings[selected].troop.order_text
	if battle.wings[selected].troop.living_count() == 0:
		order = "阵亡"
	elif battle.wings[selected].troop.routing:
		order = "溃退"
	var unit := battle.wings[selected].troop.stats.title
	var hint := "Tab 切队     " if battle.roster.selectable.size() > 1 else ""
	var actions := "%s · %s     %sZ 进攻    X 坚守    V 退守    C 撤回    Shift + 左键 移动     空格 暂停     " % [unit,order,hint]
	if battle.winner >= 0:
		actions = ""
	_strip(hud.size.y-52,actions+"F1–F3 战局    R 重开    B 返回",16,Color("fff8ec"))

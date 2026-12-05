class_name Full3dSession
extends Node3D
## 试验入口仅连接3D输入、会战和作者HUD，不拥有伤害规则。

@export var world: Full3dWorld
@export var camera: Full3dCamera
@export var gate: Node3D
@export var title_label: Label
@export var status_label: Label
@export var cards: Array[Button] = []
@export var start_button: Button
@export var pause_button: Button
@export var gate_button: Button
@export var selection_overlay: Control
@export var scenario_title: String = "异世界生活 · 城门会战"

var _left_start: Vector2 = Vector2.INF
var _right_start: Vector2 = Vector2.INF
var _order_start: Vector3 = Vector3.INF
var _slow: bool = false
var _notice: String = ""
var _notice_until: int = 0

func _ready() -> void:
    assert(world != null and camera != null,"会战入口缺少会战或镜头绑定")
    assert(cards.size() == world.blue_profiles.size(),"3D编队卡数量与玩家编队不一致")
    for index: int in cards.size():
        cards[index].pressed.connect(func() -> void: world.select_squad(index,DisplayServer.window_is_focused() and Input.is_key_pressed(KEY_SHIFT)))
    start_button.pressed.connect(world.start_battle)
    pause_button.pressed.connect(_toggle_pause)
    gate_button.visible = gate != null
    if gate != null:
        gate_button.pressed.connect(_toggle_gate)
    world.changed.connect(_refresh_hud)
    world.battle_finished.connect(func(_winner: int) -> void: _refresh_hud())
    if gate != null:
        gate.connect("state_changed",func(_open: bool) -> void: _refresh_hud())
        gate.connect("close_rejected",_on_close_rejected)
    selection_overlay.draw.connect(_draw_selection)
    set_process(false)
    _refresh_hud()

func _process(_delta: float) -> void:
    if _notice_until > 0 and Time.get_ticks_msec() >= _notice_until:
        _notice = ""
        _notice_until = 0
        set_process(false)
        _refresh_hud()

func _exit_tree() -> void:
    Engine.time_scale = 1.0

func _input(event: InputEvent) -> void:
    if not DisplayServer.window_is_focused() and event.device != 99:
        get_viewport().set_input_as_handled()
        return
    # HUD可消费鼠标抬起；在全局输入阶段结束已开始的手势，避免框选或拖阵粘住。
    if event is InputEventMouseButton and not event.pressed and get_viewport().gui_get_hovered_control() != null:
        if event.button_index == MOUSE_BUTTON_LEFT:
            _left_start = Vector2.INF
            selection_overlay.queue_redraw()
        elif event.button_index == MOUSE_BUTTON_RIGHT:
            _right_start = Vector2.INF
            _order_start = Vector3.INF

func _notification(what: int) -> void:
    if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
        _left_start = Vector2.INF
        _right_start = Vector2.INF
        _order_start = Vector3.INF
        if is_instance_valid(selection_overlay):
            selection_overlay.queue_redraw()

func _unhandled_input(event: InputEvent) -> void:
    if not DisplayServer.window_is_focused() and event.device != 99:
        return
    if event is InputEventMouseButton:
        var button: InputEventMouseButton = event as InputEventMouseButton
        if button.button_index == MOUSE_BUTTON_LEFT:
            if button.pressed:
                _left_start = button.position
            elif _left_start.is_finite():
                select_screen_region(_left_start,button.position,button.shift_pressed)
                _left_start = Vector2.INF
                selection_overlay.queue_redraw()
        elif button.button_index == MOUSE_BUTTON_RIGHT:
            if button.pressed:
                _right_start = button.position
                var hit: Dictionary = camera.ray_hit(button.position,1)
                _order_start = hit.get("position",Vector3.INF)
            elif _right_start.is_finite():
                issue_screen_order(_right_start,button.position,_order_start)
                _right_start = Vector2.INF
                _order_start = Vector3.INF
    elif event is InputEventMouseMotion and _left_start.is_finite():
        selection_overlay.queue_redraw()
    elif event is InputEventKey and event.pressed and not event.echo:
        var key: Key = event.physical_keycode as Key
        if key >= KEY_1 and key <= KEY_4:
            world.select_squad(int(key-KEY_1),event.shift_pressed)
        elif key == KEY_ENTER:
            world.start_battle()
        elif key == KEY_SPACE:
            _toggle_pause()
        elif key == KEY_TAB:
            _slow = not _slow
            Engine.time_scale = 0.35 if _slow else 1.0
            _refresh_hud()
        elif key == KEY_E:
            _toggle_gate()
        elif key == KEY_H:
            for squad: Full3dSquad in world.squads:
                if squad.team == 0 and squad.selected:
                    squad.order(squad.center,squad.front,squad.columns)
        elif key == KEY_R:
            get_tree().reload_current_scene()

func select_screen_region(start: Vector2,end: Vector2,additive: bool = false) -> void:
    if start.distance_to(end) < 7.0:
        var hit: Dictionary = camera.ray_hit(end,2)
        var unit: Full3dUnit = hit.get("collider") as Full3dUnit
        if unit != null and unit.squad.team == 0:
            world.select_squad(unit.squad.id,additive)
        elif not additive:
            world.clear_selection()
        return
    var rect: Rect2 = Rect2(start,end-start).abs()
    if not additive:
        world.clear_selection()
    for squad: Full3dSquad in world.squads:
        if squad.team != 0 or squad.routing or squad.withdrawn:
            continue
        for unit: Full3dUnit in squad.units:
            if unit.alive and not camera.is_position_behind(unit.global_position) and rect.has_point(camera.unproject_position(unit.global_position+Vector3.UP*0.8)):
                world.select_squad(squad.id,true)
                break

func issue_screen_order(start: Vector2,end: Vector2,ground_start: Vector3 = Vector3.INF) -> void:
    var hit: Dictionary = camera.ray_hit(end,1)
    if hit.is_empty():
        return
    var point: Vector3 = hit["position"]
    var unit_hit: Dictionary = camera.ray_hit(end,2)
    var unit: Full3dUnit = unit_hit.get("collider") as Full3dUnit
    if start.distance_to(end) < 10.0:
        world.order_selected(point,Vector3.ZERO,0,unit.squad if unit != null and unit.squad.team == 1 else null)
        return
    if not ground_start.is_finite():
        var from: Dictionary = camera.ray_hit(start,1)
        if from.is_empty():
            return
        ground_start = from["position"]
    var line: Vector3 = point-ground_start
    line.y = 0.0
    if line.length() < 0.5:
        return
    var front: Vector3 = Vector3(-line.z,0.0,line.x).normalized()
    for squad: Full3dSquad in world.squads:
        if squad.team == 0 and squad.selected:
            if front.dot(squad.front) < 0.0:
                front = -front
            break
    var file_pitch: float = FormationPlanner.FILE_PITCH*Full3dSquad.WORLD_SCALE
    world.order_selected((point+ground_start)*0.5,front,clampi(roundi(line.length()/file_pitch),1,world.living_total(0)))

func _toggle_pause() -> void:
    world.tactical_pause = not world.tactical_pause
    _refresh_hud()

func _toggle_gate() -> void:
    if gate == null:
        return
    gate.call("toggle")
    _refresh_hud()

func _on_close_rejected() -> void:
    _notice = "门洞有人，暂时不能关闭"
    _notice_until = Time.get_ticks_msec()+3000
    set_process(true)
    _refresh_hud()

func _refresh_hud() -> void:
    title_label.text = scenario_title
    var phase: String = "部署中 · Enter 开战" if not world.started else ("战术暂停" if world.tactical_pause else "交战中")
    if world.victor >= 0:
        phase = "蓝方胜利" if world.victor == 0 else "敌方胜利"
    status_label.text = "蓝方 %d  /  %d 敌方     %s     %.2f×" % [world.living_total(0),world.living_total(1),phase,Engine.time_scale]
    if Time.get_ticks_msec() < _notice_until:
        status_label.text += " · "+_notice
    for index: int in cards.size():
        var squad: Full3dSquad = world.squads[index]
        cards[index].text = "%d  %s\n%d / %d   士气 %d\n%s" % [index+1,squad.profile.title,squad.living_count(),squad.units.size(),roundi(squad.morale),squad.order_text]
        cards[index].button_pressed = squad.selected
        cards[index].disabled = squad.routing or squad.withdrawn or squad.living_count() == 0
    start_button.disabled = world.started
    pause_button.text = "继续 [Space]" if world.tactical_pause else "暂停 [Space]"
    if gate != null:
        gate_button.text = "关闭城门 [E]" if gate.get("is_open") else "打开城门 [E]"

func _draw_selection() -> void:
    if _left_start.is_finite():
        selection_overlay.draw_rect(Rect2(_left_start,get_viewport().get_mouse_position()-_left_start).abs(),Color(0.35,0.83,0.95,0.15),true)
        selection_overlay.draw_rect(Rect2(_left_start,get_viewport().get_mouse_position()-_left_start).abs(),Color(0.35,0.83,0.95,0.8),false,1.5)

extends Node3D
## 复用野战的透视镜头、地面坐标和分件显示，独立 GF 会话管理本次遭遇。
signal leaving(report: Dictionary)
const Session := preload("res://scripts/atlas/hunt_battle.gd")
const Contract := preload("res://scripts/atlas/hunt_contract.gd")
const ValleyUI := preload("res://scripts/atlas/valley_ui.gd")
const Battle := Session.Battle
const Markers := preload("res://scripts/atlas/hunt_orders.gd")
const Camera := preload("res://scripts/atlas/meadow_camera.gd")
const Terrain := preload("res://scripts/atlas/hunt_meadow.gd")
const Soldiers := preload("res://scripts/march_fighter_view.gd")
const Monsters := preload("res://scripts/atlas/hunt_frog_view.gd")
const Shadow := preload("res://scripts/atlas/hunt_shadow.gd")

@onready var field: Node2D = $Simulation
@onready var ground: Terrain = $Ground
@onready var meadow: Camera3D = $Camera3D
@onready var markers: Markers = $Markers
@onready var ui: Control = $Interface/Layout
@onready var header: PanelContainer = $Interface/Layout/Header
@onready var footer: PanelContainer = $Interface/Layout/Footer
@onready var orders: HBoxContainer = ui.get_node("%Orders")
@onready var caption: Label = ui.get_node("%Caption")
@onready var allies: Label = ui.get_node("%Allies")
@onready var opposition: Label = ui.get_node("%Opposition")
@onready var clock: Label = ui.get_node("%Clock")
@onready var enemy_icon: TextureRect = ui.get_node("%EnemyIcon")
@onready var status_icon: TextureRect = ui.get_node("%StatusIcon")
@onready var info: Label = ui.get_node("%Info")
@onready var follow_up: Label = ui.get_node("%FollowUp")
@onready var back: Button = ui.get_node("%Back")
@onready var pause: Button = ui.get_node("%Pause")
var guards := Soldiers.new()
var frogs := Monsters.new()
var shadows: Array[Shadow] = []
var target := Vector3.ZERO
var yaw := 0.
var zoom := Camera.SQUAD
var _goal := Camera.SQUAD
var _grab := Vector2.INF
var _cursor := Vector2.INF
var session := Session.new()
var _contract: Contract
var report: Dictionary = {}
var _retreating := false
var _exiting := false
var _requested := Vector2.INF
var _request_frame := -1
var _plan := -1
var _original_msaa: int = -1

func open(contract: Contract, monster_scene: PackedScene) -> bool:
    _contract = contract
    if not await session.open(field, contract.party, contract.enemies, monster_scene, contract.roster.loadouts()):
        return false
    _present()
    return true

func open_army() -> bool:
    if not await session.open_army(field): return false
    _present()
    return true

func _present() -> void:
    _home()
    _original_msaa = get_viewport().msaa_3d
    get_viewport().msaa_3d = Viewport.MSAA_4X
    var party: Array[LegionSoldier] = []
    var enemies: Array[LegionSoldier] = []
    for actor in session.battle.actors:
        if actor is Session.Monster: enemies.append(actor)
        else: party.append(actor)
    guards.setup(self, $Fighters, party, Battle.PX)
    frogs.setup(self, $Fighters, enemies, Battle.PX)
    for fighter: Soldiers.Fighter in guards._fighters + frogs._fighters:
        var material := fighter.body.material_override as StandardMaterial3D
        material.alpha_antialiasing_mode = BaseMaterial3D.ALPHA_ANTIALIASING_ALPHA_TO_COVERAGE_AND_TO_ONE
        material.alpha_antialiasing_edge = .25
        shadows.append(Shadow.new(fighter.shadow, ground))
    ui.get_node("%Advance").pressed.connect(command.bind(Battle.Order.ADVANCE))
    ui.get_node("%Hold").pressed.connect(command.bind(Battle.Order.HOLD))
    pause.pressed.connect(toggle_pause)
    ui.get_node("%Retreat").pressed.connect(retreat)
    back.pressed.connect(return_to_map)
    if session.army:
        enemy_icon.texture = ui.get_theme_icon(&"axe", &"Battle")
        status_icon.texture = ui.get_theme_icon(&"target", &"Battle")
    session.battle.combat.hit_resolved.connect(_impact)
    ui.resized.connect(_sync_marker)
    get_viewport().mouse_exited.connect(_clear_cursor)
    _refresh()

func _home() -> void:
    var center := Battle.ARENA.get_center()
    target = Vector3(center.x + (0. if session.army else .9), 0., center.y)
    zoom = Camera.ARMY if session.army else Camera.SQUAD
    _goal = zoom
    yaw = -10. if session.army else 1.5
    _grab = Vector2.INF
    _frame()

func _frame() -> void:
    target.x = clampf(target.x, Battle.ARENA.position.x, Battle.ARENA.end.x)
    target.z = clampf(target.z, Battle.ARENA.position.y, Battle.ARENA.end.y)
    Camera.frame(meadow, target, yaw, zoom)
    # 近景视线更贴坡，沿相同视线收近网格，不改变角色投影和脚点。
    guards.relief_bias = lerpf(.135, .052, smoothstep(0., Camera.ARMY, zoom))
    frogs.relief_bias = guards.relief_bias

func screen(point: Vector2, height := 0.) -> Vector2:
    return meadow.unproject_position(Vector3(point.x, ground.surface_y(point.x, point.y) + height, point.y))

func ground_point(pixel: Vector2) -> Vector2:
    return ground.pick(meadow.global_position, meadow.project_ray_normal(pixel))

func _process(delta: float) -> void:
    if not session.started or _exiting: return
    var h := Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
    h.x += float(Input.is_key_pressed(KEY_D)) - float(Input.is_key_pressed(KEY_A))
    h.y += float(Input.is_key_pressed(KEY_S)) - float(Input.is_key_pressed(KEY_W))
    var side := meadow.global_basis.x
    var speed := (10. + zoom * 30.) * (2. if Input.is_key_pressed(KEY_SHIFT) else 1.)
    target += (side * h.x + side.cross(Vector3.UP) * h.y).limit_length() * delta * speed
    zoom = lerpf(zoom, _goal, 1. - exp(-delta * 9.))
    _frame()
    guards.refresh()
    frogs.refresh()
    for shadow in shadows:
        shadow.refresh()
    _sync_marker()
    markers.advance(delta if session.battle.phase.current_state_name != &"paused" else 0., screen)

func _impact(source: Vector2, dest: Vector2, _ranged: bool, hit: LegionSoldier.HitResult) -> void:
    markers.impact(dest.lerp(source, .26) / Battle.PX, hit.blocked)

func _sync_marker() -> void:
    if not session.started or not report.is_empty(): return
    var battle := session.battle
    var line := battle.roster.line
    var goal := Vector2.INF
    # GF 在下一次战斗步消费指令。暂停时只预览最后一次请求。
    if line.can_order():
        if _request_frame == battle.frame:
            goal = _requested
        elif line.order == Battle.Order.MOVE:
            goal = line.troop.destination
    var hover := Vector2.INF
    if _cursor.is_finite() and not _grab.is_finite() and Battle.ARENA.has_point(ground_point(_cursor)):
        hover = _cursor
    markers.sync(screen(line.troop.center / Battle.PX), screen(goal / Battle.PX) if goal.is_finite() else Vector2.INF,
        hover, meadow.global_basis.z.y)

func _exit_tree() -> void:
    if _original_msaa >= 0:
        get_viewport().msaa_3d = _original_msaa as Viewport.MSAA
    session.close()

func _physics_process(delta: float) -> void:
    if not session.started or _retreating or _exiting: return
    session.tick(delta)
    if report.is_empty() and session.battle.winner >= 0:
        _finish()
    _refresh()

func command(order: Battle.Order, point := Vector2.ZERO) -> void:
    if not report.is_empty() or not session.started: return
    if not session.battle.roster.line.can_order(): return
    if order == Battle.Order.MOVE and not Battle.ARENA.has_point(point): return
    # 暂停期间只保留最后一条预令。被覆盖的移动不能在恢复时中断交战。
    if session.battle.phase.current_state_name == &"paused":
        _plan = order
    else:
        session.battle.command(session.battle.roster.line.troop.id, order, point)
    _request_frame = session.battle.frame
    _requested = point * Battle.PX if order == Battle.Order.MOVE else Vector2.INF
    _refresh()

func toggle_pause() -> void:
    if not report.is_empty() or not session.started: return
    session.battle.toggle_pause()
    if _plan >= 0 and session.battle.phase.current_state_name == &"battle":
        var order := _plan as Battle.Order
        _plan = -1
        command(order, _requested / Battle.PX if order == Battle.Order.MOVE else Vector2.ZERO)
    _refresh()

func retreat() -> void:
    if not report.is_empty() or not session.started: return
    _retreating = true
    _finish()
    _refresh()

func _finish() -> void:
    report = session.result()
    markers.hide()
    orders.hide()
    back.show()

func return_to_map() -> void:
    if report.is_empty() or _exiting: return
    _exiting = true
    leaving.emit(report)

func _clear_cursor() -> void:
    _cursor = Vector2.INF
    _grab = Vector2.INF
    _sync_marker()

func _input(event: InputEvent) -> void:
    if event is InputEventMouseButton and not event.pressed and event.button_index == MOUSE_BUTTON_MIDDLE:
        _grab = Vector2.INF
    if event is InputEventMouseMotion:
        _cursor = Vector2.INF

func input(event: InputEvent) -> void:
    if not session.started or _exiting: return
    if event is InputEventKey and event.pressed and not event.echo:
        match event.keycode:
            KEY_HOME: _home()
            KEY_SPACE: toggle_pause()
            KEY_Z: command(Battle.Order.ADVANCE)
            KEY_X: command(Battle.Order.HOLD)
            KEY_ENTER, KEY_KP_ENTER: return_to_map()
            KEY_ESCAPE:
                if report.is_empty(): toggle_pause()
                else: return_to_map()
    if event is InputEventMouseButton and event.pressed:
        match event.button_index:
            MOUSE_BUTTON_LEFT: command(Battle.Order.MOVE, ground_point(event.position))
            MOUSE_BUTTON_MIDDLE: _grab = ground_point(event.position)
            MOUSE_BUTTON_WHEEL_UP: _goal = maxf(0., _goal - .064)
            MOUSE_BUTTON_WHEEL_DOWN: _goal = minf(1., _goal + .064)
    if event is InputEventMouseMotion:
        if _grab.is_finite() and event.button_mask & MOUSE_BUTTON_MASK_MIDDLE:
            # 拖动约束的是按下时抓住的世界点，不能每帧改用鼠标下另一处坡高。
            var ray := meadow.project_ray_normal(event.position)
            if ray.y > -.035: return
            var eye := meadow.global_position
            var hit := eye + ray * ((ground.surface_y(_grab.x, _grab.y) - eye.y) / ray.y)
            var change := _grab - Vector2(hit.x, hit.z)
            target += Vector3(change.x, 0., change.y)
            _frame()
        elif event.button_mask & MOUSE_BUTTON_MASK_RIGHT:
            yaw -= event.relative.x * .22
            _frame()
        else:
            _cursor = event.position

func _refresh() -> void:
    var battle := session.battle
    var live := [0, 0]
    var hp := PackedStringArray()
    var uses := session.skill_uses() if not report.is_empty() else {}
    var regulars := 0
    for actor in battle.actors:
        if actor.alive: live[actor.regiment.team] += 1
        if session.army or actor.regiment.team != 0: continue
        var key:=session.member_id(actor)
        var roster:=_contract.roster
        if key == roster.player.id or key == roster.companion.id:
            var member:=roster.player if key == roster.player.id else roster.companion
            var status := "%s %s" % [member.name,ValleyUI.health_text(actor.health) if actor.alive else "重伤"]
            if not report.is_empty():
                var xp := member.practice_gain(report.get("practice",{}).get(key,{}))
                if xp > 0:
                    status += "　经验 +%d"%xp
                    if member.level_after(xp)>member.level: status += "　升至 %d 级"%member.level_after(xp)
                for skill: String in uses.get(key,{}):
                    status += "　%s ×%d"%[member.DATA.skills[skill].name,uses[key][skill]]
            hp.append(status)
        elif actor.alive:
            regulars += 1
    if not session.army and _contract.roster.strength()>0:
        hp.append("士兵可战 %d/%d" % [regulars,_contract.roster.strength()])
    var kills: int = Contract.COUNT - live[1]
    allies.text = ("盾剑卫队  %d" if session.army else "盾剑小队  %d") % live[0]
    clock.text = "%02d:%02d" % [floori(battle.frame / 3600.), floori(battle.frame / 60.) % 60]
    opposition.text = "战斧队  %d" % live[1] if session.army else "已讨伐  %d / %d" % [kills, Contract.COUNT]
    if not report.is_empty():
        if session.army:
            caption.text = "撤出战场" if _retreating else ["盾剑卫队获胜", "战斧队获胜", "双方退却"][battle.winner]
            status_icon.texture = ui.get_theme_icon(&"medal", &"Battle")
            info.text = "百人会战　·　排练结束"
            return
        caption.text = "撤出战场" if _retreating else ["小队获胜", "小队败退", "双方退却"][battle.winner]
        var drops := _contract.drops_in(report.enemies)
        var next := "回公会交付领赏" if _contract.proof_count() + drops >= Contract.COUNT else "仍有巨蛙存活，可以再次讨伐"
        if live[0] == 0 and kills < Contract.COUNT: next = "全员负伤，请回公会前台疗伤"
        if drops > 0:
            status_icon.texture = ui.get_theme_icon(&"bag", &"Battle")
        var loot := "%s × %d　·　" % [Contract.PROOF_NAME, drops] if drops > 0 else ""
        info.text = loot + next
        follow_up.text = "\n".join(hp)
        follow_up.show()
        return
    var paused := battle.phase.current_state_name == &"paused"
    _sync_marker()
    var action := "继续 空格" if paused else "暂停 空格"
    if pause.text != action:
        pause.text = action
        pause.icon = ui.get_theme_icon(&"play" if paused else &"pause", &"Battle")
    var order := battle.roster.line.troop.order_text
    if paused:
        order = "暂停"
        if _plan >= 0: order += " · " + Battle.Wing.LABELS[_plan]
    var title := "草原会战" if session.army else "讨伐" + Contract.TITLE
    caption.text = "%s · %s" % [title, order]
    info.text = "左键移动　滚轮缩放　Home 复位" if session.army else "%s　·　左键移动" % "　".join(hp)

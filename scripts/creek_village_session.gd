extends LegionBattle
## 村庄与会战同时使用一次实例化的场地。

enum Phase { VISIT, DEFENSE, AFTERMATH }

const WALK_SPEED: float = 116.0
const INTERACTION_REACH: float = 62.0
const RATION_PRICE: int = 3
const VISIT_ACTIONS: Dictionary[StringName,String] = {
    &"Well": "E  打水",
    &"Guard": "E  向守卫报到",
    &"Merchant": "E  买口粮",
}

@export var visitor_stats: TroopStats

var village_phase: Phase = Phase.VISIT
var visitor: LegionSoldier
var water_taken: bool = false
var outcome: String = ""
var coins: int = 12
var rations: int = 0
var _residents: Array[VillageResident] = []
var _points: Array[Marker2D] = []
var _visit_path: PackedVector2Array
var _visit_center: Vector2
var _visit_zoom: Vector2
var _context: String = ""
var _context_time: float = 0.0

@onready var _visit_hud: CanvasLayer = $VisitHUD
@onready var _visit_status: Label = $VisitHUD/Location/Status
@onready var _visit_context: Label = $VisitHUD/Action/Context
@onready var _action: Panel = $VisitHUD/Action
@onready var _shop: Panel = $VisitHUD/Shop
@onready var _buy: Button = $VisitHUD/Shop/Buy
@onready var _close_shop: Button = $VisitHUD/Shop/Close

func _ready() -> void:
    super._ready()
    var points: Node = field.get_node("VillagePoints")
    var arrival: Marker2D = points.get_node("Arrival") as Marker2D
    for point_name: StringName in VISIT_ACTIONS:
        _points.append(points.get_node(NodePath(String(point_name))) as Marker2D)
    for child: Node in field.get_node("Residents").get_children():
        var resident: VillageResident = child as VillageResident
        resident.enter_village(field, _residents.size())
        _residents.append(resident)
    visitor = visitor_stats.visual_scene.instantiate() as LegionSoldier
    visitor.name = "Visitor"
    field.get_node("Residents").add_child(visitor)
    var party: LegionRegiment = LegionRegiment.new()
    party.stats = visitor_stats
    party.facing = Vector2.RIGHT
    visitor.initialize(party,arrival.position,0)
    _buy.pressed.connect(_buy_ration)
    _close_shop.pressed.connect(_hide_shop)
    _apply_phase()

func _physics_process(delta: float) -> void:
    if village_phase == Phase.DEFENSE:
        if not tactical_pause and not ended:
            _advance_residents(delta * speed)
        super._physics_process(delta)
        return
    _advance_residents(delta)
    _move_camera(delta)
    _advance_visitor(delta)
    _context_time = maxf(0.0, _context_time - delta)
    _refresh_visit_hud()

func _advance_residents(delta: float) -> void:
    for resident: VillageResident in _residents:
        resident.advance_resident(delta)

func _advance_visitor(delta: float) -> void:
    if visitor == null:
        return
    visitor.velocity = Vector2.ZERO
    if not _visit_path.is_empty():
        var previous: Vector2 = visitor.position
        var goal: Vector2 = _visit_path[0]
        var next: Vector2 = previous.move_toward(goal,WALK_SPEED*field.speed_at(previous)*delta)
        if field.terrain_open(next):
            visitor.position = next
            visitor.velocity = (next-previous)/maxf(delta,0.0001)
            if visitor.position.distance_to(goal) <= 0.1:
                _visit_path.remove_at(0)
        else:
            _visit_path.clear()
    visitor.moving = visitor.velocity.length_squared() > 1.0
    visitor.step_visual(delta)

func _unhandled_input(event: InputEvent) -> void:
    if village_phase == Phase.DEFENSE:
        super._unhandled_input(event)
        return
    if event is InputEventKey and event.pressed and not event.echo:
        if event.keycode == KEY_E:
            _interact()
        elif event.keycode == KEY_ESCAPE and _shop.visible:
            _hide_shop()
        elif event.keycode == KEY_HOME and visitor != null:
            _move_camera_to(visitor.position)
        return
    if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
        if event.pressed and visitor != null:
            _hide_shop()
            var point: Vector2 = get_canvas_transform().affine_inverse()*event.position
            var destination: Vector2 = field.closest_formation_slot(point)
            _visit_path = field.path_to(visitor.position,destination)
        return
    if event is InputEventMouseMotion or (event is InputEventMouseButton and event.button_index != MOUSE_BUTTON_RIGHT):
        super._unhandled_input(event)

func _interact() -> void:
    if _shop.visible:
        _buy_ration()
        return
    var point: Marker2D = _nearby_point()
    if point == null:
        return
    match point.name:
        &"Well":
            _show_context("水囊已有水。" if water_taken else "水囊已补满。")
            water_taken = true
        &"Merchant":
            _visit_path.clear()
            _shop.show()
        &"Guard":
            if village_phase == Phase.AFTERMATH:
                _show_context(outcome)
            else:
                _begin_defense()
    _refresh_visit_hud()

func _buy_ration() -> void:
    if not _shop.visible or coins < RATION_PRICE:
        return
    coins -= RATION_PRICE
    rations += 1
    _hide_shop()
    _show_context("口粮 +1")
    _refresh_visit_hud()

func _hide_shop() -> void:
    _shop.hide()

func _show_context(message: String) -> void:
    _context = message
    _context_time = 2.8

func _nearby_point() -> Marker2D:
    if visitor == null:
        return null
    var result: Marker2D = null
    var distance: float = INTERACTION_REACH
    for point: Marker2D in _points:
        var current: float = visitor.position.distance_to(point.position)
        if current < distance:
            result = point
            distance = current
    return result

func _begin_defense() -> void:
    _visit_path.clear()
    _hide_shop()
    _visit_center = camera.position
    _visit_zoom = camera.zoom
    village_phase = Phase.DEFENSE
    for resident: VillageResident in _residents:
        resident.react_to_alarm(true)
    _apply_phase()
    _announce("守村部署 · 敌军沿主桥和上游浅滩进逼",6.0)

func _start_or_restart() -> void:
    if village_phase != Phase.DEFENSE:
        return
    if ended:
        village_phase = Phase.AFTERMATH
        camera.zoom = _visit_zoom
        _move_camera_to(_visit_center)
        for resident: VillageResident in _residents:
            resident.react_to_alarm(false)
        _show_context(outcome)
        _apply_phase()
        return
    super._start_or_restart()

func _finish_battle(winner: int, message: String) -> void:
    super._finish_battle(winner,message)
    outcome = message

func _apply_phase() -> void:
    var defending: bool = village_phase == Phase.DEFENSE
    units.visible = defending
    overlay.visible = defending
    hud.visible = defending
    _visit_hud.visible = not defending
    visitor.visible = not defending
    left_down = false
    right_down = false
    panning = false
    _refresh_ui()
    _refresh_visit_hud()
    queue_redraw()

func _refresh_visit_hud() -> void:
    if village_phase == Phase.DEFENSE:
        return
    _visit_status.text = "金币 %d   口粮 %d" % [coins, rations] + ("   水囊已满" if water_taken else "")
    var point: Marker2D = _nearby_point()
    if _context_time > 0.0:
        _visit_context.text = _context
    elif point != null:
        _visit_context.text = "E  询问战况" if point.name == &"Guard" and village_phase == Phase.AFTERMATH else VISIT_ACTIONS[point.name]
    _action.visible = not _shop.visible and (_context_time > 0.0 or point != null)
    _buy.disabled = coins < RATION_PRICE

func _draw() -> void:
    if village_phase == Phase.DEFENSE:
        super._draw()

class_name VillageResident
extends LegionSoldier

@export var stats: TroopStats
@export var headwear: Texture2D
@export var clothes: Texture2D
@export var clothing_tint: Color = Color.WHITE
@export var work_route: PackedVector2Array
@export var alarm_destination: Vector2
@export var walk_speed: float = 58.0
@export var pause_seconds: float = 1.8
@export var starts_facing_left: bool = false

var _field: LegionBattlefield
var _route_index: int = 0
var _wait: float = 0.0
var _alarmed: bool = false
var _route_goal: Vector2
var _route_revision: int = 0

func enter_village(field: LegionBattlefield, index: int) -> void:
    _field = field
    _route_revision = field.obstruction_revision
    var role: LegionRegiment = LegionRegiment.new()
    role.stats = stats
    role.facing = Vector2.LEFT if starts_facing_left else Vector2.RIGHT
    initialize(role, position, index)
    _wait = pause_seconds * fposmod(float(index + 1) * 0.618034, 1.0)
    step_visual(0.0)

func react_to_alarm(active: bool) -> void:
    _alarmed = active
    _wait = 0.0
    _route_index = 0
    path.clear()
    if _alarmed:
        _move_to(alarm_destination)

func advance_resident(delta: float) -> void:
    velocity = Vector2.ZERO
    if _route_revision != _field.obstruction_revision and (_alarmed or not path.is_empty()):
        _move_to(_route_goal)
    if path.is_empty() and not _alarmed and not work_route.is_empty():
        _wait -= delta
        if _wait <= 0.0:
            _move_to(work_route[_route_index])
            _route_index = (_route_index + 1) % work_route.size()
            _wait = pause_seconds
    if not path.is_empty():
        var previous: Vector2 = position
        position = previous.move_toward(path[0], walk_speed * _field.speed_at(previous) * delta)
        velocity = (position - previous) / delta
        if absf(velocity.x) > 12.0:
            regiment.facing = Vector2(signf(velocity.x), 0.0)
        if position.is_equal_approx(path[0]):
            path.remove_at(0)
    moving = velocity.length_squared() > 1.0
    step_visual(delta)

func _move_to(point: Vector2) -> void:
    _route_goal = point
    _route_revision = _field.obstruction_revision
    path = _field.path_to(position,point)

func _apply_appearance() -> void:
    super._apply_appearance()
    if headwear == null:
        return
    var hat: Sprite2D = $Visual/Body/Head/Helmet
    hat.texture = headwear
    hat.position = Vector2(1.5, -22.0)
    hat.visible = true
    $Visual/HandRight.hide()
    $Visual/HandLeft.hide()
    if clothes != null:
        cape.texture = clothes
    cape.modulate = clothing_tint

func _draw() -> void:
    pass

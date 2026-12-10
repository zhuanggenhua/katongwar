class_name SiegeGate
extends SiegeStructure
## 城门独占门洞对应的动态阻挡格；两态贴图只投影开关状态。

const OCCUPANT_MARGIN: float = 10.0

@export var passable_size: Vector2 = Vector2(278.0, 68.0)
## 门洞的通行方向，必须为上下左右之一；门宽取其垂直方向。
@export var passage_direction: Vector2 = Vector2.DOWN
@export var open_texture: Texture2D
@export var closed_texture: Texture2D
@export var interaction_area: Rect2
@export var start_closed: bool = false

var is_open: bool = true
var _occupied_area: Rect2

func _init() -> void:
    kind = Kind.GATE
    max_hp = 900.0

func _ready() -> void:
    super._ready()
    assert(appearance != null and open_texture != null and closed_texture != null, "城门缺少开关状态贴图")
    assert(passable_size.x > 0.0 and passable_size.y > 0.0, "城门门洞必须具有正尺寸")
    assert(passage_direction in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT], "城门通行方向必须为单位轴向")
    is_open = not start_closed
    _refresh_appearance()

func passage_width() -> float:
    return passable_size.x if passage_direction.x == 0.0 else passable_size.y

func passage_depth() -> float:
    return passable_size.y if passage_direction.x == 0.0 else passable_size.x

func bind_field(field: LegionBattlefield) -> void:
    assert(field.grid.region.has_area(), "城门需在战场寻路初始化后绑定")
    assert(_field == null or _field == field, "城门已绑定其他战场")
    if _field == field:
        return
    _field = field
    var center: Vector2 = field.to_local(global_position)
    var opening: Rect2 = Rect2(center - passable_size * 0.5, passable_size)
    var size: float = LegionBattlefield.CELL
    # 沿门宽盖到两侧门柱，沿通行方向只收中心落在门洞内的格子。
    var axis: Vector2 = passage_direction.abs()
    var first: Vector2i = field.cell_at(opening.position + axis * size * 0.5)
    var end: Vector2i = Vector2i((opening.end / size).ceil())
    if axis.x > 0.0:
        end.x = maxi(first.x + 1, ceili(opening.end.x / size - 0.5))
    else:
        end.y = maxi(first.y + 1, ceili(opening.end.y / size - 0.5))
    var region: Rect2i = Rect2i(first, end - first).intersection(field.grid.region)
    assert(region.has_area(), "城门门洞位于战场外")
    _occupied_area = Rect2(Vector2(region.position) * size, Vector2(region.size) * size).grow(OCCUPANT_MARGIN)
    for x: int in range(region.position.x, region.end.x):
        for y: int in range(region.position.y, region.end.y):
            cells.append(Vector2i(x, y))
    if not is_open and not destroyed:
        _set_blocked(true)

func hit_test(point: Vector2) -> bool:
    if interaction_area.has_area():
        return interaction_area.has_point(to_local(point))
    return appearance.get_rect().has_point(appearance.to_local(point))

func toggle(field: LegionBattlefield, units: Array[LegionSoldier], visitor: LegionSoldier = null) -> bool:
    if field != _field or cells.is_empty():
        push_error("城门未绑定当前战场")
        return false
    if destroyed or (is_open and (_under_gate(visitor) or units.any(_under_gate))):
        return false
    is_open = not is_open
    _set_blocked(not is_open)
    _refresh_appearance()
    return true

func _exit_tree() -> void:
    super._exit_tree()

func receive_damage(amount: float) -> float:
    var dealt: float = super.receive_damage(amount)
    if destroyed:
        is_open = true
        _refresh_appearance()
    return dealt

func _under_gate(unit: LegionSoldier) -> bool:
    return (
        is_instance_valid(unit) and unit.alive and unit.is_visible_in_tree()
        and _occupied_area.has_point(_field.to_local(unit.global_position))
    )

func _set_blocked(blocked: bool) -> void:
    if blocked:
        _field.register_dynamic_obstacle(id, cells, true, true)
    else:
        _field.unregister_dynamic_obstacle(id)

func _refresh_appearance() -> void:
    appearance.texture = broken_texture if destroyed and broken_texture != null else (open_texture if is_open else closed_texture)

class_name SiegeStructure
extends Node2D
## 结构物拥有耐久状态，战场注册表负责合并所有障碍所有者。

enum Kind { GATE, WEAK_WALL, BARRICADE }
signal structure_destroyed(structure: SiegeStructure)

@export var id: StringName
@export var kind: Kind = Kind.WEAK_WALL
@export var team: int = 0
@export var max_hp: float = 650.0
@export var blocks_shots: bool = true
@export var obstacle_size: Vector2 = Vector2(64.0, 240.0)
@export var appearance: Sprite2D
@export var intact_texture: Texture2D
@export var broken_texture: Texture2D
@export var deck_node: Sprite2D

var hp: float
var destroyed: bool = false
var cells: Array[Vector2i] = []
var _field: LegionBattlefield

func _ready() -> void:
    assert(max_hp > 0.0, "结构物耐久必须为正")
    add_to_group(&"siege_structure")
    hp = max_hp
    if id.is_empty():
        id = StringName(str(get_path()))
    if appearance != null and intact_texture != null:
        appearance.texture = intact_texture

func bind_field(field: LegionBattlefield) -> void:
    assert(field.grid.region.has_area(), "结构物需在战场初始化后绑定")
    assert(_field == null or _field == field, "结构物已绑定其他战场")
    if _field == field:
        return
    _field = field
    var center: Vector2 = field.to_local(global_position)
    var rect: Rect2 = Rect2(center - obstacle_size * 0.5, obstacle_size)
    var first: Vector2i = field.cell_at(rect.position)
    var end: Vector2i = Vector2i((rect.end / LegionBattlefield.CELL).ceil())
    var region: Rect2i = Rect2i(first, end - first).intersection(field.grid.region)
    assert(region.has_area(), "结构物位于战场外")
    for x: int in range(region.position.x, region.end.x):
        for y: int in range(region.position.y, region.end.y):
            cells.append(Vector2i(x, y))
    if not destroyed:
        _field.register_dynamic_obstacle(id, cells, true, blocks_shots)

func receive_damage(amount: float) -> float:
    if destroyed or amount <= 0.0:
        return 0.0
    var dealt: float = minf(hp, amount)
    hp -= dealt
    if hp <= 0.0:
        destroyed = true
        if is_instance_valid(_field):
            _field.unregister_dynamic_obstacle(id)
        if appearance != null and broken_texture != null:
            appearance.texture = broken_texture
        if kind == Kind.WEAK_WALL and is_instance_valid(deck_node):
            deck_node.call("force_evacuate", _field)
        structure_destroyed.emit(self)
    return dealt

func hit_test(point: Vector2) -> bool:
    return Rect2(-obstacle_size * 0.5, obstacle_size).has_point(to_local(point))

func _exit_tree() -> void:
    if is_instance_valid(_field):
        _field.unregister_dynamic_obstacle(id)
    _field = null
    cells.clear()

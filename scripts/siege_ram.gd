class_name SiegeRam
extends Node2D
## 攻城锤由会战持有并推进，所有结构伤害交由战斗结算。

signal destroyed_signal

@export var team: int = 1
@export var max_hp: float = 700.0
@export var speed: float = 48.0
@export var impact_damage: float = 120.0
@export var impact_interval: float = 2.6
@export var impact_reach: float = 50.0
@export var image_size: Vector2 = Vector2(190.0, 127.0)
@export var texture: Texture2D = preload("res://assets/fortifications/siege_ram.png")

var hp: float = 700.0
var destroyed: bool = false
var selected: bool = false:
    set(value):
        selected = value
        queue_redraw()
var target: SiegeStructure
var _field: LegionBattlefield
var _combat: BattleCombat
var _structures: Array[SiegeStructure] = []
var _ordered_target: SiegeStructure
var _cooldown: float = 0.0
var _path: PackedVector2Array = PackedVector2Array()
var _path_target: SiegeStructure
var _path_revision: int = -1
var _repath_in: float = 0.0

func _ready() -> void:
    hp = max_hp
    var sprite: Sprite2D = Sprite2D.new()
    sprite.texture = texture
    sprite.scale = image_size / Vector2(texture.get_size())
    add_child(sprite)

func configure(field: LegionBattlefield, combat: BattleCombat, structures: Array[SiegeStructure]) -> void:
    assert(field != null and combat != null, "攻城锤需要已初始化的战场与战斗结算")
    _field = field
    _combat = combat
    _structures = structures

func order_attack(structure: SiegeStructure) -> bool:
    if destroyed or not _valid_enemy(structure):
        return false
    _ordered_target = structure
    target = null
    _path.clear()
    return true

func hit_test(world_point: Vector2) -> bool:
    return Rect2(-image_size * 0.5, image_size).has_point(to_local(world_point))

func receive_hit(amount: float, ranged: bool = false) -> float:
    if destroyed or amount <= 0.0:
        return 0.0
    var applied: float = minf(hp, amount * (0.5 if ranged else 1.0))
    hp -= applied
    if hp <= 0.0:
        destroyed = true
        selected = false
        destroyed_signal.emit()
        queue_free()
    return applied

func step(delta: float) -> void:
    if destroyed or _field == null or _combat == null:
        return
    _cooldown = maxf(0.0, _cooldown - delta)
    _repath_in -= delta
    var goal: SiegeStructure = _choose_goal()
    if goal == null:
        target = null
        return
    target = _blocking_barricade(goal)
    if target == null:
        target = goal
    var field_position: Vector2 = _field.to_local(global_position)
    var closest: Vector2 = _closest_target_point(target, field_position)
    if field_position.distance_to(closest) <= impact_reach:
        _path.clear()
        if _cooldown <= 0.0:
            var multiplier: float = 1.5 if target.kind == SiegeStructure.Kind.BARRICADE else 1.0
            _combat.damage_structure(target, impact_damage * multiplier, team)
            _cooldown = impact_interval
        return
    if _path_target != target or _path_revision != _field.obstruction_revision or _repath_in <= 0.0:
        var approach: Vector2 = _approach_point(target, field_position)
        _path = _field.path_to(field_position, approach)
        _path_target = target
        _path_revision = _field.obstruction_revision
        _repath_in = 0.6
    if _path.is_empty():
        return
    var remaining: float = speed * delta
    while remaining > 0.0 and not _path.is_empty():
        var next: Vector2 = _path[0]
        var distance: float = field_position.distance_to(next)
        var moved: Vector2 = field_position.move_toward(next, remaining)
        if not _field.walk_segment(field_position, moved, 0.0):
            _path.clear()
            break
        field_position = moved
        var reached: bool = distance <= remaining + 0.001
        remaining -= minf(remaining, distance)
        if reached:
            _path.remove_at(0)
        else:
            break
    global_position = _field.to_global(field_position)

func _valid_enemy(structure: SiegeStructure) -> bool:
    return is_instance_valid(structure) and not structure.destroyed and structure.team != team

func _choose_goal() -> SiegeStructure:
    if _valid_enemy(_ordered_target):
        return _ordered_target
    _ordered_target = null
    var gate: SiegeStructure
    var wall: SiegeStructure
    var barricade: SiegeStructure
    var wall_distance: float = INF
    var barricade_distance: float = INF
    for structure: SiegeStructure in _structures:
        if not _valid_enemy(structure):
            continue
        var distance: float = global_position.distance_squared_to(structure.global_position)
        match structure.kind:
            SiegeStructure.Kind.GATE:
                if gate == null or distance < global_position.distance_squared_to(gate.global_position):
                    gate = structure
            SiegeStructure.Kind.WEAK_WALL:
                if distance < wall_distance:
                    wall = structure
                    wall_distance = distance
            SiegeStructure.Kind.BARRICADE:
                if distance < barricade_distance:
                    barricade = structure
                    barricade_distance = distance
    if gate != null:
        return gate
    return wall if wall != null else barricade

func _blocking_barricade(goal: SiegeStructure) -> SiegeStructure:
    if goal.kind == SiegeStructure.Kind.BARRICADE:
        return goal
    var start: Vector2 = global_position
    var end: Vector2 = goal.global_position
    var best: SiegeStructure
    var best_distance: float = INF
    for structure: SiegeStructure in _structures:
        if not _valid_enemy(structure) or structure.kind != SiegeStructure.Kind.BARRICADE:
            continue
        var closest: Vector2 = Geometry2D.get_closest_point_to_segment(structure.global_position, start, end)
        var along: float = start.distance_to(closest)
        if structure.global_position.distance_to(closest) <= 100.0 and along < best_distance:
            best = structure
            best_distance = along
    return best

func _closest_target_point(structure: SiegeStructure, from: Vector2) -> Vector2:
    var nearest: Vector2 = _field.to_local(structure.global_position)
    var best_distance: float = INF
    for cell: Vector2i in structure.cells:
        var rect: Rect2 = Rect2(Vector2(cell) * LegionBattlefield.CELL, Vector2.ONE * LegionBattlefield.CELL)
        var point: Vector2 = from.clamp(rect.position, rect.end)
        var distance: float = from.distance_squared_to(point)
        if distance < best_distance:
            nearest = point
            best_distance = distance
    return nearest

func _approach_point(structure: SiegeStructure, from: Vector2) -> Vector2:
    var center: Vector2 = _field.to_local(structure.global_position)
    # 优先对准城门/薄弱墙/拒马的垂直中心线东侧正面撞击，避免从侧翼接近时偏斜停在门柱角落
    var east_x: float = center.x
    for cell: Vector2i in structure.cells:
        east_x = maxf(east_x, float(cell.x + 1) * LegionBattlefield.CELL)
    var probe: Vector2 = Vector2(east_x + impact_reach * 0.65, center.y)
    if from.x < center.x:
        var west_x: float = center.x
        for cell: Vector2i in structure.cells:
            west_x = minf(west_x, float(cell.x) * LegionBattlefield.CELL)
        probe = Vector2(west_x - impact_reach * 0.65, center.y)
    return _field.closest_open(probe)

func _draw() -> void:
    if selected:
        draw_arc(Vector2.ZERO, image_size.x * 0.48, 0.0, TAU, 48, Color("ffe080"), 3.0, true)

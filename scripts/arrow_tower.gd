extends Sprite2D

const DOOR_TRANSIT_TIME: float = 0.28
const DOOR_REACH: float = 12.0
const DOOR_CLEARANCE: float = 30.0

## Local coordinates are the ground projections of the elevated deck positions.
@export var deck_height: float = 110.0
@export var deck_slots: PackedVector2Array
@export var entrance_offset: Vector2
@export var staging_offset: Vector2
@export var interaction_area: Rect2

func fortification_name() -> String:
    return str(get_meta(&"fortification_name","箭塔"))

var group: LegionRegiment
var departing: bool = false
var destroyed: bool = false

var _crew: Array[LegionSoldier] = []
var _seated: Array[LegionSoldier] = []
var _next_at_door: LegionSoldier
var _inside: LegionSoldier
var _leaving_door: LegionSoldier
var _door_timer: float = 0.0

func capacity() -> int:
    return deck_slots.size()

func staging_point() -> Vector2:
    return position + staging_offset

func entrance_point() -> Vector2:
    return position + entrance_offset

func hit_test(point: Vector2) -> bool:
    return interaction_area.has_point(to_local(point))

func begin_occupation(regiment: LegionRegiment) -> void:
    if destroyed:
        return
    group = regiment
    departing = false

func force_evacuate(field: LegionBattlefield, fall_damage: float = 25.0) -> void:
    destroyed = true
    var occupants: Array[LegionSoldier] = _crew.duplicate()
    for soldier: LegionSoldier in _seated:
        if not occupants.has(soldier):
            occupants.append(soldier)
    if is_instance_valid(_inside) and not occupants.has(_inside):
        occupants.append(_inside)
    for soldier: LegionSoldier in occupants:
        if not is_instance_valid(soldier):
            continue
        if soldier.alive and soldier.tower_height > 0.0:
            var landing: Vector2 = field.closest_open(field.to_local(soldier.global_position) + Vector2(-80.0, 0.0))
            soldier.global_position = field.to_global(landing)
            soldier.simulation_position = soldier.position
            # 从背侧受击以绕开盾牌；抵消普通战斗的背击加成，使跌落伤保持固定值。
            soldier.receive_hit(fall_damage / 1.25, soldier.position - soldier.regiment.facing * 20.0)
        soldier.set_tower_height(0.0)
        soldier.visible = true
        soldier.velocity = Vector2.ZERO
    _inside = null
    _door_timer = 0.0
    _crew.clear()
    _seated.clear()
    _next_at_door = null
    _leaving_door = null
    group = null
    departing = false

func leave() -> void:
    departing = true
    for soldier: LegionSoldier in _crew:
        soldier.cancel_attack()

func approach(soldier: LegionSoldier, normal_slot: Vector2) -> Vector2:
    if soldier == _leaving_door:
        return entrance_point().move_toward(staging_point(), DOOR_CLEARANCE + 14.0)
    if departing or not _crew.has(soldier):
        return normal_slot
    if soldier == _next_at_door:
        return entrance_point()
    var waiting_index: int = 0
    for other: LegionSoldier in _crew:
        if other == soldier:break
        if other.alive and other.tower_height == 0.0 and other != _next_at_door:
            waiting_index += 1
    var rear: Vector2 = entrance_offset.direction_to(staging_offset)
    var side: Vector2 = Vector2(rear.y,-rear.x)
    return entrance_point() + side * float(waiting_index % 3 - 1) * 34.0 + rear * (34.0 + floorf(float(waiting_index) / 3.0) * 34.0)

func boarding(soldier: LegionSoldier) -> bool:
    return not departing and _crew.has(soldier) and not _seated.has(soldier)

func on_deck(soldier: LegionSoldier) -> bool:
    return not departing and _seated.has(soldier)

func occupied_slots() -> int:
    var count: int = 0
    for soldier: LegionSoldier in _seated:
        if soldier.alive:count += 1
    return count

func has_members_above_ground() -> bool:
    return _crew.any(func(soldier: LegionSoldier) -> bool: return soldier.alive and soldier.tower_height > 0.0)

func step(dt: float) -> void:
    if group == null:
        return
    if not departing and (group.routing or group.withdrawn or group.living_count() == 0):
        leave()
    if departing and not has_members_above_ground():
        _release_tower()
        return

    if _inside != null:
        _door_timer = maxf(0.0, _door_timer - dt)
        if _door_timer == 0.0:_finish_transit()
    if departing:
        if _inside == null:_try_departure()
    elif group.center.distance_to(staging_point()) < 18.0:
        if _crew.is_empty():_assign_deck()
        _try_boarding()

    if not departing:
        var stationed: int = occupied_slots()
        group.order_text = "驻守%s" % fortification_name() if stationed == group.living_count() else "登%s" % fortification_name()

func _assign_deck() -> void:
    for soldier: LegionSoldier in group.soldiers:
        if soldier.alive and _crew.size() < capacity():
            soldier.cancel_attack()
            _crew.append(soldier)

func _try_boarding() -> void:
    if not is_instance_valid(_next_at_door) or not _next_at_door.alive:
        _next_at_door = null
        var nearest: float = INF
        for soldier: LegionSoldier in _crew:
            if not soldier.alive or soldier.tower_height > 0.0:
                continue
            var distance: float = soldier.position.distance_squared_to(entrance_point())
            if distance < nearest:
                nearest = distance
                _next_at_door = soldier
    if _inside != null or _next_at_door == null or _next_at_door.position.distance_to(entrance_point()) >= DOOR_REACH:
        return
    _start_transit(_next_at_door)
    _inside.position = position + deck_slots[_crew.find(_inside)]
    _inside.set_tower_height(deck_height)
    _next_at_door = null

func _try_departure() -> void:
    if _leaving_door != null and _leaving_door.alive and _leaving_door.position.distance_to(entrance_point()) < DOOR_CLEARANCE:
        return
    _leaving_door = null
    for index: int in range(_seated.size() - 1, -1, -1):
        var soldier: LegionSoldier = _seated[index]
        if soldier.alive:
            _seated.remove_at(index)
            _start_transit(soldier)
            return

func _start_transit(soldier: LegionSoldier) -> void:
    _inside = soldier
    _door_timer = DOOR_TRANSIT_TIME
    soldier.visible = false
    soldier.velocity = Vector2.ZERO

func _finish_transit() -> void:
    var soldier: LegionSoldier = _inside
    _inside = null
    if departing:
        soldier.position = entrance_point()
        soldier.set_tower_height(0.0)
        _leaving_door = soldier
    elif soldier.alive:
        _seated.append(soldier)
    soldier.visible = not group.withdrawn

func _release_tower() -> void:
    if _inside != null:_finish_transit()
    _crew.clear()
    _seated.clear()
    _next_at_door = null
    _leaving_door = null
    group = null
    departing = false

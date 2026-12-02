extends Sprite2D

const DECK_HEIGHT: float = 160.0
const CLIMB_SPEED: float = 128.0
const CAPACITY: int = 2
const STAGING_OFFSET: Vector2 = Vector2(0,132)
const FOOT_OFFSETS: Array[Vector2] = [Vector2(-22,43),Vector2(17,43)]

var group: LegionRegiment
var members: Array[LegionSoldier] = []
var departing: bool = false

@onready var pennant: Polygon2D = $RedGarrisonPennant

func staging_point() -> Vector2:
    return position+STAGING_OFFSET

func footprint() -> Rect2:
    var size: Vector2 = get_meta(&"footprint")
    return Rect2(position-size*0.5,size)

func begin_occupation(regiment: LegionRegiment) -> void:
    group = regiment
    departing = false

func leave() -> void:
    departing = true
    for soldier: LegionSoldier in members:
        soldier.cancel_attack()

func approach(soldier: LegionSoldier, normal_slot: Vector2) -> Vector2:
    var index: int = members.find(soldier)
    return position+FOOT_OFFSETS[index] if index >= 0 and not departing else normal_slot

func climbing(soldier: LegionSoldier) -> bool:
    return soldier.tower_height > 0.0 and (departing or soldier.tower_height < DECK_HEIGHT)

func on_deck(soldier: LegionSoldier) -> bool:
    return not departing and soldier.tower_height >= DECK_HEIGHT

func occupied_slots() -> int:
    var count: int = 0
    for soldier: LegionSoldier in members:
        if soldier.alive and soldier.tower_height >= DECK_HEIGHT:
            count += 1
    return count

func step(dt: float) -> void:
    if group == null:
        return
    if (group.routing or group.withdrawn or group.living_count() == 0) and not departing:
        leave()
    if not departing and members.is_empty() and group.center.distance_to(staging_point()) < 30.0:
        var nearby: Array[LegionSoldier] = []
        for soldier: LegionSoldier in group.soldiers:
            if soldier.alive:
                nearby.append(soldier)
        for slot: int in mini(CAPACITY,nearby.size()):
            var foot: Vector2 = position+FOOT_OFFSETS[slot]
            nearby.sort_custom(func(a: LegionSoldier,b: LegionSoldier) -> bool: return a.position.distance_squared_to(foot)<b.position.distance_squared_to(foot))
            var recruit: LegionSoldier = nearby.pop_front()
            recruit.cancel_attack()
            members.append(recruit)
    var above_ground: bool = false
    for index: int in members.size():
        var soldier: LegionSoldier = members[index]
        if not soldier.alive:
            continue
        var foot: Vector2 = position+FOOT_OFFSETS[index]
        if departing or soldier.tower_height>0.0 or soldier.position.distance_to(foot)<8.0:
            if not departing and soldier.tower_height==0.0:
                soldier.position = foot
                soldier.velocity = Vector2.ZERO
            var height: float = move_toward(soldier.tower_height,0.0 if departing else DECK_HEIGHT,dt*CLIMB_SPEED)
            soldier.set_tower_height(height)
        above_ground = above_ground or soldier.tower_height>0.0
    var empty_crew: bool = not members.is_empty() and members.all(func(soldier: LegionSoldier) -> bool: return not soldier.alive)
    if (departing and not above_ground) or group.living_count() == 0 or empty_crew:
        members.clear()
        group = null
        departing = false
        pennant.color = Color("766651")
    elif occupied_slots()>0:
        pennant.color = Color("397a92") if group.team==0 else Color("a64535")

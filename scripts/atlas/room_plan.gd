extends RefCounted
## Local XZ floor plans. Door and service stops use the same space as the furniture.
const Workshops := preload("res://scripts/atlas/workshops.gd")
const DOOR := Vector2(0,6)
const COUNTER := Vector2(0,-2)
const LOBBY := Rect2(-10,-7,20,14)
const Guild := preload("res://scripts/atlas/guild_plan.gd")
const DAIS := Rect2(-2.25,-5.64,4.5,1.32)
const SERVICE := {"guild":"公会接待","herbs":"调配草药","forge":"打磨佩剑","market":"购买补给"}

static func bounds(id: String) -> Rect2:
    return Guild.INSIDE if id=="guild" else LOBBY

static func blocks(id: String) -> Array:
    if id=="guild": return Guild.solid_footprints()
    var result: Array=Workshops.BLOCKS[id] + [DAIS]
    for p: Vector2 in guests(id): result.append(Rect2(p-Vector2(.34,.34),Vector2(.68,.68)))
    return result

static func guests(id: String) -> Array:
    return Guild.guests() if id=="guild" else Workshops.GUESTS[id]

static func hit_bounds(id: String, key: String) -> AABB:
    if id=="guild": return Guild.volume(key)
    if key=="exit": return AABB(Vector3(-1.35,0,5.85),Vector3(2.7,1.6,1.65))
    var rect:=Workshops.COUNTER
    return AABB(Vector3(rect.position.x,0,rect.position.y),Vector3(rect.size.x,2.2,rect.size.y))

static func pins(id: String) -> Dictionary:
    if id=="guild": return Guild.STOPS
    return { "exit":["返回街道",DOOR], "serve":[SERVICE[id],COUNTER] }

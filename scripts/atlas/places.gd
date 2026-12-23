extends RefCounted
## 地点的地标、交互落脚点和名称由两种视图共用。
const Guild := preload("res://scripts/atlas/guild_plan.gd")
const CITY := Vector3(-8,0,-5)
const VILLAGE := Vector3(17,0,-10)
const MILL := Vector3(-22,0,10)
const MINE := Vector3(22,0,14)
const START := Vector2(0,9)
const ENTRY := Vector2(2.5,10.5)
const FOUNTAIN := Vector2(0,8)
# 河谷试验的往返路线，单程时间以行军秒计。人数只用于地图。
const PATROLS := [
    {"id":"north","title":"北桥巡卫","kind":"spear","count":12,"color":Color("178ba0"),"a":Vector2(.5,-14),"b":Vector2(4,-18),"seconds":5.},
    {"id":"birch","title":"白桦猎手","kind":"archer","count":6,"color":Color("287342"),"a":Vector2(17,3),"b":Vector2(17,-5),"seconds":6.},
    {"id":"outlaws","title":"荒野劫匪","kind":"raider","count":9,"color":Color("c8412f"),"a":Vector2(-14,17),"b":Vector2(-14,8),"seconds":8.},
    {"id":"watch","title":"晴钟卫队","kind":"spear","count":16,"color":Color("178ba0"),"a":Vector2(-18,3),"b":Vector2(-12,3),"seconds":5.}
]
const REGION := {
    "city": ["晴钟城",CITY,Vector2(-8,3.5),7.3],
    "mill": ["麦风磨坊",MILL,Vector2(-22,13),2.6],
    "village": ["白桦村",VILLAGE,Vector2(17,-6.5),3.2],
    "mine": ["旧银矿",MINE,Vector2(22,16.5),2.2]
}
const TOWN := {
    "guild": ["冒险者公会",Vector3(Guild.AXIS,0,Guild.MID),Guild.EXTERIOR,6.0],
    "forge": ["火砧锻坊",Vector3(13.5,0,-3.5),Vector2(13.5,1),4.5],
    "market": ["东岸商会",Vector3(32,0,-2.5),Vector2(32,2),4.5],
    "herbs": ["青葵药房",Vector3(-26,0,13.5),Vector2(-26,18),4.5],
    "gate": ["南门出城",Vector3(0,0,38),Vector2(0,36),3.0]
}
const PIN_HEIGHT := {"city":8.35,"mill":5.1,"village":4.3,"mine":3.6,
    "guild":12.3,"forge":6.6,"herbs":8.2,"market":7.1,"gate":4.0}
const CANAL := 22.0
const CROSSINGS := [-14,6,26]
const CITY_GRID := Rect2i(-76,-56,161,133)
const HOMES := [
    Vector2(-30.85,-15.95),Vector2(-24.4,-17),Vector2(-20.95,-9.9),Vector2(-11.4,-24.3),
    Vector2(13.3,-18),Vector2(29.3,-17.6),Vector2(36.55,-9),Vector2(29.9,-10),
    Vector2(-33,-4),Vector2(-26,-4),Vector2(-34,13),
    Vector2(-13,14.95),Vector2(-10,22.8),Vector2(11.5,15),Vector2(11,22),
    Vector2(-33,24),Vector2(-25,28),Vector2(-18,29),Vector2(-10,32),
    Vector2(11,33),Vector2(32,15),Vector2(38.5,14.5),Vector2(31.9,22.4)]
const LINDENS := [Vector3(-19,0,-4.1),Vector3(11.7,0,-10.2),Vector3(14.1,0,10.8),Vector3(-16.5,0,6),
    Vector3(-24,0,5.4),Vector3(-32,0,6.8),Vector3(-36,0,19),Vector3(-23,0,22),
    Vector3(-7,0,-25.6),Vector3(7,0,-24.8),Vector3(-27,0,-10),Vector3(17.3,0,-22.45),Vector3(36.65,0,20.5),
    Vector3(-5.5,0,26),Vector3(5.5,0,26),Vector3(-21,0,-24),Vector3(27.4,0,22.8)]
const PLANTERS := [Vector3(4.2,0,1.2),Vector3(-9,0,11.7),Vector3(27,0,10)]
const LAMPS := [Vector2(-19,1.1),Vector2(-19.2,13.3),Vector2(16.6,.34),Vector2(16.4,8.75)]
const STALLS := [Vector2(-6.5,17),Vector2(6.5,17),Vector2(31,9),Vector2(36,9),Vector2(-17,24.2)]
const CHAPEL := Rect2(-5,-33.05,10,9.5)
const BOARD := Rect2(Guild.AXIS-6.8,1,2.5,1)
const HOUSE_HALF := Vector2(3.17,2.65)
const TOWN_BLOCKS := [CHAPEL,Rect2(-2,-23.55,4,1.81),BOARD,Rect2(-3.8,37.5,7.6,2),Rect2(-6,35,3,4),Rect2(3,35,3,4)]
const NEIGHBORHOODS := {"belfry":["北钟楼",Vector3(0,0,-28.3),Vector2(0,-21),10.5],
    "quay":["东河桥",Vector3(22,0,6),Vector2(22,6),1.3],
    "orchard":["西庭花园",Vector3(-27,0,5),Vector2(-27,5),3.5]}

static func footprint(id: String) -> Rect2:
    if id=="guild": return Guild.SHELL
    if id=="gate": return Rect2(-5,36,10,3)
    var c: Vector3=TOWN[id][1]
    var half: float=TOWN[id][3]
    return Rect2(c.x-half,c.z-3.5,half*2,7)

static func obstacles() -> Array[Rect2]:
    var blocks: Array[Rect2]=[]
    blocks.assign(TOWN_BLOCKS)
    blocks.append_array(Guild.outside_blocks())
    for id: String in TOWN:
        if id not in ["gate","guild"]: blocks.append(footprint(id))
    for tree: Vector3 in LINDENS: blocks.append(Rect2(tree.x-1.2,tree.z-1.2,2.4,2.4))
    for lamp: Vector2 in LAMPS: blocks.append(Rect2(lamp-Vector2(.26,.26),Vector2(.52,.52)))
    for pot: Vector3 in PLANTERS: blocks.append(Rect2(pot.x-1.05,pot.z-.39,2.1,.78))
    for p: Vector2 in HOMES: blocks.append(Rect2(p-HOUSE_HALF,HOUSE_HALF*2))
    for p: Vector2 in STALLS: blocks.append(Rect2(p-Vector2(1.53,.3),Vector2(3.06,1.9)))
    return blocks

static func ground(p: Vector2) -> bool:
    if absf(p.x-CANAL)<3.52:
        for z: float in CROSSINGS:
            if absf(p.y-z)<=1.5: return true
        return false
    return Vector2((p.x-2)/41.0,(p.y-5)/34.0).length()<=1.0

static func clear(p: Vector2, inside: bool) -> bool:
    if inside:
        if not ground(p) or p.distance_to(FOUNTAIN)<2.5: return false
        for r: Rect2 in obstacles():
            if r.grow(.49).has_point(p): return false
    else:
        for place: Array in REGION.values():
            if p.distance_to(Vector2(place[1].x,place[1].z))<place[3]: return false
    return true

static func district(p: Vector2) -> String:
    if p.x>18: return "东岸商埠"
    if p.y<-10: return "北钟楼街"
    if p.x<-18: return "西庭花园"
    if p.y>14: return "南门商街"
    return "公会广场"

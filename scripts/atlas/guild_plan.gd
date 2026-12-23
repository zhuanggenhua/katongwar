extends RefCounted
## P–05/P–06。图纸左上为北西角，地坪为室内零高。室内外、选取和寻路共享构件坐标。
const FRONT := -1.6
const BACK := -20.1
const WEST := -16.
const EAST := 8.
const AXIS := (WEST+EAST)*.5
const WIDTH := EAST-WEST
const DEPTH := FRONT-BACK
const MID := (BACK+FRONT)*.5
const FLOOR := .50
const SHELL := Rect2(WEST,BACK,WIDTH,DEPTH)
const INSIDE := Rect2(WEST+.32,BACK+.32,WIDTH-.64,DEPTH-.64)
const EAVES := 7.70
const RIDGE := 11.10
const RAIL_LEVEL := 4.08
const SILL := .83
const SPRING := 3.03
const HIGH_SILL := 5.02
const HIGH_SPRING := 6.02
const WINDOW_RADIUS := .92
const FRONT_WINDOWS := [AXIS-9.85,AXIS-5.65,AXIS+5.65,AXIS+9.85]
const SIDE_WINDOWS := [BACK+17.2,BACK+14.98,BACK+12.75]
const REAR_LOW := [Vector2(WEST+3.5,1.16),Vector2(WEST+9.12,1.69),Vector2(WEST+13.72,1.77)]
const REAR_HIGH := [Vector2(WEST+1.70,1.58),Vector2(WEST+4.04,1.38),Vector2(WEST+6.85,1.6),
    Vector2(WEST+9.44,1.6),Vector2(WEST+11.5,1.6),Vector2(WEST+15.04,1.26),Vector2(WEST+18.96,1.54),Vector2(WEST+22.97,1.12)]
const WEST_LOW := [Vector2(BACK+3.52,1.45),Vector2(BACK+17.2,1.72)]
const WEST_HIGH := [Vector2(BACK+3.52,1.45),Vector2(BACK+6.15,1.35)]
const EAST_LOW := [Vector2(BACK+3.43,1.88),Vector2(BACK+12.75,1.77),Vector2(BACK+14.98,1.77),Vector2(BACK+17.2,1.77)]
const EAST_HIGH := [Vector2(BACK+6.15,1.35)]
const EDGE := BACK+7.40
const SIDE_POSTS := [BACK,BACK+4.84,EDGE,BACK+11.55,BACK+13.86,BACK+16.09,FRONT]
const BAYS := [WEST,AXIS-7.75,AXIS-3.6,AXIS+3.6,AXIS+7.75,EAST]
const TRUSSES := [WEST,AXIS-8.,AXIS-4.,AXIS+4.,AXIS+8.,EAST]
const STAIR := Rect2(WEST+.40,EDGE,1.98,7.96)
const TRANSFER := Vector2(STAIR.position.x+STAIR.size.x*.5,STAIR.end.y-1.1)
const ARCADE := Rect2(WEST,BACK,WIDTH,7.40)
const SEAM := ARCADE.end.x
const PARTITION := WEST+5.35
const OFFICE_FRONT := BACK+5.01
const OFFICE_DOOR := WEST+3.97
const OFFICE_WIDTH := 1.4
const OFFICE_HEIGHT := 3.28
const LINTEL := 2.40
const UPPER_ROOMS := [Rect2(WEST+.32,BACK+.32,4.93,4.59),Rect2(WEST+5.45,BACK+.32,7.9,4.59),
    Rect2(WEST+13.55,BACK+.32,3.8,4.59),Rect2(WEST+17.55,BACK+.32,6.13,4.59)]
const UPPER_DOORS := [OFFICE_DOOR,WEST+6.45,WEST+14.73,WEST+18.85]
const INNER_WINDOWS := [WEST+4.21,WEST+6.62,WEST+9.62,WEST+12.62,WEST+15.62,WEST+18.62,WEST+21.62]
const OFFICE := Rect2(WEST+.99,BACK+1.70,2.11,.88)
const COUNCIL := Rect2(WEST+7.79,BACK+2.1,3.39,1.)
const ARCHIVE := Rect2(WEST+22.86,BACK+1.18,.61,3.26)
const UPPER_FURNITURE := {
    "chief_desk":OFFICE, "chair":Rect2(WEST+1.87,BACK+.84,.58,.54),
    "books":Rect2(WEST+4.56,BACK+.56,.56,1.95),"map_table":COUNCIL,"map_rack":Rect2(WEST+12.74,BACK+1.23,.50,2.71),
    "cashbox":Rect2(WEST+13.73,BACK+.63,.88,.85),"accounts":Rect2(WEST+15.86,BACK+1.67,1.24,.82),
    "safe":Rect2(WEST+16.53,BACK+3.11,.62,1.37),"writing":Rect2(WEST+18.07,BACK+.54,2.56,.73),
    "ledger":Rect2(WEST+20.65,BACK+3.9,1.71,.69),"files":ARCHIVE}
const MEETING_CHAIRS := [Rect2(WEST+8.07,BACK+1.49,.58,.54),Rect2(WEST+9.19,BACK+1.49,.58,.54),Rect2(WEST+10.31,BACK+1.49,.58,.54),
    Rect2(WEST+8.07,BACK+3.17,.58,.54),Rect2(WEST+9.19,BACK+3.17,.58,.54),Rect2(WEST+10.31,BACK+3.17,.58,.54)]
const KITCHEN := Rect2(WEST+16.12,BACK+.32,7.56,7.22)
const BAR := Rect2(WEST+17.12,BACK+6.22,4.65,1.32)
const BARMAN := Vector2(WEST+19.38,BACK+5.20)
const SERVICE_RISE := .48
const DELIVERY_X := WEST+19.05
const DELIVERY_WIDTH := 1.74
const DELIVERY_HEIGHT := 2.58
const DELIVERY_STEPS := Rect2(DELIVERY_X-1.12,BACK-1.46,2.24,1.46)
const UNLOAD := Vector2(3.,-22.5)
const BEND := Vector2(9.,UNLOAD.y)
const LARDER := Rect2(WEST+16.52,BACK+.69,1.98,2.03)
const PREP := Rect2(WEST+22.59,BACK+2.36,.89,2.30)
const SERVICE_SCREEN := Rect2(WEST+15.88,BACK+.32,.24,7.18)
const DISPATCH := Rect2(WEST+16.31,BACK+5.21,.81,2.33)
const DELIVERY_LANE := Rect2(DELIVERY_X-.5,BACK+.32,1.,2.43)
const HEARTH := Rect2(WEST+20.88,BACK+.32,1.92,1.22)
const FLUE := Rect2(WEST+21.17,BACK,.88,.94)
const SERVICE_WALL := BACK
const STEPS := Rect2(AXIS-2.05,FRONT,4.1,-FRONT)
const PORTAL := Vector2(AXIS,FRONT)
const DOOR_WIDTH := 2.2
const DOOR_ARC := .86
const DOOR_SPRING := 2.86-DOOR_WIDTH*.5*DOOR_ARC
const STAIR_TREADS := 23
const NOSING := .026
const COLLAR := 4.08
const TIE := 7.49
const CHANDELIER := 4.35
const SPLICE := 3.48
const PIER_RADIUS := .46
const ENTRY := Vector2(AXIS,BACK+13.2)
const EXTERIOR := Vector2(AXIS,1)
const RISERS := 3
const TREAD := .29
const DESK := Rect2(WEST+8.12,BACK+4.,6.12,1.12)
const BAY := 1.53
const WORK := Rect2(DESK.end.x-2*BAY,DESK.position.y,2*BAY,DESK.size.y)
const PLATFORM := Rect2(DESK.position.x,BACK+.32,DESK.size.x,3.68)
const BACKING := Rect2(WEST+9.10,BACK+.6,5.8,.9)
const BOARD := Rect2(WEST+8.12,BACK+5.36,.10,2.)
const WAITING := Rect2(WEST+3.54,BACK+7.78,3.13,.51)
const DINING := Rect2(WEST+17.34,BACK+10.695,4.26,2.29)
const COMMON := Rect2(WEST+17.34,BACK+14.585,4.26,2.29)
const WAITER := Vector2(WEST+22.69,BACK+5.55)
const MEAL_STOP := Vector2(4.7,-10.2)
const DINE_STOP := Vector2(4.8,-6.3)
const SERVE_MEAL := Vector2(WAITER.x,(DINING.position+DINING.size*.5).y+.77)
const SERVE_COMMON := Vector2(WAITER.x,(COMMON.position+COMMON.size*.5).y-.78)
const DAIS_HEIGHT := .48
const DESK_PASS := Rect2(DESK.end.x,BACK+.32,SERVICE_SCREEN.position.x-DESK.end.x,4.80)
const REGISTRY_LIGHTS := [WEST+6.85,WEST+9.44,WEST+11.50]
const BENCH_HEIGHT := .57
const CLERK := Vector2(DESK.position.x+1.5*BAY,DESK.position.y-.57)
const SCRIBE := Vector2(DESK.position.x+2.5*BAY,DESK.position.y-.57)
const PIER := Vector2.ONE*PIER_RADIUS
const HALL_LAMP := Vector3(AXIS,5.84,BACK+10.4)
const POST := Rect2(Vector2(TRUSSES[2],BACK+11.55)-PIER,PIER*2.)
const PILLARS := [POST,Rect2(Vector2(TRUSSES[3],BACK+11.55)-PIER,PIER*2.),
    Rect2(Vector2(TRUSSES[2],BACK+15.9)-PIER,PIER*2.),Rect2(Vector2(TRUSSES[3],BACK+15.9)-PIER,PIER*2.)]
const PATRONS := [
    [(COMMON.position+COMMON.size*.5)+Vector2(-1.17,.94),"scout",1],[(DINING.position+DINING.size*.5)+Vector2(-1.07,-.94),"hunter",1],
    [(DINING.position+DINING.size*.5)+Vector2(.46,.94),"mage",-1],[(COMMON.position+COMMON.size*.5)+Vector2(.34,-.94),"traveler",-1],
    [SCRIBE,"scribe",-1],[(WAITING.position+WAITING.size*.5)+Vector2(-.65,0),"reader",1]]
const UPPER_CAST := [[(MEETING_CHAIRS[1].position+MEETING_CHAIRS[1].size*.5),"council",1,"council"], [(UPPER_FURNITURE.chair.position+UPPER_FURNITURE.chair.size*.5),"master",-1,"master"]]
const STOPS := {
    "council":["议事桌",Vector2(-9.,-17.5)],"master":["会长室",Vector2(-13.8,-16.6)],
    "bar":["吧台买酒",Vector2(4.1,-11.6)],"exit":["返回街道",ENTRY],
    "serve":["登记与回收",Vector2(-4.,-13.7)],"notices":["任务板",Vector2(-6.9,-13.7)],
    "meal":["用餐",MEAL_STOP],"dine":["餐桌",DINE_STOP]}
const UPPER := {"council":COUNCIL,"master":OFFICE}
const FIXTURES := {"exit":Rect2(AXIS-DOOR_WIDTH*.5,FRONT-.62,DOOR_WIDTH,1.7),
    "bar":BAR,"serve":DESK,"notices":BOARD,"meal":DINING,"dine":COMMON}
const HEIGHTS := {"bar":1.79,"exit":.64,"serve":1.46,"notices":2.10,"meal":1.73,"dine":1.69,"council":1.45,"master":1.6}
const AISLE := Rect2(AXIS-1.25,DESK.end.y,2.5,FRONT-.33-DESK.end.y)
const NEWEL_MARGIN := .25
const LANDING := Rect2(STAIR.position.x,STAIR.end.y+NEWEL_MARGIN,STAIR.size.x,2.15)
const CROSS_AISLE := Rect2(LANDING.position.x,BACK+16.45,AISLE.position.x-LANDING.position.x,1.31)
static func wall_lights() -> PackedVector3Array:
    var points:=PackedVector3Array()
    for pier: Rect2 in PILLARS:
        var p:=pier.get_center()
        points.append(Vector3(p.x-.824,2.59,p.y))
    for x: float in [BAR.position.x-.33,BAR.end.x+.03]:
        points.append(Vector3(x,3.01,BAR.end.y+.28))
    points.append(Vector3((WAITING.position+WAITING.size*.5).x+.62,2.48,EDGE+1.34))
    points.append(Vector3(DESK.get_center().x,2.90,DESK.position.y-.43))
    return points

static func pendant(table: Rect2) -> Vector3:
    var p:=table.get_center()
    return Vector3(p.x,CHANDELIER,p.y)

static func tie_level(x: float) -> float:
    return TIE+(.48 if x==TRUSSES[1] or x==TRUSSES[2] else 0.)


# 两跑各十二个高差，中间的第十二级延伸为休息平台，末级接上层楼板。
static func step_slab(index: int) -> AABB:
    var run:=1.80 if index==11 else .28
    var z:=STAIR.end.y-(index+1)*.28 if index<11 else EDGE+(22-index)*.28 if index>11 else BACK+10.48
    return AABB(Vector3(STAIR.position.x,0,z),Vector3(STAIR.size.x,(index+1)*.17,run))

static func guests() -> Array:
    return PATRONS.map(func(p: Array) -> Vector2: return p[0])

static func service_lane() -> Rect2:
    return Rect2(WAITER-Vector2(.4,.4),SERVE_COMMON-WAITER+Vector2(.8,.8))


static func office_walls() -> Array[Rect2]:
    var walls: Array[Rect2]=[]
    for i in 3:
        var a: Rect2=UPPER_ROOMS[i]
        walls.append(Rect2(a.end.x,a.position.y,.2,a.size.y))
    var x:=INSIDE.position.x
    for door: float in UPPER_DOORS:
        walls.append(Rect2(x,OFFICE_FRONT-.10,door-.7-x,.20))
        x=door+.7
    walls.append(Rect2(x,OFFICE_FRONT-.10,INSIDE.end.x-x,.20))
    return walls

static func solid_footprints(upper:=false) -> Array:
    var blocks: Array=[]
    for x: float in [STAIR.position.x,STAIR.end.x]:
        blocks.append(Rect2(x-.14,EDGE,.28,STAIR.size.y))
    if upper:
        blocks.append(Rect2(STAIR.end.x,EDGE-.20,EAST-STAIR.end.x,DEPTH-7.20))
        blocks.append(Rect2(WEST,STAIR.end.y-.02,STAIR.size.x+1,3.16))
        blocks.append(FLUE)
        blocks.append_array(office_walls())
        blocks.append_array(UPPER_FURNITURE.values())
        blocks.append_array(MEETING_CHAIRS)
        for i in 4:
            var x: float=UPPER_DOORS[i]
            if i>=2: blocks.append(Rect2(x-.70,OFFICE_FRONT-.1,1.40,.20))
            else: blocks.append(Rect2(x+(.655 if i==0 else -.7),OFFICE_FRONT-1.50,.045,1.40))
    else:
        blocks.append_array([Rect2(WEST,BACK,8.12,7.5),BOARD,WAITING,DINING,COMMON,KITCHEN,SERVICE_SCREEN,
            Rect2(DESK.position.x,BACK,SERVICE_SCREEN.position.x-DESK.position.x,DESK.end.y-BACK),service_lane()])
        blocks.append_array(PILLARS)
    return blocks

static func volume(key: String) -> AABB:
    var r: Rect2=UPPER[key] if UPPER.has(key) else FIXTURES[key]
    var base:=FLOOR+(RAIL_LEVEL if UPPER.has(key) else 0.)
    return AABB(Vector3(r.position.x,base,r.position.y),Vector3(r.size.x,HEIGHTS[key],r.size.y))


static func floor_height(point: Vector2, upper:=false) -> float:
    if upper and ARCADE.has_point(point): return RAIL_LEVEL
    if STAIR.has_point(point):
        for i in range(STAIR_TREADS-1,-1,-1):
            var slab:=step_slab(i)
            if point.y<=slab.end.z+NOSING: return slab.end.y
    return 0.

# 从最高可见的地面依次向下投射，阶面取实际踏板高度。
static func floor_hit(origin: Vector3, ray: Vector3, upper:=false) -> Vector2:
    var top:=origin+ray*((FLOOR+RAIL_LEVEL-origin.y)/ray.y)
    if upper and origin.y>FLOOR+RAIL_LEVEL and ARCADE.has_point(Vector2(top.x,top.z)): return Vector2(top.x,top.z)
    # 低阶背后有更高的竖向踢面，同一条射线可能命中多级，取最近的交点。
    var nearest_y:=-INF
    var stair_hit:=Vector2.INF
    for i in STAIR_TREADS:
        var slab:=step_slab(i)
        var p: Variant=slab.intersects_ray(origin-Vector3.UP*FLOOR,ray)
        if p!=null and p.y>nearest_y:
            nearest_y=p.y
            stair_hit=Vector2(p.x,p.z)
    if stair_hit.is_finite(): return stair_hit
    var base:=origin+ray*((FLOOR-origin.y)/ray.y)
    var point:=Vector2(base.x,base.z)
    if (upper and ARCADE.has_point(point)) or STAIR.has_point(point): return Vector2.INF
    return point

static func outside_blocks() -> Array[Rect2]:
    return [SHELL.grow(.12),STEPS,DELIVERY_STEPS]

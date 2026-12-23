extends RefCounted
## Staff and regulars share the town's animation cache. The service lane is
## reserved on the floor plan, so service never pushes a visitor out of line.
const G:=preload("res://scripts/atlas/guild_plan.gd")
const Party:=preload("res://scripts/atlas/party.gd")
var attendants: Dictionary[String,Node3D]={}
var keeper: Party.Soldier
const Tray:=preload("res://scripts/atlas/guild_tray.gd")
var tray: Tray
var rest: Party.Poses
var walk: Party.Poses
var speed: float
var serving:=false
var seat:=G.SERVE_MEAL
var dwell:=2.4

func fill(party: Party, cast: Array[Node3D], light: Material) -> void:
    attendants.clear()
    cast.append(party.visitor("reception",G.CLERK,G.DAIS_HEIGHT+.08,1))
    cast[0].scale=Vector3.ONE*1.10
    attendants["serve"]=cast[0]
    keeper=party.visitor("waiter",G.WAITER,.08,-1)
    tray=Tray.new()
    keeper.add_child(tray)
    tray.prepare(keeper,light)
    attendants["meal"]=keeper
    rest=keeper.poses
    walk=party.guild_clip("waiter",true)
    speed=party.raider.walk_reference_speed
    cast.append(keeper)
    for seat: Array in G.PATRONS:
        var foot: Vector2=seat[0]
        var h:=.08
        if G.PLATFORM.has_point(foot): h+=G.DAIS_HEIGHT
        elif G.WAITING.has_point(foot) or G.DINING.has_point(foot) or G.COMMON.has_point(foot):
            h=G.BENCH_HEIGHT+.015
        cast.append(party.visitor(seat[1],foot,h,seat[2]))
    cast.append(party.visitor("publican",G.BARMAN,G.SERVICE_RISE+.08,-1))
    attendants["bar"]=cast.back()
    cast.back().scale=Vector3.ONE*1.09
    for seat: Array in G.UPPER_CAST:
        var p: Vector2=seat[0]
        var y:=G.RAIL_LEVEL+G.BENCH_HEIGHT+.015
        cast.append(party.visitor(seat[1],p,y,seat[2]))
        attendants[seat[3]]=cast.back()

func pick_actor(key: String,origin: Vector3,ray: Vector3) -> Variant:
    if not attendants.has(key): return null
    var actor:=attendants[key]
    var radius:=.47*actor.scale.x
    var box:=AABB(actor.global_position-Vector3(radius,0,radius),Vector3(2*radius,1.55*actor.scale.y,2*radius))
    return box.intersects_ray(origin,ray)

func advance(delta: float, order: String) -> void:
    var ordering:=order in ["meal","dine"]
    if ordering:
        seat=G.SERVE_COMMON if order=="dine" else G.SERVE_MEAL
        serving=true
        dwell=2.8
    var goal:=seat.y if serving else G.WAITER.y
    var z:=keeper.position.z
    var next:=move_toward(z,goal,delta*speed)
    tray.visible=serving or next==G.WAITER.y
    if next!=z:
        keeper.position.z=next
        keeper.start=keeper.position
    var motion:=rest if next==goal else walk
    if keeper.poses!=motion:
        keeper.poses=motion
        keeper.frame=-1
    if next==goal:
        if not ordering:
            dwell-=delta
            if dwell<=0:
                serving=not serving
                dwell=2.2 if serving else 4.6

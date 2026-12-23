extends RefCounted
## P–05 / P–06。装配以世界坐标实测，剖面以室内地坪为零。
const G := preload("res://scripts/atlas/guild_plan.gd")
const Windows := preload("res://scripts/atlas/guild_windows.gd")
var expected: Array=[]
var actual: Array=[]
var solid: Array=[]
var free: Array=[]
var portals: Array=[]
var height:=0.

func _anchor(id: String, plan: Vector3, built: Vector3) -> void:
    expected.append({"id":id,"position":[plan.x,plan.y,plan.z]})
    actual.append({"id":id,"position":[built.x,built.y,built.z]})

func _volume(id: String, r: Rect2, base: float, top: float) -> Dictionary:
    return {"id":id,"rect":[r.position.x,r.position.y,r.end.x,r.end.y],"y":[base,top]}

func _bounds(mesh: MeshInstance3D) -> AABB:
    return mesh.global_transform*mesh.get_aabb()

func _vertices(mesh: MeshInstance3D) -> PackedVector3Array:
    return mesh.global_transform*mesh.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]

func _footprint(bounds: AABB) -> Rect2:
    return Rect2(bounds.position.x,bounds.position.z,bounds.size.x,bounds.size.z)

func _mesh_volume(id: String, bounds: AABB) -> void:
    solid.append(_volume(id,_footprint(bounds),bounds.position.y-G.FLOOR,bounds.end.y-G.FLOOR))

# 从同一批次中取出目标平面的顶点。没有顶点时立即让锚点比对失败。
func _slice(points: PackedVector3Array, level: float, zone: Rect2) -> AABB:
    var found:=false
    var box:=AABB()
    for point in points:
        if absf(point.y-level)>.002 or not zone.has_point(Vector2(point.x,point.z)): continue
        box=box.expand(point) if found else AABB(point,Vector3.ZERO)
        found=true
    assert(found,"Missing mesh plane at "+str(level)+" in "+str(zone))
    return box

func _stairs(hall: Node) -> void:
    var deck:=_bounds(hall.get_node("Arcade/Deck"))
    var level:=G.FLOOR+G.RAIL_LEVEL
    _anchor("deck_front",Vector3(G.WEST,level,G.EDGE),Vector3(deck.position.x,deck.end.y,deck.end.z))
    _anchor("deck_back",Vector3(G.EAST,level-.32,G.BACK),Vector3(deck.end.x,deck.position.y,deck.position.z))
    _mesh_volume("deck",deck)
    _mesh_volume("edge_beam",_bounds(hall.get_node("Arcade/EdgeBeam")))
    var stair:=_vertices(hall.get_node("Arcade/StoneSteps"))
    var nose:=_slice(stair,level,G.STAIR.grow(.05))
    _anchor("last_rise",Vector3(G.STAIR.get_center().x,level,G.EDGE),Vector3(nose.get_center().x,nose.end.y,nose.position.z))
    for i in G.STAIR_TREADS:
        var slab:=G.step_slab(i)
        var id:="landing" if i==11 else "tread_%02d"%(i+1)
        var top:=G.FLOOR+.17*(i+1)
        var cap:=_slice(stair,top,G.STAIR.grow(.05))
        # 每级顶面含一条外伸的包边。测量首尾角，而非整段楼梯的外包框。
        _anchor(id+"_back",Vector3(slab.position.x,top,slab.position.z),cap.position)
        _anchor(id+"_front",Vector3(slab.end.x,top,slab.end.z+G.NOSING),cap.end)
        var strip:=_footprint(cap).grow_individual(-.42,-.04,-.42,-.04)
        var y:=cap.end.y-G.FLOOR
        solid.append(_volume("step_%02d"%(i+1),_footprint(cap),0.,y))
        free.append(_volume("walk_"+id,strip,y,y+height))
        if i==11:
            _anchor("landing_depth",Vector3(G.STAIR.get_center().x,2.04+G.FLOOR,G.BACK+11.38),
                Vector3(cap.get_center().x,cap.end.y,cap.get_center().z-G.NOSING*.5))

func _upper(hall: Node) -> void:
    var ceiling: MeshInstance3D=hall.get_node("Council/Ceiling")
    var soffit:=G.FLOOR+G.RAIL_LEVEL+G.OFFICE_HEIGHT
    var panel:=_slice(_vertices(ceiling),soffit,G.ARCADE.grow(.01))
    _anchor("ceiling_nw",Vector3(G.WEST,soffit,G.BACK),panel.position)
    _anchor("ceiling_se",Vector3(G.EAST,soffit,G.EDGE),panel.end)
    _mesh_volume("ceiling_with_beams",_bounds(ceiling))
    var floor_y:=_bounds(hall.get_node("Arcade/Deck")).end.y-G.FLOOR
    var top:=floor_y+G.OFFICE_HEIGHT
    for wall: Rect2 in G.office_walls():
        solid.append(_volume("partition_%d"%solid.size(),wall,floor_y,top))
    for key: String in G.UPPER_FURNITURE:
        solid.append(_volume("upper_"+key,G.UPPER_FURNITURE[key],floor_y,floor_y+1.))
    for seat: Rect2 in G.MEETING_CHAIRS:
        solid.append(_volume("meeting_chair_%d"%solid.size(),seat,floor_y,floor_y+1.))
    var entry:=Rect2(G.STAIR.position.x+.4,G.EDGE-1.94,G.STAIR.size.x-.8,1.94)
    free.append(_volume("stair_turn",entry,floor_y,floor_y+height))
    free.append(_volume("passage",Rect2(G.INSIDE.position.x,G.EDGE-1.98,G.INSIDE.size.x,1.55),floor_y,floor_y+height))
    var screen:=_vertices(hall.get_node("Council/Screen"))
    for i in G.UPPER_DOORS.size():
        var x: float=G.UPPER_DOORS[i]
        var zone:=Rect2(x-G.OFFICE_WIDTH*.5,G.OFFICE_FRONT-.10,G.OFFICE_WIDTH,.2)
        var head:=_slice(screen,G.FLOOR+G.RAIL_LEVEL+G.LINTEL,zone.grow(.01))
        _anchor("lintel_%d"%i,Vector3(x,G.FLOOR+G.RAIL_LEVEL+G.LINTEL,G.OFFICE_FRONT),head.get_center())
        if i>=2:
            solid.append(_volume("locked_door_%d"%i,zone,floor_y,top))
            continue
        var lintel:=head.position.y-G.FLOOR
        solid.append(_volume("header_%d"%i,zone,lintel,top))
        var leaf_x:=zone.end.x-.07 if i==0 else zone.position.x
        solid.append(_volume("leaf_%d"%i,Rect2(leaf_x,zone.position.y-G.OFFICE_WIDTH,.07,G.OFFICE_WIDTH),floor_y,lintel))
        portals.append({"id":"office" if i==0 else "meeting","axis":"z","floors":[floor_y,floor_y],
            "rect":[zone.position.x,zone.position.y,zone.end.x,zone.end.y],"top":lintel})
    for key: String in G.UPPER:
        var p: Vector2=G.STOPS[key][1]
        free.append(_volume("visit_"+key,Rect2(p-Vector2(.5,.5),Vector2.ONE),floor_y,floor_y+height))

func _side_sills(inside: PackedVector3Array, outside: PackedVector3Array, upstairs: bool) -> void:
    for west in [true,false]:
        var wall:=G.WEST if west else G.EAST
        var bays: Array=G.WEST_HIGH if upstairs else G.WEST_LOW
        if not west: bays=G.EAST_HIGH if upstairs else G.EAST_LOW
        for i in bays.size():
            var bay: Vector2=bays[i]
            var sill: float=(Windows.UPPER_SILL if upstairs else Windows.LOW_SILL)-.107
            if bay.x>G.EDGE: sill=G.SILL-.085
            var zone:=Rect2(wall-.5,bay.x-bay.y*.5-.13,1.,bay.y+.26)
            var inner:=_slice(inside,G.FLOOR+sill,zone)
            var outer:=_slice(outside,G.FLOOR+sill,zone)
            var id:="side_%s_%d_%d"%["west" if west else "east",2 if upstairs else 1,i]
            _anchor(id,Vector3(wall,G.FLOOR+sill,bay.x),(inner.get_center()+outer.get_center())*.5)

func _windows(hall: Node, facade: Node, vault: Node) -> void:
    for upper in [false,true]:
        var inside:=_vertices(hall.get_node("UpperShell/UpperGlazing" if upper else "CouncilWindows/GroundGlazing"))
        var outside:=_vertices(facade.get_node("CouncilWindows/UpperGlazing" if upper else "CouncilWindows/GroundGlazing"))
        if upper: _side_sills(inside,outside,true)
        var y:=G.FLOOR+(Windows.UPPER_SILL if upper else Windows.LOW_SILL)+Windows.PANE_HEIGHT
        var bays: Array=G.REAR_HIGH if upper else G.REAR_LOW
        for i in bays.size():
            var bay: Vector2=bays[i]
            var zone:=Rect2(bay.x-bay.y*.5-.04,G.BACK-.5,bay.y+.08,1.)
            var front:=_slice(outside,y,zone)
            var back:=_slice(inside,y,zone)
            var id:="rear_%d_%d"%[2 if upper else 1,i]
            _anchor(id+"_left",Vector3(bay.x-bay.y*.5,y,G.BACK),
                Vector3(front.position.x,front.end.y,(front.position.z+back.end.z)*.5))
            _anchor(id+"_right",Vector3(bay.x+bay.y*.5,y,G.BACK),
                Vector3(back.end.x,back.end.y,(front.end.z+back.position.z)*.5))
    var outside:=_bounds(facade.get_node("Glazing").get_child(0))
    var inside:=_bounds(vault.get_node("FrontWindows").get_child(0))
    _anchor("high_window",Vector3(G.AXIS,G.FLOOR+G.HIGH_SPRING+G.WINDOW_RADIUS+.085,G.FRONT),
        Vector3(inside.get_center().x,inside.end.y,(inside.position.z+outside.end.z)*.5))
    _side_sills(_vertices(hall.get_node("SideWindows").get_child(0)),_vertices(facade.get_node("Glazing").get_child(0)),false)

func _hearth(hall: Node, facade: Node) -> void:
    var stove: MeshInstance3D=hall.get_node("Registry/Fireplace")
    var throat:=_slice(_vertices(stove),G.FLOOR+G.RAIL_LEVEL,G.FLUE.grow(.04))
    var shaft:=_bounds(hall.get_node("Council/Flue"))
    var chimney:=_bounds(facade.get_node("Chimney"))
    var axis:=G.FLUE.get_center()
    var room_axis:=G.FLUE.intersection(G.INSIDE).get_center()
    _anchor("fireplace",Vector3(axis.x,G.FLOOR+G.RAIL_LEVEL,axis.y),throat.get_center())
    _anchor("shaft",Vector3(room_axis.x,G.FLOOR+G.RAIL_LEVEL,room_axis.y),
        Vector3(shaft.get_center().x,shaft.position.y,shaft.get_center().z))
    _anchor("shaft_top",Vector3(room_axis.x,G.FLOOR+G.RAIL_LEVEL+G.OFFICE_HEIGHT,room_axis.y),
        Vector3(shaft.get_center().x,shaft.end.y,shaft.get_center().z))
    _anchor("chimney",Vector3(axis.x,G.FLOOR+G.EAVES,axis.y),
        Vector3(chimney.get_center().x,chimney.position.y,chimney.get_center().z))
    _mesh_volume("fireplace",_bounds(stove))
    _mesh_volume("shaft",shaft)

func _pendants(vault: Node) -> void:
    var lamp:=_bounds(vault.get_node("HallPendant"))
    _anchor("hall_lamp",Vector3(G.HALL_LAMP.x,G.FLOOR+G.TIE-.147,G.HALL_LAMP.z),
        Vector3(lamp.get_center().x,lamp.end.y,lamp.get_center().z))
    _mesh_volume("hall_lamp",lamp)
    for key: String in ["DiningPendant","SupperPendant"]:
        var ring:=_bounds(vault.get_node(key))
        var table: Rect2=G.DINING if key=="DiningPendant" else G.COMMON
        var lamp_low:=G.FLOOR+G.CHANDELIER-.48-.44*.86
        _anchor(key,Vector3(table.get_center().x,lamp_low,table.get_center().y),
            Vector3(ring.get_center().x,ring.position.y,ring.get_center().z))
        _mesh_volume(key,ring)
    for post: Rect2 in [G.POST,G.PILLARS[2]]:
        var r:=Rect2(G.WEST,post.get_center().y-.21,G.WIDTH,.42)
        solid.append(_volume("tie_%s"%post.position.y,r,G.TIE-.196,G.TIE+.18))
    for x: float in G.TRUSSES:
        var level:=G.tie_level(x)
        solid.append(_volume("truss_%s"%x,Rect2(x-.19,G.BACK,.38,G.DEPTH),level-.22,level+.22))

func _doors(hall: Node, facade: Node, steps: AABB, width: float) -> void:
    _anchor("threshold",Vector3(G.AXIS,G.FLOOR,G.FRONT),Vector3(steps.get_center().x,steps.end.y,steps.position.z))
    var inner:=_bounds(hall.get_node("DeliveryDoor"))
    var outer:=_bounds(facade.get_node("DeliveryDoor"))
    var stoop:=_bounds(facade.get_node("DeliverySteps"))
    _anchor("delivery",Vector3(G.DELIVERY_X,G.FLOOR,G.BACK),Vector3(inner.get_center().x,inner.position.y,(inner.position.z+outer.end.z)*.5))
    _anchor("delivery_steps",Vector3(outer.get_center().x,outer.position.y,G.BACK),Vector3(stoop.get_center().x,stoop.end.y,stoop.end.z))
    for i in G.RISERS:
        var z: float=G.STEPS.end.y-i*G.TREAD
        solid.append(_volume("entry_%d"%(i+1),Rect2(G.STEPS.position.x,G.FRONT,G.STEPS.size.x,z-G.FRONT),
            -G.FLOOR,(i+1)*G.FLOOR/G.RISERS-G.FLOOR))
    var radius:=G.DOOR_WIDTH*.5
    var half:=width*.5
    var top:=G.DOOR_SPRING+G.DOOR_ARC*sqrt(radius*radius-half*half)-.04
    portals.append({"id":"door","axis":"z","rect":[G.AXIS-half,G.FRONT-.1,G.AXIS+half,G.FRONT+.1],
        "floors":[steps.end.y-G.FLOOR,0.],"top":top})
    portals.append({"id":"delivery_door","axis":"z","rect":[G.DELIVERY_X-half,G.BACK-.1,G.DELIVERY_X+half,G.BACK+.1],
        "floors":[stoop.end.y-G.FLOOR,0.],"top":G.DELIVERY_HEIGHT})

func _ground(hall: Node, clerk: Vector3) -> void:
    _anchor("reception",Vector3(G.CLERK.x,G.FLOOR+G.DAIS_HEIGHT+.08,G.CLERK.y),clerk)
    var notices:=_bounds(hall.get_node("NoticeBoard"))
    _anchor("board",Vector3(G.BOARD.get_center().x,G.FLOOR+1.425,G.BOARD.get_center().y),
        Vector3(notices.position.x+.041,notices.get_center().y,notices.get_center().z))
    _mesh_volume("notice_board",notices)
    for i in G.PILLARS.size():
        solid.append(_volume("post_%d"%i,G.PILLARS[i],0,G.TIE))
    for key: String in ["serve","bar","meal","dine"]:
        solid.append(_volume("fixture_"+key,G.FIXTURES[key],0,G.HEIGHTS[key]))
    solid.append(_volume("waiting",G.WAITING,0,1.4))
    solid.append(_volume("larder",G.LARDER,0,1.4))
    solid.append(_volume("prep",G.PREP,0,1.))
    solid.append(_volume("screen",G.SERVICE_SCREEN,0,G.RAIL_LEVEL-.32))
    solid.append(_volume("dispatch",G.DISPATCH,0,1.38))
    free.append(_volume("serving",G.service_lane(),0,height))
    free.append(_volume("receiving",G.DELIVERY_LANE,0,height))
    free.append(_volume("entrance_aisle",G.AISLE,0,height))
    free.append(_volume("west_crossing",G.CROSS_AISLE,0,height))

func measure(host: Node, plan: Dictionary) -> void:
    for poses in [host.indoor_cast.idle,host.indoor_cast.moving]:
        for frame: ArrayMesh in poses.frames:
            height=maxf(height,frame.get_aabb().end.y*host.indoor_cast.hero.scale.y+.095)
    var hall: Node=host.interior.get_node("GuildHall")
    var facade: Node=host.town.get_node("Guild/AdventurersGuild")
    _doors(hall,facade,_bounds(host.town.get_node("Guild/Steps")),plan.agent_width)
    _ground(hall,host.guests[0].global_position)
    _anchor("bartender",Vector3(G.BARMAN.x,G.FLOOR+G.SERVICE_RISE+.08,G.BARMAN.y),host.company.attendants.bar.global_position)
    _stairs(hall)
    _upper(hall)
    _windows(hall,facade,host.interior.vault)
    _hearth(hall,facade)
    _pendants(host.interior.vault)
    plan.section={"agent_height":height,"max_step":.17,"solids":solid,"protected":free,"portals":portals}
    plan.assembly={"tolerance":.012,"expected":expected,"actual":actual}

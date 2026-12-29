extends SceneTree
## Run with --headless --path . --script res://tests/atlas_tests.gd -- --no-mcp
const Atlas := preload("res://scripts/atlas/atlas.gd")
const G := Atlas.G
const Places := preload("res://scripts/atlas/places.gd")
const Scene := preload("res://scenes/atlas.tscn")
const Journey := preload("res://scripts/atlas/journey.gd")
var host: Atlas
var errors := PackedStringArray()
var count := 0
var layout_dir:=""
var survey: Dictionary={}

func _initialize() -> void:
    run.call_deferred()

func verify(ok: bool, why: String) -> void:
    count+=1
    if not ok:
        errors.append(why)
        push_error(why)

func verify_guild_cast() -> void:
    var crew:=host.company
    var sheet:=host.indoor_cast.guild_sheet
    var uniforms: Array[Vector2]=[]
    for actor in host.guests:
        var unit:=actor as Atlas.Party.Soldier
        var pose:=unit.poses.frames.front() as ArrayMesh
        verify(pose.surface_get_material(0).albedo_texture==sheet,"Indoor clothing "+actor.name)
        var uv: PackedVector2Array=pose.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV]
        if actor in [crew.keeper,crew.attendants["bar"],crew.attendants["serve"]]:
            verify(not uniforms.has(uv[6]),"Distinct staff clothing "+actor.name)
            uniforms.append(uv[6])
        var site:=Vector2(actor.position.x,actor.position.z)
        if G.WAITING.has_point(site) or G.DINING.has_point(site) or G.COMMON.has_point(site) or actor.position.y>G.RAIL_LEVEL:
            # First six vertices are the rounded lower body, next six the tunic.
            # A different origin alone would not distinguish standing on a bench.
            var initial: PackedVector3Array=pose.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
            var mid: PackedVector3Array=unit.poses.frames[unit.poses.frames.size()>>1].surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
            var bottom:=(initial[0]+initial[2])*.5
            var coat:=(initial[6]+initial[8])*.5
            verify(bottom.x>coat.x+.12 and bottom.y<coat.y,"Bent lap "+actor.name)
            verify(initial[0].is_equal_approx(mid[0]) and not initial[12].is_equal_approx(mid[12]),"Anchored seat, live head "+actor.name)
    verify(uniforms.size()==3 and crew.walk.frames.front().surface_get_material(0).albedo_texture==sheet,"Server keeps outfit when walking")
    for clip in [crew.walk,crew.rest]:
        verify(clip.grip.size()==clip.frames.size() and clip.grip[0].distance_to(clip.grip[clip.grip.size()>>1])>.005,"Tray tracks animated grip")
    verify(host.indoor_cast.idle.frames.front().surface_get_material(0).albedo_texture!=sheet,"Hero keeps army atlas")

func verify_guild_layout() -> void:
    var facade:=host.town.get_node("Guild")
    verify(not facade.is_visible_in_tree() and host.interior.is_visible_in_tree(),"Street hidden inside guild")
    var vault:=host.interior.vault
    for surface in ["Roof","Gables","StreetWall","FrontWindows","HallPendant"]:
        verify(vault.get_node(surface).is_visible_in_tree(),"Indoor architecture "+surface)
    var eye:=host.camera.global_position
    verify(G.INSIDE.has_point(Vector2(eye.x,eye.z)) and eye.y<G.FLOOR+G.TIE,"Arrival camera is inside")
    verify(not host.overview and host.hall_view==0 and host.active.hero.visible,"Arrival follows player")
    host._toggle_map()
    verify(not vault.visible and host.overview and not host.town.visible,"Explicit plan has no street")
    verify(not host.residents.hero.visible and host.indoor_cast.hero.is_visible_in_tree(),"Single visible player")
    verify(G.PORTAL.x==G.SHELL.get_center().x and G.EXTERIOR.x==G.ENTRY.x and G.ENTRY.x==G.PORTAL.x,"Centered street entrance")
    verify(is_equal_approx(G.DESK.size.x,G.BAY*4.) and is_equal_approx(G.CLERK.x,G.DESK.position.x+G.BAY*1.5) and is_equal_approx(G.SCRIBE.x,G.DESK.position.x+G.BAY*2.5),"Four windows share the reception counter")
    verify(G.STOPS.serve[1].x==G.AXIS and G.PLATFORM.has_point(G.CLERK) and G.PLATFORM.has_point(G.SCRIBE),"Reception staff behind the desk")
    verify(not host.upper_floor and not host.hud.upper_map,"Enter guild on the ground floor")
    verify(host.room_nav.grid.cell_size.is_equal_approx(Vector2.ONE*.1) and host.upper_nav.grid.cell_size.is_equal_approx(Vector2.ONE*.1),"Fine grid for both guild floors")
    verify(G.SPRING+G.WINDOW_RADIUS<G.RAIL_LEVEL and G.HIGH_SPRING+G.WINDOW_RADIUS<G.EAVES and G.RAIL_LEVEL+1.15<G.EAVES and G.EAVES<G.RIDGE,"Section heights")
    verify(is_equal_approx(G.STAIR.position.y,G.ARCADE.end.y) and G.STAIR.end.x<G.ARCADE.end.x,"Stairs terminate at railing")
    for pier: Rect2 in G.PILLARS:
        verify(G.TRUSSES.any(func(x: float) -> bool: return is_equal_approx(x,pier.get_center().x)),"Pillar sits below truss")
    for level: Array in [G.WEST_LOW,G.EAST_LOW,G.WEST_HIGH,G.EAST_HIGH]:
        for opening: Vector2 in level:
            verify(opening.x-opening.y*.5>=G.INSIDE.position.y and opening.x+opening.y*.5<=G.INSIDE.end.y,"Side glazing inside shell")
    for office: Rect2 in G.UPPER_ROOMS:
        verify(G.REAR_HIGH.any(func(w: Vector2) -> bool: return w.x-w.y*.5>office.position.x and w.x+w.y*.5<office.end.x),"Separate rear window for "+str(office))
    var outer:=facade.get_node("AdventurersGuild/Glazing").get_child(0) as MeshInstance3D
    var glazing:=outer.get_aabb()
    verify(absf(glazing.end.y-(G.FLOOR+G.HIGH_SPRING+G.WINDOW_RADIUS))<.12,"Street clerestory within frame thickness")
    for pair: Array in [["notices","serve"],["serve","bar"]]:
        var gap: float=host.hud.markers[pair[1]].x-host.hud.markers[pair[0]].x
        var w1:=host.hud._pin_width(G.STOPS[pair[0]][0],false)
        var w2:=host.hud._pin_width(G.STOPS[pair[1]][0],false)
        verify(gap>(w1+w2)*.5+8.,"Independent map targets "+str(pair))
    var dining:=G.DINING.get_center()
    var meal_center:=host.camera.unproject_position(Vector3(dining.x,G.FLOOR+1.6,dining.y))
    verify(host.hud.markers.meal.y<meal_center.y,"Meal label clears the table")
    var entry:=Vector3(G.PORTAL.x,G.FLOOR+.095,G.ENTRY.y)
    verify(host.player==G.ENTRY and host.active.hero.global_position.is_equal_approx(entry),"Arrival on interior floor")
    var stairs: AABB=facade.get_node("Steps").get_aabb()
    verify(is_equal_approx(stairs.get_center().x,G.PORTAL.x) and absf(stairs.end.y-G.FLOOR)<.005,"Door aligned with landing")
    verify(G.WAITING.position.x>G.STAIR.end.x and G.WAITING.position.y>G.EDGE and G.WAITING.end.x<G.BOARD.position.x,"Waiting seat off the stairs")
    verify(G.DINING.position.x>G.AXIS and G.COMMON.position.x==G.DINING.position.x,"East refectory")
    for block: Rect2 in [G.DINING,G.COMMON,G.PREP,G.BAR,G.DISPATCH,G.LARDER,G.HEARTH]:
        verify(not G.service_lane().intersects(block) and not G.DELIVERY_LANE.intersects(block),"Clear kitchen routes "+str(block))
    verify(G.KITCHEN.has_point(G.WAITER) and G.KITCHEN.has_point(G.BARMAN),"Employees start in service bay")
    verify(not Places.clear(G.DELIVERY_STEPS.get_center(),true),"Rear landing blocks town traffic")
    var street:=Vector2(G.BEND.x,Places.CROSSINGS[0])
    for leg: Array in [[street,G.BEND],[G.BEND,G.UNLOAD]]:
        var route:=host.streets.route(leg[0],leg[1])
        verify(not route.is_empty() and route[-1]==leg[1] and route.size()<=1+leg[0].distance_to(leg[1])/Atlas.Routes.STEP,"Unobstructed delivery lane")
    verify(is_equal_approx(G.BOARD.position.x,G.DESK.position.x) and G.BOARD.position.y>G.DESK.end.y,"Board on return wall to left of desk")
    verify(is_equal_approx(G.BOARD.size.x,.10) and is_equal_approx(G.BOARD.size.y,2.),"Wall mounted board without a floor stand")
    verify(G.ARCADE.encloses(G.DESK) and G.ARCADE.encloses(G.BOARD),"Lower services beneath upper corridor")
    for rect: Rect2 in G.solid_footprints():
        verify(G.SHELL.grow(.001).encloses(rect) and not rect.intersects(G.AISLE),"Clear central aisle "+str(rect))
    for p: Vector2 in [G.WAITING.get_center(),G.STAIR.get_center(),G.STEPS.get_center()]:
        verify(not Places.clear(p,true),"Exterior blocks "+str(p))
    verify(G.STAIR_TREADS==23 and is_equal_approx(G.step_slab(11).size.z,1.8),"Two flights share an intermediate landing")
    for i in G.STAIR_TREADS:
        var line:=G.step_slab(i)
        var lower:=G.step_slab(i-1).position.z if i else G.STAIR.end.y
        verify(is_equal_approx(lower,line.end.z) and is_equal_approx(line.end.y,(i+1)*.17),"Continuous stair and tread "+str(i))
        if i:
            var seam:=Vector2(line.get_center().x,line.end.z)
            verify(is_equal_approx(G.floor_height(seam),line.end.y),"Foot support at joint "+str(i))
    verify(is_equal_approx(G.step_slab(G.STAIR_TREADS-1).end.y+.17,G.RAIL_LEVEL),"Last riser joins upper landing")
    verify_upper_floor()
    verify_stair_access()
    survey.clear()
    survey.agent_width=1.
    preload("res://tests/guild_survey.gd").new().measure(host,survey)
    for i in survey.assembly.expected.size():
        var anchor: Dictionary=survey.assembly.expected[i]
        var built: Dictionary=survey.assembly.actual[i]
        var delta:=Vector3(anchor.position[0],anchor.position[1],anchor.position[2])-Vector3(built.position[0],built.position[1],built.position[2])
        verify(delta.length()<=survey.assembly.tolerance,"Guild geometry "+anchor.id+" offset "+str(delta))
    var door: Dictionary=survey.section.portals[0]
    verify(door.top-maxf(door.floors[0],door.floors[1])>=survey.section.agent_height,"Pass beneath door arch")
    for idx in G.PATRONS.size():
        var p: Vector2=G.PATRONS[idx][0]
        var guest:=host.guests[idx+2]
        verify(guest.position.x==p.x and guest.position.z==p.y,"Patron stays on its assigned site")
        if G.WAITING.has_point(p) or G.DINING.has_point(p) or G.COMMON.has_point(p):
            verify(absf(guest.position.y-G.BENCH_HEIGHT)<.03,"Hip anchor follows the seat height")
    if not layout_dir.is_empty():
        _export_plans(layout_dir)
        layout_dir=""
    verify_floor_targets(false)
    host._toggle_floor()
    verify_floor_targets(true)
    host._toggle_floor()
    verify(not host.hud.upper_map and not host.upper_floor,"Return to ground plan without moving player")
    var straight:=host.room_nav.route(G.ENTRY,G.STOPS.serve[1])
    verify(not straight.is_empty() and Array(straight).all(func(p: Vector2) -> bool: return is_equal_approx(p.x,G.AXIS)),"Straight path to front desk")

func _valid(nav: Atlas.Routes,p: Vector2) -> bool:
    return nav.valid(Vector2i((p/nav.grid.cell_size).round()))

func verify_floor_targets(upper: bool) -> void:
    verify(host.overview and host.hud.upper_map==upper and not host.upper_floor,"Map layer changes independently from player")
    var nav:=host.upper_nav if upper else host.room_nav
    var start:=Vector2(G.STAIR.get_center().x,G.EDGE-1.) if upper else G.ENTRY
    for key: String in G.STOPS:
        if G.UPPER.has(key)!=upper:
            verify(not host.hud.markers.has(key),"No other-floor marker "+key)
            continue
        var center:=G.volume(key).get_center()
        verify(host._pick(host.camera.unproject_position(center))==key,"Pick furniture on shown floor "+key)
        var target: Vector2=G.STOPS[key][1]
        var path:=nav.route(start,target)
        verify(not path.is_empty() and path[-1].is_equal_approx(target),"Reach visible stop "+key)
    for key: String in host.company.attendants:
        if G.UPPER.has(key)!=upper: continue
        var actor: Node3D=host.company.attendants[key]
        var face:=actor.global_position+Vector3.UP*1.10
        verify(host._pick(host.camera.unproject_position(face))==key,"Talk directly to "+key)

func verify_upper_floor() -> void:
    var nav:=host.upper_nav
    var landing:=Vector2(G.STAIR.get_center().x,G.EDGE-1.)
    verify(G.UPPER_ROOMS.size()==4 and G.UPPER_DOORS.size()==4 and G.ARCADE.size.is_equal_approx(Vector2(24,7.4)),"Four rooms across rear wing")
    for i in G.UPPER_ROOMS.size():
        var room: Rect2=G.UPPER_ROOMS[i]
        var door:=Vector2(G.UPPER_DOORS[i],G.OFFICE_FRONT)
        var approach:=Vector2(door.x,landing.y)
        verify(G.ARCADE.encloses(room) and not nav.route(landing,approach).is_empty(),"Clear corridor to door "+str(i))
        verify(_valid(nav,door)==(i<2),"Public and staff doors "+str(i))
        if i>=2:
            verify(nav.route(landing,room.get_center()).is_empty(),"Private room stays locked "+str(i))
    var aligned: Vector2=G.STOPS.serve[1]
    verify(_valid(nav,aligned) and _valid(host.room_nav,aligned),"Corridor above reception")
    verify(G.floor_height(aligned)==0. and is_equal_approx(G.floor_height(aligned,true),G.RAIL_LEVEL),"Same XZ has two elevations")
    verify(not _valid(nav,G.ENTRY) and not _valid(nav,G.BAR.get_center()),"No walking over the open hall")
    verify(not _valid(host.room_nav,G.STOPS.master[1]),"Ground visitors cannot enter the warehouse")
    for rect: Rect2 in G.MEETING_CHAIRS:
        verify(not _valid(nav,rect.get_center()),"Chair blocks foot traffic "+str(rect))
    var ring: Array[Vector2]=[Vector2(7.,2.6),Vector2(7.,.9),Vector2(12.,.9),Vector2(12.,4.3),Vector2(7.,4.3)]
    for i in ring.size():
        var origin:=Vector2(G.WEST,G.BACK)
        var path:=nav.route(origin+ring[i-1],origin+ring[i])
        var length:=ring[i-1].distance_to(ring[i])
        verify(not path.is_empty() and path.size()<=roundi(length/nav.step)+1,"Walk around meeting table "+str(i))

func verify_stair_access() -> void:
    verify(G.INSIDE.encloses(G.CROSS_AISLE) and G.CROSS_AISLE.intersects(G.LANDING),"Cross aisle reaches landing")
    for rect: Rect2 in G.solid_footprints():
        verify(not G.CROSS_AISLE.intersects(rect),"Clear stair approach "+str(rect))
    for seat: Vector2 in G.guests():
        verify(not G.CROSS_AISLE.grow(.31).has_point(seat),"Seat outside stair approach")
    for stop: Array in G.STOPS.values():
        if stop==G.STOPS.exit: continue
        verify(not G.CROSS_AISLE.grow(.5).has_point(stop[1]),"No service stop in stair approach")
    for delta: float in [-.15,.15]:
        var row:=snappedf(G.CROSS_AISLE.get_center().y+delta,host.room_nav.step)
        var approach:=host.room_nav.route(Vector2(G.AXIS,row),Vector2(G.STAIR.get_center().x,row))
        verify(not approach.is_empty() and Array(approach).all(func(v: Vector2) -> bool: return is_equal_approx(v.y,row)),"Walk straight across to stair foot")
    verify(not host.room_nav.route(G.ENTRY,G.LANDING.get_center()).is_empty(),"Reach stair foot from street door")

# Keep the three forecasts at the same departure time. Run each on its own
# scene so neither the quest pass below nor the next forecast inherits a clock.
func _check_valley_gate(v:Atlas,approach:Vector2,gate:Vector2) -> void:
    var outward:=Vector2(signf(gate.x),0.) if absf(gate.x)==v.region.WALK_LIMIT.x else Vector2(0.,signf(gate.y))
    v._switch(false,approach)
    var click:=InputEventMouseButton.new()
    click.button_index=MOUSE_BUTTON_LEFT
    click.pressed=true
    click.position=v.camera.unproject_position(v._surface(gate-outward*1.5))
    v._unhandled_input(click)
    for i in 70: v._process(.05)
    var reached:=v.player
    verify(reached.distance_to(gate)<2.1 and v.path.is_empty(),"Walk to barrier "+str(gate))
    click.position=v.camera.unproject_position(v._surface(gate+outward*2.))
    v._unhandled_input(click)
    v._process(.25)
    verify(v.player==reached and v.path.is_empty() and v.hud.toast=="河谷之外暂未开放" and v.hud.until>0,"Click past barrier "+str(gate))

func verify_scouting() -> void:
    var v:Atlas=Scene.instantiate()
    root.add_child(v)
    v.set_process(false)
    var terrain:=v.travelers_nav.terrain
    var guard:=Atlas.Sight.Watch.new()
    var patrol:=v.march.hostile
    var p:=Vector2(-14,12.5)
    guard.orient(terrain,p,Vector2.UP)
    var road:=Places.START
    var observer:=Atlas.Sight.new(terrain)
    observer.update(road,0.,false,p,Vector2.UP)
    guard.orient(terrain,road,Vector2.UP)
    for i in 8:
        var target:=road+Vector2.RIGHT.rotated(i*TAU/8.)*4.
        verify(terrain.kind_at(target)!=terrain.Kind.WOOD and guard.detects(target,false),"See all open bearings "+str(i))
        verify(observer.sees(target),"Player sees open bearing "+str(i))
    var woods:=Vector2(-15,18)
    guard.orient(terrain,p,Vector2.UP)
    verify(not guard.detects(woods,false),"Cover behind the patrol remains outside the forest sector")
    verify(guard.detects(p+Vector2.DOWN*2.9,true) and not guard.detects(p+Vector2.UP*4.,true),"Close range works behind the patrol even when hidden")
    verify(guard.detects(p+Vector2.RIGHT*5.,false),"Side approach in the open")
    verify(not guard.detects(p+Vector2.UP*11.1,false),"Beyond forward reach")
    guard.orient(terrain,p,Vector2.DOWN)
    verify(guard.detects(woods,false) and not guard.detects(p+Vector2.DOWN*8.,false),"Forest in front is visible only up to the canopy limit")
    guard.orient(terrain,Vector2(-8,7),Vector2.UP)
    verify(not guard.detects(Vector2(-8,-2),false),"Settlement blocks further sight")
    verify(Atlas.ValleyMarch.heading(patrol,7.999)==Vector2.UP and Atlas.ValleyMarch.heading(patrol,8.)==Vector2.DOWN and Atlas.ValleyMarch.heading(patrol,16.)==Vector2.UP,"Heading flips exactly at both ends")
    verify(v.region.exits.size()==3,"Three roads lead out of valley")
    for exit:Vector2 in v.region.exits:
        var gate:=Vector2(terrain.cell(exit))*terrain.STEP
        var route:=v.travelers_nav.route(Places.START,gate)
        verify(route.size()>=14,"Reach road end "+str(gate))
        if route.size()>=14:
            _check_valley_gate(v,route[-14],gate)
        var bank:=absf(exit.x-v.region._river_center(exit.y))-v.region._river_width(exit.y)
        verify(bank>1.7,"Barrier clear of water "+str(exit))
    v._switch(false,Places.START)
    v.travel(Vector2(1,14))
    var original:=v.path.duplicate()
    verify(not original.is_empty(),"March before testing out-of-bounds orders")
    for outside in [Vector2(0,42.1),Vector2(-58.1,18),Vector2(58.1,-15)]:
        v.travel(outside)
        verify(v.path==original and v.hud.toast=="河谷之外暂未开放","Reject before rounding, keep current order")
    v._stop()
    v.march.clock=0.
    v.march.hunt=Atlas.ValleyMarch.Pursuit.new()
    v._switch(false,Places.START)
    _march_key(v,KEY_V)
    verify(v.scouting.inspecting and not v.scouting.sector_visible and v.scouting.marks.is_empty(),"No field sector or footprints before the first step")
    _march_key(v,KEY_V)
    verify(not v.scouting.sector_visible and v.scouting.marks.is_empty(),"Ordinary travel has no scouting overlay")
    var old_pointer:=v.pointer
    v.pointer=v.camera.unproject_position(v._surface(v.march.hunt.pos))
    v._markers()
    verify(v._enemy_visible() and not v.scouting.sector_visible and not v.region.terrain_material.get_shader_parameter("watch_active"),"Hovering a visible outlaw in the open keeps the ground clear")
    v.pointer=old_pointer
    v.march.clock=4.
    v._switch(false,Vector2(-11,16))
    _march_key(v,KEY_V)
    verify(v.sight.watched and not v.sight.in_woods and not v.scouting.sector_visible and not v.scouting.marks.is_empty(),"Open rear approach is detected without drawing a cone")
    var prints:=v.scouting.marks.duplicate()
    var ages:=v.scouting.ages.duplicate()
    _march_key(v,KEY_P)
    v._process(5.)
    verify(v.scouting.marks==prints and v.scouting.ages==ages,"Pause freezes footprint positions and ages")
    _march_key(v,KEY_P)
    v._process(7.)
    for age:float in v.scouting.ages:
        verify(age>=0. and age<=Atlas.Scouting.TRACK_LIFE,"Only recent footprints survive")
    for rate:float in [1.,2.]:
        v.march.clock=11.8
        v.march.hunt=Atlas.ValleyMarch.Pursuit.new()
        v.march.rate=rate
        v._switch(false,Vector2(-15,18))
        verify(v.sight.watched and v.scouting.sector_visible and v.region.terrain_material.get_shader_parameter("watch_active"),"Forest shows approaching patrol without inspecting")
        v._process(1.6/rate)
        verify(is_equal_approx(v.march.clock,13.4) and not v.sight.watched and v.sight.concealed and v.scouting.sector_visible,"Hidden while watching patrol at 13.4s x"+str(rate))
        v._process(1.3/rate)
        verify(is_equal_approx(v.march.clock,14.7) and v.sight.watched,"Near patrol spots concealed player at 14.7s x"+str(rate))
    v._switch(false,Vector2(-11,16))
    verify(v._enemy_visible() and not v.sight.in_woods and not v.scouting.sector_visible and not v.region.terrain_material.get_shader_parameter("watch_active"),"Leaving woodland clears both ground indicators while the patrol remains visible")
    v._switch(false,Vector2(4,34))
    _march_key(v,KEY_V)
    verify(not v.scouting.sector_visible and v.scouting.marks.is_empty() and v.scouting.exit_labels.size()==1,"No remote intel from a valley exit")
    v._switch(true,Places.ENTRY)
    verify(not v.scouting.inspecting and v.scouting.exit_labels.is_empty(),"Clear scouting when entering town")
    verify_pursuit(v)
    v.free()

const Hunt:=Atlas.ValleyMarch.Pursuit

func verify_pursuit(v:Atlas) -> void:
    # 每次从同一组可见坐标和时间出发，沿正式入口的矿外路线行军。
    for rate:float in [1.,2.]:
        v.march.hunt=Hunt.new()
        v.march.paused=false
        v.march.rate=1.
        v._start_pursuit()
        var a:=v.march.hunt
        var contacts:=v.march.contacts
        verify(a.state==Hunt.State.CHASE and v.sight.watched and a.last_seen==v.player,"Confirm visible target from patrol")
        verify(not v.path.is_empty() and not v.march.choosing and not is_finite(v.march.contact_in()),"No schedule prediction during pursuit")
        verify(not v.sight.in_woods and v.scouting.inspecting and not v.scouting.sector_visible,"Scout during road pursuit without a cone")
        _march_key(v,KEY_V)
        verify(not v.scouting.sector_visible and not v.region.terrain_material.get_shader_parameter("watch_active"),"Pursuit alone does not draw field warnings")
        _frozen(v,"Pursuit starts paused")
        v.march.rate=rate
        _march_key(v,KEY_P)
        var legal:=true
        var lost_at:=Vector2.INF
        var scanned:=false
        var returned:=false
        var resumed:=false
        var last:=a.pos
        var fresh_track:=false
        for tick in 440:
            v._advance_region(.05/rate)
            var cell:=Atlas.Terrain.cell(a.pos)
            if not v.travelers_nav.valid(cell) or last.distance_to(a.pos)>.28: legal=false
            last=a.pos
            if not a.prints.is_empty() and a.prints[-1].x>v.march.hostile.a.x+1.: fresh_track=true
            if a.state==Hunt.State.SEARCH:
                if not lost_at.is_finite(): lost_at=a.last_seen
                if lost_at!=a.last_seen: legal=false
                if a.pos.distance_to(lost_at)<.4 and v.player.distance_to(lost_at)>10.: scanned=true
            elif a.state==Hunt.State.RETURN:
                returned=true
            elif a.state==Hunt.State.PATROL:
                resumed=a.pos.is_equal_approx(a.home)
                break
        verify(legal and fresh_track,"Pursuer stays on walkable ground with real tracks and no teleport")
        verify(scanned and returned and resumed and v.march.contacts==contacts,"Search last observation, fail to find escaped player, resume patrol")
        v._process(.4/rate)
        var expected:=Atlas.ValleyMarch.at(v.march.hostile,v.march.clock-a.delay)
        verify(a.pos.is_equal_approx(expected) and a.pos!=a.home,"Resume on shifted schedule")
        verify(not v._enemy_visible() and not v.scouting.sector_visible,"No remote patrol overlay after return")
        var patrol:=v.march.hostile
        var speed:float=patrol.a.distance_to(patrol.b)/patrol.seconds
        var target:=a.pos+a.facing*(v.march.REACH+speed)
        var hit:=v.march._crossing(target,target,v.march.clock,2.)
        v._advance_region(1./rate)
        verify(is_equal_approx(hit,1.) and is_equal_approx(target.distance_to(a.pos),v.march.REACH),"Forecast after pursuit matches the actual next contact")
    for stay in [true,false]:
        v.march.hunt=Hunt.new()
        v.march.paused=false
        v.march.rate=1.
        v._start_pursuit()
        var contacts:=v.march.contacts
        _march_key(v,KEY_P)
        if stay:
            _march_key(v,KEY_SPACE)
        else:
            v._process(4.3)
            verify(v.march.hunt.state==Hunt.State.SEARCH,"Crossing bridge breaks sight")
            v.travel(Vector2(0,9))
            v._process(.65)
            verify(v.march.hunt.state==Hunt.State.CHASE and v.sight.watched,"Returning towards patrol reacquires target")
        for step in 80:
            v._process(.05)
            if v.march.contacts!=contacts: break
        verify(v.march.contacts==contacts+1 and v.march.hunt.state==Hunt.State.RETURN,"One contact ends chase")
        if not stay: verify(v.march.holding>0. and not v.path.is_empty(),"Caught on the road briefly yields without losing orders")
        v._process(1.)
        verify(v.march.contacts==contacts+1,"No immediate recontact")

func verify_valley_sight() -> void:
    var v:Atlas=Scene.instantiate()
    root.add_child(v)
    v.set_process(false)
    var nav:=v.travelers_nav
    var land:=nav.terrain
    var start:=Places.START
    var mill:Vector2=Places.REGION.mill[2]
    var woods:=Vector2(-15,18)
    var fast:=nav.route(start,mill)
    var short:=nav.route(start,mill,true)
    verify(not fast.is_empty() and fast!=short and nav.route(start,mill)==fast,"Shortest does not change the next fastest path")
    verify(land.kind_at(start)==Atlas.Terrain.Kind.ROAD and land.kind_at(woods)==Atlas.Terrain.Kind.WOOD,"Use real road and canopy cells")
    for z:float in v.region.BRIDGES:
        var deck:=Vector2(v.region._river_center(z),z)
        verify(land.kind_at(deck)==Atlas.Terrain.Kind.BRIDGE and land.speed_to(deck)==land.speed_to(start),"Bridge continues road speed")
    verify(land.speed_to(start)>land.speed_to(Vector2(0,5)) and land.speed_to(Vector2(0,5))>land.speed_to(woods),"Road, meadow, woods actual speed order")
    verify(not v.camera.has_node("ValleyFog") and v.hud.markers.has("village"),"Distant landmarks stay readable without a scouting overlay")
    verify(v.hud.parties.size()==1 and v._enemy_visible(),"Only nearby outlaws are shown at the crossroads")
    var unknown:=Vector2(17,-5)
    verify(v.sight.state(unknown)==Atlas.Sight.UNKNOWN,"East bank starts unexplored")
    v.tracking=false
    v.target=Vector3(17,0,-5)
    v._process(.01)
    verify(v.sight.state(unknown)==Atlas.Sight.UNKNOWN and not v.rivals[1].visible and v.hud.markers.has("village"),"Camera pan shows the village without revealing its patrol")
    v.travel(Vector2.ZERO,"mill")
    var duration:=v.march.remaining
    verify(not v.march.choosing and duration<v.march.duration(start,short),"Fastest road misses patrol and beats cross-country time")
    verify(_route_length(start,fast)>_route_length(start,short),"Faster road is physically longer")
    v._process(duration+.04)
    verify(v.player==mill and v.hud.dialog=="mill" and absf(v.march.clock-duration-.01)<.002 and v.march.contacts==0,"Actual road arrival matches prediction with a long frame")
    v._action("cancel")
    v.travel(woods)
    var forest_time:=v.march.remaining
    var begin:=v.march.clock
    v._process(forest_time+.02)
    verify(v.player==woods and absf(v.march.clock-begin-forest_time-.02)<.00001 and absf(v.sight.still-.02)<.00001 and v.sight.in_woods,"Forest movement consumes the estimated cost")
    verify(v.sight.radius<Atlas.Sight.RANGE and not v.sight.concealed,"Woodland restricts vision before concealment")
    # 独立重放同一段林地行军，不能把上次追来的劫匪也带到新起点。
    for frame_count in [1,7,41]:
        v.march.hunt=Atlas.ValleyMarch.Pursuit.new()
        v.march.clock=7.
        v._switch(false,Vector2(-14,18))
        v.travel(woods)
        var trip:=v.march.remaining
        var departure:=v.march.clock
        for frame in frame_count: v._process((trip+.073)/frame_count)
        verify(v.player==woods and absf(v.march.clock-departure-trip-.073)<.00001 and absf(v.sight.still-.073)<.00001,"Unused frame time counts as standing in woods "+str(frame_count))
    var same_cell:=v.march.clock
    v.travel(woods)
    v._process(.08)
    verify(v.path.is_empty() and absf(v.march.clock-same_cell-.08)<.000001 and absf(v.sight.still-.153)<.00001,"Clicking current cell keeps time and cover")
    v._march_action("pause")
    v._process(4.)
    verify(not v.sight.concealed,"Paused time cannot finish hiding")
    v._march_action("pause")
    v._process(Atlas.Sight.COVER_TIME+.1)
    verify(v.sight.concealed and not v.sight.watched,"Standing still inside woods grants cover")
    v.travel(Vector2(-14,18))
    v._process(.05)
    verify(not v.sight.concealed,"Moving breaks concealment")
    var scout:=Atlas.Sight.new(land)
    var nearby:=Vector2(-14,14)
    scout.update(woods,0.,true,nearby,Vector2.DOWN)
    verify(scout.watched,"Outlaw can spot the moving party on the forest edge")
    scout.update(woods,Atlas.Sight.COVER_TIME,false,nearby,Vector2.DOWN)
    verify(not scout.watched and scout.sees(nearby),"Hidden party can observe the passing outlaw")
    scout.update(woods,.05,false,Vector2(-14,17),Vector2.UP)
    verify(scout.watched,"Close contact reveals the hidden party")
    scout.update(Vector2(-15,15),0.,true,nearby,Vector2.DOWN)
    verify(scout.sees(Vector2(-15,17)) and not scout.sees(Vector2(-15,23)) and scout.sees(Vector2(-7,15)),"Trees occlude the far side but not equally distant open ground")
    v.march.clock=0.
    v.march.hunt=Atlas.ValleyMarch.Pursuit.new()
    v._switch(false,Vector2(5,9))
    v.travel(Vector2.ZERO,"mill",true)
    verify(v.sight.state(mill)==Atlas.Sight.MEMORY and not v._enemy_visible(),"Exploration memory persists without live intelligence")
    verify(v.hud.intercept==Vector2.INF and v.hud.alternate.is_empty() and not v.march.choosing and not v.rivals[2].visible and not is_finite(v.march.contact_in()),"Out-of-sight patrol hides sprite, timing, intercept, and alternate path")
    v._march_action("speed")
    v._process(3.)
    verify(v.march.choosing and v.march.clock<2. and v._enemy_visible() and v.hud.intercept.is_finite() and v.march.contacts==0,"Discover and stop before contact even at 2x with a long frame")
    v._switch(true,Places.ENTRY)
    verify(v.hud.parties.is_empty(),"Town has no regional flags")
    v.free()
    verify_scouting()

func _route_length(p:Vector2,points:PackedVector2Array) -> float:
    var distance:=0.
    for q in points:
        distance+=p.distance_to(q)
        p=q
    return distance

func verify_march() -> void:
    verify_valley_sight()
    var timing:=Atlas.ValleyMarch.new()
    var short_trip:=PackedVector2Array([Vector2(-14,16)])
    timing.clock=16.
    var start:=Vector2(-14,14.5)
    verify(not is_finite(timing._delay(start,short_trip,timing.clock)),"Cannot wait in the path of an approaching patrol")
    for order: String in ["wait","detour","direct"]:
        var valley: Atlas=Scene.instantiate() as Atlas
        root.add_child(valley)
        valley.set_process(false)
        await verify_mill_order(valley,order)
        if order=="direct":
            valley._action("cancel")
            verify_crossing(valley)
        valley.free()
    # 磨坊位于劫匪视距内，验证无干扰的周期巡逻时从远处观察。
    var observer:Atlas=Scene.instantiate()
    root.add_child(observer)
    observer.set_process(false)
    verify_patrols(observer)
    observer.free()

func _march_key(valley: Atlas,code: Key) -> void:
    var key: InputEventKey=InputEventKey.new()
    key.pressed=true
    key.keycode=code
    valley._unhandled_input(key)

func _positions(valley: Atlas) -> PackedVector2Array:
    var points: PackedVector2Array=[]
    for unit: Node3D in valley.rivals:
        points.append(Vector2(unit.position.x,unit.position.z))
    return points

func _frozen(valley: Atlas,reason: String) -> void:
    var soldiers: PackedVector2Array=_positions(valley)
    var clock_before: float=valley.march.clock
    var wait_before: float=valley.march.holding
    var player: Vector2=valley.player
    valley._process(.36)
    verify(valley.march.clock==clock_before and valley.march.holding==wait_before and player==valley.player and soldiers==_positions(valley),reason)

func verify_mill_order(valley: Atlas,order: String) -> void:
    var mill: Vector2=Places.REGION.mill[2]
    var route: PackedVector2Array=valley.travelers_nav.route(Places.START,mill,true)
    verify(valley.march.clock==0. and valley.march.rate==1. and not valley.march.paused and valley.march.contacts==0,"New march "+order)
    valley.travel(Vector2.ZERO,"mill",true)
    verify(valley.march.choosing and valley.march.danger.is_finite(),"Forecast mill encounter "+order)
    _frozen(valley,"Forecast freezes player and all patrols "+order)
    var bypass: PackedVector2Array=valley.march.bypass.duplicate()
    verify(not bypass.is_empty() and bypass[-1]==mill and bypass!=route,"Alternative path to the same mill "+order)
    verify(valley.hud.intercept.is_finite() and not valley.hud.alternate.is_empty(),"Map previews encounter and bypass "+order)
    verify(valley.travelers_nav.route(Places.START,mill,true)==route,"Preview restores the normal navigation grid "+order)
    if order=="wait":
        _march_key(valley,KEY_ESCAPE)
        verify(not valley.march.choosing and valley.path.is_empty() and valley.destination=="" and valley.march.danger==Vector2.INF,"Cancel risk and abandon route")
        _march_key(valley,KEY_P)
        valley.travel(Vector2.ZERO,"mill",true)
        verify(valley.march.paused and valley.march.choosing,"Forecast still available while manually paused")
    var expected: float=valley.march.direct_seconds()
    var uninterrupted:=valley.march.remaining
    var pursued:=false
    var delay: float=valley.march.wait_seconds
    if order=="detour": expected=valley.march.bypass_seconds
    if order=="wait": expected=valley.march.remaining+delay
    # 点正式面板，确保底板和标签不会抢走按钮事件。
    await process_frame
    await process_frame
    for id: String in ["wait","detour","direct","speed","pause"]:
        var index:=valley.hud.actions.find(id)
        verify(index>=0 and valley.hud.hit(valley.hud.targets[index].get_center())==id,"HUD button reachable "+id)
    var selection:=valley.hud.actions.find(order)
    if selection<0: return
    var click:=InputEventMouseButton.new()
    click.button_index=MOUSE_BUTTON_LEFT
    click.pressed=true
    click.position=valley.hud.targets[selection].get_center()
    valley._unhandled_input(click)
    verify(not valley.march.choosing,"Commit mill order "+order)
    if order=="wait":
        verify(valley.march.paused and delay>0. and valley.march.holding==delay,"Wait preserves manual pause")
        _frozen(valley,"Paused wait consumes no time")
        _march_key(valley,KEY_P)
        var remaining: float=valley.march.holding
        if not is_finite(remaining):
            verify(false,"No finite mill departure")
            return
        var here: Vector2=valley.player
        valley._process(remaining*.5)
        verify(valley.player==here and valley.march.holding>0. and is_equal_approx(valley.march.holding,remaining*.5) and valley.march.clock>0.,"Patrol advances before player departs")
    elif order=="detour":
        verify(valley.path==bypass and valley.march.holding==0.,"Detour uses preview without waiting")
        valley._process(.1)
        verify(valley.player!=Places.START,"Detour starts immediately")
    var yielded: bool=false
    var nearest: float=INF
    var hostile: int=Places.PATROLS.find(valley.march.hostile)
    if hostile<0 or hostile>=valley.rivals.size():
        verify(false,"Missing hostile party")
        return
    for frame: int in 600:
        var previous: Vector2=valley.player
        valley._process(.05)
        var rival: Vector3=valley.rivals[hostile].position
        nearest=minf(nearest,valley.player.distance_to(Vector2(rival.x,rival.z)))
        if not pursued and valley.march.hunt.state==Hunt.State.CHASE:
            pursued=true
            verify(not valley.march.danger.is_finite() and not is_finite(valley.march.contact_in()),"Pursuit cancels static stop "+order)
            if order=="direct": expected=uninterrupted
        if valley.march.contacts>0 and valley.player==previous and valley.player!=mill:
            yielded=true
        var eta:=expected+float(valley.march.contacts)
        if absf(valley.march.clock+valley.march.direct_seconds()-eta)>.003:
            verify(false,"March ETA reflects the actual pursuit delay once "+order)
            break
        if valley.hud.dialog!="" or valley.march.choosing: break
    verify(pursued,"Moving through open ground triggers pursuit "+order)
    var contact_count:=0 if order=="detour" else 1
    verify(absf(valley.march.clock-expected-contact_count)<.051,"Terrain travel, waiting and one second per catch "+order)
    verify(valley.hud.dialog=="mill" and valley.player==mill and valley.path.is_empty(),"Reach mill after "+order)
    verify((nearest<=Atlas.ValleyMarch.REACH)==(contact_count==1),"Contact requires the actual outlaw to be in reach "+order)
    verify(valley.march.contacts==contact_count and yielded==(contact_count==1),"Wait avoids the patrol line but only the wider detour evades pursuit "+order)
    verify(not valley.march.choosing and valley.march.holding==0.,"No unresolved orders on arrival "+order)

func verify_patrols(valley: Atlas) -> void:
    verify(valley.rivals.size()==4 and valley.rivals.size()==Places.PATROLS.size(),"Four patrols on the valley map")
    if valley.rivals.size()!=Places.PATROLS.size(): return
    var starts: Dictionary={}
    var ends: Dictionary={}
    var invalid: Dictionary={}
    var synced: bool=true
    var period: float=0.
    for patrol: Dictionary in Places.PATROLS:
        period=maxf(period,2.*patrol.seconds)
    var beginning: float=valley.march.clock
    valley._march_action("speed")
    verify(valley.march.rate==2.,"Fast march enabled")
    for frame: int in ceili(period*20.):
        valley._process(.025)
        var points: PackedVector2Array=_positions(valley)
        for i: int in points.size():
            var patrol: Dictionary=Places.PATROLS[i]
            var p: Vector2=points[i]
            var origin: Vector2=patrol.a
            var expected: Vector2=origin.lerp(patrol.b,pingpong(valley.march.clock/patrol.seconds,1.))
            if p.distance_to(expected)>.001: synced=false
            if p.distance_to(patrol.a)<.10: starts[i]=true
            if p.distance_to(patrol.b)<.10: ends[i]=true
            if not Places.clear(p,false) or not valley.region.walkable(p): invalid[i]=p
    verify(synced,"Visible patrols follow the same clock")
    verify(is_equal_approx(valley.march.clock-beginning,period),"Twice the patrol time at 2x")
    valley._march_action("speed")
    verify(valley.march.rate==1.,"Normal speed restored")
    for i: int in valley.rivals.size():
        verify(starts.has(i) and ends.has(i),"Patrol visits both ends "+Places.PATROLS[i].id)
        verify(not invalid.has(i),"Blocked patrol position "+Places.PATROLS[i].id+" "+str(invalid.get(i)))

func _follow_region(valley: Atlas,goal: Vector2) -> void:
    for frame: int in 900:
        if valley.march.choosing: valley._march_action("wait")
        valley._process(.05)
        if valley.player==goal or valley.hud.dialog!="": break
    verify(valley.player==goal and not valley.march.choosing,"Regional route to "+str(goal))

func verify_crossing(valley: Atlas) -> void:
    var z: float=valley.region.BRIDGES[0]
    var center: float=valley.region._river_center(z)
    var west: Vector2=Vector2(roundf(center)-6,z)
    var east: Vector2=Vector2(roundf(center)+6,z)
    valley.travel(west)
    _follow_region(valley,west)
    valley.travel(east)
    valley._process(.16)
    var stopped: Vector2=valley.player
    _march_key(valley,KEY_SPACE)
    valley._process(.23)
    verify(stopped!=west and stopped==valley.player and valley.path.is_empty() and valley.destination=="","Space stops active march")
    _march_key(valley,KEY_P)
    valley.travel(west)
    valley.travel(east)
    verify(valley.march.paused and not valley.path.is_empty() and valley.path[-1]==east,"Redirect during pause")
    _frozen(valley,"A new destination cannot resume the clock")
    _march_key(valley,KEY_P)
    var on_bridge: bool=false
    var passable: bool=true
    for frame: int in 160:
        valley._process(.025)
        if absf(valley.player.x-center)<.15 and absf(valley.player.y-z)<1.: on_bridge=true
        if not valley.region.walkable(valley.player): passable=false
        if valley.path.is_empty(): break
    verify(on_bridge and passable and valley.player==east,"Walk across the bridge without entering the river")
    valley.travel(Vector2.ZERO,"city")
    _follow_region(valley,Places.REGION.city[2])
    verify(valley.hud.dialog=="city","City gate dialog remains reachable")
    if valley.hud.dialog!="city": return
    valley._action("confirm")
    valley.travel(Vector2.ZERO,"gate")
    valley._process(.4)
    verify(valley.inside and valley.player!=Places.ENTRY and not valley.march.choosing and valley.hud.dialog=="","Street movement cannot trigger a regional choice")

func arrive(key: String) -> void:
    host.travel(Vector2.ZERO,key)
    for i in 950:
        if not host.inside and host.march.choosing: host._march_action("wait")
        host._process(1.0/30)
        if host.path.is_empty(): break
    if host.inside and host.room==key:
        verify(host.indoor_cast.visible and not host.town.visible,"Entered "+key)
        var staff_floor: Rect2=G.PLATFORM if key=="guild" else Atlas.Plan.DAIS
        verify(not _valid(host.room_nav,staff_floor.get_center()),"Block staff area "+key)
        if key=="guild":
            verify_guild_layout()
            host._toggle_map()
            verify(host.interior.vault.visible and not host.overview,"Restore ceiling after plan")
        else:
            for id: String in host.stops:
                var center:=Atlas.Plan.hit_bounds(key,id).get_center()
                verify(host._pick(host.camera.unproject_position(center))==id,"Pick fixture "+key+"/"+id)
                verify(not host.room_nav.route(host.player,host.stops[id][1]).is_empty(),"Reach "+key+"/"+id)
        var stop:="notices" if key=="guild" and host.book.stage==Journey.Stage.AVAILABLE else "serve"
        host.travel(Vector2.ZERO,stop)
        host._process(4)
        if key=="guild":
            verify(host.hud.dialog==stop,"Reached "+stop)
            return
    verify(host.hud.dialog==key,"Reached "+key)

func visit(key: String) -> void:
    arrive(key)
    if host.hud.dialog=="notices":
        host._action("board_delivery")
        verify(host.book.stage==Journey.Stage.AVAILABLE and host.hud.dialog=="notices","阅读送货详情尚未接取")
    host._action("confirm")
    if host.room!="":
        host.travel(Vector2.ZERO,"exit")
        host._process(4)
        verify(host.room=="" and host.player==Places.TOWN[key][2],"Return to "+key+" threshold")

func run() -> void:
    await verify_march()
    host = Scene.instantiate() as Atlas
    root.add_child(host)
    current_scene=host
    host.set_process(false)
    for arg: String in OS.get_cmdline_user_args():
        if arg.begins_with("--layout-dir="):
            layout_dir=arg.trim_prefix("--layout-dir=")
    for key: String in ["exit","gate"]:
        host.hud.register_target(key,Rect2(40,30,160,40))
        host.hud.register_target(key,Rect2(590,340,115,40))
        verify(host.hud.hit(Vector2(80,45))==key and host.hud.hit(Vector2(630,360))==key,"Pin and button both active "+key)
        host.hud.clear_targets()
    host.hud.panels.append(Rect2(23,22,310,87))
    var click := InputEventMouseButton.new()
    click.button_index=MOUSE_BUTTON_LEFT
    click.position=Vector2(85,85)
    click.pressed=true
    host._unhandled_input(click)
    verify(host.hud.hit(click.position)=="blocked" and host.path.is_empty(),"Status panel never issues movement")
    verify(host.player==Places.START and not host.inside,"Default start outside")
    verify(host.rivals.size()==4 and host.travelers._soldiers.size()==5,"One visual per party")
    for id: String in Places.REGION:
        var site: Vector3 = Places.REGION[id][1]
        verify(host._pick(host.camera.unproject_position(site+Vector3.UP*2))==id,"Pick structure "+id)
    host.travel(Vector2(-5,13))
    host._process(.17)
    verify(host.player!=Places.START and host.travelers.hero.poses==host.travelers.moving,"Leave road")
    host.travel(Vector2(4,12))
    verify(host.path[-1]==Vector2(4,12),"Change course")
    host._stop()
    var stopped := host.player
    host._process(.41)
    verify(stopped==host.player and host.travelers.hero.poses==host.travelers.idle,"Stop and idle")
    for z: float in host.region.BRIDGES:
        var center := host.region._river_center(z)
        var crossing := host.travelers_nav.route(Vector2(roundf(center)-6,z),Vector2(roundf(center)+6,z))
        verify(not crossing.is_empty() and crossing.size()<28,"Cross bridge "+str(z))
        verify(not host.region.walkable(Vector2(host.region._river_center(z+4),z+4)),"River bank blocks crossing")
    var grove := host.region.tree_roots[0]
    verify(not host.region.walkable(grove),"Tree roots exclude walkers")
    verify(not Places.clear(Vector2(13,11),true) and not Places.clear(Vector2(-9,11.5),true),"Planters and tree beds")
    arrive("city")
    host._action("quick_market")
    host._action("confirm")
    verify(host.book.coins==52 and host.book.rations==7 and not host.inside,"Gate service")
    visit("city")
    verify(host.inside and not host.region.visible and host.town.visible,"Enter square")
    verify(host.town.get_node("Residences").DISTRICT.size()==Places.HOMES.size(),"Each lot has a house type")
    for lot: Vector2 in Places.HOMES:
        var corner:=Vector2(absf(lot.x),absf(lot.y-5))+Places.HOUSE_HALF
        verify((corner/Vector2(47,39)).length()<.95,"Lot clear of curtain wall "+str(lot))
        var plot:=Rect2(lot-Places.HOUSE_HALF,Places.HOUSE_HALF*2)
        for obstacle: Rect2 in Places.obstacles():
            if obstacle!=plot and obstacle.intersects(plot):
                verify(false,"Overlapping lot "+str(lot)+" with "+str(obstacle))
    for unit in host.residents._soldiers:
        var clear_route:=true
        for step in 13:
            var p: Vector3=unit.start+unit.patrol*step/12.0
            if not Places.clear(Vector2(p.x,p.z),true): clear_route=false
        verify(clear_route,"Resident passes through scenery "+str(unit.start))
    for id: String in Places.TOWN:
        var path := host.streets.route(Places.ENTRY,Places.TOWN[id][2])
        verify(not path.is_empty(),"Accessible "+id)
        verify(Array(path).all(func(p: Vector2) -> bool: return Places.clear(p,true)),"Clear street "+id)
    for area: String in Places.NEIGHBORHOODS:
        verify(not host.streets.route(Places.ENTRY,Places.NEIGHBORHOODS[area][2]).is_empty(),"Walk to "+area)
    for z: float in Places.CROSSINGS:
        var crossing := host.streets.route(Vector2(17,z),Vector2(27,z))
        verify(not crossing.is_empty() and crossing.size()<24,"Walk across bridge "+str(z))
        verify(not Places.clear(Vector2(22,z-3),true),"Canal is solid away from bridge")
    visit("guild")
    verify(host.book.stage==Journey.Stage.ACCEPTED,"Take contract")
    visit("gate")
    verify(not host.inside and host.player==Places.REGION.city[2],"Return to exit")
    visit("mill")
    verify(host.book.stage==Journey.Stage.COLLECTED,"Collect parcel")
    visit("city")
    visit("guild")
    verify(host.book.stage==Journey.Stage.PAID and host.book.coins==87,"Deliver")
    visit("guild")
    verify(host.book.coins==87,"No duplicate reward")
    visit("forge")
    visit("forge")
    verify(host.book.honed and host.book.coins==75,"One sharpening")
    visit("herbs")
    visit("market")
    host.travel(Vector2.ZERO,"meal")
    host._process(16)
    verify(host.room=="guild" and host.destination=="meal","Dining via the guild door")
    host._process(.25)
    verify(host.town.get_node("Guild/AdventurersGuild").is_visible_in_tree() and not host.interior.visible,"Keep roof on street during entry")
    verify(host.crossing==Atlas.Threshold.ENTER and host.player.y>G.FRONT and host.player.y<0 and host.active.hero.global_position.y<G.FLOOR,"Climbing the steps before lunch")
    host._process(.43)
    verify(host.crossing==Atlas.Threshold.ENTER and host.interior.visible and not host.town.visible,"Pass inside before the walk ends")
    var body:=host.active.hero.global_position+Vector3.UP*.85
    verify(host.camera.is_position_in_frustum(body) and host.hud.door_fade<.25,"Follow through the doorway")
    host._process(6)
    verify(host.hud.dialog=="meal" and host.player.is_equal_approx(host.stops.meal[1]),"Meal beside the dining table")
    var staff:=host.company
    verify_guild_cast()
    verify(staff.tray.visible and staff.tray.get_parent()==staff.keeper,"Service tray travels to table")
    verify(is_equal_approx(staff.keeper.position.z,G.SERVE_MEAL.y) and staff.keeper.position.x-host.player.x>1. and staff.keeper.poses==staff.rest,"Table service arrives")
    verify(not _valid(host.room_nav,G.WAITER),"Reserve staff movement beside table")
    verify(not _valid(host.room_nav,G.KITCHEN.get_center()) and not _valid(host.room_nav,G.POST.get_center()),"Block kitchen and timber post")
    verify(not host.room_nav.route(G.STOPS.dine[1],G.STOPS.notices[1]).is_empty(),"Cross from table to board")
    verify(not host.room_nav.route(G.STOPS.dine[1],G.STOPS.meal[1]).is_empty(),"Cross dining area")
    host._action("confirm")
    host.travel(Vector2.ZERO,"notices")
    host._process(6)
    verify(host.hud.dialog=="notices" and host.book.stage==Journey.Stage.PAID,"Quest board after lunch")
    host._process(.13)
    verify(not staff.tray.visible,"Empty return trip")
    verify(staff.keeper.poses==staff.walk and staff.keeper.position.z<G.SERVE_MEAL.y,"Staff return after service")
    host._action("cancel")
    host.travel(Vector2.ZERO,"dine")
    host._process(5)
    verify(host.hud.dialog=="meal","Eat at a table without changing rooms")
    verify(staff.tray.visible,"Carry order to second table")
    verify(is_equal_approx(staff.keeper.position.z,G.SERVE_COMMON.y),"Serve second table in the same aisle")
    host._action("cancel")
    verify_hall_views()
    host._process(4)
    verify(host.room=="" and host.player==Places.TOWN.guild[2],"Leave through the guild door")
    verify(host.company==null and not is_instance_valid(staff.keeper),"Guild staff removed on exit")
    verify(host.town.get_node("Guild/AdventurersGuild").is_visible_in_tree() and host.residents.hero.visible and not host.indoor_cast.visible,"Restore exterior and street party")
    verify(host.book.coins==56 and host.book.potions==1 and host.book.rations==12,"Town purchases")
    var hunt_flow := preload("res://tests/atlas_hunt_flow.gd").new()
    await hunt_flow.run(host, verify)
    print("ATLAS checks=",count," errors=",errors.size())
    quit(0 if errors.is_empty() else 1)

func verify_hall_views() -> void:
    var pose:=host.camera.transform
    var fov:=host.camera.fov
    var pressed:=InputEventKey.new()
    pressed.pressed=true
    pressed.keycode=KEY_V
    for i in Atlas.Interior.Vault.VIEWS.size():
        host._unhandled_input(pressed)
        verify(host.hall_view==i+1 and host.interior.vault.visible and host.hud.hall_view!="","Enclosed view "+str(i))
        verify(not host.active.hero.visible,"First-person tour "+str(i))
        for actor: Node3D in host.guests:
            var distance:=host.camera.global_position.distance_to(actor.global_position+Vector3.UP*1.04)
            verify(not actor.visible or distance>2.08,"No guest in tour lens "+str(i))
    pressed.keycode=KEY_ESCAPE
    host._unhandled_input(pressed)
    verify(host.active.hero.visible and host.guests.all(func(actor: Node3D) -> bool: return actor.visible),"Restore player and guests on tour exit")
    verify(host.camera.transform.is_equal_approx(pose) and is_equal_approx(host.camera.fov,fov) and host.interior.vault.visible,"Restore enclosed walk camera after indoor views")
    verify(G.BOARD.size.y>G.BOARD.size.x and G.DESK.size.x>G.DESK.size.y,"Notice wall at right angles to windows")
    verify(Atlas.Interior.Vault.VIEWS.size()==9,"Hall and gallery views")
    for view: Array in Atlas.Interior.Vault.VIEWS:
        var eye: Vector3=view[1]
        var foot:=Vector2(eye.x,eye.z)
        var local_y:=eye.y-G.FLOOR
        verify(local_y>G.floor_height(foot,local_y>G.RAIL_LEVEL) and local_y<G.EAVES and G.INSIDE.has_point(foot),"Inside shell "+view[0])
    verify(host.stops.has("bar") and not host.stops.has("work") and not host.stops.has("archive") and not host.stops.has("table"),"No obsolete guild stops")
    pressed.keycode=KEY_M
    host._unhandled_input(pressed)
    verify(host.overview and not host.interior.vault.visible,"M opens plan")
    var lower: Vector2=G.STOPS.serve[1]
    var low:=Vector3(lower.x,G.FLOOR,lower.y)
    verify(host._ground(host.camera.unproject_position(low)).is_equal_approx(lower),"Pick reception beneath floor")
    host._toggle_floor()
    var high:=low+Vector3.UP*G.RAIL_LEVEL
    verify(host._ground(host.camera.unproject_position(high)).is_equal_approx(lower),"Pick corridor directly above reception")
    verify(host.hud.upper_map and not host.indoor_cast.hero.visible,"Hide lower-floor hero when inspecting upper plan")
    host._toggle_floor()
    for step in G.STAIR_TREADS:
        var slab:=G.step_slab(step)
        var point:=slab.get_center()
        point.y=slab.end.y+G.FLOOR
        var click:=host._ground(host.camera.unproject_position(point))
        verify(click.distance_to(Vector2(point.x,point.z))<.01,"Pick tread "+str(step))
    verify(G.TIE-.22-G.RAIL_LEVEL>survey.section.agent_height,"Upper floor headroom")
    verify(not _valid(host.upper_nav,Vector2(G.AXIS,G.EDGE)),"No crossing the corridor windows")
    host.travel(Vector2.ZERO,"serve")
    host._process(9.)
    verify(host.hud.dialog=="serve" and host.player.is_equal_approx(G.STOPS.serve[1]),"Reach registration counter")
    verify(not host.overview and host.interior.vault.visible,"Walking closes plan")
    host._action("cancel")
    host.travel(Vector2.ZERO,"bar")
    host._process(9.)
    verify(host.hud.dialog=="bar" and G.floor_height(host.player)==0.,"Taproom on ground floor")
    host._action("cancel")
    var face:=host.company.attendants["bar"].global_position+Vector3.UP*1.1
    verify(host._pick(host.camera.unproject_position(face))=="bar","Indoor taproom attendant")
    host._view(6)
    verify(not host.active.hero.visible,"Player clears the taproom camera")
    host._view(0)
    verify(host.active.hero.visible,"Restore player on return to walking")
    pressed.keycode=KEY_4
    host._unhandled_input(pressed)
    verify(host.destination=="master","Shortcut goes upstairs")
    # 在休息台中途改道，验证不会因上下层平面重叠而跳层。
    for frame in 600:
        host._process(1./60.)
        if is_equal_approx(host._focus().y,2.04): break
    verify(host.upper_floor and is_equal_approx(host._focus().y,2.04),"Reached intermediate landing")
    host.travel(Vector2.ZERO,"notices")
    verify(host.destination=="notices" and not host.path.is_empty(),"Reroute on landing")
    for frame in 600:
        host._process(1./60.)
        if host.path.is_empty(): break
    verify(not host.upper_floor and host.hud.dialog=="notices","Turn back from stair to the board")
    host._action("cancel")
    host.travel(Vector2.ZERO,"master")
    _walk_stairs(true)
    verify(host.hud.dialog=="master" and host.player.is_equal_approx(G.STOPS.master[1]) and host.upper_floor,"Reach chair through office door")
    var office:=host.interior.get_node("GuildHall/Council")
    verify(office.get_node("Files").is_visible_in_tree() and office.get_node("Divider").visible and office.get_node("LowWalls").visible,"Cut away near walls only for office follow camera")
    verify(host.interior.vault.get_node("Roof").is_visible_in_tree() and office.get_node("Ceiling").is_visible_in_tree() and not host.town.visible,"Upstairs indoors")
    var boss:=host.company.attendants["master"].global_position+Vector3.UP*1.1
    verify(host._pick(host.camera.unproject_position(boss))=="master","Indoor guildmaster")
    host._action("cancel")
    host._view(8)
    verify(not office.get_node("Files").visible and office.get_node("ArchiveWall").visible and office.get_node("Screen").visible and office.get_node("Ceiling").visible,"Restore corridor and office walls in enclosed view")
    host._view(0)
    host._toggle_map()
    verify(host.hud.upper_map and host.active.hero.visible and host.hud.markers.has("council"),"Upper plan opens on current floor")
    host.travel(Vector2.ZERO,"council")
    host._process(5.)
    verify(host.hud.dialog=="council" and host.player.is_equal_approx(G.STOPS.council[1]) and G.floor_height(host.player,host.upper_floor)==G.RAIL_LEVEL,"Upper meeting room reached via corridor")
    verify_contracts()
    var order:=Journey.new()
    order.transact("bar")
    verify(order.coins==58 and order.stage==Journey.Stage.AVAILABLE,"Bar purchase independent from quests")
    host._action("cancel")
    host.travel(Vector2.ZERO,"exit")
    _walk_stairs(false)

func verify_contracts() -> void:
    for source: String in ["master","notices"]:
        var book:=Journey.new()
        book.transact("serve")
        verify(book.stage==Journey.Stage.AVAILABLE,"Registration is not a contract")
        book.transact(source)
        verify(book.stage==Journey.Stage.ACCEPTED,"Independent contract via "+source)
        book.transact("mill")
        book.transact("notices")
        book.transact("master")
        verify(book.stage==Journey.Stage.COLLECTED and book.coins==60,"Delivery requires reception")
        book.transact("serve")
        book.transact("serve")
        verify(book.stage==Journey.Stage.PAID and book.coins==95,"Single desk payout via "+source)

func _walk_stairs(up: bool) -> void:
    var seen: Dictionary={}
    var previous:=G.floor_height(host.player,host.upper_floor)
    var continuous:=true
    for frame in 900:
        host._process(1./60)
        if host.crossing==Atlas.Threshold.EXIT or host.path.is_empty(): break
        var y:=host.active.hero.global_position.y-G.FLOOR-.095
        if not is_equal_approx(y+.1,G.floor_height(host.player,host.upper_floor)+.1): continuous=false
        if absf(previous-y)>.171: continuous=false
        if G.STAIR.has_point(host.player):
            seen[roundi(y/.17)]=true
        previous=y
    verify(host.upper_floor==up and continuous and seen.size()==G.STAIR_TREADS,"Both directions use every tread, ascending="+str(up))

# Optional input for game-architecture/scripts/check_layout.py, never written to res://.
func _export_plans(folder: String) -> void:
    if not folder.is_absolute_path() or folder.begins_with("res://") or not DirAccess.dir_exists_absolute(folder):
        verify(false,"Missing layout output folder")
        return
    for id: String in Atlas.Plan.SERVICE:
        var floor_box:=Atlas.Plan.bounds(id)
        var solids:=_blocks(Atlas.Plan.blocks(id),floor_box,id=="guild")
        var routes: Array=[]
        var stops:=Atlas.Plan.pins(id)
        var door: Vector2=stops.exit[1]
        for stop: String in stops:
            if stop=="exit" or (id=="guild" and G.UPPER.has(stop)): continue
            var point: Vector2=stops[stop][1]
            routes.append({"id":stop,"start":[door.x,door.y],"end":[point.x,point.y]})
        var aisle:=Atlas.Plan.Guild.AISLE if id=="guild" else Rect2(-1.34,-2.5,2.68,9.5)
        var width:=Atlas.Plan.Guild.DOOR_WIDTH if id=="guild" else 2*(1.48-.14)
        var plan:={"bounds":_coords(floor_box),"cell_size":.125,"agent_width":1.0,
            "obstacles":solids,"clearances":[{"id":"aisle","rect":_coords(aisle)}],
            "passages":[{"id":"south_door","net_width":width,"required_width":1.0}],"routes":routes}
        if id=="guild":
            var r:=G.CROSS_AISLE
            plan.clearances.append({"id":"landing_crossing","rect":_coords(r)})
            var foot:=Vector2(G.STAIR.get_center().x,r.get_center().y)
            routes.append({"id":"landing","start":[G.AXIS,foot.y],"end":[foot.x,foot.y]})
            plan.cell_size=host.room_nav.step
            plan.merge(survey,true)
            _export_upper(folder)
        _write_plan(folder,id,plan)

func _export_upper(folder: String) -> void:
    var floor_box:=G.ARCADE.intersection(G.INSIDE)
    var solids:=_blocks(G.solid_footprints(true),floor_box,false)
    var routes: Array=[]
    var landing:=Vector2(G.STAIR.get_center().x,G.EDGE-1.)
    for key: String in G.UPPER:
        var point: Vector2=G.STOPS[key][1]
        routes.append({"id":key,"start":[landing.x,landing.y],"end":[point.x,point.y]})
    _write_plan(folder,"guild_upper",{"bounds":_coords(floor_box),
        "cell_size":host.upper_nav.step,"agent_width":1.,"obstacles":solids,"routes":routes})

# 建筑图以毫米为单位对齐共边。仅导出该层内界，楼梯另由剖面和逐级行走测试覆盖。
func _coords(r: Rect2) -> Array:
    return [snappedf(r.position.x,.001),snappedf(r.position.y,.001),snappedf(r.end.x,.001),snappedf(r.end.y,.001)]

func _blocks(source: Array,bounds: Rect2,ground: bool) -> Array:
    var solids: Array=[]
    for rect: Rect2 in source:
        var r:=bounds.intersection(rect)
        if not r.has_area(): continue
        if ground:
            # 禁入厨房已覆盖送餐线起点，北面库房已覆盖扶手嵌墙段。只裁这两处重合区。
            if rect==G.service_lane():
                r=Rect2(r.position.x,G.KITCHEN.end.y,r.size.x,r.end.y-G.KITCHEN.end.y)
            elif is_equal_approx(rect.size.y,G.STAIR.size.y) and rect.intersects(G.STAIR):
                for wall: Rect2 in source:
                    if wall.position==Vector2(G.WEST,G.BACK) and wall.intersects(rect):
                        r=Rect2(r.position.x,wall.end.y,r.size.x,r.end.y-wall.end.y)
        solids.append({"id":"furniture_%d"%solids.size(),"rect":_coords(r)})
    return solids

func _write_plan(folder: String,id: String,plan: Dictionary) -> void:
    var output:=FileAccess.open(folder.path_join(id+".json"),FileAccess.WRITE)
    if output==null:
        verify(false,"Cannot create "+id+" layout")
        return
    output.store_string(JSON.stringify(plan))
    output.close()

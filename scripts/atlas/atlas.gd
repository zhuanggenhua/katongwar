extends Node3D
## Scene host. Movement requests share one route even when a place is clicked.
const Places := preload("res://scripts/atlas/places.gd")
const Region := preload("res://scripts/atlas/region.gd")
const Party := preload("res://scripts/atlas/party.gd")
const Routes := preload("res://scripts/atlas/routes.gd")
const HUD := preload("res://scripts/atlas/hud.gd")
const Plan := preload("res://scripts/atlas/room_plan.gd")
const G := Plan.Guild
const GuildCamera:=preload("res://scripts/atlas/guild_camera.gd")
const Interior := preload("res://scripts/atlas/interior.gd")
const Journey := preload("res://scripts/atlas/journey.gd")
const Quarry := preload("res://scripts/atlas/valley_quarry.gd")
const HuntField := preload("res://scripts/atlas/hunt_field.gd")
@export var monster_scene: PackedScene
@export var encounter_scene: PackedScene
var quarry := Quarry.new()
var quarry_body: Node2D
var quarry_motion: AnimationPlayer
var encounter: HuntField
@export var start_in_town := false
@export var start_at_hunt := false
@export var camera: Camera3D
@export var region: Region
@export var town: Node3D
@export var travelers: Party
@export var residents: Party
@export var indoor_cast: Party
var room := ""
var interior: Interior
var room_nav: Routes
var upper_nav: Routes
var upper_floor:=false
enum Threshold { NONE, ENTER, EXIT }
var crossing:=Threshold.NONE
var overview := false
const GuildCompany:=preload("res://scripts/atlas/guild_company.gd")
var company: GuildCompany
var guests: Array[Node3D]=[]
var stops := {}
@export var hud: HUD
const ValleyMarch:=preload("res://scripts/atlas/valley_march.gd")
const Terrain:=preload("res://scripts/atlas/valley_terrain.gd")
const Sight:=preload("res://scripts/atlas/valley_sight.gd")
const Scouting:=preload("res://scripts/atlas/valley_scouting.gd")
var scouting:=Scouting.new()
var march:=ValleyMarch.new()
var sight:Sight
var book := Journey.new()
var inside := false
var player := Places.START
var active: Party
var travelers_nav: Routes
var streets: Routes
var destination := ""
var path := PackedVector2Array()
var target := Vector3.ZERO
var hall_view:=0
var field_of_view: float
var zoom := 1.0
var tracking := true
var dragging := false
var pointer := Vector2.ZERO
var rivals: Array[Node3D] = []

func _ready() -> void:
    get_viewport().msaa_3d = Viewport.MSAA_4X
    field_of_view=camera.fov
    hud.book = book
    hud.requests.leader_changed.connect(_dress_leader)
    hud.march=march
    hud.scouting=scouting
    var terrain:=Terrain.new(region)
    sight=Sight.new(terrain)
    hud.sight=sight
    quarry_body = monster_scene.instantiate() as Node2D
    quarry_body.hide()
    quarry_body.z_index = -12
    hud.get_parent().add_child(quarry_body)
    quarry_motion = quarry_body.get_node("AnimationPlayer") as AnimationPlayer
    quarry_motion.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
    travelers_nav = Routes.new(false,region.walkable,[],false,Rect2(),Terrain.STEP,terrain)
    streets = Routes.new(true,Callable())
    travelers.deploy(_surface(player),false)
    residents.deploy(Vector3(Places.ENTRY.x,.06,Places.ENTRY.y),true)
    for patrol: Dictionary in Places.PATROLS:
        var unit:=travelers.spawn(patrol.kind,_surface(patrol.a),1) as Party.Soldier
        unit.poses=travelers.patrol_walk(patrol.kind)
        unit.frame=-1
        unit.scale=Vector3.ONE*1.44
        rivals.append(unit)
    for data: Array in [["spear",G.AXIS-2.78,.73,0],["spear",G.AXIS+2.78,.73,0],["archer",Places.BOARD.get_center().x,2.96,0],
            ["guard",-7.35,4.4,1.55],["raider",7.44,9.14,0],["archer",-5.6,10.8,3],
            ["archer",3.84,5,1.9],["spear",6.1,2.96,0],["guard",-2.13,17.64,0],["spear",2.13,17.64,0]]:
        residents.spawn(data[0],Vector3(data[1],.066,data[2]),-signf(data[1]),Vector3(data[3],0,0))
    indoor_cast.deploy(Vector3(0,.09,6),true)
    for p: Vector3 in [Vector3(-14.5,0,3.15),Vector3(12,0,2.5),Vector3(27,0,5),Vector3(30,0,3),Vector3(-29,0,19),Vector3(-4,0,-21),Vector3(1,0,26),Vector3(-4,0,29)]:
        residents.spawn("archer" if p.x<0 else "guard",p+Vector3.UP*.07,1,Vector3(1.7,0,0))
    if start_at_hunt and "--grass-battle" in OS.get_cmdline_user_args():
        _switch(false, Places.START)
        await _begin_army()
    elif start_at_hunt:
        # 只给独立排练入口预置交会点。沿用公会交易、实际战场和离场回写。
        book.transact_hunt("master", "hunt_accept")
        _switch(false, ValleyMarch.at(Quarry.PATROL, march.clock))
        await _begin_hunt()
        if encounter: encounter.toggle_pause()
    elif start_in_town or "--town" in OS.get_cmdline_user_args(): _switch(true,Places.ENTRY)
    elif "--pursuit" in OS.get_cmdline_user_args():
        _start_pursuit()
    elif "--scout" in OS.get_cmdline_user_args():
        march.clock=11.8
        march.paused=true
        _switch(false,Vector2(-15,18))
        _march_action("scout")
    else:
        _switch(false,Places.START)
        if "--mill" in OS.get_cmdline_user_args(): travel(Vector2.ZERO,"mill",true)
        if "--army" in OS.get_cmdline_user_args(): _army_review()

func _army_review(small: bool=false) -> void:
    if hud.dialog!="" or overview or encounter or march.choosing: return
    _action("party")
    if hud.dialog=="party": hud.requests.dossier.review_army(small)

func _switch(city: bool, start: Vector2) -> void:
    overview=false
    hud.overview=false
    quarry.stop_tracking()
    march.clear()
    scouting.inspecting=false
    inside = city
    region.visible = not city
    town.visible = city
    player = start
    path.clear()
    if city: scouting.clear(region)
    else: _sync_patrols(0.,true)
    active = residents if city else travelers
    active.update_leader(_surface(start),false,0)
    hud.inside = inside
    hud.dialog = ""
    hud.until=0
    destination = ""
    zoom = 1.0
    tracking = true
    target = _focus()
    _camera()
    _markers()

func _room_change(id: String) -> void:
    if hall_view: _view(0)
    var last:=room
    company=null
    for actor in guests: actor.free()
    guests.clear()
    if interior:
        interior.free()
        interior=null
    room=id
    hud.room=id
    camera.fov=field_of_view
    residents.hero.visible=id!="guild"
    indoor_cast.position.y=G.FLOOR if id=="guild" else 0.0
    indoor_cast.visible=room!=""
    if room=="":
        _switch(true,Places.TOWN[last][2])
        return
    overview=false
    hud.overview=false
    town.visible=false
    active=indoor_cast
    interior=Interior.new()
    add_child(interior)
    interior.position.y=indoor_cast.position.y
    interior.furnish(id)
    upper_floor=false
    hud.upper_map=false
    upper_nav=null
    room_nav=Routes.new(true,Callable(),Plan.blocks(id),true,Plan.bounds(id),.1 if id=="guild" else Routes.STEP)
    if id=="guild": upper_nav=Routes.new(true,Callable(),G.solid_footprints(true),true,G.INSIDE,.1)
    stops=Plan.pins(room)
    player=stops.exit[1]
    active.update_leader(_surface(player),false,-1)
    if id=="guild":
        company=GuildCompany.new()
        company.fill(indoor_cast,guests,interior.lighting)
        hud.requests.mount(interior,camera,book)
    else:
        guests.append(indoor_cast.spawn("archer" if id!="forge" else "raider",Vector3(-.82,.35,-4.91),1))
        guests[0].scale=Vector3.ONE*1.22
        for q: Vector2 in Plan.guests(id):
            var type: String=["guard","spear","archer","raider"][guests.size()%4]
            guests.append(indoor_cast.spawn(type,Vector3(q.x,.08,q.y),-signf(q.x)))
    hud.dialog=""
    zoom=1
    tracking=true
    _stop()
    target=_focus()
    _camera()
    _markers()

func _focus() -> Vector3:
    if room=="guild":
        return Vector3(player.x,G.floor_height(player,upper_floor),player.y)
    if room!="": return Vector3(player.x*.26,1,clampf(player.y*.22,-1.2,1))
    if overview: return Vector3(1,1,7)
    if inside:
        return Vector3(player.x*.96,1.38,player.y-5.55*zoom)
    return Vector3(player.x,0,player.y-7.5*zoom)

func _view(index: int) -> void:
    dragging=false
    hall_view=index
    overview=false
    hud.overview=false
    var overlay:=indoor_cast.hero.body.material_overlay as ShaderMaterial
    overlay.set_shader_parameter("highlight",index==0)
    hud.hall_view=Interior.Vault.VIEWS[index-1][0] if index else ""
    camera.fov=field_of_view
    _camera()
    # 环视时相机可能正好在玩家身后，近距离按第一人称处理。
    indoor_cast.hero.visible=index==0
    _markers()

func _camera() -> void:
    hud.door_fade=0.
    camera.fov=field_of_view
    if room=="guild":
        if crossing!=Threshold.NONE:
            hud.door_fade=1.-smoothstep(.24,1.12,absf(player.y-G.FRONT-.16))
        var street:=crossing!=Threshold.NONE and player.y>G.FRONT+.16
        town.visible=street
        interior.visible=not street
        var upper_visible:=not overview or hud.upper_map
        for guest in guests:
            guest.visible=not overview or (guest.position.y>=G.RAIL_LEVEL)==upper_visible
        if not hall_view: active.hero.visible=hud.dialog!="party" and (not overview or hud.upper_map==upper_floor)
        hud.show_leader=active.hero.visible
        if street:
            var door:=Vector3(G.AXIS,1.38,G.EXTERIOR.y-5.55)
            camera.position=door+Vector3(5.3,17.6,21.4)
            camera.look_at(door)
        elif hud.dialog in ["notices","master","serve"] and company:
            interior.frame_hall(false,false,upper_floor,Vector3.ZERO,active.hero.global_position)
            active.hero.visible=false
            hud.show_leader=false
            if hud.dialog=="notices":
                hud.requests.frame_board()
            else:
                GuildCamera.converse(camera,company.attendants[hud.dialog].global_position,upper_floor)
        elif hall_view:
            interior.frame_hall(false,false,false)
            interior.vault.frame_camera(camera,hall_view)
            active.hero.visible=false
            for guest in guests:
                guest.visible=camera.position.distance_to(guest.global_position+Vector3.UP*1.04)>2.08
        elif overview:
            interior.frame_hall(true,false,hud.upper_map)
            GuildCamera.plan(camera,field_of_view,hud.upper_map)
        else:
            var focus:=_focus() if crossing!=Threshold.NONE else target
            GuildCamera.follow(camera,focus,zoom)
            interior.frame_hall(false,camera.position.z>G.FRONT-.65,upper_floor and target.y>G.RAIL_LEVEL*.64,camera.position,active.hero.global_position)
        return
    var offset := Vector3(5.3,17.6,21.4) if inside else Vector3(13,33,36)
    if room!="": offset=Vector3(3.2,14.5,16.9)
    if overview: offset=Vector3(.01,111,28)
    var aim:=target
    var arm:=offset*zoom
    camera.position=aim+arm
    camera.look_at(aim)

func _surface(p: Vector2) -> Vector3:
    if room=="guild" and p.y>G.FRONT:
        var level:=G.FLOOR*clampf(ceilf(-p.y/G.TREAD)/G.RISERS,0,1)
        return Vector3(p.x,.095+level-G.FLOOR,p.y)
    if room=="guild": return Vector3(p.x,.095+G.floor_height(p,upper_floor),p.y)
    return Vector3(p.x,.095 if inside else region.height_at(p)+.07,p.y)

func _ground(at: Vector2, flat:=false) -> Vector2:
    var ray := camera.project_ray_normal(at)
    var pos := camera.global_position
    if room=="guild":
        if ray.y>=-.025: return Vector2.INF
        if not flat: return G.floor_hit(pos,ray,hud.upper_map if overview else upper_floor)
    var floor_y:=G.FLOOR if room=="guild" else 0.
    var hit := pos+ray*((floor_y-pos.y)/ray.y)
    if not inside:
        for i in 4:
            hit=pos+ray*((region.height_at(Vector2(hit.x,hit.z))-pos.y)/ray.y)
    return Vector2(hit.x,hit.z)

func _unhandled_input(event: InputEvent) -> void:
    if encounter:
        encounter.input(event)
        return
    if crossing!=Threshold.NONE: return
    if room=="guild" and hud.dialog=="" and event is InputEventKey and event.pressed and not event.echo and event.keycode==KEY_V:
        _stop()
        _view((hall_view+1)%(Interior.Vault.VIEWS.size()+1))
        return
    if hall_view:
        if event is InputEventKey and event.pressed and not event.echo:
            if event.keycode==KEY_ESCAPE: _view(0)
            elif event.keycode==KEY_H: hud.hud_hidden=not hud.hud_hidden
        if event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_RIGHT:
            _view(0)
        return
    if hud.dialog=="party" and hud.requests.dossier.list_input(event): return
    if event is InputEventKey and event.pressed and not event.echo:
        if hud.dialog=="party":
            match event.keycode:
                KEY_C,KEY_P: _action("party")
                KEY_ESCAPE: _action("board_back")
                KEY_ENTER,KEY_KP_ENTER,KEY_E: _action("confirm")
                KEY_LEFT,KEY_RIGHT: _action("member_prev" if event.keycode==KEY_LEFT else "member_next")
                KEY_TAB: _action("switch_tab")
                KEY_UP,KEY_DOWN: _action("row_up" if event.keycode==KEY_UP else "row_down")
                KEY_PAGEUP,KEY_PAGEDOWN: _action("prev_page" if event.keycode==KEY_PAGEUP else "next_page")
            return
        match event.keycode:
            KEY_C:
                if hud.dialog=="": _action("party")
            KEY_F7:
                if OS.is_debug_build(): _army_review(event.shift_pressed)
            KEY_F6:
                if start_at_hunt: _begin_army()
            KEY_ESCAPE:
                if hud.requests.visible: _action("board_back")
                elif hud.dialog!="": hud.dialog=""
                elif overview: _toggle_map()
                elif room!="": travel(Vector2.ZERO,"exit")
                else: _stop()
            KEY_ENTER, KEY_KP_ENTER:
                if hud.dialog!="": _action("confirm")
            KEY_LEFT, KEY_RIGHT:
                if hud.requests.visible: hud.requests.focus_poster(event.keycode == KEY_RIGHT)
            KEY_F:
                if room=="guild" and overview: _toggle_floor()
            KEY_M:
                if inside and room in ["","guild"] and hud.dialog=="": _toggle_map()
            KEY_E:
                if hud.requests.visible: _action("confirm")
                elif room=="guild" and hud.dialog in ["serve","master"]:
                    var offer:=book.hunt.action_at(hud.dialog)
                    if not offer.is_empty(): _action(offer)
                elif room!="" and hud.dialog=="": travel(Vector2.ZERO,"serve")
            KEY_1,KEY_2,KEY_3,KEY_4,KEY_5:
                if room=="guild" and event.keycode==KEY_2 and hud.dialog=="":
                    travel(Vector2.ZERO,"meal")
                elif room=="guild" and event.keycode==KEY_3 and hud.dialog=="":
                    travel(Vector2.ZERO,"bar")
                elif room=="guild" and event.keycode==KEY_4 and hud.dialog=="":
                    travel(Vector2.ZERO,"master")
                elif inside and room=="" and hud.dialog=="":
                    travel(Vector2.ZERO,["guild","meal","forge","herbs","market"][event.keycode-KEY_1])
            KEY_V:
                if not inside and hud.dialog=="": _march_action("scout")
            KEY_P:
                if not inside and hud.dialog=="": _march_action("pause")
                elif room=="guild" and not overview and hud.dialog in ["","party"]: _action("party")
            KEY_SPACE: _stop()
            KEY_H: hud.hud_hidden=not hud.hud_hidden
            KEY_TAB: hud.show_names=not hud.show_names
            KEY_HOME: tracking=true
        return
    if event is InputEventMouseMotion:
        if hud.requests.visible: hud.requests.point()
        if dragging and hud.dialog=="" and not overview:
            tracking=false
            var a:=_ground(pointer,true)
            var b:=_ground(event.position,true)
            if a.is_finite() and b.is_finite():
                var diff:=(a-b).limit_length(2.) if room=="guild" else a-b
                target += Vector3(diff.x,0,diff.y)
            var limits:=Vector2(6,4) if room!="" else Vector2(41,38) if inside else Region.WALK_LIMIT
            var bounds:=G.INSIDE if room=="guild" else Rect2(-limits,limits*2)
            target.x=clampf(target.x,bounds.position.x,bounds.end.x)
            target.z=clampf(target.z,bounds.position.y,bounds.end.y)
            _camera()
        pointer=event.position
        hud.pointer=pointer
    if not event is InputEventMouseButton: return
    pointer=event.position
    if event.button_index==MOUSE_BUTTON_RIGHT:
        if event.pressed and hud.dialog!="":
            _action("board_back" if hud.requests.visible else "cancel")
            return
        dragging=event.pressed
        return
    if not event.pressed: return
    if hud.dialog=="party" and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
        _action("prev_page" if event.button_index==MOUSE_BUTTON_WHEEL_UP else "next_page")
        return
    if event.button_index==MOUSE_BUTTON_LEFT:
        var key := hud.hit(pointer)
        if hud.dialog!="":
            if key!="": _action(key)
            return
        if key=="blocked": return
        if key=="party":
            _action(key)
            return
        if not inside and key in ["pause","speed","wait","direct","detour","stop","scout","hunt_route"]:
            _march_action(key)
            return
        if key=="floor":
            _toggle_floor()
            return
        if key=="map":
            _toggle_map()
            return
        if key=="home":
            tracking=true
            return
        var p := _ground(pointer)
        if key=="":
            key=_pick(pointer)
        if key=="" and not p.is_finite(): return
        travel(p,key,event.shift_pressed and not inside)
    elif hud.dialog=="" and not overview:
        if event.button_index==MOUSE_BUTTON_WHEEL_UP: zoom=maxf(.59,zoom*.89)
        if event.button_index==MOUSE_BUTTON_WHEEL_DOWN: zoom=minf(1.48,zoom/.89)
        _camera()

func _toggle_floor() -> void:
    hud.upper_map=not hud.upper_map
    _camera()
    _markers()

func _toggle_map() -> void:
    hud.upper_map=upper_floor
    overview=not overview
    hud.overview=overview
    zoom=1.0
    tracking=true
    target=_focus()
    _camera()
    _markers()

func _pick(at: Vector2) -> String:
    var places := Places.TOWN if inside else Places.REGION
    var ray := camera.project_ray_normal(at)
    var origin := camera.position
    if room!="":
        var nearest:=INF
        var selected:=""
        for key: String in stops:
            var hit: Variant=Plan.hit_bounds(room,key).intersects_ray(origin,ray)
            if room=="guild":
                if (not overview and key=="exit") or G.UPPER.has(key)!=(hud.upper_map if overview else upper_floor): continue
                var actor_hit: Variant=company.pick_actor(key,origin,ray)
                if actor_hit!=null and (hit==null or origin.distance_squared_to(actor_hit)<origin.distance_squared_to(hit)):
                    hit=actor_hit
            if hit==null: continue
            var distance:=origin.distance_squared_to(hit)
            if distance<nearest:
                nearest=distance
                selected=key
        return selected
    var board := AABB(Vector3(Places.BOARD.position.x,0,Places.BOARD.position.y),Vector3(Places.BOARD.size.x,2.4,Places.BOARD.size.y))
    if inside and board.intersects_ray(origin,ray)!=null: return "guild"
    var nearest := INF
    var result := ""
    for id: String in places:
        var base: Vector3 = places[id][1]
        var radius: float = places[id][3]
        if not inside:
            # Treat a settlement as a low cylinder plus a narrower landmark.
            var center := Vector2(base.x,base.z)
            var low := 3.15 if id=="city" else 2.1
            for h: float in [0.0,low]:
                var top: float = low if h==0 else Places.PIN_HEIGHT[id]
                var a := origin+ray*((h-origin.y)/ray.y)
                var b := origin+ray*((top-origin.y)/ray.y)
                var foot := Geometry2D.get_closest_point_to_segment(center,Vector2(a.x,a.z),Vector2(b.x,b.z))
                if center.distance_to(foot)<=radius*(1.0 if h==0 else .55): return id
            continue
        var r: Rect2 = Places.footprint(id)
        var parts: Array=G.outside_blocks() if id=="guild" else [r]
        for part: Rect2 in parts:
            var h: float=Places.PIN_HEIGHT[id]
            if id=="guild" and part in [G.STEPS,G.DELIVERY_STEPS]: h=G.FLOOR
            var volume:=AABB(Vector3(part.position.x,0,part.position.y),Vector3(part.size.x,h,part.size.y))
            var hit: Variant=volume.intersects_ray(origin,ray)
            if hit!=null and origin.distance_squared_to(hit)<nearest:
                nearest=origin.distance_squared_to(hit)
                result=id
    return result

func _march_action(key: String) -> void:
    if inside or hud.dialog!="" or encounter: return
    match key:
        "hunt_route":
            if not book.hunt.can_fight(): return
            # 登记后可按公告找草地。路遇时只能跟随目击坐标，脱离视野不透露当前位置。
            if not book.hunt.active() and not sight.sees(quarry.pursuit.pos): return
            if player.distance_to(quarry.pursuit.pos) <= ValleyMarch.REACH and not march.paused:
                _begin_hunt()
                return
            # 暂停时只登记追踪意图，不解除离场保护。停步和改令均可取消。
            quarry.stop_tracking()
            travel(quarry.observe_target(sight), "", false, true)
        "scout": scouting.inspecting=not scouting.inspecting
        "stop": _stop()
        "pause": march.paused=not march.paused
        "speed": march.rate=2. if march.rate==1. else 1.
        _: path=march.choose(key,path)
    _markers()

func _stop() -> void:
    quarry.stop_tracking()
    if not inside: march.clear()
    path.clear()
    destination=""

func travel(p: Vector2, key := "", shortest:=false, pursue:=false) -> void:
    if encounter: return
    var nav := room_nav if room!="" else streets if inside else travelers_nav
    var end:=p
    if key!="":
        if room!="": end=stops[key][1]
        elif inside and key=="meal": end=Places.TOWN.guild[2]
        elif Places.NEIGHBORHOODS.has(key): end=Places.NEIGHBORHOODS[key][2]
        else: end=(Places.TOWN if inside else Places.REGION)[key][2]
    if not inside and Region.outside(end):
        hud.say("河谷之外暂未开放")
        return
    var adjusting := pursue and quarry.following
    var candidate: PackedVector2Array
    if room=="guild":
        var target_upper:=G.UPPER.has(key) if key!="" else (hud.upper_map if overview else upper_floor)
        if key.is_empty() and not G.ARCADE.has_point(end):
            target_upper=G.STAIR.has_point(end) and end.y<=G.TRANSFER.y
        candidate=_hall_route(end,target_upper)
    elif adjusting and not path.is_empty():
        # 先走完当前半格，避免追踪重算把队伍拉回刚离开的格心。
        var next := path[0]
        candidate = nav.route(next, end, shortest)
        if not candidate.is_empty() and candidate[0] != next: candidate.insert(0, next)
    else: candidate=nav.route(player,end,shortest)
    if candidate.is_empty():
        if pursue: _stop()
        hud.say("此处无法通行")
        return
    if overview: _toggle_map()
    if pursue: quarry.following = true
    else: quarry.stop_tracking()
    if not inside:
        march.plan(player,candidate,key,travelers_nav,_enemy_visible(),shortest)
        if pursue: march.label = _quarry_label()
        if march.choosing:
            hud.hud_hidden=false
            hud.until=0
    path = candidate
    if not adjusting: tracking=true
    destination=key
    if not inside and not adjusting: _markers()

func _quarry_label() -> String:
    if not quarry.last_sighting.is_finite(): return book.hunt.AREA
    return "追踪巨蛙" if sight.sees(quarry.pursuit.pos) else "最后发现处"

func _follow_quarry() -> void:
    if not quarry.following or not book.hunt.can_fight(): return
    var goal := quarry.observe_target(sight)
    march.label = _quarry_label()
    # 不覆盖玩家选定的绕行、等候或劫匪交会决策。与原落点差两格才重算。
    if march.choosing or march.holding > 0.: return
    if not path.is_empty():
        if march.detouring or is_finite(march.contact_in()): return
        if path[-1].distance_to(goal) < Terrain.STEP * 2.: return
    elif player.distance_to(goal) <= Terrain.STEP:
        quarry.stop_tracking()
        hud.say("已抵达，附近暂未发现巨蛙")
        return
    travel(goal, "", false, true)

# 上下层在楼梯下段共享一小段通道，不能从接待台直接穿楼板到达议事室。
func _hall_route(end: Vector2,to_upper: bool) -> PackedVector2Array:
    var source:=upper_nav if upper_floor else room_nav
    if upper_floor==to_upper: return source.route(player,end)
    if G.STAIR.has_point(player) and G.STAIR.has_point(end): return room_nav.route(player,end)
    var transfer:=G.TRANSFER
    var first:=source.route(player,transfer)
    var last:=(upper_nav if to_upper else room_nav).route(transfer,end)
    if first.is_empty() or last.is_empty(): return []
    first.append_array(last)
    return first

func _sync_floor() -> void:
    if room!="guild": return
    if G.STAIR.has_point(player):
        upper_floor=player.y<=G.TRANSFER.y+.02
    elif player.y>=G.EDGE: upper_floor=false

func _dress_leader(gear: Dictionary) -> void:
    indoor_cast.wear(gear, [residents, travelers])

func _action(key: String) -> void:
    if encounter: return
    if key=="party" and hud.dialog in ["","party"] and not overview:
        if hud.dialog.is_empty():
            if not inside and march.choosing: return
            dragging=false
            hud.dialog="party"
        else: hud.dialog=""
        return
    if hud.requests.visible:
        var action: String = hud.requests.choose(key)
        hud.clear_targets()
        hud.queue_redraw()
        if action.is_empty(): return
        if action == "take_notice":
            if not book.hunt.take_notice(): return
            hud.say("收好委托单，交给柜台的接待员登记。")
        elif action == "delivery_accept":
            if book.stage != Journey.Stage.AVAILABLE: return
            hud.say(book.transact(hud.dialog))
        hud.dialog = ""
        return
    match key:
        "hunt_accept", "hunt_claim", "hunt_heal":
            var line := book.transact_hunt(hud.dialog, key)
            if not line.is_empty():
                hud.say(line)
                hud.dialog = ""
        "confirm":
            var id := hud.dialog
            if id=="city": _switch(true,Places.ENTRY)
            elif id=="gate": _switch(false,Places.REGION.city[2])
            elif id!="": hud.say(book.transact(id))
            hud.dialog=""
        "quick_meal": hud.dialog="meal"
        "quick_market": hud.dialog="market"
        "cancel": hud.dialog=""

func _arrive(key: String) -> void:
    hud.hud_hidden=false
    if room!="":
        match key:
            "exit":
                if room=="guild":
                    crossing=Threshold.EXIT
                    tracking=true
                    path=PackedVector2Array([G.EXTERIOR])
                else: _room_change("")
            "serve": hud.dialog="serve" if room=="guild" else room
            "notices","bar","master","council": hud.dialog=key
            "meal","dine": hud.dialog="meal"
    elif Places.NEIGHBORHOODS.has(key): hud.say(Places.NEIGHBORHOODS[key][0])
    elif inside and key in ["guild","meal"]:
        _room_change("guild")
        if key=="meal": travel(Vector2.ZERO,"meal")
        path.insert(0,G.ENTRY)
        player=G.EXTERIOR
        crossing=Threshold.ENTER
        dragging=false
        active.update_leader(_surface(player),true,-1)
        _camera()
    elif inside and key!="gate": _room_change(key)
    else: hud.dialog=key

# 从真实侦察开始，模拟到追击发生。预选矿外空地，抵达时不弹出地点对话。
func _start_pursuit() -> void:
    march.clock=1.
    _switch(false,Vector2(-10,9))
    _advance_region(ValleyMarch.Pursuit.NOTICE+.5)
    march.paused=true
    travel(Places.REGION.mine[2]+Vector2.LEFT)
    _march_action("scout")

func _advance_region(delta:float) -> bool:
    # 快进或掉帧也必须经过视野边缘，发现敌人时停下重算。
    var budget:=delta
    while budget>0.:
        var tick:=minf(budget,.1/march.rate)
        var start:=player
        var traveling:=not path.is_empty()
        var clock:=march.clock
        if not _advance(tick): return false
        var elapsed:=march.clock-clock
        _sync_patrols(elapsed,start!=player)
        if encounter: return false
        if march.scouting and not path.is_empty() and _enemy_visible():
            march.plan(player,path,destination,travelers_nav,true,march.shortest)
            if quarry.following: march.label = _quarry_label()
            if march.choosing:
                hud.hud_hidden=false
                hud.until=0
        if march.paused or march.choosing or hud.dialog!="": break
        # 空地抵达只扣实际行军时间，余下时间下一步原地驻足。同格点击也会清空路径。
        budget-=elapsed/march.rate if traveling and path.is_empty() else tick
    return true

func _process(delta: float) -> void:
    if encounter: return
    if company:
        var order:=destination
        if hud.dialog=="meal" and order.is_empty():
            order="dine" if player==G.DINE_STOP else "meal"
        company.advance(delta,order)
    var before := player
    if hud.dialog!="party":
        if inside:
            if not _advance(delta): return
        elif not _advance_region(delta): return
    _sync_floor()
    var delta_x := Vector3(player.x-before.x,0,player.y-before.y).dot(camera.basis.x)
    active.update_leader(_surface(player),not path.is_empty() and (inside or before!=player),delta_x)
    if not inside:
        travelers.pose_speed=0. if march.paused or march.choosing or hud.dialog!="" else march.rate
    if tracking and crossing==Threshold.NONE:
        target=target.lerp(_focus(),1-exp(-delta*(12. if room=="guild" else 5.2)))
    _camera()
    _markers()

func _advance(delta:float) -> bool:
    var time_left:=delta
    if not inside:
        var contacts:=march.contacts
        time_left=march.step(delta,not path.is_empty()) if hud.dialog=="" else 0.
        if contacts!=march.contacts: hud.say("遇到荒野劫匪，停步让行")
    while not path.is_empty() and time_left>0:
        var speed:=5.4 if room!="" else 7.3 if inside else march.speed_to(path[0])
        var duration:=player.distance_to(path[0])/speed
        if duration>time_left:
            player=player.move_toward(path[0],speed*time_left)
            break
        player=path[0]
        _sync_floor()
        path.remove_at(0)
        time_left-=duration
        if crossing==Threshold.EXIT:
            crossing=Threshold.NONE
            _room_change("")
            return false
        crossing=Threshold.NONE
        if path.is_empty() and destination!="":
            var arrived:=destination
            destination=""
            _arrive(arrived)
            if crossing==Threshold.NONE: break
            # Keep the first rendered indoor frame at the street-side foot of the steps.
            if crossing==Threshold.ENTER: break
    return true

func _enemy_visible() -> bool:
    return sight.sees(march.hunt.pos)

func _sync_patrols(seconds:=0.,moving:=false) -> void:
    march.advance_patrol(travelers_nav,seconds)
    var hunt:=march.hunt
    sight.update(player,seconds,moving,hunt.pos,hunt.facing)
    if march.observe(travelers_nav,seconds,player if sight.watched else Vector2.INF):
        hud.say("劫匪追上了队伍，暂时让行")
    hud.footing=sight.terrain.kind_at(player if path.is_empty() or march.holding>0. else path[0])
    for i in rivals.size():
        var unit:=rivals[i] as Party.Soldier
        var patrol: Dictionary=Places.PATROLS[i]
        var hostile:bool=patrol.id==march.hostile.id
        var p:=hunt.pos if hostile else ValleyMarch.at(patrol,march.clock)
        var heading:=hunt.facing if hostile else ValleyMarch.heading(patrol,march.clock)
        if hostile and seconds>0.:
            var clip:=travelers.patrol_walk(patrol.kind) if hunt.walking else travelers.patrol_idle(patrol.kind)
            if unit.poses!=clip:
                unit.poses=clip
                unit.frame=-1
        unit.visible=sight.sees(p)
        unit.position=_surface(p)
        unit.start=unit.position
        var side:=heading.dot(Vector2(camera.basis.x.x,camera.basis.x.z))
        if not is_zero_approx(side): unit.facing=signf(side)
    # 蛙群始终沿草地巡游，只有可交战时才会追击或触发遭遇。
    if book.hunt.present():
        if quarry.advance(travelers_nav, sight, march.clock, seconds, player, book.hunt.can_fight()):
            _begin_hunt()
            return
        if seconds > 0.: _follow_quarry()
        var motion := &"Walk" if quarry.pursuit.walking else &"Idle"
        if quarry_motion.current_animation != motion: quarry_motion.play(motion)
        quarry_motion.advance(seconds)

func _begin_hunt() -> void:
    if encounter or inside or not hud.dialog.is_empty(): return
    var serial := book.hunt.begin()
    if serial <= 0: return
    _enter_meadow()
    encounter.leaving.connect(_end_hunt.bind(serial), CONNECT_ONE_SHOT)
    if not await encounter.open(book.hunt, monster_scene):
        book.hunt.cancel(serial)
        _leave_quarry()
        push_error("讨伐战未能建立，会话已取消")
        hud.say("未能开战，委托和队伍已保留")

func _begin_army() -> void:
    # 排练使用独立名册，不接取、结算或改写旅程中的委托。
    if not start_at_hunt or encounter or inside or not hud.dialog.is_empty(): return
    _enter_meadow()
    encounter.leaving.connect(_end_army, CONNECT_ONE_SHOT)
    if not await encounter.open_army():
        _restore_valley()
        push_error("百人会战未能建立")
        return
    encounter.toggle_pause()

func _end_army(_report: Dictionary) -> void:
    _restore_valley()
    hud.say("草原会战排练结束。按 F6 再次列阵")

func _enter_meadow() -> void:
    _stop()
    dragging = false
    scouting.clear(region)
    hud.hide()
    travelers.hide()
    quarry_body.hide()
    # 野战沿用东门的世界坐标，暂时撤下河谷布景、轮廓通道和日光。
    region.hide()
    camera.get_node("Outline").hide()
    $Sun.hide()
    encounter = encounter_scene.instantiate() as HuntField
    add_child(encounter)

func _end_hunt(report: Dictionary, serial: int) -> void:
    var before := book.hunt.proof_count()
    if not book.hunt.resolve(serial, report):
        push_error("讨伐战果与出战记录不一致")
        book.hunt.cancel(serial)
        _leave_quarry()
        hud.say("战果未能核对，已保留原队伍")
        return
    _leave_quarry()
    var drops := book.hunt.proof_count()-before
    if book.hunt.ready_to_claim():
        hud.say("获得%s × %d · 回公会交付领赏" % [book.hunt.PROOF_NAME,drops])
    elif drops > 0:
        hud.say("获得%s × %d · 已收进背包" % [book.hunt.PROOF_NAME,drops])
    elif not book.hunt.can_fight():
        hud.say("小队已撤回 · 前台可免费疗伤")
    elif report.winner < 0:
        hud.say("已撤出战斗 · 伤势和进度已保留")
    else:
        hud.say("仍有巨蛙存活 · 可继续追踪")

func _leave_quarry() -> void:
    # 只有实际接触过蛙群才进入分离冷却，百人排练不触碰正在进行的追击。
    if book.hunt.present(): quarry.disengage(travelers_nav, march.clock, player)
    _restore_valley()

func _restore_valley() -> void:
    # 不重建河谷，也不消耗战场时间。保留交会坐标、侦察记录与委托。
    encounter.hide()
    encounter.queue_free()
    encounter = null
    region.show()
    camera.get_node("Outline").show()
    $Sun.show()
    camera.make_current()
    travelers.show()
    travelers.update_leader(_surface(player), false, 0)
    hud.show()
    hud.hud_hidden = false
    tracking = true
    target = _focus()
    _camera()
    _markers()

func _quarry_marker() -> void:
    hud.quarry_point = Vector2.INF
    hud.quarry_anchor = Vector2.INF
    hud.quarry_state = ValleyMarch.Pursuit.State.PATROL
    hud.following_frogs = quarry.following
    hud.quarry_alert = not inside and book.hunt.can_fight() and quarry.detected
    quarry_body.hide()
    if inside or encounter or not book.hunt.present(): return
    var trace := quarry.pursuit
    if not sight.sees(trace.pos): return
    hud.quarry_state = trace.state
    var foot := _surface(trace.pos)
    if camera.is_position_behind(foot): return
    var base := camera.unproject_position(foot)
    var height := base.distance_to(camera.unproject_position(foot + camera.basis.y * 3.1))
    var right := Vector2(camera.basis.x.x, camera.basis.x.z)
    hud.quarry_anchor = base
    hud.quarry_height = height
    hud.quarry_point = hud.quarry_display_point(base)
    quarry_body.position = hud.quarry_point
    quarry_body.scale = Vector2(-1.0 if trace.facing.dot(right)>0.0 else 1.0, 1.0) * (height/130.)
    quarry_body.show()

func _markers() -> void:
    if inside: _quarry_marker()
    hud.markers.clear()
    hud.staff_labels.clear()
    if room=="guild" and overview and hud.upper_map:
        for i in [2,3]:
            var center: Vector2=G.UPPER_ROOMS[i].get_center()
            var label: String="账房 · 职员" if i==2 else "文书室 · 职员"
            hud.staff_labels[label]=camera.unproject_position(Vector3(center.x,G.FLOOR+G.RAIL_LEVEL+2.42,G.BACK+1.1))
    if hall_view:
        hud.queue_redraw()
        return
    hud.district=Places.district(player) if inside else ""
    var places: Dictionary = (Places.TOWN if inside else Places.REGION).duplicate()
    if overview: places.merge(Places.NEIGHBORHOODS)
    if room!="":
        places.clear()
        if crossing!=Threshold.NONE:
            hud.dots.clear()
            hud.leader=Vector2(-40,-40)
            hud.queue_redraw()
            return
        for key: String in stops:
            var box:=Plan.hit_bounds(room,key)
            if key=="dine": continue
            if room=="guild" and G.UPPER.has(key)!=(hud.upper_map if overview else upper_floor): continue
            var pin:=box.get_center()
            pin.y=.35 if key=="exit" else maxf(box.size.y,3.76 if key=="serve" else 1.8)
            if room=="guild":
                pin.y=box.end.y+.09
                if key=="serve":
                    pin.y=G.FLOOR+2.87
                elif key=="meal":
                    pin.z=box.position.z+.16
                    pin.y=G.FLOOR+G.BENCH_HEIGHT+2.42
                elif key=="bar":
                    pin.y=G.FLOOR+2.96
                    pin.z=G.BARMAN.y
                elif key in ["master","council"]:
                    pin.y=G.FLOOR+G.RAIL_LEVEL+2.47
                    pin.z=G.BACK+.77
                elif key=="exit":
                    pin.z=G.STEPS.end.y+.08
                    pin.y=G.FLOOR
            if room=="guild" and not overview:
                if key=="exit" or camera.is_position_behind(pin): continue
                var reach:=Vector2(pin.x,pin.z).distance_to(player)
                if reach>12.9: continue
                if key=="meal" and player.y<G.DINING.position.y: continue
                if key=="bar" and player.y>G.DINING.position.y+.7: continue
                if upper_floor and player.y<G.OFFICE_FRONT:
                    if key=="master" and player.x>G.PARTITION: continue
                    if key=="council" and player.x<G.PARTITION: continue
            hud.markers[key]=camera.unproject_position(pin)
        hud.space_registry_pins()
    for id: String in places:
        var pin: Vector3 = places[id][1]+Vector3.UP*(float(places[id][3]) if Places.NEIGHBORHOODS.has(id) else float(Places.PIN_HEIGHT[id]))
        # 贴近广场时屋脊会离开视口。近景用入口上方的门楣，全城图仍用屋顶。
        if id=="guild" and not overview:
            pin=Vector3(G.AXIS,4.7,G.FRONT)
        if not camera.is_position_behind(pin):
            hud.markers[id]=camera.unproject_position(pin)
    if room=="guild":
        hud.leader=camera.unproject_position(active.hero.global_position+camera.basis.y*1.93)+Vector2.UP*16
    else:
        hud.leader=camera.unproject_position(active.hero.global_position)+Vector2.UP*((28.0 if overview else 104.0 if room!="" else 91.0)/zoom)
    hud.dots.clear()
    var preview_upper:=upper_floor
    for i in range(0,path.size(),2):
        var dot:=_surface(path[i])+active.position
        if room=="guild":
            if G.STAIR.has_point(path[i]): preview_upper=path[i].y<=G.TRANSFER.y+.02
            if overview and hud.upper_map!=preview_upper: continue
            dot.y=G.FLOOR+.095+G.floor_height(path[i],preview_upper)
        if not camera.is_position_behind(dot): hud.dots.append(camera.unproject_position(dot))
    hud.parties.clear()
    if not inside:
        var half_width:=34./zoom
        hud.leader_bounds=Rect2(hud.leader-Vector2(half_width,17.),Vector2(half_width*2.,91./zoom+24.))
        _quarry_marker()
        var aim:=_ground(pointer)
        hud.hover_wood=aim.is_finite() and sight.terrain.kind_at(aim)==Terrain.Kind.WOOD and travelers_nav.valid(Terrain.cell(aim))
        hud.alternate.clear()
        hud.intercept=Vector2.INF
        if march.danger.is_finite() and _enemy_visible():
            hud.intercept=camera.unproject_position(_surface(march.danger))
        if march.choosing:
            for i in range(0,march.bypass.size(),2):
                hud.alternate.append(camera.unproject_position(_surface(march.bypass[i])))
        for i in rivals.size():
            var unit := rivals[i]
            if unit.visible and not camera.is_position_behind(unit.position):
                var point := camera.unproject_position(unit.position)+Vector2.UP*70/zoom
                var patrol: Dictionary=Places.PATROLS[i]
                var foot:=camera.unproject_position(unit.position)
                hud.parties[point]=[patrol,foot]
        scouting.refresh(camera,region,sight,march,hud.dialog=="" and not hud.hud_hidden,player)
    hud.queue_redraw()

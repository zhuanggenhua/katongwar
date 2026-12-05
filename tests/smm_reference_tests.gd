extends SceneTree
## 新SMM参考入口的原2D角色/3D场地契约回归；不替代原生画面验收。

var checks: int = 0
var failures: Array[String] = []
var session: Full3dSession
var world: Full3dWorld

func opaque_boundary(texture: AtlasTexture,image: Image) -> PackedVector2Array:
    # 每列最上/最下的不透明像素边界足以验任何仿射姿势的脚掌最低点。
    var points: PackedVector2Array = PackedVector2Array()
    for x: int in int(texture.region.size.x):
        var first: int = -1
        var last: int = -1
        for y: int in int(texture.region.size.y):
            if image.get_pixel(int(texture.region.position.x)+x,int(texture.region.position.y)+y).a >= 0.05:
                if first < 0:
                    first = y
                last = y
        if first >= 0:
            points.append_array(PackedVector2Array([Vector2(x,first),Vector2(x+1,first),Vector2(x,last+1),Vector2(x+1,last+1)]))
    return points

func check_native_feet(sprite: Full3dSpriteVisual,profile: Full3dUnitProfile,camera: Camera3D) -> void:
    var source: Node2D = profile.native_scene.instantiate() as Node2D
    source.set_script(null)
    source.hide()
    root.add_child(source)
    var source_animation: AnimationPlayer = source.get_node("AnimationPlayer") as AnimationPlayer
    source_animation.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
    var source_body: Sprite2D = source.get_node("Visual/Body") as Sprite2D
    var body_texture: AtlasTexture = source_body.texture as AtlasTexture
    var boundary: PackedVector2Array = opaque_boundary(body_texture,Full3dSpriteVisual.ATLAS.get_image())
    var source_rect: Rect2 = source_body.get_rect()
    var uv_origin: Vector2 = (body_texture.region.position+Vector2(0.5,0.5))/Full3dSpriteVisual.ATLAS.get_size()
    var phases: Dictionary[StringName,PackedFloat32Array] = {
        &"Idle": PackedFloat32Array([0.0,0.5]),
        &"Walk": PackedFloat32Array([0.0,0.25,0.5,0.75,0.8]),
        &"Run": PackedFloat32Array([0.0,0.5,0.8333333])
    }
    var lowest_world_foot: float = INF
    var largest_pose_error: float = 0.0
    var missing_body: bool = false
    for clip: StringName in phases:
        source_animation.play(&"RESET")
        source_animation.advance(0.0)
        source_animation.play(clip)
        sprite._play(clip)
        for phase: float in phases[clip]:
            var time: float = source_animation.get_animation(clip).length*phase
            source_animation.seek(time,true)
            sprite.animation.seek(time,true)
            sprite._pose_dirty = true
            sprite._process(0.0)
            var source_pose: Transform2D = source.global_transform.affine_inverse()*source_body.global_transform
            var arrays: Array = sprite._body_geometry.surface_get_arrays(0)
            var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
            var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
            var base: int = -1
            for index: int in range(0,uvs.size(),6):
                if uvs[index].distance_to(uv_origin) < 0.000001:
                    base = index
                    break
            if base < 0:
                missing_body = true
                continue
            var origin: Vector3 = vertices[base]
            var axis_x: Vector3 = vertices[base+1]-origin
            var axis_y: Vector3 = vertices[base+5]-origin
            var source_bottom: float = -INF
            var rendered_bottom: float = INF
            for point: Vector2 in boundary:
                source_bottom = maxf(source_bottom,(source_pose*(source_rect.position+point)).y)
                var rendered: Vector3 = origin+axis_x*(point.x/body_texture.region.size.x)+axis_y*(point.y/body_texture.region.size.y)
                rendered_bottom = minf(rendered_bottom,(sprite.global_basis*rendered).y)
            lowest_world_foot = minf(lowest_world_foot,rendered_bottom)
            # 从真实mesh反推脚的原canvas位置：动态姿态必须与独立原scene同相位一致，
            # 固定锚不能偷偷把每一帧的最低点钉死到地面。
            var mesh_foot_pixel: float = INF
            for point: Vector2 in boundary:
                var rendered: Vector3 = origin+axis_x*(point.x/body_texture.region.size.x)+axis_y*(point.y/body_texture.region.size.y)
                var camera_y: float = (sprite.global_basis*rendered).dot(camera.global_basis.y)
                mesh_foot_pixel = minf(mesh_foot_pixel,camera_y)
            var expected: float = (Full3dSpriteVisual.SOURCE_FOOT_ANCHOR.y-source_bottom)*profile.canvas_to_world_scale*profile.model_scale
            largest_pose_error = maxf(largest_pose_error,absf(mesh_foot_pixel-expected))
    verify(not missing_body and lowest_world_foot >= -0.00001,"%s source opaque feet remain above ground through Idle/Walk/Run phases" % profile.title)
    verify(largest_pose_error < 0.0001,"%s actual mesh retains original foot bob at identical source phases with one fixed anchor" % profile.title)
    var shadow_arrays: Array = sprite._shadow_geometry.surface_get_arrays(0)
    var shadow_vertices: PackedVector3Array = shadow_arrays[Mesh.ARRAY_VERTEX]
    var shadow_center: Vector3 = (shadow_vertices[0]+shadow_vertices[2])*0.5
    var forward: Vector3 = Vector3(-camera.global_basis.x.z,0.0,camera.global_basis.x.x)
    var source_shadow: Sprite2D = source.get_node("Visual/Shadow") as Sprite2D
    var shadow_source_center: Vector2 = (source.global_transform.affine_inverse()*source_shadow.global_transform)*source_shadow.get_rect().get_center()
    var expected_shadow: float = (shadow_source_center.y-Full3dSpriteVisual.SOURCE_FOOT_ANCHOR.y)*profile.canvas_to_world_scale*profile.model_scale
    verify(absf((sprite.global_basis*shadow_center).dot(forward)-expected_shadow) < 0.0001,"%s original ground shadow uses the same fixed source anchor" % profile.title)
    print("OPAQUE_FEET ",profile.title," lowest_world_y=",lowest_world_foot," source_pose_error=",largest_pose_error)
    source.queue_free()
    sprite._play(profile.idle_clip)
    sprite._process(0.0)

func _initialize() -> void:
    call_deferred(&"run")

func verify(ok: bool,message: String) -> void:
    checks += 1
    if not ok:
        failures.append(message)
        print("FAIL: ",message)

func frames(count: int) -> void:
    for index: int in count:
        await physics_frame

func place_fixture(squad: Full3dSquad,center: Vector3) -> void:
    # 仅安排命中契约测试；成员是否真实移动由此前独立的运行时命令验证。
    squad.center = center
    squad.destination = center
    squad.path.clear()
    squad.target = null
    squad.force_move = false
    for unit: Full3dUnit in squad.units:
        unit.position = squad.slot(unit.slot_index)+Vector3.UP*0.04
        unit.velocity = Vector3.ZERO
        unit.invalidate_move()

func run() -> void:
    session = load("res://experiments/smm_reference/battle.tscn").instantiate() as Full3dSession
    root.add_child(session)
    current_scene = session
    world = session.world
    Engine.time_scale = 4.0
    await frames(8)
    world.tactical_pause = true
    verify(world._navigation_ready,"actual reference entry has synchronized navigation")
    verify(world.squads.size() == 8 and world.living_total(0) == 36 and world.living_total(1) == 36,"actual entry spawns eight squads and 72 units")
    verify(session.gate == null and not session.gate_button.visible,"reference entry has no inherited city gate")
    verify(session.camera.projection == Camera3D.PROJECTION_PERSPECTIVE,"reference camera uses perspective")
    for index: int in world.blue_profiles.size():
        var profile: Full3dUnitProfile = world.blue_profiles[index]
        var unit: Full3dUnit = world.squads[index].units[0]
        verify(profile.model == null and profile.native_scene == profile.stats.visual_scene,"profile %d consumes exact original TroopStats visual scene and no GLB" % index)
        verify(unit.visual is Full3dSpriteVisual,"profile %d instantiates native sprite adapter" % index)
        var visual: Full3dSpriteVisual = unit.visual as Full3dSpriteVisual
        verify(visual.native_root.get_script() == null and not visual.native_root is LegionSoldier and not visual.native_root.visible,"profile %d strips original unit business and hidden 2D canvas" % index)
        verify(visual.animation != null and visual.parts.size() == 41 and visual._body_geometry.get_surface_count() == 1,"profile %d retains animated original parts and creates cutout geometry" % index)
        verify(visual._native_contacts.get(&"Attack",-1.0) == 1.0,"profile %d extracts exact original one-second hit event" % index)
        check_native_feet(visual,profile,session.camera)
    var rebuild_visual: Full3dSpriteVisual = world.squads[0].units[0].visual as Full3dSpriteVisual
    var rebuilds: int = rebuild_visual.pose_rebuild_count
    rebuild_visual.face_direction(Vector3.RIGHT,0.02)
    rebuild_visual.advance(0.02)
    rebuild_visual.face_direction(Vector3.RIGHT,0.02)
    rebuild_visual.advance(0.02)
    verify(rebuild_visual.pose_rebuild_count == rebuilds,"multiple physics pose/heading updates do not rebuild meshes")
    rebuild_visual._process(0.0)
    verify(rebuild_visual.pose_rebuild_count == rebuilds+1,"render frame combines pending poses into one mesh update")
    rebuild_visual._process(0.0)
    verify(rebuild_visual.pose_rebuild_count == rebuilds+1,"unchanged render frame does not rebuild body or shadow")
    var all_native: bool = true
    for squad: Full3dSquad in world.squads:
        for unit: Full3dUnit in squad.units:
            all_native = all_native and unit.visual is Full3dSpriteVisual and unit.profile.model == null
    verify(all_native,"all 72 members use original 2D actors")
    var guard: Full3dSquad = world.squads[0]
    var foe: Full3dSquad = world.squads[4]
    for squad: Full3dSquad in world.squads:
        squad.withdrawn = squad != guard and squad != foe
    world.start_battle()
    world.tactical_pause = false
    world._ai_timer = 100000.0
    world.select_squad(0)
    var initial: PackedVector3Array = PackedVector3Array()
    for unit: Full3dUnit in guard.units:
        initial.append(unit.position)
    world.order_selected(guard.center+Vector3.RIGHT*7.0,Vector3.RIGHT,3)
    var minimum_move: float = 0.0
    for frame: int in 240:
        await physics_frame
        minimum_move = INF
        for index: int in guard.units.size():
            minimum_move = minf(minimum_move,Vector2(guard.units[index].position.x-initial[index].x,guard.units[index].position.z-initial[index].z).length())
        if minimum_move > 5.0:
            break
    print("NATIVE_MOVEMENT minimum_actual_member_displacement=",minimum_move)
    verify(minimum_move > 5.0,"selected squad order moves all nine actual CharacterBodies more than five metres")
    world.tactical_pause = true
    var attacker: Full3dUnit = guard.units[0]
    var victim: Full3dUnit = foe.units[2]
    place_fixture(guard,Vector3(14,0,-42))
    place_fixture(foe,Vector3(19.5,0,-42))
    await frames(2)
    verify(world.clear_sight(attacker,victim) and attacker.position.distance_to(victim.position) <= attacker.attack_reach(),"source-contact fixture is in physical range with clear sight")
    var previous_contacts: int = world.melee_contacts
    var previous_health: float = victim.health
    attacker._begin_attack(victim)
    attacker.visual.advance(0.99)
    verify(world.melee_contacts == previous_contacts and victim.health == previous_health,"native Attack has no premature fraction-based damage before one second")
    attacker.visual.advance(0.02)
    verify(world.melee_contacts == previous_contacts+1 and victim.health < previous_health,"crossing original one-second Attack event applies shared rules once")
    var hit_health: float = victim.health
    attacker.visual.advance(2.0)
    verify(world.melee_contacts == previous_contacts+1 and victim.health == hit_health,"remaining native attack cannot duplicate contact or damage")
    print("NATIVE_CONTACT original_time=1.0 damage=",previous_health-hit_health," contact_count=",world.melee_contacts-previous_contacts)
    var paused_position: Vector3 = attacker.position
    var paused_clock: float = attacker.visual.animation.current_animation_position
    await frames(10)
    verify(attacker.position == paused_position and attacker.visual.animation.current_animation_position == paused_clock,"tactical pause stops actual bodies and original animation clock")
    var sprite: Full3dSpriteVisual = attacker.visual as Full3dSpriteVisual
    var old_basis: Basis = session.camera.global_basis
    session.camera.yaw_degrees += 20.0
    session.camera.sync_pose()
    await process_frame
    await process_frame
    verify(not old_basis.is_equal_approx(session.camera.global_basis) and sprite._view_basis.is_equal_approx(session.camera.global_basis),"paused camera changes still update billboard basis")
    verify(attacker.visual.animation.current_animation_position == paused_clock and sprite.rotation == Vector3.ZERO,"billboarding does not rotate actor in 3D or advance paused animation")
    guard.target = foe
    foe.target = guard
    var old_squad: WeakRef = weakref(guard)
    var old_member: WeakRef = weakref(attacker)
    guard = null
    foe = null
    attacker = null
    victim = null
    sprite = null
    var restart: InputEventKey = InputEventKey.new()
    restart.device = 99
    restart.physical_keycode = KEY_R
    restart.pressed = true
    session._unhandled_input(restart)
    session = null
    world = null
    await frames(5)
    verify(old_squad.get_ref() == null and old_member.get_ref() == null,"actual R handler releases mutually targeted squads and their native actors")
    session = current_scene as Full3dSession
    world = session.world
    verify(not world.started and world.living_total(0)+world.living_total(1) == 72,"actual R handler reloads the same reference entry with 72 fresh units")
    world.squads[0].target = world.squads[4]
    world.squads[4].target = world.squads[0]
    var exit_squad: WeakRef = weakref(world.squads[0])
    session.queue_free()
    session = null
    world = null
    await frames(3)
    verify(exit_squad.get_ref() == null,"normal scene exit also breaks squad target cycles")
    print("SMM_REFERENCE ",checks-failures.size(),"/",checks," passed")
    quit(0 if failures.is_empty() else 1)

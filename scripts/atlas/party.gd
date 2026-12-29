extends "res://scripts/march_garrison.gd"

const Costume:=preload("res://scripts/atlas/guild_costume.gd")
@export var guild_sheet: Texture2D
var pose_speed:=1.
var hero: Soldier
var idle: Poses
var moving: Poses

func deploy(p: Vector3, in_town: bool) -> void:
    hero = spawn("guard",p,1) as Soldier
    # 城内墙体和河谷树冠都可能遮住玩家，只高亮被遮挡的部分。
    var base := hero.body.mesh.surface_get_material(0) as StandardMaterial3D
    var silhouette := ShaderMaterial.new()
    silhouette.shader = preload("res://scripts/atlas/leader_behind.gdshader")
    silhouette.set_shader_parameter("armor",base.albedo_texture)
    silhouette.render_priority = 55
    hero.body.material_overlay = silhouette
    idle = hero.poses
    moving = _sample(guard,guard.walk_clip)
    hero.scale = Vector3.ONE*(1.06 if in_town else 1.84)

# 三处主角面对同一套装备。只在实际换装时重新采样，驻军和巡逻兵的缓存保持原样。
func wear(gear: Dictionary, others: Array = []) -> void:
    var dress := _dress_leader.bind(gear)
    var standing := _sample(guard, guard.idle_clip, false, dress)
    var walking := _sample(guard, guard.walk_clip, false, dress)
    _set_leader_poses(standing, walking)
    for party in others:
        party._set_leader_poses(standing, walking)

func _dress_leader(visual: Node2D, _parts: Array[Sprite2D], gear: Dictionary) -> Callable:
    LegionSoldier.dress_parts(visual, gear)
    return Callable()

func _set_leader_poses(standing: Poses, walking: Poses) -> void:
    hero.poses = walking if hero.poses == moving else standing
    idle = standing
    moving = walking
    hero.frame = -1
    hero.update_pose(0.0, _camera_transform())

func update_leader(p: Vector3, walking: bool, side: float) -> void:
    if absf(side)>.001: hero.facing = signf(side)
    hero.position = p
    hero.start = p
    var clip := moving if walking else idle
    if clip!=hero.poses:
        hero.frame = -1
        hero.poses = clip

func patrol_idle(kind:String) -> Poses:
    var key:="watch/"+kind
    if not _clips.has(key):
        var profile:=get(kind) as Full3dUnitProfile
        _clips[key]=_sample(profile,profile.idle_clip)
    return _clips[key]

func patrol_walk(kind: String) -> Poses:
    var key:="patrol/"+kind
    if not _clips.has(key):
        var profile:=get(kind) as Full3dUnitProfile
        _clips[key]=_sample(profile,profile.walk_clip)
    return _clips[key]

func guild_clip(role: String,walking:=false) -> Poses:
    var clip:=raider.walk_clip if walking else raider.idle_clip
    var key:="guild/"+role+"/"+String(clip)
    if not _clips.has(key):
        var costume:=Costume.new(guild_sheet,role)
        var poses:=_sample(raider,clip,true,costume.dress)
        poses.duration=costume.tempo(poses.duration)
        _clips[key]=poses
    return _clips[key]

func visitor(role: String, p: Vector2, height: float, side: float) -> Soldier:
    return _place(role,Vector3(p.x,height,p.y),side,guild_clip(role))

func _process(delta: float) -> void:
    if is_visible_in_tree(): super._process(delta*pose_speed)

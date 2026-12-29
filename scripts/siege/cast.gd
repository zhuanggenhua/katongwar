extends Node3D
## 复用驻军的原始角色分件、动作采样和贴地图集，战斗状态只读。
const Man := preload("res://scripts/siege/fighter.gd")
const Garrison := preload("res://scripts/march_garrison.gd")
const Siege := preload("res://scripts/siege/assault.gd")
const Wall := preload("res://scripts/march_masonry.gd")
const Plan := preload("res://scripts/march_approach.gd")
const Aim := preload("res://scripts/siege/aim_poses.gd")
const Pose := preload("res://scripts/siege/motion.gd").Pose
class Body:
	var unit: Man
	var sprite := MeshInstance3D.new()
	var shadow := MeshInstance3D.new()
	var clips: Array[Garrison.Poses] = []
	var bare: Array[Garrison.Poses] = []
	var seed: float
	var slope := 0
	var mode := -1
	var face := 1.

var bodies: Array[Body] = []
var lens: Camera3D
var passage: Material
var _library: Garrison

func bind(battle: Siege,library: Garrison,camera: Camera3D,tunnel: Material) -> void:
	bind_army(battle.army,library,camera,battle.gear.crew,tunnel)

func bind_army(army: Array[Man],library: Garrison,camera: Camera3D,crew: Array[Man]=[],tunnel: Material=null) -> void:
	_library = library
	lens = camera
	passage = tunnel
	var samples := {}
	for unit in army:
		var profile := unit.profile
		var helper := unit in crew
		# 同种武器可配不同角色和动作。外层与单动作缓存均按配置实例隔离。
		var key := "%d/%d" % [profile.get_instance_id(),int(helper)]
		var bare_key := key + "/bare"
		if not samples.has(key):
			samples[key] = _sample(profile,helper,false)
			if profile.stats.shield>0.: samples[bare_key] = _sample(profile,helper,true)
		var b := Body.new()
		b.unit = unit
		b.clips = samples[key]
		if samples.has(bare_key): b.bare = samples[bare_key]
		b.seed = fposmod(.618034*bodies.size(),1.)
		b.shadow.mesh = b.clips[0].shadow
		for node in [b.sprite,b.shadow]:
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(node)
		bodies.append(b)
	refresh()

static func _unshield(visual: Node2D,parts: Array[Sprite2D]) -> Callable:
	parts.erase(visual.get_node("HandLeft/Shield"))
	return Callable()

func _sample(profile: Full3dUnitProfile,helper: bool,bare: bool) -> Array[Garrison.Poses]:
	var poses: Array[Garrison.Poses] = []
	for clip: StringName in [profile.idle_clip,profile.run_clip,profile.attack_clips[0],profile.death_clip,&"reactions/Hit",profile.walk_clip]:
		if clip==profile.attack_clips[0] and not helper:
			# 在部署时采样，共享各武器角度，避免第一轮接敌时阻塞主线程。
			for slope in range(-4,5): Aim.clip(_library,profile,slope,bare)
			poses.append(Aim.clip(_library,profile,0,bare))
			continue
		var slot := "siege/%d/%s/%d/%d" % [profile.get_instance_id(),clip,int(helper),int(bare)]
		if not _library._clips.has(slot):
			_library._clips[slot] = _library._sample(profile,clip,helper,_unshield if bare else Callable())
		poses.append(_library._clips[slot])
	return poses

# 命中由离散战斗步触发。前摇、收势各自映射，接触步必须落在原武器的事件姿势。
static func attack_phase(man: Man) -> float:
	var ratio := man.profile.attack_contact_fraction
	var hit := ceilf(Man.SWING_TIME*ratio/Siege.STEP)*Siege.STEP
	if man.swing<hit: return man.swing/hit*ratio
	# 30 Hz 显示可能隔一个物理步才刷新，让接触姿态至少覆盖一次刷新。
	if man.swing<hit+1.5*Siege.STEP: return ratio
	return lerpf(ratio,1.,inverse_lerp(hit+Siege.STEP,Man.SWING_TIME,man.swing))

func _attack(b: Body,bare: bool) -> Garrison.Poses:
	var man := b.unit
	var chest := Vector3.UP*.94
	var d := lens.unproject_position(man.pos+chest).direction_to(lens.unproject_position(man.aim+chest))
	if absf(d.x)>.15: b.face = signf(d.x)
	var angle := atan2(d.y,absf(d.x))/(PI/8.)
	if b.mode!=Pose.ATTACK or absf(angle-b.slope)>.64:
		b.slope = roundi(angle)
	return Aim.clip(_library,man.profile,b.slope,bare)

func refresh() -> void:
	var view := lens.global_basis
	for b in bodies:
		var man := b.unit
		if not man.deployed or man.dead_time>1.35:
			b.sprite.visible = false
			b.shadow.visible = false
			continue
		b.sprite.visible = true
		var movement := man.motion
		var bare := man.armor<=0. and not b.bare.is_empty()
		var clips := b.bare if bare else b.clips
		var mode := movement.pose(man.hp<=0.,man.swing>=0.,clips[Pose.HIT].duration)
		var clip := clips[mode]
		var phase := b.seed+man.age/clip.duration
		if mode==Pose.ATTACK:
			clip = _attack(b,bare)
			phase = attack_phase(man)
		else:
			var dot := movement.heading.dot(view.x)
			if absf(dot)>.17 and mode!=Pose.DEAD: b.face = signf(dot)
			match mode:
				Pose.DEAD: phase = man.dead_time/clip.duration
				Pose.HIT: phase = movement.hit_time/clip.duration
				Pose.WALK: phase = b.seed+movement.walk_time/clip.duration
				Pose.RUN: phase = b.seed+movement.run_time/clip.duration
		b.mode = mode
		var index := roundi(phase*clip.frames.size())
		if mode==Pose.IDLE or mode==Pose.WALK or mode==Pose.RUN:
			index = posmod(index,clip.frames.size())
		else:
			index = clampi(index,0,clip.frames.size()-1)
		var mesh := clip.frames[index]
		if b.sprite.mesh!=mesh: b.sprite.mesh = mesh
		var at := man.pos
		var climbing := absf(absf(at.z)-Plan.WALL_GAP)<1.8 and at.x>-.8 and at.x<13.2 and at.y>.01
		var up := view.y
		if at.y>.25 and lens.position.y>at.y+1.:
			var ray := lens.position-at
			up += ray*((1.-up.y)/ray.y)
		b.sprite.transform = Transform3D(Basis(view.x*b.face,up,view.z),at)
		b.sprite.material_override = passage if absf(at.x)<Wall.PASSAGE_HALF+1. and absf(at.z)<Wall.HALF_GATE and at.y<1. else null
		b.shadow.visible = man.hp>0. and not climbing
		b.shadow.position = at

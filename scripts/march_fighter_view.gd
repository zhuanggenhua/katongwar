extends RefCounted
## 每场战斗一个显示适配器。原角色负责骨骼求值，战场宿主负责销毁全部三维节点。

const Garrison := preload("res://scripts/march_garrison.gd")
const Terrain := preload("res://scripts/march_river.gd")
const CHEST := Vector3.UP * 0.84

class Part:
	var sprite: Sprite2D
	var rect: Rect2
	var tint := Color.TRANSPARENT
	var ancestors: Array[CanvasItem] = []

	func color() -> Color:
		if not sprite.visible:
			return Color.TRANSPARENT
		var result := sprite.self_modulate * sprite.modulate
		for parent in ancestors:
			if not parent.visible:
				return Color.TRANSPARENT
			result *= parent.modulate
		return result

class Fighter:
	var actor: LegionSoldier
	var body: MeshInstance3D
	var shadow: MeshInstance3D
	var mesh := ArrayMesh.new()
	var parts: Array[Part] = []
	var vertices := PackedVector3Array()
	var colors := PackedColorArray()
	var arrays: Array = []
	var facing := 1.0
	var factor: float
	var contacts: Dictionary[StringName, float] = {}

var keep_front: Callable
## 朝向相机的纸片在斜坡上可能穿地。只由有坡度的场景启用，东门保持原深度。
var relief_bias := 0.0
var _camera: Camera3D
var _ground: Terrain
var _meters_per_pixel: float
var _fighters: Array[Fighter] = []

func setup(level: Node3D, host: Node3D, actors: Array[LegionSoldier], pixels_per_meter: float) -> void:
	var units := level.get_node("Garrison") as Garrison
	_camera = level.get_node("Camera3D") as Camera3D
	_ground = level.get_node("Ground") as Terrain
	_meters_per_pixel = 1.0 / pixels_per_meter
	var profiles: Dictionary[TroopStats.Role, Full3dUnitProfile] = {
		TroopStats.Role.GUARD: units.guard,
		TroopStats.Role.SPEAR: units.spear,
		TroopStats.Role.RAIDER: units.raider,
	}
	for actor in actors:
		var role := actor.regiment.stats.role
		var profile: Full3dUnitProfile = profiles[role]
		var f := Fighter.new()
		f.actor = actor
		f.factor = profile.canvas_to_world_scale * profile.model_scale * Garrison.HEIGHT_SCALE[role] * Garrison.GARRISON_SCALE
		f.facing = -1.0 if actor.regiment.facing.x < 0.0 else 1.0
		var shadow := actor.visual.get_node("Shadow") as Sprite2D
		var atlas := (shadow.texture as AtlasTexture).atlas
		f.shadow = units._mesh_node("Shadow")
		var shadow_parts: Array[Sprite2D] = [shadow]
		f.shadow.mesh = units._mesh(actor, shadow_parts, f.factor, units._material(atlas, true), true)
		host.add_child(f.shadow)
		f.body = units._mesh_node("Fighter")
		f.body.mesh = f.mesh
		f.body.material_override = units._material(atlas, false)
		host.add_child(f.body)
		for clip: StringName in [&"Attack", &"Jump Attack"]:
			if actor.animation.has_animation(clip):
				f.contacts[clip] = WeaponDirection2D.contact_time(actor.animation.get_animation(clip), actor.directional_attack_event)
		_bind_parts(f, shadow, atlas)
		_fighters.append(f)
	refresh()

## 每个分件固定占一个四边形，原动画中暂时隐藏的分件仍保留槽位。
func _bind_parts(f: Fighter, shadow: Sprite2D, atlas: Texture2D) -> void:
	var indices := PackedInt32Array()
	var uvs := PackedVector2Array()
	for node in f.actor.visual.find_children("*", "Sprite2D", true, false):
		var sprite := node as Sprite2D
		var texture := sprite.texture as AtlasTexture
		if sprite == shadow or texture == null:
			continue
		assert(texture.atlas == atlas)
		var part := Part.new()
		part.sprite = sprite
		part.rect = sprite.get_rect()
		var parent := sprite.get_parent() as CanvasItem
		while parent != f.actor:
			part.ancestors.append(parent)
			parent = parent.get_parent() as CanvasItem
		for index in Garrison.TRIANGLES:
			indices.append(f.parts.size() * 4 + index)
		for corner in Garrison.CORNERS:
			var uv := Vector2(1.0 - corner.x if sprite.flip_h else corner.x, 1.0 - corner.y if sprite.flip_v else corner.y)
			uvs.append((texture.region.position + Vector2(0.5, 0.5) + uv * (texture.region.size - Vector2.ONE)) / atlas.get_size())
		f.parts.append(part)
	f.vertices.resize(uvs.size())
	f.colors.resize(uvs.size())
	f.arrays.resize(Mesh.ARRAY_MAX)
	f.arrays[Mesh.ARRAY_TEX_UV] = uvs
	f.arrays[Mesh.ARRAY_INDEX] = indices
	# 动态更新顶点时引擎不会自动重算包围盒，预留跳跃与纵向出手的空间。
	f.mesh.custom_aabb = AABB(Vector3(-4.0, -3.0, -1.0), Vector3(8.0, 9.0, 6.0))

func _foot(position: Vector2) -> Vector3:
	var p := position * _meters_per_pixel
	return _ground.to_global(Vector3(p.x, _ground.surface_y(p.x, p.y), p.y))

func refresh() -> void:
	var view := _camera.global_basis
	for f in _fighters:
		var actor := f.actor
		if not is_instance_valid(actor) or actor.regiment.withdrawn:
			f.body.hide()
			f.shadow.hide()
			continue
		f.body.show()
		f.shadow.visible = actor.alive
		var foot := _foot(actor.position)
		f.shadow.global_position = foot
		f.body.global_transform = Transform3D(view, foot)
		var depth := 0.0
		if actor.alive:
			depth = _project_aim(f, foot)
		actor.visual.scale.x = absf(actor.visual.scale.x) * f.facing
		_upload_pose(f, depth)

func _project_aim(f: Fighter, foot: Vector3) -> float:
	var actor := f.actor
	var attacking := actor.attack_time > 0.0
	var target := actor.attack_target if attacking else actor.melee_focus
	var heading := actor.velocity.normalized() if actor.moving and not actor.velocity.is_zero_approx() else actor.regiment.facing
	if keep_front.is_valid() and keep_front.call(actor):
		heading = actor.regiment.facing
	var aim := foot + Vector3(heading.x, 0, heading.y)
	if is_instance_valid(target):
		aim = _foot(target.position)
	var direction := _camera.unproject_position(foot + CHEST).direction_to(_camera.unproject_position(aim + CHEST))
	# 纯上下接触时沿用上一帧的屏幕朝向，避免被逻辑层的世界 X 朝向覆盖。
	if absf(direction.x) > 0.13:
		f.facing = signf(direction.x)
	if not attacking or not is_instance_valid(target):
		return 0.0
	actor.visual.scale.x = absf(actor.visual.scale.x) * f.facing
	actor.apply_attack_direction(direction)
	var contact: float = f.contacts.get(actor.animation.current_animation, -1.0)
	if contact < 0.0:
		return 0.0
	var phase := 1.0 - smoothstep(0.09, 0.30, absf(actor.animation.current_animation_position - contact))
	var separation := (aim - foot).dot(_camera.global_basis.z)
	return clampf(separation + 0.04, 0.0, actor.regiment.stats.reach * _meters_per_pixel) * phase

func _upload_pose(f: Fighter, contact_depth: float) -> void:
	var rebuild := f.mesh.get_surface_count() == 0
	var inverse := f.actor.global_transform.affine_inverse()
	for i in f.parts.size():
		var part := f.parts[i]
		var tint := part.color()
		var start := i * 4
		if tint.a <= 0.01:
			for j in 4:
				f.vertices[start + j] = Vector3.ZERO
			continue
		if tint != part.tint:
			part.tint = tint
			for j in 4:
				f.colors[start + j] = tint
			rebuild = true
		var pose := inverse * part.sprite.global_transform
		for j in 4:
			var p := pose * (part.rect.position + part.rect.size * Garrison.CORNERS[j])
			p = (p - Garrison.FOOT) * f.factor
			f.vertices[start + j] = Vector3(p.x, -p.y, i * 0.001)
		if part.sprite == f.actor.directional_attack_weapon and f.actor.attack_time > 0.0:
			_adjust_depth(f, start, contact_depth)
	if relief_bias > 0.0:
		# 以眼位为中心等比收近，屏幕投影、脚点、彼此遮挡顺序均不变。
		var eye := f.body.to_local(_camera.global_position)
		for j in f.vertices.size():
			f.vertices[j] = f.vertices[j].lerp(eye, relief_bias)
	# 仅装备颜色变化时重建表面。普通帧的顶点流只有位置，UV、颜色、索引不重复提交。
	if rebuild:
		f.mesh.clear_surfaces()
		f.arrays[Mesh.ARRAY_VERTEX] = f.vertices
		f.arrays[Mesh.ARRAY_COLOR] = f.colors
		f.mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, f.arrays, [], {}, Mesh.ARRAY_FLAG_USE_DYNAMIC_UPDATE)
		f.arrays[Mesh.ARRAY_VERTEX] = null
		f.arrays[Mesh.ARRAY_COLOR] = null
	else:
		f.mesh.surface_update_vertex_region(0, 0, f.vertices.to_byte_array())

## 仅抬出手部件。沿各顶点原视线补足离地高度和目标视深，轮廓、握点和屏幕长度不变。
## 仍参加正常深度测试，前方的墙体或其他更近的单位可以遮住部件。
func _adjust_depth(f: Fighter, start: int, contact_depth: float) -> void:
	var eye := f.body.to_local(_camera.global_position)
	var height := _camera.global_position.y - f.body.global_position.y
	if height <= 0.0 or eye.z <= 0.0:
		return
	var amount := contact_depth / eye.z
	for j in 4:
		var y := (f.body.global_basis * f.vertices[start + j]).y
		if y < 0.0:
			amount = maxf(amount, -y / (height - y))
	for j in 4:
		var vertex := f.vertices[start + j]
		f.vertices[start + j] = vertex.lerp(eye, amount)

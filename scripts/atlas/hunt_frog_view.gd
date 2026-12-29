extends "res://scripts/march_fighter_view.gd"
## 沿用东门的地面投影与动态网格。时序、分件变换和透明度由原巨蛙的骨骼动画提供。

const Monster := preload("res://scripts/atlas/hunt_monster.gd")
# Swallow 双角色动作台的站姿，沿用盾卫世界单位换算。
const WORLD_WIDTH := 4.22
# 原始图集站姿的可见轮廓从 x=-800.5 到 801.5，前后掌底位于骨架 y=0。
const REST_WIDTH := 1602.0
# 咬合判定靠近前掌。放大体型时让后躯向后展开，保留嘴沿与盾面的接触距离。
const PALM_OFFSET := .70

class Frog extends Fighter:
	var sole: Vector2
	var shade: Part
	var shadow_material: StandardMaterial3D
	var skin: StandardMaterial3D

func setup(level: Node3D, host: Node3D, actors: Array[LegionSoldier], pixels_per_meter: float) -> void:
	var units := level.get_node("Garrison") as Garrison
	_camera = level.get_node("Camera3D") as Camera3D
	_ground = level.get_node("Ground") as Terrain
	_meters_per_pixel = 1.0 / pixels_per_meter
	for actor in actors:
		var frog := Frog.new()
		frog.actor = actor
		var rig := (actor as Monster).body.get_node("Rig") as Skeleton2D
		var setup_pose := actor.global_transform.affine_inverse() * rig.global_transform
		frog.sole = setup_pose.origin
		frog.factor = WORLD_WIDTH / (REST_WIDTH * setup_pose.x.length())
		frog.facing = -1.0 if actor.regiment.facing.x > 0.0 else 1.0
		var shadow := rig.get_node("root/shadow/slot_shade") as Sprite2D
		var atlas := shadow.texture
		frog.skin = units._material(atlas, false)
		frog.body = units._mesh_node("Frog")
		frog.body.mesh = frog.mesh
		frog.body.material_override = frog.skin
		host.add_child(frog.body)
		_bind_regions(frog, rig, shadow)
		frog.shadow = units._mesh_node("FrogShadow")
		frog.shadow_material = units._material(atlas, true)
		var quad := QuadMesh.new()
		quad.size = shadow.region_rect.size * frog.factor
		var uv := _region(shadow)
		frog.shadow_material.uv1_scale = Vector3(uv.size.x, uv.size.y, 1.0)
		frog.shadow_material.uv1_offset = Vector3(uv.position.x, uv.position.y, 0.0)
		quad.material = frog.shadow_material
		frog.shadow.mesh = quad
		host.add_child(frog.shadow)
		_fighters.append(frog)
	refresh()

static func _region(sprite: Sprite2D) -> Rect2:
	var size := sprite.texture.get_size()
	return Rect2((sprite.region_rect.position + Vector2.ONE * 0.5) / size,
		(sprite.region_rect.size - Vector2.ONE) / size)

func _bind_regions(frog: Frog, rig: Skeleton2D, shadow: Sprite2D) -> void:
	var slots := rig.find_children("slot_*", "Sprite2D", true, false)
	# Spine 的槽顺序由 z_index 给定，骨骼父子遍历顺序与遮挡顺序不同。
	slots.sort_custom(func(a: Sprite2D, b: Sprite2D) -> bool: return a.z_index < b.z_index)
	var indices := PackedInt32Array()
	var uvs := PackedVector2Array()
	for sprite: Sprite2D in slots:
		assert(sprite.region_enabled and sprite.texture == shadow.texture)
		var part := Part.new()
		part.sprite = sprite
		part.rect = sprite.get_rect()
		var parent := sprite.get_parent() as CanvasItem
		while parent != frog.actor:
			part.ancestors.append(parent)
			parent = parent.get_parent() as CanvasItem
		if sprite == shadow:
			frog.shade = part
			continue
		var uv := _region(sprite)
		for index in Garrison.TRIANGLES:
			indices.append(frog.parts.size() * 4 + index)
		for corner in Garrison.CORNERS:
			uvs.append(uv.position + corner * uv.size)
		frog.parts.append(part)
	frog.vertices.resize(uvs.size())
	frog.colors.resize(uvs.size())
	frog.arrays.resize(Mesh.ARRAY_MAX)
	frog.arrays[Mesh.ARRAY_TEX_UV] = uvs
	frog.arrays[Mesh.ARRAY_INDEX] = indices
	frog.mesh.custom_aabb = AABB(Vector3(-5, -3, -1), Vector3(10, 10, 8))

func _project_aim(f: Fighter, foot: Vector3) -> float:
	# 巨蛙原画朝左，正对镜头时保持原侧向。咬合不走盾剑的武器旋转逻辑。
	var actor := f.actor
	var target := actor.attack_target if actor.attack_time > 0.0 else actor.melee_focus
	var heading := actor.velocity.normalized() if actor.moving and actor.velocity.length_squared() > 64.0 else actor.regiment.facing
	var aim := _foot(target.position) if is_instance_valid(target) else foot + Vector3(heading.x, 0, heading.y)
	var direction := _camera.unproject_position(foot + CHEST).direction_to(_camera.unproject_position(aim + CHEST))
	if absf(direction.x) > 0.13:
		f.facing = -signf(direction.x)
	return 0.0

func _anchor(frog: Frog) -> Vector3:
	var delta := (frog.sole - Garrison.FOOT) * frog.factor
	return Vector3(delta.x - frog.facing * PALM_OFFSET, -delta.y, 0)

func foot_world(f: Fighter) -> Vector3:
	var frog := f as Frog
	return frog.body.to_global(_anchor(frog))

func _upload_pose(f: Fighter, contact_depth: float) -> void:
	var frog := f as Frog
	# 东门网格以盾卫足底为原点。补偿一次固定锚点差，保留跳步的真实离地高度。
	frog.body.global_position -= frog.body.global_basis * _anchor(frog)
	if not frog.actor.alive:
		frog.skin.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	super._upload_pose(f, contact_depth)
	var tint := frog.shade.color()
	frog.shadow.visible = tint.a > 0.01
	if not frog.shadow.visible:
		return
	frog.shadow_material.albedo_color = tint
	var pose := frog.actor.global_transform.affine_inverse() * frog.shade.sprite.global_transform
	var right := _camera.global_basis.x
	var back := right.cross(Vector3.UP)
	var center := (pose.origin - frog.sole) * frog.factor
	center.x += frog.facing * PALM_OFFSET
	# 阴影沿地面随视角转动，宽度和深度仍由原 shadow 骨骼驱动。
	var x := right * pose.x.x + back * pose.x.y
	var y := -right * pose.y.x - back * pose.y.y
	var at := foot_world(frog) + right * center.x + back * center.y + Vector3.UP * 0.022
	frog.shadow.global_transform = Transform3D(Basis(x, y, Vector3.UP), at)

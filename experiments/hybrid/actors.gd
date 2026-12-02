extends MeshInstance3D
## Convert the live animated CanvasItem pose to cutout geometry sharing the original atlas.

const ATLAS: Texture2D = preload("res://assets/character_maker/atlas/parts.png")
const UNIT: float = 0.01
const QUAD_TRIANGLES: Array[int] = [0, 1, 2, 0, 2, 3]
const CORNERS: Array[Vector2] = [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.DOWN]
const SPRITE_SCALE: float = 0.92

class ActorPose:
    var soldier: LegionSoldier
    var parts: Array[Sprite2D] = []

var poses: Array[ActorPose] = []
var ground: ForestGround3D
var batch: ArrayMesh = ArrayMesh.new()
var atlas_dimensions: Vector2 = ATLAS.get_size()
var vertices: PackedVector3Array
var uvs: PackedVector2Array
var colors: PackedColorArray

func bind(soldiers: Array[LegionSoldier], surface: ForestGround3D) -> void:
    ground = surface
    for soldier: LegionSoldier in soldiers:
        var pose: ActorPose = ActorPose.new()
        pose.soldier = soldier
        for node: Node in soldier.visual.find_children("*", "Sprite2D", true, false):
            var part: Sprite2D = node as Sprite2D
            if part.name != &"Shadow":
                pose.parts.append(part)
        poses.append(pose)
    var material: StandardMaterial3D = StandardMaterial3D.new()
    material.albedo_texture = ATLAS
    material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
    material.alpha_scissor_threshold = 0.38
    material.cull_mode = BaseMaterial3D.CULL_DISABLED
    material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    material.vertex_color_use_as_albedo = true
    material.vertex_color_is_srgb = true
    material_override = material
    mesh = batch

func update_pose(camera_basis: Basis) -> void:
    vertices.clear()
    uvs.clear()
    colors.clear()
    for pose: ActorPose in poses:
        var soldier: LegionSoldier = pose.soldier
        if soldier.regiment.withdrawn or not soldier.visible:
            continue
        var foot: Vector3 = ground.world_point(soldier.position,0.027)
        var heading: Vector2 = soldier.velocity if soldier.regiment.routing else soldier.regiment.facing
        if is_instance_valid(soldier.attack_target):
            heading = soldier.position.direction_to(soldier.attack_target.position)
        var face: float = Vector2(camera_basis.x.x,camera_basis.x.z).dot(heading)
        if absf(face)>0.06:
            soldier.visual.scale.x = -0.60 if face<0.0 else 0.60
        var actor_origin: Vector2 = soldier.global_position
        for index: int in pose.parts.size():
            var part: Sprite2D = pose.parts[index]
            var texture: AtlasTexture = part.texture as AtlasTexture
            if texture == null or not part.visible:
                continue
            var color: Color = part.self_modulate * part.modulate
            var ancestor: CanvasItem = part.get_parent() as CanvasItem
            while ancestor != soldier:
                if not ancestor.visible:
                    color.a = 0.0
                    break
                color *= ancestor.modulate
                ancestor = ancestor.get_parent() as CanvasItem
            if color.a <= 0.01:
                continue
            var rect: Rect2 = part.get_rect()
            var region: Rect2 = texture.region
            var transform_2d: Transform2D = part.global_transform
            var offset: Vector2 = transform_2d * rect.position - actor_origin
            var origin: Vector3 = foot + camera_basis.z * (float(index) * 0.00045)
            var anchor: Vector3 = origin + _plane_vector(offset,camera_basis)
            var local_x: Vector3 = _plane_vector(transform_2d.x * rect.size.x,camera_basis)
            var local_y: Vector3 = _plane_vector(transform_2d.y * rect.size.y,camera_basis)
            var uv_origin: Vector2 = (region.position + Vector2(0.5,0.5)) / atlas_dimensions
            var uv_size: Vector2 = (region.size - Vector2.ONE) / atlas_dimensions
            var flip_x: bool = part.flip_h
            var flip_y: bool = part.flip_v
            for corner_index: int in QUAD_TRIANGLES:
                var corner: Vector2 = CORNERS[corner_index]
                vertices.append(anchor + local_x * corner.x + local_y * corner.y)
                var sample: Vector2 = Vector2(1.0 - corner.x if flip_x else corner.x, 1.0 - corner.y if flip_y else corner.y)
                uvs.append(uv_origin + sample * uv_size)
                colors.append(color)
    batch.clear_surfaces()
    if vertices.is_empty():
        return
    var arrays: Array = []
    arrays.resize(Mesh.ARRAY_MAX)
    arrays[Mesh.ARRAY_VERTEX] = vertices
    arrays[Mesh.ARRAY_TEX_UV] = uvs
    arrays[Mesh.ARRAY_COLOR] = colors
    batch.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)

func _plane_vector(offset: Vector2, basis: Basis) -> Vector3:
    return (basis.x * offset.x - basis.y * offset.y) * (UNIT * SPRITE_SCALE)

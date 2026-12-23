@tool
extends Node3D
## 固定侧向视角。草地使用原地图的格子，林缘按纵深布置。
@export var trees: Array[Texture2D]
@export var bushes: Array[Texture2D]
@export var stones: Array[Texture2D]
@export var grasses: Array[Texture2D]
@export var shadow: Texture2D
@export var layout_seed: int = 473

var _feet: Dictionary[Texture2D, float] = {}
var _rng := RandomNumberGenerator.new()

func _ready() -> void:
	_rng.seed = layout_seed
	_sow()
	_ridge(-140, 13, 3.5, Color("a1cddd"))
	_ridge(-104, 9, 2.8, Color("83b9c6"))
	_ridge(-79, 5, 2.3, Color("65a69c"))
	_woodland()
	_margins()
	_wildflowers()

func _woodland() -> void:
	for band in range(3):
		var z: float = -58.0 + band * 15.0
		var x: float = z - 4.0
		while x < -z:
			var pos := Vector3(x, 0, z + 5.0 * sin(x * 0.19) + _rng.randf_range(-3, 3))
			if band == 0 or (absf(x - 4) > 6.0 * band and cos(x * 0.33 + band) > -0.73):
				_plant(_pick(trees), pos, _rng.randf_range(3.3, 6.3) + 1.7 * cos(x * 0.21), band == 2)
			x += _rng.randf_range(0.7, 2.35) if band < 2 else _rng.randf_range(1.5, 3.6)

func _margins() -> void:
	_rng.seed = layout_seed + 43
	for side in [-1.0, 1.0]:
		for z: float in [-19, -14, -7, 1, 6, 11]:
			var x: float = side * (22.0 - z) * _rng.randf_range(0.64, 0.82)
			var pos := Vector3(x, 0, z)
			if z < 0 or (side < 0 and z == 6) or (side > 0 and z == 1):
				_plant(_pick(trees), pos, _rng.randf_range(4.2, 6.3), true)
			_plant(_pick(stones), pos + Vector3(-side * 1.4, 0, 0.65), _rng.randf_range(0.5, 1.0), true)
			_plant(_pick(bushes), pos + Vector3(-side * 0.4, 0, 1.1), _rng.randf_range(0.6, 1.0), true)
	_plant(trees[1], Vector3(-9.62, 0, 11.55), 4.4, true)
	_plant(trees[2], Vector3(9.85, 0, 11.3), 5.2, true)
	_plant(bushes[0], Vector3(8.5, 0, 11.65), 1.1, true)
	_plant(stones[0], Vector3(-8.35, 0, 11.65), 0.84, true)

func _wildflowers() -> void:
	for i in range(175):
		var z := _rng.randf_range(-26, 13)
		var x := (22.0 - z) * _rng.randf_range(-0.78, 0.78)
		var edge := absf(x) > (22.0 - z) * 0.49 or z < -14 or z > 9
		if not edge and _rng.randf() < 0.65:
			continue
		for j in range(_rng.randi_range(2, 5) if edge else 1):
			var pos := Vector3(x + _rng.randf_range(-0.7, 0.7), 0, z + _rng.randf_range(-0.3, 0.3))
			_plant(_pick(grasses), pos, _rng.randf_range(0.13, 0.34) if edge else 0.14, false)

func _sow() -> void:
	var tiles: TileMapLayer = $GrassAtlas/MeadowTiles
	for row in range(4):
		for col in range(4):
			# (4,3) 是完整草芯，其余过渡格需要匹配相邻地形。
			var flip := TileSetAtlasSource.TRANSFORM_FLIP_H if (col + row * 2) % 3 == 1 else 0
			tiles.set_cell(Vector2i(col, row), 0, Vector2i(4, 3), flip)
	var mat: ShaderMaterial = $Ground.material_override
	mat.set_shader_parameter("meadow", $GrassAtlas.get_texture())
	$GrassAtlas.render_target_update_mode = SubViewport.UPDATE_ONCE

func _pick(pool: Array[Texture2D]) -> Texture2D:
	return pool[_rng.randi_range(0, pool.size() - 1)]

func _plant(tex: Texture2D, pos: Vector3, height: float, shade: bool) -> void:
	var sprite := Sprite3D.new()
	sprite.texture = tex
	sprite.pixel_size = height / tex.get_height()
	sprite.flip_h = _rng.randf() > 0.5
	if not _feet.has(tex):
		var bounds := tex.get_image().get_used_rect()
		_feet[tex] = float(bounds.end.y - 1) / tex.get_height() - 0.5
	sprite.position = pos + Vector3.UP * height * _feet[tex]
	sprite.modulate = Color.WHITE.lerp(Color("b4dbef"), clampf((-pos.z - 12) / 76.0, 0, 0.6))
	if pos.z < -15:
		sprite.modulate.a = clampf(1.0 + (pos.z + 15.0) / 105.0, 0.58, 1)
	sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	$Forest.add_child(sprite)
	if shade:
		var patch := Sprite3D.new()
		patch.texture = shadow
		patch.pixel_size = sprite.pixel_size * tex.get_width() / shadow.get_width()
		patch.position = pos + Vector3(-height * 0.08, 0.025, -0.12 if height < 1.5 else 0.0)
		patch.render_priority = -1
		patch.rotation.x = -PI / 2
		patch.modulate = Color(0.1, 0.18, 0.2, 0.25)
		$Forest.add_child(patch)

func _ridge(z: float, base: float, amplitude: float, tint: Color) -> void:
	var strip := ImmediateMesh.new()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = tint
	strip.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP, mat)
	for i in range(-180, 181):
		var h := base + amplitude * (sin(i * 0.069 + z) + 0.36 * cos(i * 0.16 + z) + 0.1 * sin(i * 0.43))
		strip.surface_add_vertex(Vector3(i, -1, z))
		strip.surface_add_vertex(Vector3(i, h, z))
	strip.surface_end()
	var hills := MeshInstance3D.new()
	hills.mesh = strip
	$Forest.add_child(hills)


extends MultiMeshInstance3D
## One XY plane per instance. In this fixed camera study, world up is Y.
## The caller owns simulation, facing and lifetime. Only visual phase lives here.
const CODE := """
shader_type spatial;
render_mode unshaded, cull_disabled;
uniform sampler2D atlas : source_color, filter_linear, repeat_disable;
uniform vec2 cells;
uniform float frame_count;
uniform float tick;
varying flat vec2 cell;
void vertex() {
	float k = mod(floor(INSTANCE_CUSTOM.x + tick * INSTANCE_CUSTOM.y), frame_count);
	cell = vec2(mod(k, cells.x), floor(k / cells.x));
}
void fragment() {
	vec2 margin = 0.5 * cells / vec2(textureSize(atlas, 0));
	vec2 at = (cell + clamp(UV, margin, vec2(1.0) - margin)) / cells;
	vec4 col = texture(atlas, at);
	ALBEDO = col.rgb;
	ALPHA = col.a;
	ALPHA_SCISSOR_THRESHOLD = 0.5;
}
"""

var surface: ShaderMaterial
var cells_total: int
var centre_y: float

static func valid_grid(pixels: Vector2i, grid: Vector2i, frames: int, foot: float) -> bool:
	return grid.x > 0 and grid.y > 0 and pixels.x > 0 and pixels.y > 0 \
		and pixels.x % grid.x == 0 and pixels.y % grid.y == 0 \
		and frames > 0 and frames <= grid.x * grid.y \
		and foot >= 0.0 and foot <= float(pixels.y) / grid.y

func setup(texture: Texture2D, grid: Vector2i, frames: int, foot: float, height: float, count: int) -> bool:
	if texture == null or count <= 0 or height <= 0 or not valid_grid(texture.get_size(), grid, frames, foot):
		return false
	cells_total = frames
	var size := texture.get_size() / Vector2(grid)
	centre_y = height * (foot / size.y - 0.5)
	var quad := QuadMesh.new()
	quad.size = Vector2(height * size.x / size.y, height)
	surface = ShaderMaterial.new()
	var shader := Shader.new()
	shader.code = CODE
	surface.shader = shader
	surface.set_shader_parameter("atlas", texture)
	surface.set_shader_parameter("cells", Vector2(grid))
	surface.set_shader_parameter("frame_count", float(frames))
	surface.set_shader_parameter("tick", 0.0)
	quad.material = surface
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_custom_data = true
	batch.mesh = quad
	batch.instance_count = count
	multimesh = batch
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return true

func foot_transform(local_foot: Vector3) -> Transform3D:
	return Transform3D(Basis.IDENTITY, local_foot + Vector3.UP * centre_y)

func phase_data(phase: int, playing: bool) -> Color:
	return Color(float(posmod(phase, cells_total)), float(playing), 0, 1)

func place(i: int, local_foot: Vector3, phase: int, playing: bool = true) -> void:
	multimesh.set_instance_transform(i, foot_transform(local_foot))
	multimesh.set_instance_custom_data(i, phase_data(phase, playing))

func set_tick(sample: int) -> void:
	surface.set_shader_parameter("tick", float(posmod(sample, cells_total)))


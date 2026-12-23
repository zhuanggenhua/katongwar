extends SceneTree
## Headless logic test. No file output and no renderer throughput claims.
var errors := PackedStringArray()
var checks := 0

func verify(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		errors.append(label)

func _initialize() -> void:
	var code := load(get_script().resource_path.get_base_dir().path_join("atlas_batch.gd")) as GDScript
	if not code:
		printerr("Cannot open atlas_batch.gd")
		quit(1)
		return
	var texture := ImageTexture.create_from_image(Image.create(640, 512, false, Image.FORMAT_RGBA8))
	var batch: MultiMeshInstance3D = code.new()
	var grid := Vector2i(5, 4)
	verify(not batch.call("setup",texture,Vector2i(0,4),20,101,2.35,100), "empty grid")
	verify(not batch.call("setup",texture,Vector2i(3,4),12,101,2.35,100), "non-integral cells")
	verify(not batch.call("setup",texture,grid,21,101,2.35,100), "too many frames")
	verify(not batch.call("setup",texture,grid,20,129,2.35,100), "foot outside cell")
	verify(not batch.call("setup",texture,grid,20,101,2.35,0), "zero count")
	verify(batch.call("setup",texture,grid,20,101,2.35,100), "setup")
	verify(batch.multimesh.instance_count == 100, "100 instances")
	var surface := batch.multimesh.mesh.material as ShaderMaterial
	verify(surface.get_shader_parameter("atlas") == texture, "atlas identity")
	verify(surface.get_shader_parameter("cells") == Vector2(5,4), "cells")
	for i in range(100):
		batch.call("place", i, Vector3(i,0.5,0), i*3, i != 99)
	var trs: Transform3D = batch.call("foot_transform", Vector3(9,0.5,0))
	var world := trs.origin
	verify(is_equal_approx(world.y, 0.5+2.35*(101.0/128.0-0.5)), "feet")
	verify(is_equal_approx(world.x,9.0), "x")
	var moving: Color = batch.call("phase_data", 9 * 3, true)
	var fixed: Color = batch.call("phase_data", 99 * 3, false)
	verify(moving.r == 7 and moving.g == 1, "moving phase 27 wraps to 7")
	verify(fixed.r == 17 and fixed.g == 0, "fixed phase 297 wraps to 17")
	batch.call("set_tick", 23)
	verify(surface.get_shader_parameter("tick") == 3.0, "tick wraps")
	batch.call("set_tick", -1)
	verify(surface.get_shader_parameter("tick") == 19.0, "reverse wrap")
	verify(batch.call("phase_data", -3, false) == fixed, "negative phase")
	batch.free()
	print("mass-units checks=",checks," failures=",errors.size()," ",errors)
	quit(0 if errors.is_empty() else 1)


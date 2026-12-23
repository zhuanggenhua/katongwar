extends SceneTree
## Capture an unmodified scene, or evaluate a named subtree of upright Sprite3Ds on a flat surface.
var args := {"scene":"", "out":"", "views":"0", "floor":"", "scope":".", "tolerance":"0.002", "wait":"8", "no-mcp":true}
var anchors: Dictionary = {}
var violations: Array = []
var skipped: Dictionary = {}
var tested := 0

func _initialize() -> void:
	call_deferred("_run")

func _failure(message: String) -> void:
	push_error(message)
	quit(1)

func _skip(reason: String) -> void:
	skipped[reason] = int(skipped.get(reason, 0)) + 1

func _inspect(node: Node, floor_y: float, tolerance: float) -> void:
	for n in node.find_children("*", "Sprite3D", true, false):
		var spr := n as Sprite3D
		if not spr.is_visible_in_tree() or not spr.texture:
			_skip("hidden_or_empty")
			continue
		if spr.axis != Vector3.AXIS_Z or spr.global_basis.y.normalized().dot(Vector3.UP) < 0.99999:
			_skip("non_upright")
			continue
		if not spr.centered or spr.hframes != 1 or spr.vframes != 1 or spr.flip_v or spr.region_enabled or spr.billboard != 0 or spr.fixed_size:
			_skip("custom_geometry")
			continue
		var tex := spr.texture
		if not anchors.has(tex):
			var img := tex.get_image()
			if img == null or (img.is_compressed() and img.decompress() != OK):
				anchors[tex] = null
			else:
				var rect := img.get_used_rect()
				anchors[tex] = rect.end.y - 1 - tex.get_height() * 0.5 if rect.has_area() else null
		if anchors[tex] == null:
			_skip("unreadable_alpha")
			continue
		tested += 1
		var local_y := (spr.offset.y - float(anchors[tex])) * spr.pixel_size
		var delta := spr.to_global(Vector3(0, local_y, 0)).y - floor_y
		if absf(delta) > tolerance:
			violations.append({"node":str(spr.get_path()),"gap":delta,"asset":tex.resource_path})

func _run() -> void:
	var words := OS.get_cmdline_user_args()
	var i := 0
	while i < words.size():
		var key := words[i].trim_prefix("--")
		i += 1
		if key == "no-mcp":
			continue
		if not args.has(key) or i >= words.size():
			_failure("Unknown or incomplete argument " + key)
			return
		args[key] = words[i]
		i += 1
	var dst := str(args.out).replace("\\", "/").simplify_path()
	var root_dir := ProjectSettings.globalize_path("res://").simplify_path().trim_suffix("/")
	if not dst.is_absolute_path() or dst.contains("://") or (dst.to_lower()+"/").begins_with(root_dir.to_lower()+"/") or DirAccess.dir_exists_absolute(dst):
		_failure("Choose a new absolute output directory outside the project")
		return
	if not str(args.wait).is_valid_int() or int(args.wait)<1 or not str(args.tolerance).is_valid_float() or float(args.tolerance)<0:
		_failure("Invalid wait or tolerance")
		return
	var no_gpu := DisplayServer.get_name() == "headless"
	if (args.floor == "" and no_gpu) or (args.floor != "" and not str(args.floor).is_valid_float()):
		_failure("Use --floor <height> for headless geometry tests")
		return
	var path := str(args.scene) if args.scene else str(ProjectSettings.get_setting("application/run/main_scene",""))
	var packed := ResourceLoader.load(path, "PackedScene") as PackedScene
	if not packed or DirAccess.make_dir_recursive_absolute(dst) != OK:
		_failure("Cannot load scene or create output")
		return
	var level := packed.instantiate()
	root.add_child(level)
	current_scene = level
	for step in range(int(args.wait)):
		await process_frame
	var cam := root.get_camera_3d()
	var pivot := cam.global_position if cam else Vector3.ZERO
	var snaps: Array = []
	if args.floor != "":
		var scope := level.get_node_or_null(NodePath(args.scope))
		if scope == null:
			_failure("Inspection subtree not found")
			return
		_inspect(scope, float(args.floor), float(args.tolerance))
	if not no_gpu:
		for offset in str(args.views).split(","):
			if not offset.is_valid_float() or (not cam and float(offset) != 0.0):
				_failure("View offsets require numeric X values and a Camera3D")
				return
			if cam:
				cam.global_position = pivot + Vector3.RIGHT * float(offset)
			await process_frame
			await RenderingServer.frame_post_draw
			var img := root.get_texture().get_image()
			var name := "view-%02d.png" % snaps.size()
			if not img or img.save_png(dst.path_join(name)) != OK:
				_failure("Cannot save viewport")
				return
			snaps.append({"file":name, "x_offset":float(offset), "size":[img.get_width(),img.get_height()], "camera":str(cam.global_transform) if cam else "2D", "fov":cam.fov if cam else null})
	var result := {"engine":Engine.get_version_info().string,"project":root_dir,"scene":path,
		"renderer":RenderingServer.get_current_rendering_method(),"views":snaps,
		"checked":tested, "skipped":skipped, "issues":violations, "args":args}
	var file := FileAccess.open(dst.path_join("report.json"),FileAccess.WRITE)
	if not file:
		_failure("Cannot write report")
		return
	file.store_string(JSON.stringify(result, "  "))
	file.close()
	print("Views ",snaps.size()," checked ",tested," excluded ",skipped," issues ",violations.size())
	quit(2 if violations or (args.floor != "" and tested==0) else 0)


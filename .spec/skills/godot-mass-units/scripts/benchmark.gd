extends SceneTree
## Standalone test harness. Asset and scene paths are supplied by the caller.
var options := {"mode":"animated", "count":100, "columns":5, "rows":4, "frames":20,
	"fps":60.0, "foot-y":101.0, "height":2.35, "duration":8.0, "warmup":2.0,
	"sequence":0, "capture-time":2.0, "scene":"", "report":"", "capture":"", "atlas":"",
	"still-camera":false, "still-units":false, "no-mcp":false}
var batch: MultiMeshInstance3D
var camera: Camera3D
var origin: Vector3

func _initialize() -> void:
	call_deferred("_run")

func _parse() -> String:
	var args := OS.get_cmdline_user_args()
	var i := 0
	while i < args.size():
		var key := args[i].trim_prefix("--")
		i += 1
		if not options.has(key):
			return "unknown flag: " + key
		var kind := typeof(options[key])
		if kind == TYPE_BOOL:
			options[key] = true
			continue
		if i >= args.size():
			return "missing value: " + key
		var s := args[i]
		i += 1
		if kind == TYPE_INT and s.is_valid_int():
			options[key] = int(s)
		elif kind == TYPE_FLOAT and s.is_valid_float() and is_finite(float(s)):
			options[key] = float(s)
		elif kind == TYPE_STRING:
			options[key] = s
		else:
			return "bad value for " + key
	if not options.mode in ["empty", "static", "animated"] or not str(options.scene).begins_with("res://"):
		return "expected --scene res://... --mode empty|static|animated"
	if options.count <= 0 or options.count > 1000000 or options.duration <= 0 or options.warmup < 0 or options.fps <= 0 or options["capture-time"] < 0:
		return "invalid range"
	if options.sequence < 0 or options.sequence > 600 or (options.sequence > 0 and not options.capture):
		return "sequence needs --capture and 1..600 frames"
	if options.capture and DisplayServer.get_name() == "headless":
		return "capture requires a real renderer"
	for key in ["report","capture"]:
		var path := str(options[key]).replace("\\","/").simplify_path()
		if str(options[key]).is_empty():
			continue
		if not path.is_absolute_path() or path.contains("://") or path.to_lower().begins_with(ProjectSettings.globalize_path("res://").to_lower()) or not DirAccess.dir_exists_absolute(path.get_base_dir()) or FileAccess.file_exists(path):
			return "use a fresh absolute path outside the project for " + key
		options[key] = path
	if options.capture and options.capture.to_lower() == options.report.to_lower():
		return "outputs must differ"
	return ""

func _fail(reason: String) -> void:
	printerr("mass-units: ", reason)
	quit(2)

func _pose(t: float) -> void:
	if not options["still-camera"]:
		camera.position = origin + Vector3.RIGHT * (4.0 * sin(t * 0.5))
	if batch != null:
		if not options["still-units"]:
			batch.position.x = 1.05 * t
		if options.mode == "animated":
			batch.call("set_tick", floori(t * float(options.fps) + 0.000001))

func _run() -> void:
	var error := _parse()
	if error:
		_fail(error)
		return
	var scene := load(options.scene) as PackedScene
	if scene == null:
		_fail("missing scene")
		return
	current_scene = null
	var level := scene.instantiate()
	root.add_child(level)
	current_scene = level
	camera = root.get_camera_3d()
	if camera == null:
		_fail("active Camera3D required")
		return
	origin = camera.position
	if options.mode != "empty":
		var atlas := Image.load_from_file(options.atlas)
		if atlas == null or atlas.is_empty():
			_fail("missing --atlas PNG")
			return
		var script := load(get_script().resource_path.get_base_dir().path_join("atlas_batch.gd")) as GDScript
		if script == null:
			_fail("cannot load atlas_batch.gd")
			return
		batch = script.new()
		var grid := Vector2i(options.columns, options.rows)
		if not batch.call("setup", ImageTexture.create_from_image(atlas), grid, options.frames, options["foot-y"], options.height, options.count):
			_fail("invalid cell grid, frame count, foot or height")
			return
		var width := ceili(sqrt(float(options.count)))
		for i in range(options.count):
			var x := (float(i % width) - (width - 1) * 0.5) * 1.65
			var z := (floorf(float(i) / width) - floorf((width - 1) * 0.5)) * 1.52 - 3.0
			batch.call("place", i, Vector3(x, 0, z), i * 3, options.mode == "animated")
		root.add_child(batch)
	var start := Time.get_ticks_usec()
	while Time.get_ticks_usec() - start < options.warmup * 1e6:
		_pose((Time.get_ticks_usec() - start) * 0.000001)
		await process_frame
	if options.capture:
		var folder := str(options.capture).get_basename() + "-frames"
		if options.sequence > 0 and (DirAccess.dir_exists_absolute(folder) or DirAccess.make_dir_absolute(folder) != OK):
			_fail("sequence requires a new sibling directory")
			return
		for index in range(maxi(1, options.sequence)):
			_pose(float(options["capture-time"]) + float(index) / float(options.fps))
			await process_frame
			await RenderingServer.frame_post_draw
			var frame := root.get_texture().get_image()
			var dest := folder.path_join("%03d.png" % index) if options.sequence > 0 else str(options.capture)
			if frame == null or frame.save_png(dest) != OK:
				_fail("cannot save PNG")
				return
	_pose(0.0)
	await process_frame
	await process_frame
	var times := PackedFloat64Array()
	start = Time.get_ticks_usec()
	var last := start
	while last - start < options.duration * 1e6:
		_pose((last - start) * 0.000001)
		await process_frame
		var now := Time.get_ticks_usec()
		times.append((now - last) * 0.001)
		last = now
	var seconds := (last - start) * 0.000001
	times.sort()
	var result := {"parameters":options,"rendering":DisplayServer.get_name() != "headless",
		"backend":RenderingServer.get_current_rendering_method(),"adapter":RenderingServer.get_video_adapter_name(),
		"viewport":[root.size.x,root.size.y],"scene":level.scene_file_path,"engine":Engine.get_version_info().string,
		"elapsed_s":seconds,"frames":times.size(),"fps":times.size()/seconds,
		"frame_p50_ms":times[floori((times.size()-1)*0.50)],"frame_p99_ms":times[ceili((times.size()-1)*0.99)],
		"instances":batch.multimesh.instance_count if batch else 0,"draw_calls_last":Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)}
	var json := JSON.stringify(result)
	if options.report:
		var handle := FileAccess.open(options.report, FileAccess.WRITE)
		if not handle:
			_fail("cannot open report")
			return
		handle.store_line(json)
		handle.close()
	print(json)
	quit()



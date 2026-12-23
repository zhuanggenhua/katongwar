extends SceneTree

# 独立重载，避免把导出时留在内存里的资源误认为落盘结果。
func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 2:
		quit(1)
		return
	for id in args.slice(1):
		var base := args[0].path_join(id)
		var doc = JSON.parse_string(FileAccess.get_file_as_string(base + ".json"))
		var sf := ResourceLoader.load(base + ".res", "SpriteFrames", ResourceLoader.CACHE_MODE_IGNORE) as SpriteFrames
		if not sf or not sf.has_animation("default") or not doc is Dictionary:
			fail(id)
			return
		var meta: Dictionary = doc.meta.pixelfx
		var n := sf.get_frame_count("default")
		if meta.id != id or n < 1 or n != int(meta.frames) or n != doc.frames.size() or sf.get_animation_loop("default") != meta.loop or not is_equal_approx(sf.get_animation_speed("default"), float(meta.fps)):
			fail(id)
			return
		var size := Vector2i(int(meta.frameSize[0]), int(meta.frameSize[1]))
		for i in n:
			var tex := sf.get_frame_texture("default", i)
			if not tex or Vector2i(tex.get_size()) != size or sf.get_frame_duration("default", i) != 1.0:
				fail(id)
				return
		if not check_cache(id, n):
			fail(id)
			return
		print("SpriteFrames OK ", id, " ", n, " frames, pivot ", meta.pivot, ", cache OK")
	quit(0)


func check_cache(id: String, n: int) -> bool:
	# 只在工具进程中探测固定版本的缓存，不在游戏进程清理共享资源。
	var player = load("res://addons/pixelfx/nodes/pixel_fx_2d.gd")
	player.clear_cache()
	player.prebake(id)
	if player._cache.size() != 1:
		return false
	var track = player._cache.values()[0]
	player.prebake(id)
	var shared: bool = player._cache.size() == 1 and player._cache.values()[0] == track
	var complete: bool = track.frames.size() == n and not track.frames.has(null)
	player.prebake(id, {"flip": true})
	var isolated: bool = player._cache.size() == 2
	player.clear_cache()
	return shared and complete and isolated and player._cache.is_empty()


func fail(id: String) -> void:
	printerr("SpriteFrames/JSON mismatch: ", id)
	quit(1)

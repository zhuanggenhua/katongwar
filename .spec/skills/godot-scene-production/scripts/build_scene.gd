extends SceneTree

func _initialize() -> void:
    var args := OS.get_cmdline_user_args()
    var options := {}
    var i := 0
    while i < args.size():
        if args[i] in ["--config", "--output", "--report"] and i + 1 < args.size():
            options[args[i]] = args[i + 1]
            i += 2
        else:
            i += 1
    if not options.has("--config") or not options.has("--output") or not options.has("--report"):
        push_error("Required: --config, --output, --report")
        quit(1); return
    var root_dir := ProjectSettings.globalize_path("res://").simplify_path().trim_suffix("/").to_lower()
    for key in ["--output", "--report"]:
        var path := str(options[key]).replace("\\", "/").simplify_path()
        var ext := "tscn" if key == "--output" else "json"
        if not path.is_absolute_path() or path.contains("://") or path.get_extension() != ext or path.to_lower().begins_with(root_dir + "/") or not DirAccess.dir_exists_absolute(path.get_base_dir()) or FileAccess.file_exists(path) or DirAccess.dir_exists_absolute(path):
            push_error("Use a new external ." + ext + " path for " + key)
            quit(1); return
        options[key] = path
    var config_file := FileAccess.open(options["--config"], FileAccess.READ)
    if config_file == null:
        push_error("Cannot open config")
        quit(1); return
    var cfg = JSON.parse_string(config_file.get_as_text())
    if not cfg is Dictionary or not cfg.has("scene"):
        push_error("Invalid config or missing scene")
        quit(1); return
    var source := load(cfg.scene) as PackedScene
    if source == null:
        push_error("Cannot load scene")
        quit(1); return
    var scene := source.instantiate()
    var parent := scene.get_node_or_null(str(cfg.get("parent", ".")))
    if parent == null:
        push_error("Parent not found")
        quit(1); return
    var group := Node3D.new()
    group.name = "GeneratedVegetation"
    parent.add_child(group)
    group.owner = scene
    var rng := RandomNumberGenerator.new()
    rng.seed = int(cfg.get("seed", 1))
    var placed := {}
    var results := []
    for layer in cfg.get("layers", []):
        var id := str(layer.get("id", ""))
        var tex := load(str(layer.get("texture", ""))) as Texture2D
        var bounds = layer.get("bounds", [])
        if id.is_empty() or placed.has(id) or tex == null or bounds.size() != 4:
            push_error("Layer requires unique id, valid texture and [xmin,zmin,xmax,zmax]")
            quit(1); return
        var points: Array = []
        var count := maxi(0, int(layer.get("count", 0)))
        var spacing := maxf(0.0, float(layer.get("min_distance", 0)))
        var attempts := 0
        var max_attempts := maxi(count * int(layer.get("attempts_per_item", 50)), 0)
        while points.size() < count and attempts < max_attempts:
            attempts += 1
            var pos := Vector2(rng.randf_range(float(bounds[0]), float(bounds[2])), rng.randf_range(float(bounds[1]), float(bounds[3])))
            var ok := true
            for rect in layer.get("exclusions", []):
                if rect.size() == 4 and pos.x >= rect[0] and pos.y >= rect[1] and pos.x <= rect[2] and pos.y <= rect[3]:
                    ok = false; break
            if not ok: continue
            for point in points:
                if pos.distance_to(point) < spacing:
                    ok = false; break
            if not ok: continue
            for other in layer.get("avoid_layers", []):
                if not placed.has(str(other)):
                    push_error("Unknown or later avoid layer: " + str(other))
                    quit(1); return
                for point in placed[str(other)]:
                    if pos.distance_to(point) < float(layer.get("avoid_distance", spacing)):
                        ok = false; break
                if not ok: break
            if not ok: continue
            points.append(pos)
            var sprite := Sprite3D.new()
            sprite.name = id + "_" + str(points.size())
            sprite.texture = tex
            var h := float(layer.get("height", 1.0))
            sprite.pixel_size = h / tex.get_height()
            var used := tex.get_image().get_used_rect()
            if used.size.y == 0:
                push_error("Texture has no visible pixels: " + tex.resource_path); quit(1); return
            var foot_offset := h * (float(used.end.y - 1) / tex.get_height() - 0.5)
            sprite.position = Vector3(pos.x, float(layer.get("ground_y", 0)) + foot_offset, pos.y)
            sprite.flip_h = bool(layer["flip_h"]) if layer.has("flip_h") else rng.randf() < 0.5
            group.add_child(sprite)
            sprite.owner = scene
        placed[id] = points
        results.append({"id":id, "requested":count, "actual":points.size(), "attempts":attempts})
    var camera_cfg = cfg.get("camera", {})
    if camera_cfg.has("path"):
        var camera := scene.get_node_or_null(str(camera_cfg.path)) as Camera3D
        if camera == null:
            push_error("Camera not found"); quit(1); return
        if camera_cfg.has("position"):
            var v = camera_cfg.position; camera.position = Vector3(v[0], v[1], v[2])
        if camera_cfg.has("rotation_degrees"):
            var v = camera_cfg.rotation_degrees; camera.rotation_degrees = Vector3(v[0], v[1], v[2])
        if camera_cfg.has("fov"): camera.fov = float(camera_cfg.fov)
    var env_cfg = cfg.get("environment", {})
    if env_cfg.has("ambient_color"):
        var world := WorldEnvironment.new()
        world.name = "GeneratedEnvironment"
        world.environment = Environment.new()
        world.environment.background_mode = Environment.BG_COLOR
        world.environment.background_color = Color(str(env_cfg.get("background_color", "#8eb9ce")))
        world.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
        world.environment.ambient_light_color = Color(str(env_cfg.ambient_color))
        world.environment.ambient_light_energy = float(env_cfg.get("ambient_energy", 1.0))
        group.add_child(world); world.owner = scene
    var light_cfg = cfg.get("light", {})
    if not light_cfg.is_empty():
        var light := DirectionalLight3D.new()
        light.name = "GeneratedSun"
        var rot = light_cfg.get("rotation_degrees", [-45, 30, 0])
        light.rotation_degrees = Vector3(rot[0], rot[1], rot[2])
        light.light_color = Color(str(light_cfg.get("color", "#ffffff")))
        light.light_energy = float(light_cfg.get("energy", 1.0))
        group.add_child(light); light.owner = scene
    var packed := PackedScene.new()
    var err := packed.pack(scene)
    if err == OK: err = ResourceSaver.save(packed, options["--output"])
    if err != OK:
        push_error("Scene save failed: " + str(err)); quit(1); return
    var report := FileAccess.open(options["--report"], FileAccess.WRITE)
    if report == null:
        push_error("Report save failed"); quit(1); return
    report.store_string(JSON.stringify({"seed": int(cfg.get("seed", 1)), "layers":results}, "  "))
    report.close()
    print(JSON.stringify(results))
    scene.free()
    quit()


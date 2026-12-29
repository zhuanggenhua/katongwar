extends SceneTree
## 核对会战镜头的裁剪范围与角色分件深度预算。实际闪烁仍需对照 GPU 帧。
const Session := preload("res://scripts/field_line/session.gd")
const Scene := preload("res://scenes/field_line.tscn")
const DEPTH_LEVELS := (1 << 24) - 1

func _initialize() -> void:
	_check.call_deferred()

func _check() -> void:
	root.size = Vector2i(1600, 1000)
	var scene: Session = Scene.instantiate()
	root.add_child(scene)
	scene.set_physics_process(false)
	scene.set_process(false)
	var camera := scene.lens
	var mesh: Mesh = scene.cast.bodies[0].sprite.mesh
	var vertices: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var spacing: float = INF
	for i: int in range(1, vertices.size()):
		var dz := absf(vertices[i].z - vertices[i - 1].z)
		if dz > 0.0:
			spacing = minf(spacing, dz)
	var min_steps := INF
	var min_margin := INF
	var count := 0
	for t: float in [0.0, 12.0, 33.0, 46.0, 58.0]:
		scene.battle.time = t
		for zoom: float in [0.25, 1.0, 1.4]:
			scene.scale_view = zoom
			for pan: Vector2 in [Vector2.ZERO, Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
				scene.pan = pan * zoom * 70.0
				scene._camera()
				# 上下边界包含整个平地可见区。头顶按 3 米包络留余量。
				for pixel: Vector2 in [Vector2.ZERO, Vector2(root.size)]:
					var ray := camera.project_ray_normal(pixel)
					var factor := ray.dot(camera.global_basis.z) / ray.y
					var depth := camera.global_position.y * factor
					min_margin = minf(min_margin, minf(depth - 3.0 * factor - camera.near, camera.far - depth))
					var steps := spacing * DEPTH_LEVELS / (depth * depth * (1.0 / camera.near - 1.0 / camera.far))
					min_steps = minf(min_steps, steps)
				count += 1
	var ok := is_finite(min_steps) and min_steps >= 4.0 and min_margin > 0.0
	print("field_line_depth ", "PASS" if ok else "FAIL", " poses=", count,
			" spacing=", spacing, " min_steps=", min_steps, " margin=", min_margin)
	quit(0 if ok else 1)

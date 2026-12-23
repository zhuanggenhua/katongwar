extends SceneTree
## 走与 F1–F3 相同的入口。默认只录侧翼增援，可传入项目外的绝对路径前缀和场景编号，录制时使用 --fixed-fps 60。
const Scene = preload("res://scenes/east_march.tscn")
const Session = preload("res://scripts/march_session.gd")
var errors: Array[String] = []

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, message: String) -> void:
	if not ok:
		errors.append(message)

func press(level: Node, code: Key) -> void:
	var key := InputEventKey.new()
	key.pressed = true
	key.keycode = code
	level._unhandled_input(key)

func _run() -> void:
	var level := Scene.instantiate()
	root.add_child(level)
	current_scene = level
	var args := OS.get_cmdline_user_args()
	var prefix := args[0] if not args.is_empty() and args[0].is_absolute_path() else ""
	var mode := 2
	if args.size() > 1 and args[1].is_valid_int():
		mode = clampi(int(args[1]), 0, 2)
	press(level, [KEY_F1,KEY_F2,KEY_F3][mode])
	var game: Session = level.session
	check(game.started, "GF 初始化失败")
	for i in 420:
		await RenderingServer.frame_post_draw
		if prefix != "" and i in [0,111,172,204,301,399]:
			check(root.get_texture().get_image().save_png(prefix+"-"+str(i)+".png")==OK,"写图失败")
	var b := game.battle
	print("mode=", mode, " steps=",b.frame," first=",b.first_hit," hits=",b.hits," blocks=",b.blocks," flank=",b.flanks," peak=",b.peak_attackers," shared=",b.shared_hits)
	check(b.hits.min() > 0 and b.peak_attackers >= 2 and b.shared_hits > 0, "缺少双方交战或多人接敌")
	print("EastMarch contact failures=",errors)
	quit(0 if errors.is_empty() else 1)

extends SceneTree
## 只用游戏自己的输入和物理更新。采样完成后按正常路径退出战斗。
const March = preload("res://scripts/east_march.gd")
const Battle = preload("res://scripts/march_battle.gd")


func _initialize() -> void:
	_run.call_deferred()


func _key(code: Key) -> void:
	var event: InputEventKey = InputEventKey.new()
	event.keycode = code
	event.pressed = true
	root.push_input(event, true)
	event = event.duplicate()
	event.pressed = false
	root.push_input(event, true)


func _fail(reason: String) -> void:
	push_error(reason)
	quit(1)


func _run() -> void:
	print("CHECK_PROGRESS ", JSON.stringify({"phase": "load"}))
	var level: March = load("res://scenes/east_march.tscn").instantiate()
	root.add_child(level)
	current_scene = level
	await process_frame
	_key(KEY_F3)
	if not is_instance_valid(level.session) or not level.session.started:
		_fail("F3 did not start a session")
		return
	var battle: Battle = level.session.battle
	if battle.scenario != 2 or battle.roster.support == null or battle.roster.reserve == null:
		_fail("Expected the flank scenario")
		return
	print("CHECK_PROGRESS ", JSON.stringify({"phase": "contact"}))
	var first_contact: int = -1
	for tick: int in 420:
		await physics_frame
		if first_contact < 0 and battle.hits.min() > 0:
			first_contact = battle.frame
			print("CHECK_PROGRESS ", JSON.stringify({"phase": "engaged", "step": first_contact}))
	if first_contact < 0 or battle.shared_hits <= 0 or battle.roster.support.order != Battle.Order.ADVANCE:
		_fail("Missing contact, shared hits or reinforcement")
		return
	if not battle.commander.history.any(func(event): return event.plan == "SCREEN"):
		_fail("Enemy reserve did not respond")
		return
	var report: Dictionary = {
		"decisions": battle.commander.history.duplicate(),
		"action": "east_march.flank",
		"project": ProjectSettings.globalize_path("res://"),
		"scene": level.scene_file_path,
		"mode": "F3",
		"step": battle.frame,
		"first_contact": first_contact,
		"hits": battle.hits.duplicate(),
		"shared": battle.shared_hits,
	}
	_key(KEY_SPACE)
	if battle.phase.current_state_name != &"paused":
		_fail("Pause did not take effect")
		return
	for tick: int in 120:
		if level.session.audio.voices.all(_silent):
			break
		await process_frame
	if not level.session.audio.voices.all(_silent):
		_fail("Audio did not drain")
		return
	_key(KEY_B)
	if level.session != null:
		_fail("Battle did not close")
		return
	for tick: int in 20:
		await process_frame
	print("CHECK_RESULT ", JSON.stringify(report))
	quit(0)


func _silent(voice: AudioStreamPlayer2D) -> bool:
	return not voice.playing

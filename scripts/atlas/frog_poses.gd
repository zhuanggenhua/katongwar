extends SceneTree
## 从巨蛙 Spine 4.2 的单页图集和刚性分件生成可直接运行的场景。
## 只在美术数据变动后执行。游戏运行时用原生骨骼和 AnimationPlayer。
const SOURCE := "res://assets/characters/valley_frog/spine/valley_frog"
const OUTPUT := "res://scenes/monsters/Valley_Frog.tscn"
const PROPERTIES := {"translate": "position", "rotate": "rotation", "scale": "scale"}
var actor := Node2D.new()
var bones: Dictionary[String, Bone2D] = {}
var slots: Dictionary[String, Sprite2D] = {}
var setup: Dictionary = {}
var tracks: Dictionary = {}

func _mount(node: Node, parent: Node, id: String) -> void:
	node.name = id
	parent.add_child(node)
	node.owner = actor

func _vector(key: Dictionary, fallback := 0.0) -> Vector2:
	return Vector2(key.get("x", fallback), key.get("y", fallback))

func _build(data: Dictionary) -> void:
	var skeleton := Skeleton2D.new()
	_mount(skeleton, actor, "Rig")
	skeleton.scale = Vector2.ONE * 0.14
	skeleton.position.y = 4.0
	var atlas := load(SOURCE + ".png") as Texture2D
	var regions := {}
	var last := ""
	for line: String in FileAccess.get_file_as_string(SOURCE + ".atlas").split("\n", false):
		if line.begins_with("bounds:"):
			var rect := line.trim_prefix("bounds:").split_floats(",")
			regions[last] = Rect2(rect[0], rect[1], rect[2], rect[3])
		elif not line.contains(":"):
			last = line
	for item: Dictionary in data.bones:
		var bone := Bone2D.new()
		_mount(bone, bones.get(item.get("parent", ""), skeleton), item.name)
		bones[item.name] = bone
		bone.position = _vector(item) * Vector2(1, -1)
		bone.rotation_degrees = -float(item.get("rotation", 0))
		bone.set_autocalculate_length_and_angle(false)
		bone.length = item.get("length", 0.0)
		bone.bone_angle = 0.0
		bone.rest = bone.transform
	for slot: Dictionary in data.slots:
		var id: String = slot.name
		var attachment: Dictionary = data.skins[0].attachments[id][id]
		var sprite := Sprite2D.new()
		_mount(sprite, bones[slot.bone], "slot_" + id)
		sprite.texture = atlas
		sprite.region_enabled = true
		sprite.region_rect = regions[id]
		sprite.region_filter_clip_enabled = true
		sprite.z_index = slots.size()
		sprite.position = _vector(attachment) * Vector2(1, -1)
		sprite.rotation_degrees = -float(attachment.get("rotation", 0))
		sprite.scale = Vector2(attachment.width, attachment.height) / sprite.region_rect.size
		sprite.visible = slot.has("attachment")
		slots[id] = sprite

func _path(node: Node, property: String) -> NodePath:
	return NodePath(str(actor.get_path_to(node)) + ":" + property)

func _keys(anim: Dictionary) -> Dictionary:
	var result := {}
	for id: String in anim.bones:
		var bone := bones[id]
		for kind: String in anim.bones[id]:
			var path := _path(bone, PROPERTIES[kind])
			setup[path] = bone.get(PROPERTIES[kind])
			result[path] = []
			for key: Dictionary in anim.bones[id][kind]:
				var value: Variant
				match kind:
					"translate": value = bone.position + _vector(key) * Vector2(1, -1)
					"rotate": value = bone.rotation - deg_to_rad(key.value)
					"scale": value = _vector(key, 1.0)
				result[path].append([key.time, value])
	for id: String in anim.slots:
		var slot := slots[id]
		for kind: String in anim.slots[id]:
			var swap := kind == "attachment"
			var path := _path(slot, "visible" if swap else "self_modulate:a")
			setup[path] = slot.visible if swap else 1.0
			result[path] = []
			for key: Dictionary in anim.slots[id][kind]:
				result[path].append([key.time, key.name != null if swap else key.value])
	return result

func _clip(id: String, source: Dictionary) -> Animation:
	var clip := Animation.new()
	clip.resource_name = id
	clip.step = 1.0 / 60.0
	clip.length = 0.001
	if id in ["Idle", "Walk"]:
		clip.loop_mode = Animation.LOOP_LINEAR
	# 补齐缺省轨道，确保从任一时刻切走都能清除张口、眨眼和淡出。
	for path: NodePath in setup:
		var i := clip.add_track(Animation.TYPE_VALUE)
		clip.track_set_path(i, path)
		clip.track_set_interpolation_loop_wrap(i, false)
		if setup[path] is bool:
			clip.value_track_set_update_mode(i, Animation.UPDATE_DISCRETE)
		for key: Array in tracks[id].get(path, [[0.0, setup[path]]]):
			clip.length = maxf(clip.length, key[0])
			clip.track_insert_key(i, key[0], key[1])
	for event: Dictionary in source.get("events", []):
		if event.name == "OnAttackHit":
			clip.set_meta(&"contact_time", event.time)
			clip.set_meta(&"event_times", PackedFloat32Array([event.time]))
		elif event.name in ["TongueCatch", "MouthClosed"]:
			# 双角色演出只读这两个相位，不向战斗系统发送伤害。
			clip.set_meta(event.name, event.time)
	return clip

func _initialize() -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SOURCE + ".json"))
	actor.name = "Valley_Frog"
	actor.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_build(data)
	var player := AnimationPlayer.new()
	_mount(player, actor, "AnimationPlayer")
	var library := AnimationLibrary.new()
	tracks["RESET"] = {}
	for id: String in data.animations:
		tracks[id] = _keys(data.animations[id])
	for id: String in tracks:
		library.add_animation(id, _clip(id, data.animations.get(id, {})))
	player.add_animation_library(&"", library)
	player.autoplay = &"Idle"
	var scene := PackedScene.new()
	var error := scene.pack(actor)
	if error == OK:
		error = ResourceSaver.save(scene, OUTPUT)
	print("Valley_Frog • ", bones.size(), " bones / ", slots.size(), " slots • ", error_string(error))
	actor.free()
	quit(error)

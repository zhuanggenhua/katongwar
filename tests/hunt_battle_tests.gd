extends SceneTree

const Hunt := preload("res://scripts/atlas/hunt_battle.gd")
const Contract := preload("res://scripts/atlas/hunt_contract.gd")
const Party := preload("res://scripts/atlas/party.gd")
const STEP := Hunt.Battle.STEP
var field := Node2D.new()
var body: PackedScene
var errors: Array[String] = []
var checks := 0
var contacts := 0

func _initialize() -> void:
	call_deferred("_run")

func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		errors.append(label)

func _fight(session: Hunt) -> void:
	for i in 1800:
		session.tick(STEP)
		if session.battle.winner >= 0:
			break
	_check(session.battle.winner >= 0, "30 秒内分出胜负")

func _army_drill() -> bool:
	var session := Hunt.new()
	if not await session.open_army(field):
		return false
	var battle := session.battle
	_check(session.army and session.started and field.get_child_count() == 100
		and battle.actors.size() == 100, "百人排练注册一百名独立士兵")
	_check(not await session.open_army(field), "同一会话不会叠加第二场")
	var line := battle.roster.line.troop
	var enemy := battle.roster.opposition.troop
	_check(line.stats == Hunt.GUARD and enemy.stats == Hunt.Deployment.RAIDER
		and line.facing == Vector2.RIGHT and enemy.facing == Vector2.LEFT, "盾卫与战斧左右相向")
	for troop: LegionRegiment in [line, enemy]:
		var rows := {}
		var files := {}
		var slots := {}
		var inside := true
		var bounds := Hunt.Battle.BOUNDS.grow(-troop.stats.march_radius)
		for actor in troop.soldiers:
			inside = inside and bounds.has_point(actor.position)
			rows[actor.position.x] = true
			files[actor.position.y] = true
			slots[actor.position] = true
		_check(inside and rows.size() == 5 and files.size() == 10 and slots.size() == 50
			and troop.living_count() == 50, "十列五排，身体完整位于战区内")
	for i in 3600:
		session.tick(STEP)
		if battle.winner >= 0:
			break
	var report := session.result()
	print("百人会战 first_hit=", battle.first_hit, " frame=", battle.frame, " hits=", battle.hits,
		" alive=", [line.living_count(), enemy.living_count()], " winner=", report.winner)
	_check(battle.first_hit > 0 and battle.hits.min() > 0 and report.winner >= 0,
		"双方在实战中造成伤害，完成结算")
	_check(report.party.size() == 50 and report.enemies.size() == 50
		and report.party.values().count(0.0) == 50 - line.living_count()
		and report.enemies.values().count(0.0) == 50 - enemy.living_count()
		and line.living_count() + enemy.living_count() < 100, "实战伤亡逐人对应排练报告")
	session.close()
	_check(not session.army and not session.started and field.get_child_count() == 0, "百人战后清场")
	if not await session.open_army(field):
		return false
	battle = session.battle
	battle.command(battle.roster.line.troop.id, Hunt.Battle.Order.HOLD)
	session.tick(STEP)
	_check(battle.roster.line.order == Hunt.Battle.Order.HOLD, "重新部署后可下坚守令")
	session.close()
	var contract := Contract.new()
	if not await session.open(field, contract.party, contract.enemies, body):
		return false
	var hunt := session.result()
	_check(not session.army and hunt.party == contract.party and hunt.enemies == contract.enemies,
		"百人排练中途退出后不会污染讨伐名册")
	session.close()
	return true

func _default_hunt() -> bool:
	var contract := Contract.new()
	contract.stage = Contract.Stage.ACCEPTED
	var id := contract.begin()
	var session := Hunt.new()
	if not await session.open(field, contract.party, contract.enemies, body, contract.roster.loadouts()):
		return false
	var battle := session.battle
	_check(battle.actors.size() == 6, "全员出战")
	var guards := battle.roster.line.troop.soldiers
	_check(is_equal_approx(guards[0].position.distance_to(guards[1].position), Hunt.HUNT_FILE_GAP * Hunt.Battle.PX)
		and Hunt.GUARD.march_spacing == Vector2(31.5, 31.5), "讨伐间距不改写野战盾卫")
	var frogs := battle.roster.opposition.troop.soldiers
	_check(is_equal_approx(frogs[0].position.x, frogs[2].position.x) and
		is_equal_approx(frogs[1].position.x + Hunt.Battle.PX, frogs[0].position.x), "中间巨蛙在两翼前一米")
	battle.toggle_pause()
	session.tick(1.0)
	_check(battle.frame == 0, "暂停冻结野战时钟")
	battle.toggle_pause()
	session.tick(2.0 * STEP)
	_check(battle.frame == 2, "按 60Hz 推进")
	_fight(session)
	var result := session.result()
	print("默认遭遇 frame=", battle.frame, " hits=", battle.hits, " result=", result)
	_check(result.winner == 0 and battle.hits.min() > 0, "默认互相造成伤害且小队获胜")
	_check(not contract.wounded() and contract.kills() == 0, "战斗不提前改写旅程")
	_check(contract.resolve(id, result), "旅程接收战果")
	_check(contract.ready_to_claim() and contract.wounded() and contract.healthy_count() > 0,
		"巨蛙已全部讨伐，小队有人负伤且有幸存者")
	_check(not contract.resolve(id, result), "同一编号不能重复结算")
	session.close()
	_check(not session.started and field.get_child_count() == 0, "战后清场")
	return true

func _equipment() -> bool:
	var contract := Contract.new()
	var roster := contract.roster
	var gear := roster.gear
	var leader := roster.player.id
	var friend := roster.companion.id
	var issued := roster.loadouts()
	_check(gear.give(leader, "shield") and gear.unequip(leader, "helmet") and gear.unequip(leader, "chest")
		and gear.equip(leader, "copper_sword"), "交盾、卸甲、换剑")
	var snapshot := roster.loadouts()
	var session := Hunt.new()
	if not await session.open(field, contract.party, contract.enemies, body, snapshot):
		return false
	var soldiers := session.battle.roster.line.troop.soldiers
	var player: LegionSoldier = soldiers[0]
	var ally: LegionSoldier = soldiers[1]
	var guard: LegionSoldier = soldiers[2]
	var frog: LegionSoldier = session.battle.roster.opposition.troop.soldiers[0]
	_check(is_equal_approx(player.move_scale, 1.08) and is_equal_approx(ally.impact_scale, 0.8)
		and is_equal_approx(ally.recovery_scale, 1.08) and guard.impact_scale == 1.0 and guard.move_scale == 1.0,
		"同职的轻足、稳立和佣兵经历进入战场，普通盾卫不受影响")
	var battle := session.battle
	var start := battle.roster.line.anchor
	battle.roster.line.anchor += Vector2.RIGHT * 80.0
	var first_step := battle._plan(battle._index[player]).length()
	var same_order := battle._plan(battle._index[guard]).length()
	_check(same_order > 0.0 and is_equal_approx(first_step / same_order, 1.08),
		"同一移动命令、无阻挡起步时轻足比盾卫快 8%")
	battle.roster.line.anchor = start
	_check(player.combat_state.start_attack(0.5, false, false) and guard.combat_state.start_attack(0.5, false, false)
		and is_equal_approx(player.combat_state.cooldown, guard.combat_state.cooldown * 0.94)
		and player.combat_state.attack_time == guard.combat_state.attack_time, "灵巧只缩短攻击间隔，不截断动作")
	_check(player.shield == 0.0 and not player.shield_sprite.visible and player.shield_sprite.texture == null
		and not player.get_node("Visual/Body/Head/Helmet").visible and player.get_node("Visual/Body/Head/Hair").visible
		and player.cape.texture != issued[leader].chest and player.cape.texture != null, "卸盾卸甲后保留头发和便服")
	_check(ally.shield == issued[leader].shield and ally.shield_sprite.visible
		and ally.shield_sprite.texture == issued[leader].shield_texture and ally.shield_sprite.modulate == issued[leader].shield_tint,
		"同伴用收到的盾，保留该件原有颜色")
	_check(guard.shield == Hunt.GUARD.shield and guard.base_damage == Hunt.GUARD.damage
		and guard.cape.texture == issued[leader].chest, "普通兵保留统一配发")
	var power: float = snapshot[leader].damage
	snapshot[leader].damage = 0.0
	_check(session.battle._attack_damage(player, frog) == power and power > guard.base_damage
		and player.directional_attack_weapon.modulate == roster.loadouts()[leader].sword_tint, "开战快照锁定剑伤和剑色")
	var direct := player.receive_hit(10.0, player.position + Vector2.RIGHT)
	var blocked := ally.receive_hit(10.0, ally.position + Vector2.RIGHT)
	var ordinary := guard.receive_hit(10.0, guard.position + Vector2.RIGHT)
	battle._resolved(LegionStrike.new(frog, ally, 10.0, false, false), blocked)
	battle._resolved(LegionStrike.new(frog, guard, 10.0, false, false), ordinary)
	var push := battle._shove[battle._index[guard]].length()
	_check(push > 0.0 and is_equal_approx(battle._shove[battle._index[ally]].length() / push, 0.8),
		"同等正面格挡时稳立只承受普通盾卫八成击退冲量")
	_check(not direct.blocked and direct.health == Hunt.GUARD.health - 13.0
		and blocked.blocked and blocked.health == Hunt.GUARD.health - 3.5
		and blocked.shield == ally.shield_capacity - 7.0, "护甲修正生命伤害，盾牌独立扣耐久")
	player.step_battle(STEP)
	_check(not player.shield_sprite.visible and player.get_node("Visual/Body/Head/Hair").visible
		and player.directional_attack_weapon.modulate == roster.loadouts()[leader].sword_tint, "切换受击动作后装备不还原")
	session.close()
	_check(gear.equip(friend, "kite_shield") and gear.equip(friend, "crested_helm"), "同伴改用鸢形盾和赤缨盔")
	roster.player.health = 0.0
	if not await session.open(field, contract.party, contract.enemies, body, roster.loadouts()):
		return false
	ally = session.battle.roster.line.troop.soldiers[0]
	_check(session.member_id(ally) == friend and ally.shield_capacity == 60.0
		and ally.shield_sprite.texture == gear.item("kite_shield").texture
		and ally.get_node("Visual/Body/Head/Helmet").texture == gear.item("crested_helm").texture,
		"主角重伤缺席时同伴前移，装备跟人走")
	var hit := ally.receive_hit(3.0, ally.position + Vector2.RIGHT)
	_check(hit.blocked and hit.health == Hunt.GUARD.health - 1.0, "重甲格挡保留一点伤害")
	session.close()
	_check(roster.companion.change_job("warrior"), "改修战士")
	var ticket := contract.begin()
	if not await session.open(field, contract.party, contract.enemies, body, roster.loadouts()):
		return false
	ally = session.battle.roster.line.troop.soldiers[0]
	_check(ally.max_health == 115.0 and ally.health == 115.0 and session.member_id(ally) == friend,
		"同伴前移后职业加成按身份应用，生命不截断到制式上限")
	_check(ally.base_damage == 12.0, "同伴短剑 13、鸢形盾 -2、赤缨盔 -1、战士 +2 一起结算")
	ally.receive_hit(3.0, ally.position + Vector2.RIGHT)
	_check(contract.resolve(ticket, session.result()) and roster.companion.health == 114.0
		and roster.player.health == 0.0 and not roster.companion.deployed, "战后按个人生命回写并解除换职锁")
	session.close()
	return true

func _leader_gear() -> void:
	var roster := Contract.Roster.new()
	var hall := Party.new()
	var world := Party.new()
	for view: Party in [hall, world]:
		view.guard = preload("res://data/smm_reference/shield_guard.tres")
		root.add_child(view)
		view.deploy(Vector3.ZERO, view == hall)
	var issued := hall.idle.frames[0].surface_get_array_len(0)
	var nearby := hall.spawn("guard", Vector3.RIGHT, 1.0) as Party.Soldier
	world.update_leader(Vector3.RIGHT, true, -1.0)
	roster.gear.unequip(roster.player.id, "shield")
	hall.wear(roster.loadouts()[roster.player.id], [world])
	_check(hall.hero.poses == hall.idle and world.hero.poses == hall.moving and world.moving == hall.moving
		and world.idle == hall.idle and world.hero.facing == -1.0 and world.hero.position == Vector3.RIGHT,
		"领队共享新站姿和行军姿态，未改变方位或当前动作")
	_check(hall.hero.body.mesh.surface_get_array_len(0) == issued - 6
		and world.hero.body.mesh.surface_get_array_len(0) == issued - 6
		and nearby.body.mesh.surface_get_array_len(0) == issued, "卸盾只移除领队的盾面，城内驻军不变")
	hall.free()
	world.free()

func _contact(_strike: LegionStrike) -> void:
	contacts += 1

# 每列取最上、最下的实色像素。脚掌翻转过 90 度时上缘也可能成为支撑点。
func _outline(part: Sprite2D, atlas: Image) -> PackedVector2Array:
	var region := Rect2i(part.region_rect)
	var edge := PackedVector2Array()
	for x in region.size.x:
		var first := -1
		var last := -1
		for y in region.size.y:
			if atlas.get_pixel(region.position.x + x, region.position.y + y).a > 0.5:
				if first == -1: first = y
				last = y
		if first >= 0:
			for row: int in [first, last]:
				edge.append(Vector2(x + 0.5, row + 0.5) - part.region_rect.size * 0.5)
	return edge

func _sole_y(part: Sprite2D, edge: PackedVector2Array) -> float:
	var lowest := -INF
	for point in part.global_transform * edge:
		lowest = maxf(lowest, point.y)
	return lowest

# 沿上层附件局部像素列穿过接缝，透过透明部分读取下层分件。
# 只查原稿中连续的绿色内侧，允许外缘和趾缝保留描线。
func _joint_clear(top: Sprite2D, under: Sprite2D, atlas: Image, strip: Rect2i) -> bool:
	if top.z_index <= under.z_index:
		return false
	for x in range(strip.position.x, strip.end.x, 4):
		for y in range(strip.position.y, strip.end.y):
			var point := Vector2(x + 0.5, y + 0.5) - top.region_rect.size * 0.5
			var uv := under.to_local(top.to_global(point)) + under.region_rect.size * 0.5
			var color := Color.TRANSPARENT
			if Rect2(Vector2.ZERO, under.region_rect.size).has_point(uv):
				color = atlas.get_pixelv(Vector2i(under.region_rect.position + uv))
			color = color.blend(atlas.get_pixelv(Vector2i(top.region_rect.position) + Vector2i(x, y)))
			if color.a < 0.9 or color.g < 0.6:
				return false
	return true

func _check_poses() -> void:
	var frog := body.instantiate() as Node2D
	field.add_child(frog)
	var player := frog.get_node("AnimationPlayer") as AnimationPlayer
	player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	var rig := frog.get_node("Rig") as Skeleton2D
	_check(rig.get_bone_count() == 14, "巨蛙独立骨架")
	var parts := rig.find_children("slot_*", "Sprite2D")
	_check(parts.size() == 12, "十块身体分件、屈腿外缘与独立阴影")
	var areas: Array[Rect2] = []
	for part: Sprite2D in parts:
		_check(part.get_parent() is Bone2D and part.region_enabled and
			part.texture.resource_path == "res://assets/characters/valley_frog/spine/valley_frog.png",
			"%s 绑定骨骼及图集" % part.name)
		for region in areas:
			_check(not part.region_rect.intersects(region), "%s 不与其他分件重叠" % part.name)
		areas.append(part.region_rect)
	var skull := rig.find_child("skull") as Bone2D
	var jaw := rig.find_child("jaw") as Bone2D
	var tongue := rig.find_child("slot_tongue") as Sprite2D
	var mouth := rig.find_child("slot_gullet") as Sprite2D
	var palm := rig.find_child("wrist") as Bone2D
	var heel := rig.find_child("ankle") as Bone2D
	var chest := rig.find_child("chest") as Bone2D
	var eye := rig.find_child("eye") as Bone2D
	var foot := palm.global_position
	var rear := heel.global_position
	var rest := chest.global_position
	var front_sprite := rig.find_child("slot_palm") as Sprite2D
	var hind_sprite := rig.find_child("slot_heel") as Sprite2D
	var arm := rig.find_child("slot_arm") as Sprite2D
	var thigh := rig.find_child("slot_thigh") as Sprite2D
	var fold := rig.find_child("slot_fold") as Sprite2D
	_check(fold != null and fold.get_parent() == thigh.get_parent() and fold.z_index < hind_sprite.z_index,
		"屈腿外缘跟随后腿，由后掌遮挡")
	var atlas := front_sprite.texture.get_image()
	var front_edge := _outline(front_sprite, atlas)
	var hind_edge := _outline(hind_sprite, atlas)
	var front_floor := _sole_y(front_sprite, front_edge)
	var hind_floor := _sole_y(hind_sprite, hind_edge)
	var toe := Vector2(-hind_sprite.region_rect.size.x * 0.43, 35)
	var rear_toe := hind_sprite.to_global(toe)
	var lengths := {&"Idle": 80, &"Walk": 40, &"Attack": 35, &"Hit": 35, &"Dead": 90, &"Swallow": 78}
	for clip: StringName in lengths:
		player.play(clip)
		var action := player.get_animation(clip)
		_check(is_equal_approx(action.length, lengths[clip] / 60.0), "%s 动作时长" % clip)
		for i in range(lengths[clip] + 1):
			player.seek(i / 60.0, true)
			var open := (clip == &"Attack" and i >= 4 and i < 18) or (clip == &"Swallow" and i >= 6 and i < 42)
			_check(mouth.visible == open and tongue.visible == open, "%s 第 %d 帧口腔与舌头" % [clip, i])
			var front_gap := front_floor - _sole_y(front_sprite, front_edge)
			var hind_gap := hind_floor - _sole_y(hind_sprite, hind_edge)
			if clip in [&"Attack", &"Walk", &"Swallow"]:
				_check(minf(front_gap, hind_gap) >= -0.25, "%s 第 %d 帧掌缘不穿地" % [clip, i])
				_check(_joint_clear(front_sprite, arm, atlas, Rect2i(342, 18, 24, 86)),
					"%s 第 %d 帧前腕内侧连续" % [clip, i])
			if clip == &"Swallow":
				_check(minf(front_gap, hind_gap) < 0.25, "弹舌时至少一掌承重 %d" % i)
				if i == 16: _check(front_gap > 8.0 and hind_gap < 0.25, "后掌蹬地，前掌探出")
				if i == 20: _check(front_gap < 0.25, "粘住目标时前掌接重")
				if i == 26: _check(hind_gap > 2.0 and front_gap < 0.25, "回卷时后掌跟进")
				if i == 55: _check(hind_gap < 0.25 and front_gap > 4.0, "后掌落稳再收前掌")
			if clip == &"Attack":
				if i in range(29, 32):
					_check(_joint_clear(thigh, hind_sprite, atlas, Rect2i(350, 390, 24, 66)),
						"回收第 %d 帧后踝内侧连续" % i)
				var gape := (skull.rotation - skull.rest.get_rotation()) - (jaw.rotation - jaw.rest.get_rotation())
				_check((gape > 0.1) == open, "上下颌在命中时合拢 %d" % i)
				_check(minf(front_gap, hind_gap) < 0.25, "吞咬始终有支撑 %d" % i)
				if i == 14:
					_check(front_gap > 10 and hind_gap < 0.25, "后脚发力，前掌探出")
				if i in range(17, 25):
					_check(front_gap < 0.25 and palm.global_position.x < foot.x - 28,
						"前掌在新的落点承重 %d" % i)
				if i == 20: _check(hind_gap > 6, "前掌承重后后脚离地")
				if i == 27: _check(front_gap > 8 and hind_gap < 0.25, "后掌落稳才回收前掌")
				if i == 14: _check(gape > deg_to_rad(45), "张口蓄势")
				if i == 17: _check(gape > deg_to_rad(20) and gape < deg_to_rad(30), "咬合前一帧下压")
			if clip == &"Walk":
				_check((front_gap > 0.25) == (i > 6 and i < 28), "前掌先离地先着地 %d" % i)
				_check((hind_gap > 0.25) == (i > 12 and i < 33), "后趾蹬地后离地 %d" % i)
				if i == 12: _check(rear.y - heel.global_position.y > 16, "后踝抬起时脚趾仍着地")
				if i == 20:
					_check(chest.global_position.y < rest.y - 32 and front_gap > 35 and hind_gap > 15,
						"腾空时前后掌都高于地面")
					_check(hind_sprite.to_global(toe).x > rear_toe.x + 90 and
						palm.global_position.x < foot.x - 20, "后掌向后蹬伸，前掌前探")
			if clip == &"Walk" and i == 40:
				_check(palm.global_position.distance_to(foot) < 0.01 and
					heel.global_position.distance_to(rear) < 0.01, "跳步落地回到起点")
			if clip == &"Hit" and i == 5: _check(eye.scale.y < 0.2, "受击闭眼")
	_check(is_equal_approx(player.get_animation(&"Attack").get_meta(&"contact_time"), 0.3), "咬合事件")
	for next: StringName in [&"Idle", &"Walk", &"Hit", &"Dead"]:
		player.play(&"Attack")
		player.seek(0.2, true)
		player.play(next)
		player.seek(0.0, true)
		_check(not tongue.visible and not mouth.visible, "从张口切换到 %s 时不残留" % next)
	player.play(&"Dead")
	player.seek(1.4, true)
	_check(is_zero_approx(tongue.self_modulate.a), "倒下淡出")
	player.play(&"Idle")
	player.seek(0.0, true)
	_check(is_equal_approx(tongue.self_modulate.a, 1.0), "淡出后重置透明度")
	frog.free()

func _check_swallow() -> void:
	var stage := preload("res://scenes/monsters/FrogSwallow.tscn").instantiate() as Node2D
	field.add_child(stage)
	stage.set_process(false)
	var clip: Animation = stage.frog.get_animation(&"Swallow")
	_check(not clip.has_meta(&"contact_time") and is_equal_approx(stage.catch_at, 20.0 / 60.0)
		and is_equal_approx(stage.close_at, 0.7), "弹舌的两个相位独立于普攻结算")
	var start: Vector2 = stage.guard.position
	var previous := -INF
	for i in 79:
		stage.seek(i / 60.0)
		_check(stage.guard.visible == (i < 42), "合口时吞入 %d" % i)
		if i in [0, 20]:
			var skin := Color(1.0, 0.81, 0.61)
			_check(stage.head.self_modulate.is_equal_approx(skin) and stage.body.self_modulate.is_equal_approx(skin),
				"卫兵切换动作后保留原有肤色 %d" % i)
		var tip: Vector2 = stage.to_local(stage.tongue.to_global(stage.TIP))
		if i <= 20: _check(stage.guard.position.distance_to(start) < 0.01, "接触前不拉动卫兵 %d" % i)
		if i == 19: _check(tip.x > start.x + 32.0, "接触前舌头尚未抵达")
		if i in range(20, 36):
			var chest := stage.guard.get_node("Visual/Body/Chest") as Sprite2D
			var grip: Vector2 = stage.to_local(chest.global_position)
			_check(grip.distance_to(tip) < 8.0, "回卷时舌尖跟住胸甲 %d" % i)
		if i in range(24, 38):
			_check(tip.x > previous, "舌尖连续回收 %d" % i)
			previous = tip.x
		if i == 30:
			_check(stage.guard.position.y < -20.0 and absf(stage.to_local(stage.shadow.global_position).y) < 0.01,
				"卫兵离地，影子留在地面")
		if i in range(35, 42):
			_check(stage.mouth_mask.z_index > stage.rig.find_child("slot_tongue").z_index
				and stage.mouth_mask.z_index == stage.chin.z_index and stage.mouth_mask.get_index() < stage.rig.get_parent().get_index(),
				"入嘴时卫兵在舌头前、下颌后 %d" % i)
			_check(stage.mouth_mask.clip_children == CanvasItem.CLIP_CHILDREN_ONLY and
				is_equal_approx(stage.mouth_mask.polygon[1].x, stage.to_local(stage.neck.global_position).x),
				"遮挡边界随喉口移动 %d" % i)
		if i in [36, 40]:
			var helmet := stage.head.get_node("Helmet") as Sprite2D
			var behind: bool = stage.to_local(helmet.global_position).x > stage.mouth_mask.polygon[1].x
			_check(behind == (i == 40), "头盔越过喉口后不会穿出背部 %d" % i)
	var step := InputEventKey.new()
	step.pressed = true
	step.keycode = KEY_LEFT
	for i in range(77, 18, -1):
		stage._unhandled_key_input(step)
		_check(not stage.playing and is_equal_approx(stage.clock, i / 60.0) and stage.guard.visible == (i < 42),
			"从尾帧倒退时合口时刻保持一致 %d" % i)
	step.keycode = KEY_RIGHT
	stage._unhandled_key_input(step)
	_check(stage.guard.animation.current_animation == LegionSoldier.HIT_REACTION_CLIP,
		"再次前进到第 20 帧触发受击")
	stage.seek(stage.duration - 0.01)
	stage.playing = true
	stage._process(0.025)
	_check(is_equal_approx(stage.clock, 0.015), "跨轮播放保留超出尾帧的时间")
	stage.seek(0.0)
	_check(stage.guard.visible and stage.guard.position.distance_to(start) < 0.01
		and is_zero_approx(stage.guard.rotation) and is_equal_approx(stage.shadow.modulate.a, 1.0), "重播完全复位")
	stage.free()

func _partial_retreat() -> bool:
	var contract := Contract.new()
	contract.stage = Contract.Stage.ACCEPTED
	var session := Hunt.new()
	var id := contract.begin()
	if not await session.open(field, contract.party, contract.enemies, body):
		return false
	for i in 1800:
		session.tick(STEP)
		if session.battle.roster.opposition.troop.living_count() < contract.COUNT:
			break
	var partial := session.result()
	session.close()
	_check(partial.winner == -1 and contract.resolve(id, partial), "只击杀一部分时可撤退")
	_check(contract.kills() > 0 and contract.active(), "累计击杀但不提前完成")
	id = contract.begin()
	if not await session.open(field, contract.party, contract.enemies, body):
		return false
	_check(session.result() == partial, "重新接战保留双方剩余生命")
	_check(session.battle.roster.opposition.troop.living_count() == contract.COUNT - contract.kills(),
		"已讨伐的魔物不再出战")
	_fight(session)
	_check(contract.resolve(id, session.result()) and contract.ready_to_claim(), "剩余巨蛙被讨伐后可领奖")
	session.close()
	return true

func _wounded_and_routed() -> bool:
	var party := {"left": 36.5, "middle": 0.0, "right": 20.0}
	var enemies := {"a": 0.0, "b": 11.25, "c": 29.0}
	var session := Hunt.new()
	if not await session.open(field, party, enemies, body):
		return false
	var battle := session.battle
	_check(battle.actors.size() == 4, "倒下者不出战")
	var frog: LegionSoldier = battle.roster.opposition.troop.soldiers[0]
	var guard: LegionSoldier = battle.roster.line.troop.soldiers[1]
	_check(frog.health == enemies.b and guard.health == party.right, "带入个人伤势")
	frog.strike_ready.connect(_contact)
	frog.begin_attack(guard, frog.regiment.stats.damage, false)
	var clip := frog.animation.get_animation(&"Attack")
	var expected := ceili(float(clip.get_meta(&"contact_time")) / STEP - 0.00001)
	for step in expected - 1:
		frog.step_battle(STEP)
	_check(contacts == 0, "命中前无伤害事件")
	frog.step_battle(STEP)
	_check(contacts == 1, "在原动作命中时刻发出攻击")
	for step in ceili(clip.length / STEP):
		frog.step_battle(STEP)
	_check(contacts == 1, "同次攻击仅结算一次")
	frog.receive_hit(2.0, frog.position + Vector2.LEFT)
	guard.slot_index = 0
	guard.receive_hit(8.0, guard.position + Vector2.RIGHT)
	battle.roster.opposition.troop.lose_morale(100.0)
	session.tick(STEP)
	var result := session.result()
	_check(result.winner == 0 and result.enemies == {"a": 0.0, "b": 9.25, "c": 29.0},
		"溃逃者保留生命，既往倒下者仍为零")
	_check(result.party.left == party.left and result.party.middle == 0.0 and
		result.party.right == guard.health and guard.health < party.right, "换位后按身份回写")
	session.close()
	return true

func _loss() -> bool:
	var session := Hunt.new()
	var enemies := Contract.new().enemies
	_check(not await session.open(field, {"wounded": 0.0}, enemies, body), "无可出战队员")
	_check(not await session.open(field, {"guard": 30.0}, {"gone": 0.0}, body), "无存活目标")
	var party := {"guard": 1.0}
	if not await session.open(field, party, enemies, body):
		return false
	var retreat := session.result()
	_check(retreat.winner == -1 and retreat.party == party and retreat.enemies == enemies,
		"未交手撤退保留双方生命")
	_fight(session)
	var result := session.result()
	_check(result.winner == 1 and result.party.guard == 0.0 and result.enemies.size() == enemies.size(),
		"战败回写伤员，过量伤害归零")
	session.close()
	return true

func _run() -> void:
	root.add_child(field)
	body = load("res://scenes/monsters/Valley_Frog.tscn") as PackedScene
	_check(body != null, "正式巨蛙资源可加载")
	if body != null:
		_check_poses()
		_check_swallow()
		_check(await _army_drill() == true, "百人会战")
		_check(await _default_hunt() == true, "默认三对三")
		_check(await _equipment() == true, "个人装备随出战身份生效")
		_leader_gear()
		_check(await _partial_retreat() == true, "途中撤退后再次遭遇")
		_check(await _wounded_and_routed() == true, "带伤遭遇与溃逃")
		_check(await _loss() == true, "撤退和战败")
	field.free()
	print("讨伐战斗检查 ", checks, " 项，失败 ", errors)
	quit(0 if errors.is_empty() else 1)

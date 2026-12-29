extends RefCounted
## 每次遭遇创建独立 GF 会话。只接收出战快照，不写回旅程或发放委托奖励。
const Battle := preload("res://scripts/march_battle.gd")
const Deployment := Battle.Deployment
const Monster := preload("res://scripts/atlas/hunt_monster.gd")
const Adventurer := preload("res://scripts/atlas/adventurer.gd")
const Roster := preload("res://scripts/atlas/journey_roster.gd")
const GUARD := Deployment.GUARD
const FROG := preload("res://data/hunt_monster.tres")
const ARMY_FILES := 10
const ARMY_SIZE := 50
const HUNT_FILE_GAP := 2.5 # 米，仅小队展开时使用
const COVER_DISTANCE := 3.0 * Battle.PX # 身旁一列，按双方实际脚点距离判定

var battle := Battle.new()
var started := false
var army := false
var _runtime: GFArchitecture
var _party: Dictionary
var _enemies: Dictionary
var _members: Dictionary[LegionSoldier, String] = {}
var _individuals: Array[LegionSoldier] = []
var _practice: Dictionary = {}
var _uses: Dictionary = {}

func _begin(field: Node2D) -> bool:
	if _runtime != null or not is_instance_valid(field) or not field.is_inside_tree():
		return false
	_runtime = GFArchitecture.new()
	battle = Battle.new()
	if not await _runtime.register_system(Battle, battle) or not await _runtime.init():
		close()
		return false
	if not is_instance_valid(field) or not field.is_inside_tree():
		close()
		return false
	return true

# 百人排练单独编号，直接使用兵种初始生命，不借用旅程或委托名册。
func open_army(field: Node2D) -> bool:
	if not await _begin(field):
		return false
	var line := Deployment.Group.new(Deployment.Role.LINE, 0, GUARD,
		Vector2(24, 0), Vector2.RIGHT, ARMY_FILES, ARMY_SIZE)
	var opposition := Deployment.Group.new(Deployment.Role.OPPOSITION, 1, Deployment.RAIDER,
		Vector2(43, 0), Vector2.LEFT, ARMY_FILES, ARMY_SIZE)
	line.prepare_member = _register_rank
	opposition.prepare_member = _register_rank
	if not battle.deploy(field, 0, [line, opposition]):
		close()
		return false
	army = true
	started = true
	return true

func _register_rank(actor: LegionSoldier, index: int) -> float:
	_members[actor] = "drill_%d" % (index + 1)
	return INF

func open(field: Node2D, party: Dictionary, enemies: Dictionary, monster_scene: PackedScene,
		loadouts: Dictionary = {}) -> bool:
	if monster_scene == null:
		return false
	var party_ids := _living(party)
	var enemy_ids := _living(enemies)
	if party_ids.is_empty() or enemy_ids.is_empty() or not await _begin(field):
		return false
	var first := monster_scene.instantiate()
	if not Monster.supports_body(first):
		if first != null:
			first.free()
		push_error("讨伐魔物缺少原生分件、动作或命中时刻")
		close()
		return false
	_party = party.duplicate()
	_enemies = enemies.duplicate()
	# 仅放宽小队左右脚点，保留原排距、索敌和碰撞参数。
	var scouts := GUARD.duplicate() as TroopStats
	scouts.march_spacing.x = HUNT_FILE_GAP * Battle.PX
	var line := Deployment.Group.new(Deployment.Role.LINE, 0, scouts,
		Vector2(26, 0), Vector2.RIGHT, party_ids.size(), party_ids.size())
	var opposition := Deployment.Group.new(Deployment.Role.OPPOSITION, 1, FROG,
		Vector2(41, 0), Vector2.LEFT, enemy_ids.size(), enemy_ids.size())
	line.prepare_member = _prepare.bind(party_ids, _party, loadouts)
	opposition.prepare_member = func(actor: LegionSoldier, index: int) -> float:
		(actor as Monster).body = first if index == 0 else monster_scene.instantiate()
		return _prepare(actor, index, enemy_ids, _enemies)
	if not battle.deploy(field, 0, [line, opposition]):
		first.free()
		close()
		return false
	if not _individuals.is_empty():
		battle.combat.before_strike = _before_strike
		battle.combat.strike_resolved.connect(_record_contact)
	if enemy_ids.size() == 3:
		# 开场两翼落后中间一米，起步后沿原队形追上，避免中间一只倒退。
		var frogs := battle.roster.opposition.troop.soldiers
		frogs[0].position.x += Battle.PX
		frogs[2].position.x += Battle.PX
	started = true
	return true

static func _living(roster: Dictionary) -> Array[String]:
	var ids: Array[String] = []
	for id: String in roster:
		var hp: float = roster[id]
		if not is_finite(hp) or hp < 0.0 or id.is_empty():
			return []
		if hp > 0.0:
			ids.append(id)
	return ids

func _prepare(actor: LegionSoldier, index: int, ids: Array[String], roster: Dictionary,
		loadouts: Dictionary = {}) -> float:
	var id := ids[index]
	_members[actor] = id
	if loadouts.has(id):
		var kit: Dictionary = loadouts[id]
		if kit.has("troop"):
			actor.assigned_troop = kit.troop
			if kit.troop in [Roster.HEAVY, Roster.ASSAULT]:
				LegionSoldier.dress_parts(actor.get_node("Visual"), Roster.uniform(kit.troop))
		else:
			actor.wear(kit)
			_individuals.append(actor)
	return roster[id]

static func _front(actor: LegionSoldier, source: Vector2) -> bool:
	return LegionSoldier.CombatState.is_front(actor.regiment.facing, actor.position.direction_to(source))

func _intercept(strike: LegionStrike) -> void:
	var ally := strike.target
	var source := strike.attacker.position
	if not _front(ally, source):
		return
	var nearest: LegionSoldier
	var best := COVER_DISTANCE * COVER_DISTANCE
	for candidate in _individuals:
		if candidate == ally or candidate.combat_state.cover_remaining <= 0:
			continue
		if not candidate.alive or candidate.shield <= 0.0 or candidate.regiment.routing or candidate.regiment.withdrawn:
			continue
		var distance := candidate.position.distance_squared_to(ally.position)
		if distance > best or (nearest != null and distance == best):
			continue
		if not LegionSoldier.CombatState.is_front(candidate.regiment.facing, ally.position.direction_to(source)):
			continue
		best = distance
		nearest = candidate
	if nearest != null:
		# 只改向一次。后续受击、击退、破盾与战报都由同一个实际目标承接。
		nearest.combat_state.cover_remaining -= 1
		strike.target = nearest
		_count_use(nearest, "cover")

## 原生动作接触且队列复核命中后，按此刻生命判定，同帧前一次攻击也已生效。
func _before_strike(strike: LegionStrike) -> float:
	var actor := strike.attacker
	if strike.damage <= 0.0 or actor.regiment.team == strike.target.regiment.team:
		return 0.0
	if actor.regiment.team == 1:
		_intercept(strike)
		return 0.0
	var state := actor.combat_state
	var target := strike.target
	var bonus := 0.0
	match state.profession_skill:
		"opening":
			if target.health == target.max_health: bonus = 4.0
		"execute":
			if target.health <= target.max_health * 0.5: bonus = 6.0
		"ambush":
			if not _front(target, actor.position): bonus = 6.0
	if bonus > 0.0:
		_count_use(actor, state.profession_skill)
	if state.riposte_ready and not strike.ranged:
		state.riposte_ready = false
		bonus += 8.0 if state.mastered else 5.0
		_count_use(actor, "riposte")
	return bonus

func _record_contact(strike: LegionStrike, hit: LegionSoldier.HitResult) -> void:
	if strike.damage <= 0.0 or strike.attacker.regiment.team == strike.target.regiment.team:
		return
	var attacking := strike.attacker.regiment.team == 0
	var actor := strike.attacker if attacking else strike.target
	if actor not in _individuals or (not attacking and not hit.blocked):
		return
	if not attacking and actor.combat_state.profession_skill == "brace":
		_count_use(actor, "brace")
	var key := member_id(actor)
	var enemy := member_id(strike.target if attacking else strike.attacker)
	var marks: Dictionary = _practice.get_or_add(key, {})
	marks[enemy] = int(marks.get(enemy, 0)) | (Adventurer.HIT if attacking else Adventurer.BLOCK)

func _count_use(actor: LegionSoldier, skill: String) -> void:
	var counts: Dictionary = _uses.get_or_add(member_id(actor), {})
	counts[skill] = int(counts.get(skill, 0)) + 1

func skill_uses() -> Dictionary:
	return _uses.duplicate(true)

func member_id(actor: LegionSoldier) -> String:
	return _members.get(actor, "")

func tick(delta: float) -> void:
	if started:
		_runtime.physics_tick(delta)

func result() -> Dictionary:
	# 阵位可能重排，溃逃者也可能活着。只按开战时绑定的身份和实际生命回写。
	for actor: LegionSoldier in _members:
		var roster := _party if actor.regiment.team == 0 else _enemies
		roster[_members[actor]] = maxf(0.0, actor.health)
	return {"party": _party.duplicate(), "enemies": _enemies.duplicate(), "winner": battle.winner,
		"practice": _practice.duplicate(true)}

func close() -> void:
	if _runtime == null:
		return
	started = false
	army = false
	battle.combat.before_strike = Callable()
	if battle.combat.strike_resolved.is_connected(_record_contact):
		battle.combat.strike_resolved.disconnect(_record_contact)
	_individuals.clear()
	_uses.clear()
	_practice.clear()
	_runtime.dispose()
	_runtime = null
	for actor in _members.keys():
		if is_instance_valid(actor):
			actor.free()
	_members.clear()
	_party.clear()
	_enemies.clear()

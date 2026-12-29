extends RefCounted
## 场景编制。职责用于寻址，数组顺序只决定本局的连续运行编号。
const Wing := preload("res://scripts/march_wing.gd")
const GUARD := preload("res://data/shield_guard.tres")
const SPEAR := preload("res://data/spears.tres")
const RAIDER := preload("res://data/raiders.tres")
const MODES := ["宽阵迎击", "纵向接敌", "侧翼增援"]
enum Role { LINE, OPPOSITION, SUPPORT, RESERVE, OTHER }

class Group:
	var role: Role
	var team: int
	var stats: TroopStats
	var at: Vector2
	var front: Vector2
	var files: int
	var count: int
	var initial: Wing.Order
	## 在加入场景树前按出生序绑定外观、登记身份，返回该成员的初始生命。独立实验用满血。
	var prepare_member: Callable

	func _init(job: Role, side: int, kind: TroopStats, position: Vector2, facing: Vector2,
			width: int, size: int, order := Wing.Order.ADVANCE) -> void:
		role = job
		team = side
		stats = kind
		at = position
		front = facing
		files = width
		count = size
		initial = order

static func preset(mode: int) -> Array[Group]:
	match mode:
		0:
			return [
				Group.new(Role.LINE, 0, GUARD, Vector2(26, 0), Vector2.RIGHT, 9, 18),
				Group.new(Role.OPPOSITION, 1, RAIDER, Vector2(40, 0.6), Vector2.LEFT, 6, 18)]
		1:
			return [
				Group.new(Role.LINE, 0, GUARD, Vector2(32, 6.8), Vector2.UP, 8, 16),
				Group.new(Role.OPPOSITION, 1, RAIDER, Vector2(34.5, -6.9), Vector2.DOWN, 5, 15)]
		2:
			return [
				Group.new(Role.LINE, 0, GUARD, Vector2(26, 3), Vector2.RIGHT, 6, 12),
				Group.new(Role.OPPOSITION, 1, RAIDER, Vector2(40.5, 3.1), Vector2.LEFT, 7, 14),
				# 长枪从双方初始阵线的中段切入，不在突击队身后起步。
				Group.new(Role.SUPPORT, 0, SPEAR, Vector2(33, -10.4), Vector2.DOWN, 5, 5, Wing.Order.HOLD),
				Group.new(Role.RESERVE, 1, RAIDER, Vector2(45.5, 0.5), Vector2.LEFT, 2, 4, Wing.Order.HOLD)]
	return []

## 预备队的拦截与绕侧依赖守方援军。全部检查完再实例化任何角色。
static func valid(groups: Array[Group]) -> bool:
	var seen := {}
	for spec in groups:
		if spec == null or spec.team not in [0, 1] or spec.role not in Role.values():
			return false
		if spec.count <= 0 or spec.files <= 0 or spec.stats == null or spec.stats.visual_scene == null:
			return false
		var pitch := spec.stats.march_spacing
		var diameter := 2.0 * spec.stats.march_radius
		if not pitch.is_finite() or not is_finite(diameter) or diameter <= 0.0 or pitch.x < diameter or pitch.y < diameter:
			return false
		if not spec.at.is_finite() or not spec.front.is_normalized() or spec.initial not in [Wing.Order.ADVANCE, Wing.Order.HOLD]:
			return false
		if spec.role == Role.OTHER:
			continue
		var enemy := spec.role in [Role.OPPOSITION, Role.RESERVE]
		if seen.has(spec.role) or spec.team != int(enemy):
			return false
		seen[spec.role] = true
	return seen.has(Role.LINE) and seen.has(Role.OPPOSITION) and (not seen.has(Role.RESERVE) or seen.has(Role.SUPPORT))

var line: Wing
var opposition: Wing
var support: Wing
var reserve: Wing
var selectable: Array[int] = []

func bind_group(spec: Group, wing: Wing) -> void:
	if spec.team == 0:
		selectable.append(wing.troop.id)
	match spec.role:
		Role.LINE: line = wing
		Role.OPPOSITION: opposition = wing
		Role.SUPPORT: support = wing
		Role.RESERVE: reserve = wing

func next_player(current: int) -> int:
	return selectable[(selectable.find(current) + 1) % selectable.size()]

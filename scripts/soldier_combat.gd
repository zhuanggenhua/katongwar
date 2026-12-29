extends RefCounted
## 单兵战斗状态。不保存节点、场景和动画对象。时长由动作资源提供。
var health := 100.0
var shield := 0.0
var armor_delta := 0.0
var profession_skill: String = ""
var specialty: String = ""
var mastered: bool = false
var riposte_ready: bool = false
var cover_remaining: int = 0
var alive: bool:
	get: return health > 0.0
var cooldown := 0.0
var cooldown_scale := 1.0
var attack_time := 0.0
var hit_time := 0.0
var rhythm := 0.0
var phase := 0.0
var _contact_pending := false
var ranged := false
var damage := 0.0
var charge := false

func reset(hp: float, guard: float, group_id: int, index: int) -> void:
	health = hp
	shield = guard
	riposte_ready = false
	cover_remaining = (2 if mastered else 1) if specialty == "cover" else 0
	phase = float(index) * 0.41
	rhythm = fposmod(float(index + 1) * 0.618034 + float(group_id + 1) * 0.414214, 1.0)
	cooldown = fmod(phase, 1.3)
	hit_time = 0.0
	stop_attack()

## 已由目标规则立即结算的动作只占用动作时间，不再等待接触事件。
func start_attack(duration: float, is_ranged: bool, await_contact: bool, amount := 0.0, is_charge := false) -> bool:
	if not alive or attack_time > 0.0 or duration <= 0.0:
		return false
	attack_time = duration
	ranged = is_ranged
	damage = amount
	charge = is_charge
	# 只调整两次起手的最短间隔，命中事件与动作时长仍由原动作负责。
	var interval := maxf(duration + lerpf(0.08, 0.36, rhythm), 1.8 if ranged else 1.15)
	cooldown = maxf(duration, interval * cooldown_scale)
	_contact_pending = await_contact
	return true

func take_contact(release: bool) -> bool:
	if not alive or not _contact_pending or attack_time <= 0.0 or (release and not ranged):
		return false
	_contact_pending = false
	return true

func stop_attack(interrupted := false) -> void:
	if interrupted and attack_time > 0.0:
		cooldown = minf(cooldown, 0.3)
	attack_time = 0.0
	_contact_pending = false

func tick(delta: float) -> void:
	cooldown = maxf(0.0, cooldown - delta)
	hit_time = maxf(0.0, hit_time - delta)

## 当步的原生接触事件要在关闭攻击窗口以前读取。
func finish_step(delta: float) -> void:
	attack_time = maxf(0.0, attack_time - delta)
	if attack_time <= 0.0:
		_contact_pending = false

static func is_front(facing: Vector2, to_source: Vector2) -> bool:
	return facing.dot(to_source) > 0.45

func receive_hit(amount: float, facing: Vector2, to_source: Vector2, is_ranged: bool,
		reaction_duration: float, initial_count: int, health_bonus := 0.0) -> CombatDamage.Resolution:
	if not alive:
		return CombatDamage.Resolution.new()
	var front := is_front(facing, to_source)
	# 坚守只减穿盾后的生命伤害，不减盾耗；本击破盾也算一次有效格挡。
	if front and shield > 0.0 and profession_skill == "brace":
		health_bonus -= 2.0
	var result := CombatDamage.resolve(health, shield, amount, front, is_ranged, armor_delta, health_bonus)
	if result.blocked and amount > 0.0 and specialty == "riposte":
		riposte_ready = true
	health = result.health
	shield = result.shield
	hit_time = reaction_duration
	if result.killed:
		stop_attack()
		result.impact_morale_loss += 90.0 / maxi(1, initial_count)
	return result

extends RefCounted
## 只持有战斗状态，脚点使用世界米。表现层据此采样原角色动作。
const PX := preload("res://scripts/march_battle.gd").PX
var origin: Vector3
var pos: Vector3
var deployed := true
var profile: Full3dUnitProfile
var hp: float
var armor: float
var forward := Vector3.LEFT
var age := 0.
const SWING_TIME := .68
const Motion := preload("res://scripts/siege/motion.gd")
const Response := preload("res://scripts/siege/rank_response.gd")
var response: Response
var motion: Motion
var _start: Vector3
var velocity := Vector3.ZERO
var aim := Vector3.ZERO
var traveling := false
var shuffling := false
var hurt := 0.
var cooldown := 0.
var swing := -1.
var focus := -1
var released := false
var dead_time := 0.
var distance := -1.
var lane := -1
var row := 0
var passed := false
var approach := Vector3.ZERO
var run_in := 0.
var rally_slot := -1
var rally_progress := 0.

func _init(at: Vector3, kit: Full3dUnitProfile, facing := Vector3.LEFT) -> void:
	origin = at
	pos = at
	profile = kit
	hp = kit.stats.health
	armor = kit.stats.shield
	forward = facing
	motion = Motion.new(facing)
	response = Response.new(kit.stats.training)
	_start = pos

func advance_time(dt: float) -> void:
	_start = pos
	traveling = false
	shuffling = false
	age += dt
	if hp<=0.:
		dead_time += dt
		return
	cooldown = maxf(0.,cooldown-dt)
	hurt = maxf(0.,hurt-dt)
	if swing>=0.:
		swing += dt
		if swing>=SWING_TIME:
			swing = -1.

func walk(p: Vector3) -> void:
	var d := p-pos
	if d.length_squared()>.000001:
		if swing<0.: forward = d.normalized()
		traveling = true
	pos = p

# 横移与后退保留接战朝向。小于站姿晃动的挤压不触发跑步，挥击相位不被脚步重置。
func footwork(p: Vector3,facing: Vector3,dt: float) -> void:
	var d := pos.distance_to(p)
	pos = p
	shuffling = true
	if swing<0.: forward = facing
	traveling = d>=dt*.32

func finish_motion(dt: float) -> void:
	if hp<=0. or not deployed: return
	var displacement := pos-_start
	velocity = displacement/dt
	motion.resolve(displacement,forward,shuffling,swing>=0.,profile,dt)

func melee_reach() -> float:
	return profile.stats.reach/PX+.37

func strike(target: int, toward: Vector3, interval: float) -> void:
	focus = target
	swing = 0.
	released = false
	cooldown = interval
	track(toward)

func track(toward: Vector3) -> void:
	if released: return
	aim = toward
	forward = pos.direction_to(toward)

func contact() -> bool:
	if released or swing<SWING_TIME*profile.attack_contact_fraction:
		return false
	released = true
	return true

func damage(power: float) -> void:
	if hp<=0.:
		return
	var absorbed := minf(armor,power*.65)
	armor -= absorbed
	wound(power-absorbed)

# 已经判过防向和盾耗的近战只扣实际穿透的生命，不再经过通用吸收。
func wound(power: float) -> void:
	if power<=0. or hp<=0.: return
	hp = maxf(0.,hp-power)
	hurt = .18
	motion.hit_time = 0.
	if hp<=0.:
		swing = -1.
		focus = -1

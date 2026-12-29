extends RefCounted
## 自动对照与实机摄像共用战前配置。开战后只运行正式军团、GF 行为树和士兵逻辑。
const Battle := preload("res://scripts/field_line/encounter.gd")
const GUARD := preload("res://data/smm_reference/shield_guard.tres")
const AXE := preload("res://data/smm_reference/raiders.tres")
const ORDERS := preload("res://data/field_orders.tres")
const CAVALRY := preload("res://data/field_cavalry.tres")
const MATCHED := ["common","reverse","twins"]

static func _copy_unit(author: Full3dUnitProfile) -> Full3dUnitProfile:
	var profile := author.duplicate() as Full3dUnitProfile
	profile.stats = author.stats.duplicate() as TroopStats
	return profile

static func deploy(id: String, value: int) -> Battle:
	var b := Battle.new()
	var plans := ORDERS.duplicate_deep(Resource.DEEP_DUPLICATE_ALL) as Battle.Command.Doctrine
	var left := GUARD
	var right := AXE
	# 四组对照只切换接敌分支，不改兵种与军团部署。
	if id in ["wall","edge","off"]:
		for plan in plans.plans:
			plan.shield_wall = id=="wall"
			plan.exploit_edge = id=="edge"
	if id in ["plans","both","mirror"]: plans.plans.reverse()
	if id in MATCHED:
		plans.plans[1] = plans.plans[0].duplicate_deep(Resource.DEEP_DUPLICATE_ALL)
	if id in ["units","both","mirror","reverse"]:
		left = AXE
		right = GUARD
	if id in ["reach","power","uniform","scale"]:
		right = _copy_unit(AXE)
	if id in ["power","uniform","scale"]:
		left = _copy_unit(GUARD)
		right.stats.damage = GUARD.stats.damage
		if id=="scale":
			var ratio := GUARD.stats.damage / AXE.stats.damage
			left.stats.health *= ratio
			left.stats.shield *= ratio
		else:
			left.stats.health = right.stats.health + right.stats.shield - left.stats.shield
	if id in ["reach","uniform"]:
		right.stats.reach = GUARD.stats.reach
	if id in ["guard","twins"]: right = GUARD
	if id=="axe": left = AXE
	b.deploy(left,right,plans,id=="reinforced",Battle.WING_TIME,value,false,CAVALRY if id=="cavalry" else null)
	if id in ["delay","mirror"]:
		# 右军先动时按相对时刻激活，不能把倒序时刻塞进要求递增的派遣队列。
		for foot in b.field.soldiers:
			if foot.group==Battle.Unit.LEFT_SUPPORT: foot.group = Battle.Unit.RIGHT_SUPPORT
			elif foot.group==Battle.Unit.RIGHT_SUPPORT: foot.group = Battle.Unit.LEFT_SUPPORT
	if id=="equal" or id in MATCHED:
		b.orders[Battle.Unit.RIGHT_SUPPORT] = b.orders[Battle.Unit.LEFT_SUPPORT]
	if id in ["slots","mirror"] or id in MATCHED:
		var reserves := {}
		for foot in b.field.soldiers:
			if foot.group not in [Battle.Unit.LEFT_SUPPORT,Battle.Unit.RIGHT_SUPPORT]: continue
			reserves[foot.p] = [b.command.sections[foot.company].standby,foot.reserve]
		for foot in b.field.soldiers:
			if not reserves.has(foot.p): continue
			if id in MATCHED and foot.team==0: continue
			var other: Array = reserves[Vector2(-foot.p.x,foot.p.y)]
			b.command.sections[foot.company].standby = other[0]
			foot.reserve = other[1]
	return b

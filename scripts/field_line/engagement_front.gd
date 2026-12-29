extends RefCounted
## 某一敌阵被友军牵制的实际交锋段。只在一次军团评估内使用，不持有分队。
const Field := preload("res://scripts/field_line/open_contact.gd")
var edge: Array[Field.Foot] = []
var helpers: Dictionary[int,int] = {}
var opponents: Dictionary[int,bool] = {}
var answering := 0

static func standing(group: Variant) -> bool:
	return group.nerve.phase==group.Resolve.Phase.LINE and not group.mission.ride.recovering() and not (group.controlled() and group.mission.mode==group.Order.Mode.WITHDRAW and group.mission.phase!=group.Order.Phase.HOLD)

static func live(b: Field.Foot) -> bool:
	return b!=null and b.active and b.man.deployed and b.man.hp>0.

# 命令先于下一次感知扫描执行。近敌引用可以用于朝向，但只有武器仍够得着的活敌才算接战。
static func _reachable(b: Field.Foot, other: Field.Foot) -> bool:
	return live(other) and other.team!=b.team and b.p.distance_squared_to(other.p)<=b.man.melee_reach()**2

static func touching_enemy(b: Field.Foot) -> Field.Foot:
	var other := opponent(b)
	return other if _reachable(b,other) else null

static func touching(b: Field.Foot) -> bool:
	return touching_enemy(b)!=null

static func refresh(b: Field.Foot) -> void:
	if b.foe and not live(b.foe): b.foe = null
	if not b.contact: return
	var actual := touching_enemy(b)
	if actual:
		b.foe = actual
	elif not live(b) or not _reachable(b,b.foe):
		b.contact = false

# 已出手后恢复对近敌的观察；出手前按实际挥击对象记账。
static func opponent(b: Field.Foot) -> Field.Foot:
	if not b.contact or not live(b): return null
	var other := b.foe as Field.Foot
	if b.man.swing<0. or b.man.released:
		return other if live(other) else null
	if live(other) and other.id==b.man.focus: return other
	for near: Field.Foot in b.near:
		if near.id==b.man.focus and _reachable(b,near): return near
	return null

func read(enemy: Variant, groups: Array, ignore: int) -> void:
	edge.clear()
	helpers.clear()
	opponents.clear()
	answering = 0
	if not standing(enemy): return
	for b: Field.Foot in enemy.members:
		if not enemy.body.contains(b): continue
		var ally := opponent(b)
		if not ally or ally.company==ignore or ally.team==b.team: continue
		if ally.company<0 or ally.company>=groups.size(): continue
		var unit: Variant = groups[ally.company]
		if not standing(unit) or not unit.body.contains(ally) or ally.giving_way_to(b): continue
		# 邻兵优先目标的变化不会抹掉刚发生过的反击。个人正对另一支队出手则不能充当牵制者。
		var answer := opponent(ally)
		var facing: bool = answer!=null and answer.company==b.company
		if not facing and not ally.trading_with(b): continue
		if not opponents.has(ally.id):
			helpers[ally.company] = helpers.get(ally.company,0)+1
			opponents[ally.id] = true
		if b.trading_with(ally) or ally.trading_with(b): answering += 1
		edge.append(b)

func confirmed() -> bool:
	return edge.size()>=2 and opponents.size()>=2

func holding() -> bool:
	# 仅供原目标保持。换班空隙中仍有一对确实交锋，不足以新派机动队。
	return confirmed() or answering>0

func shoulder(z: float, dir: float, pitch: float) -> Vector2:
	var far := -INF
	var at := Vector2.INF
	for b in edge:
		if b.p.y*z<=far: continue
		far = b.p.y*z
		var other := opponent(b)
		var axis := other.p.direction_to(b.p) if other and b.p!=other.p else Vector2(dir,0.)
		at = b.p+axis*pitch
	return at

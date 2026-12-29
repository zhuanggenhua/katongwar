extends SceneTree
## 玩家侧击走完整长阵。交回、士气和期限用两队镜像战例单独检查指挥拍边界。
const Setup := preload("res://tests/field_battle_setup.gd")
const Battle := Setup.Battle
const Sector := Battle.Command.Sector
const Mode := Battle.Command.Mode
const OrdersTree := Battle.Command.OrdersTree
const Horse := preload("res://data/field_light_cavalry.tres")
const SEED := 7365
var errors := 0

func _initialize() -> void:
	_run.call_deferred()

func _expect(ok: bool, message: String) -> void:
	if ok: return
	errors += 1
	push_error(message)

func _cleared(s: Sector) -> bool:
	var ride := s.mission.ride
	return not ride.active() and ride.mark<0 and not ride.anchor.is_finite()

func _long_line(unit: int, mark: int) -> void:
	var b := Setup.deploy("cavalry",SEED)
	for tick: int in 271: b.advance()
	var s := b.command.sections[unit]
	if not b.issue(unit,Mode.FLANK,mark):
		_expect(false,"长阵骑兵 #%d 无法接收玩家对 #%d 的侧击令"%[unit,mark])
		b.close()
		return
	var revision := s.revision
	var issued := s.mission.issued
	var drive := -1.
	var pull := -1.
	var exchanges := {}
	var ride := s.mission.ride
	while not b.finished and b.time<24.:
		b.advance()
		if ride.stage==ride.Stage.DRIVE:
			for foot in s.members:
				if mark in foot.exchanged: exchanges[foot.id] = true
		if b.tick_count%15!=1: continue
		if not s.controlled() or s.revision!=revision or s.action!=OrdersTree.DIRECT:
			_expect(false,"冲锋中丢失指挥权或军令换版 t=%.2f %s"%[b.time,s.decision])
			break
		if ride.stage==ride.Stage.DRIVE and drive<0.: drive = b.command.last_step
		if ride.stage==ride.Stage.PULL:
			pull = b.command.last_step
			break
	print("mounted_manual seed=",SEED," unit=",unit," target=",mark," order=",issued," drive=",drive," pull=",pull," exchanges=",exchanges.size()," goal=",ride.anchor)
	_expect(drive>=issued and pull>drive,"长阵 #%d 没有依次进入侧翼冲锋和脱离"%unit)
	if pull>=0.:
		_expect(not exchanges.is_empty(),"长阵本应接敌的侧击没有人与指定队交换打击")
		_expect(s.mission.mode==Mode.FLANK and s.mission.mark==mark and s.mission.issued==issued,"脱离时改写了原玩家令")
		_expect(ride.recovering() and ride.mark==mark and ride.anchor.is_finite(),"脱离时失去原目标或没有集合点")
		_expect(s.duty==Battle.Contact.Duty.FALL and s.movement_goal.is_equal_approx(ride.anchor),"脱离阶段未下发撤至集合点的运动令")
		var anchor := ride.anchor
		_expect(not b.issue(unit,Mode.FLANK,unit) and s.revision==revision and ride.recovering() and ride.anchor==anchor,"无效命令中断了脱离")
		var at := s.live_centre()
		_expect(b.issue(unit,Mode.HOLD) and s.revision==revision+1 and _cleared(s),"脱离时改令坚守没有清理冲程")
		for tick: int in 15: b.advance()
		_expect(s.action==OrdersTree.DIRECT and s.mission.mode==Mode.HOLD and s.flank_mark<0,"坚守令没有接管分队")
		_expect(s.movement_goal.is_equal_approx(at) and _cleared(s),"坚守令仍然向旧集合点运动")
		for foot in s.members:
			_expect(foot.duty<0 and not foot.yielding and foot.preferred_company<0,"坚守令仍保留撤离职责或锁定旧目标")
	b.close()

func _pair(side: int, spacing := 1.1) -> Battle:
	var b := Battle.new()
	b._rng.seed = SEED
	b.combat.rng.seed = SEED
	b.pitch = 2.*Setup.GUARD.stats.march_radius/Battle.Man.PX
	b.line_length = Battle.FILES*b.pitch*1.045
	b.field.begin(Battle.STEP,b.pitch,0.,0.,INF)
	b.command.setup(Setup.ORDERS,b.pitch)
	b._form(Horse,side,side,5,3,0.,18.)
	b._form(Setup.AXE,1-side,1-side,5,4,(1.-2.*side)*spacing*b.pitch,18.)
	b._orders()
	b.advance()
	return b

# 注入脱离阶段，实际执行一次撤离后再交回指挥或触发溃退。
func _interrupt(side: int, rout: bool) -> void:
	var b := _pair(side)
	var s := b.command.sections[0]
	_expect(b.issue(0,Mode.FLANK,1),"镜像骑兵没有接到侧击令")
	var revision := s.revision
	var ride := s.mission.ride
	ride.stage = ride.Stage.PULL
	ride.mark = 1
	ride.anchor = s.centre-Vector2(s.members[0].dir,0.)*10.
	ride.since = b.time
	for tick: int in 15: b.advance()
	_expect(ride.recovering() and s.duty==Battle.Contact.Duty.FALL,"中断前分队未实际接到脱离运动令")
	if rout:
		s.nerve.morale = 0.
	else:
		_expect(b.issue(0,Mode.AUTO) and s.revision==revision+1 and _cleared(s),"交回指挥没有撤销脱离任务")
	for tick: int in 15: b.advance()
	_expect(not s.controlled() and s.action!=OrdersTree.DIRECT and _cleared(s),"中断后旧玩家令仍在执行")
	if rout:
		_expect(s.nerve.phase==Sector.Resolve.Phase.ROUT and s.action==OrdersTree.SAFETY,"士气崩溃后未由安全分支接管")
		_expect(not b.issue(0,Mode.FLANK,1),"溃退时仍可重启侧击")
	else:
		for foot in s.members:
			_expect(foot.duty<0 and not foot.yielding,"交回指挥后士兵仍在执行撤离职责")
		_expect(not b.issue(0,Mode.AUTO) and s.revision==revision+1,"重复交回刷新了版本")
	b.close()

func _departing(side: int) -> void:
	var b := _pair(side,15.)
	var s := b.command.sections[0]
	var enemy := b.command.sections[1]
	_expect(b.issue(0,Mode.FLANK,1),"无法点名尚未撤退的敌队")
	var revision := s.revision
	var to := enemy.live_centre()-enemy.formation.forward*10.
	_expect(b.issue(1,Mode.WITHDRAW,-1,to),"目标没有接到撤退令")
	for tick: int in 15: b.advance()
	_expect(s.action==OrdersTree.DIRECT and s.revision==revision and s.mission.phase==s.mission.Phase.HOLD,"未冲锋时目标撤离，分队未在玩家原令下停住")
	_expect(s.mission.mark<0 and _cleared(s),"目标撤离后骑兵仍在追赶移动中的外肩")
	b.close()

func _deadline(side: int) -> void:
	var b := _pair(side)
	var s := b.command.sections[0]
	s.revision += 1
	s.request = Battle.Command.Director.Kind.WHEEL
	s.expiry = .25
	s.flank_mark = 1
	var ride := s.mission.ride
	ride.stage = ride.Stage.RALLY
	ride.mark = 1
	ride.anchor = s.centre
	s.review_order(s.expiry-Battle.STEP)
	_expect(s.request>=0 and ride.recovering(),"截止前误撤自动集结令")
	s.review_order(s.expiry)
	_expect(s.request<0 and s.mission.outcome=="超时" and _cleared(s),"到期自动令仍保留骑兵任务")
	_expect(b.issue(0,Mode.FLANK,1),"过期后无法手动接管")
	for tick: int in 15: b.advance()
	_expect(s.action==OrdersTree.DIRECT and s.mission.mode==Mode.FLANK and s.mission.mark==1,"旧自动期限误伤玩家令")
	b.close()

func _run() -> void:
	for side: int in 2:
		_interrupt(side,false)
		_interrupt(side,true)
		_deadline(side)
		_departing(side)
	_long_line(31,23)
	print("field_mounted_orders errors=",errors)
	quit(int(errors>0))

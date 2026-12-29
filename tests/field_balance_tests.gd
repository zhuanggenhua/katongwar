extends SceneTree
## 常规对照左右各 360 人。仅 reinforced 允许原有的右侧翼增援。各战例重新部署。
## Godot --headless --path . --script res://tests/field_balance_tests.gd -- --no-mcp --seed=7349 --cases=base,units,plans,both,reach
## cavalry 仅将左军两翼第二梯队换成轻骑兵，布阵资源与 field_line_cavalry 相同。
## units / plans / both 交换兵种、军团计划、两者。reach 仅将战斧武器距离临时调为盾剑值。
## delay / slots 分别交换第二梯队时刻、待命编制。mirror 四项全换，左右仍保留自身行速随机序列与处理顺序。
## equal 两侧第二梯队同时动员。guard / axe 两侧使用同一兵种。结果中的数组均按左、右排列。
## power 双方总耐久同战斧、伤害同盾剑，保留原盾量。uniform 进一步统一到盾剑射程。
## scale 仅等比缩放盾剑血盾与战斧伤害，保持每次受击后的血量比例、破盾和致死击数。
## common / reverse / twins 均采用左军的计划、待命列和出发时刻。兵种依次为常规、左右对调、全盾剑。
const Battle := preload("res://scripts/field_line/encounter.gd")
const Variants := preload("res://tests/field_variants.gd")
const Observer := preload("res://tests/field_observer.gd")
const ContactAudit := preload("res://tests/field_contact_audit.gd")
const Setup := preload("res://tests/field_battle_setup.gd")
const MATCHED := Setup.MATCHED
const CASES := ["base","cavalry","wall","edge","off","units","plans","both","reach","delay","slots","equal","mirror","guard","axe","power","uniform","scale","reinforced"]

# --timing 只读同一物理步的出手与伤亡。计入达到命中时刻却先阵亡、未释放的挥击。
# 未重新判断距离或目标是否仍在场，所以计数是可能受先后顺序影响的上界。
class Timing:
	var due: Array[Battle.Contact.Foot] = []
	var cancelled := [0,0]

	func before(b: Battle) -> void:
		due.clear()
		for foot in b.field.soldiers:
			var man := foot.man
			if man.swing<0. or man.released or man.hp<=0. or not man.deployed: continue
			if man.swing+Battle.STEP>=Battle.Man.SWING_TIME*man.profile.attack_contact_fraction:
				due.append(foot)

	func after() -> void:
		for foot in due:
			if foot.man.hp<=0. and not foot.man.released: cancelled[foot.team] += 1

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var cases := PackedStringArray(["base","units","plans","both","reach"])
	var value := 7349
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--seed="): value = arg.get_slice("=",1).to_int()
		if arg.begins_with("--cases="): cases = arg.get_slice("=",1).split(",")
	for id in cases:
		if (id not in CASES and id not in MATCHED) or not _battle(id,value):
			push_error("无效或异常的长阵线对照 "+id)
			quit(1)
			return
	quit()

func _battle(id: String, value: int) -> bool:
	var b := Setup.deploy(id,value)
	var variant := Variants.read_variant()
	var observer := Observer.new()
	var mounted := preload("res://tests/field_mounted_observer.gd").new() if id=="cavalry" else null
	var audit := "--contacts" in OS.get_cmdline_user_args()
	if not Variants.apply(b,variant):
		b.close()
		return false
	var wing := id=="reinforced"
	if b.alive != [360,360+(4*Battle.WING if wing else 0)] or b.breach_drill or b.orders.size()!=(5 if wing else 4):
		b.close()
		return false
	var snapshots := {}
	var opening := [0,0]
	var beyond := [0,0]
	var timing := Timing.new() if "--timing" in OS.get_cmdline_user_args() else null
	while not b.finished:
		if timing: timing.before(b)
		b.advance()
		observer.sample(b)
		if mounted: mounted.sample(b)
		if audit: ContactAudit.sample(b,observer.active_wheels())
		if timing: timing.after()
		# 起手当步距离由双方真实脚点量取。处于对方攻击半径之外只表示先手机会，未必命中。
		if b.time<=20.:
			for foot in b.field.soldiers:
				var man := foot.man
				if man.swing!=0.: continue
				var foe := b.army[man.focus]
				opening[foot.team] += 1
				if man.pos.distance_to(foe.pos)>foe.melee_reach(): beyond[foot.team] += 1
		if b.tick_count%roundi(1./Battle.STEP)==0 and int(b.time) in [6,10,20,40,60]:
			snapshots[int(b.time)] = [b.alive.duplicate(),b.combat.melee_hits.duplicate()]
	var winner := "time"
	if b.capable[0]==0: winner = "R" if b.capable[1]>0 else "draw"
	elif b.capable[1]==0: winner = "L"
	var first := b.army[0]
	var last := b.army[b.army.size()-1]
	var result := {"case":id,"seed":value,"pitch":b.pitch,"reach":[first.melee_reach(),last.melee_reach()],
		"health":[first.profile.stats.health,last.profile.stats.health],
		"armor":[first.profile.stats.shield,last.profile.stats.shield],
		"damage":[first.profile.stats.damage,last.profile.stats.damage],
		"starts_20s":opening,"beyond_enemy_reach_20s":beyond,
		"first":b.first_hit,"snapshots":snapshots,"winner":winner,"time":b.time,
		"alive":b.alive,"escaped":b.escaped,"capable":b.capable,"hits":b.combat.melee_hits}
	result["contact"] = b.combat.summary()
	result["variant"] = variant
	result["coordination"] = observer.summary(b)
	if mounted: result["mounted"] = mounted.runs
	result["fills"] = b.command.ranks.replacements
	result["rounds"] = b.command.ranks.outflanked
	if timing: result["cancelled_on_release_tick"] = timing.cancelled
	print("balance ",JSON.stringify(result))
	b.close()
	var valid_orders := observer.overlaps==0 and observer.expired==0 and observer.unexecuted==0
	if not valid_orders:
		push_error("军令冲突 %d，过期仍持有 %d，持有但未执行 %d"%[observer.overlaps,observer.expired,observer.unexecuted])
	return b.first_hit>0. and b.combat.melee_hits.min()>0 and valid_orders

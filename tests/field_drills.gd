extends RefCounted
## 六场均为同一份真实长阵。仅规定下达哪条军令和采样区间，不干预移动、士气或接敌。
const Battle := preload("res://scripts/field_line/encounter.gd")
const Mode := Battle.Command.Mode
const NAMES := ["坚守","整队接敌","自由冲锋","指定目标攻击","独立侧翼作战","有序撤退"]
const UNITS := [0,12,12,12,0,0]
const ENEMIES := [-1,-1,-1,1,12,-1]
const ISSUE := [90,15,15,15,15,270]
const END := [510,450,450,720,810,750]

static func order(battle: Battle, index: int) -> bool:
	var id: int = UNITS[index]
	var mode: int = index+1
	var point := Vector2.INF
	if mode==Mode.WITHDRAW:
		var s := battle.command.sections[id]
		point = s.live_centre()-Vector2.RIGHT*battle.pitch*10.
	return battle.issue(id,mode,ENEMIES[index],point)

# 对照组沿用单队命令。仅对同一主阵下令，第二梯队仍由军团指挥。
static func hold_line(battle: Battle) -> bool:
	var first := battle.command.sections[UNITS[0]]
	for id in battle.command.sections.size():
		var squad := battle.command.sections[id]
		if squad.team==first.team and not squad.mobile:
			if not battle.issue(id,Mode.HOLD): return false
	return true

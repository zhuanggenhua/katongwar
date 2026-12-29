extends RefCounted
## 测试夹具。所有变量都在首个物理步以前设置，不改兵种、阵位、时序或随机序列。
const Battle := preload("res://scripts/field_line/encounter.gd")
const MASKS := {"off":0,"gap":1,"wing":2,"push":4,"merge":8,"together":7,"all":15}

static func apply(battle: Battle, name: String) -> bool:
	if battle.tick_count!=0: return false
	if name=="current": return true
	if name=="no_yield":
		for plan in battle.command.doctrine.plans: plan.yield_files = false
		return true
	if not MASKS.has(name): return false
	var mask: int = MASKS[name]
	for plan in battle.command.doctrine.plans:
		plan.guard_lane = bool(mask&1)
		plan.second_flank = bool(mask&2)
		plan.support_push = bool(mask&4)
		plan.consolidate = bool(mask&8)
	return true

static func read_variant() -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--variant="): return arg.get_slice("=",1)
	return "current"

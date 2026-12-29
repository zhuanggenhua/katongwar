extends "res://scripts/field_line/formation_task.gd"
## 自动任务与明确军令共用版本、阶段和结束记录。目标只保存队号，不持有场内对象。
enum Mode { AUTO, HOLD, ENGAGE, CHARGE, ATTACK, FLANK, WITHDRAW }
const LABELS := ["交回指挥","坚守","整队接敌","自由冲锋","指定攻击","侧翼迂回","有序撤退"]
var mark: int = -1
var destination: Vector2 = Vector2.INF
var issued: float = 0.
var mode: int:
	get: return kind - Kind.size() if directed() else Mode.AUTO

func directed() -> bool:
	return kind > Kind.size() and owns(kind,revision)

func issue(command: int, serial: int, now: float, point: Vector2, axis: Vector2, enemy: int) -> void:
	start(Kind.size()+command,serial)
	issued = now
	destination = point
	facing = axis
	mark = enemy
	if command==Mode.HOLD: phase = Phase.HOLD

func finish(why: String, completed := false) -> void:
	super.finish(why,completed)
	destination = Vector2.INF
	mark = -1

func caption() -> String:
	if not directed(): return ""
	if phase==Phase.HOLD and mode!=Mode.HOLD: return reason+" · 坚守"
	if ride.active(): return ride.label()+" #%d"%ride.mark
	return LABELS[mode]+(" #%d"%mark if mark>=0 else "")

func secure(point: Vector2, axis: Vector2, why: String) -> void:
	ride.reset()
	clash.reset()
	local.reset()
	interceptor_id = -1
	pivot = Vector2.INF
	phase = Phase.HOLD
	facing = axis
	destination = point
	mark = -1
	reason = why

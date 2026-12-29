extends Resource
const Rule := preload("res://scripts/field_line/order_rule.gd")

const Plan := preload("res://scripts/field_line/army_plan.gd")
## 0 盾剑，1 战斧。运行时各自深拷贝。
@export var plans: Array[Plan] = []

@export_group("开阔地指挥")
## 每类命令各一条，优先级相同时按数组顺序执行。
@export var rules: Array[Rule] = []
## 从被突破位置向外寻找可用兵力的半径。
@export_range(4.,18.,.5,"suffix:肩宽") var response_radius := 11.
## 跟踪到达缺口另一侧的敌人，超时后重新评估。
@export_range(2.,15.,.5,"suffix:秒") var pursuit := 8.
## 支援队末排留出机动纵深，按本段最前排的位置掩护。0 表示全员压上。
@export_range(0.,8.,.5,"suffix:肩宽") var screen_depth := 4.

@export_group("分队预备队")
## 取消后不实施预备队截击，保留队列与原地接敌。
@export var dispatch := true
## 触发协同至少需要多少同队步兵通过缺口。
@export_range(4,15) var minimum_column := 8
## 预备队相对本阵的待命纵深。
@export_range(6.,18.,.5,"suffix:肩宽") var reserve_depth := 11.
## 可提前观察的两侧交战支点距离。
@export_range(4.,16.,.5,"suffix:肩宽") var shoulder_span := 9.
## 与预备队中心距离相同时，优先出动仍然完整的队伍。
@export_range(0.,12.,.5) var strength_weight := 5.

func valid() -> bool:
	if plans.size()!=2: return false
	for plan in plans:
		if not plan or not plan.valid(): return false
	var seen := {}
	for rule in rules:
		if not rule or rule.kind not in Rule.Kind.values() or seen.has(rule.kind): return false
		if rule.limit<3 or rule.hold<=0. or rule.threshold<=0.: return false
		seen[rule.kind] = true
	return seen.size()==Rule.Kind.size() and response_radius>0. and pursuit>0. and minimum_column>=4 and reserve_depth>0. and shoulder_span>=4.

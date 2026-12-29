extends Resource
## 一条可排序的「满足条件 → 执行动作」分支。未获授权的分队不会抢用其他队的任务。
enum Kind { RELIEF, WHEEL, MASS, BRACE, SUPPORT, PURSUE }
const NAMES := ["驰援薄弱段","向翼外迂回","集中突击","结阵固守","梯次跟进","整队追击"]
const SIGNALS := ["防段压力","外翼机会","局部优势","守势需求","友军接敌人数","敌军减员成数"]

@export var enabled := true
@export_enum("驰援薄弱段","向翼外迂回","集中突击","结阵固守","梯次跟进","整队追击") var kind := 0
@export_range(0.,12.,.1) var threshold := 1.

func title() -> String:
	return NAMES[kind]

func condition() -> String:
	return SIGNALS[kind]

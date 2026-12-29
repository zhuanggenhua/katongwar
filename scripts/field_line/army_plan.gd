extends Resource
## 一方的军团偏好和分队行为树。权重顺序为稳线、进攻、补防、迂回，零权重停用该策略。
const Branch := preload("res://scripts/field_line/branch.gd")
const LIMITS := {"keep": Vector2(0,4), "hunters": Vector2(0,4), "leash": Vector2(3,14)}
const Policy := preload("res://scripts/field_line/resolve_policy.gd")
@export var resolve: Policy = Policy.new()
@export_group("军团战术")
@export var weights := PackedFloat32Array([1.,1.,1.,1.])
## 军令最短保持时间。遭突破时允许直接转入补防。
@export_range(.5,10.,.25,"suffix:秒") var commitment := 4.
## 新战术需超过现行战术的额外分值。
@export_range(0.,3.,.05) var switch_margin := .55
## 常规调度至少保留几队应对突破，战线瓦解后解除限制。
@export_range(0,4) var keep := 1
## 同时获准主动追敌的整队数。设为 0 时仍会正常近战。
@export_range(0,4) var hunters := 2
## 相对邻近接敌线的推进纵深，以肩距计。
@export_range(3,14,1) var leash := 8.
## 实验项。交战段之间出现实际威胁时，授权空闲分队在敌人与后方之间接防。
@export var guard_lane := false
## 一翼已派出后，另一翼仍可单独申请迂回。两翼各自检查守备和通路。
@export var second_flank := true
## 突击队接战时，允许动用留守数以外的待命队跟进，仍须通过军团任务分配。
@export var support_push := true
## 非接战友军为接替、接防和外线机动临时侧移。让位不改变军令与阵位归属。
@export var yield_files := true
@export_group("分队行为树")
## 两队主群实际会合后合署，已经完成的合编不可撤销。
@export var consolidate := false
## 只在常规接敌分支按兵种执行，撤退、掩护及军团调令优先。
@export var shield_wall := true
## 在两处交锋之间出现薄弱段时，准许整支分队穿插。
@export var penetrate := true
@export var exploit_edge := true
## 选择器按数组顺序尝试分支。每种行为只出现一次。
@export var branches: Array[Branch] = []

func valid() -> bool:
	if not resolve or not resolve.valid(): return false
	for key: String in LIMITS:
		var value := float(get(key))
		if not is_finite(value) or value<LIMITS[key].x or value>LIMITS[key].y: return false
	if weights.size()!=4 or commitment<=0. or switch_margin<0. or keep<0: return false
	for weight in weights:
		if not is_finite(weight) or weight<0.: return false
	var seen := {}
	for branch in branches:
		if not branch or branch.kind not in Branch.Kind.values() or seen.has(branch.kind): return false
		if not is_finite(branch.threshold) or branch.threshold<0.: return false
		seen[branch.kind] = true
	return seen.size()==Branch.Kind.size()

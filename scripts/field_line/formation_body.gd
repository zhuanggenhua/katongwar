extends RefCounted
## 主体指分队在当前朝向上的阵列范围。提供战术朝向和侧后观测基准，不改变脚点或攻击范围。
const Field := preload("res://scripts/field_line/open_contact.gd")
var centre := Vector2.INF
var count := 0
var _axis := Vector2.RIGHT
var _length := INF
var _span := INF

func capture(members: Array[Field.Foot], facing: Vector2, depth: float, width: float, pitch: float) -> void:
	count = 0
	centre = Vector2.INF
	if members.is_empty(): return
	_axis = facing.normalized()
	var along := PackedFloat32Array()
	var across := PackedFloat32Array()
	for b in members:
		along.append(_axis.dot(b.p))
		across.append(_axis.cross(b.p))
	centre = _axis*_median(along)+Vector2(-_axis.y,_axis.x)*_median(across)
	# 取整列的纵深，留一个肩距给前排形变。尺寸与本拍重排的列数共用计算。
	_length = maxf(depth,pitch)+pitch
	_span = width+pitch
	for b in members:
		if contains(b): count += 1

static func _median(values: PackedFloat32Array) -> float:
	values.sort()
	var i := values.size()>>1
	return (values[i]+values[i-1])*.5 if values.size()%2==0 else values[i]

func contains(b: Field.Foot) -> bool:
	if not centre.is_finite(): return true
	var delta := b.p-centre
	return absf(_axis.dot(delta))<=_length and absf(_axis.cross(delta))<=_span

func origin(fallback: Vector2) -> Vector2:
	return centre if centre.is_finite() else fallback

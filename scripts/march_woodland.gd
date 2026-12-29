extends RefCounted
## Forest boundaries in ground coordinates. Each knot stores X, Z and half-width.
const River := preload("res://scripts/march_river.gd")
const REGION := Rect2(8,-75,152,150)
const GLADES := [Vector3(67,-61,6.),Vector3(122,42,6.)]
const EXITS := [Rect2(62.,-64.,10.,17.),Rect2(122,37.,12,10.)]
const CELL := 2.16
const FEATHER := 3.7
const BELTS := [
	# 北翼高地后缘留林地，西坡顶和崖下是完整的起跳、落地带。
	[Vector3(23,-65,6.),Vector3(33,-67,9.),Vector3(47,-65.,7.),
		Vector3(55,-53,6.),Vector3(59,-49,6.),Vector3(76,-51,7.),Vector3(78,-55,6.)],
	# 南翼沿坡脚收束在车道以外，近墙一端留出缺口。
	[Vector3(21,52,4.),Vector3(29,50.,6.),Vector3(38,48.,5.),Vector3(42,51.,7.)],
	[Vector3(26,59,4),Vector3(32,56,7),Vector3(44,51,8),Vector3(50,54,6)],
	[Vector3(48,67,6),Vector3(60,61,10),Vector3(72,59,7),Vector3(81,50,5)],
	# 上游从侧面伸向外岸，桥头和远端补给路仍可调头。
	[Vector3(91,-62,8),Vector3(98,-48,6),Vector3(94,-31,5)],
	[Vector3(115,-35,5),Vector3(120,-42,7),Vector3(127,-57,7),Vector3(143,-61,8)],
	[Vector3(157,-52,9),Vector3(147,-39,8),Vector3(148,-22,6),Vector3(157,-13,5)],
	[Vector3(154,14,5),Vector3(147,25,7),Vector3(151,40,9),Vector3(142,54,8)]
]
var segments: Array[Vector4] = []
var widths: Array[Vector2] = []

func _init() -> void:
	for stroke: Array in BELTS:
		_add_belt(stroke)
	# The low tongue follows the actual river rather than a fixed world X.
	var bank := []
	for z: float in [60.,52.,46.,38.,33.,28.,19.]:
		bank.append(Vector3(River.center(z)+River.width_at(z)+4.8,z,5.8))
	_add_belt(bank)
	_add_belt([bank[-2],Vector3(121,28,6.6),Vector3(125,33,4)])


func _add_belt(stroke: Array) -> void:
	for i in range(1,stroke.size()):
		var a: Vector3 = stroke[i-1]
		var b: Vector3 = stroke[i]
		segments.append(Vector4(a.x,a.y,b.x,b.y))
		widths.append(Vector2(a.z,b.z))

func depth(p: Vector2) -> float:
	var best := -INF
	for i in segments.size():
		var s := segments[i]
		var a := Vector2(s.x,s.y)
		var ab := Vector2(s.z,s.w)-a
		var t := clampf((p-a).dot(ab)/ab.length_squared(),0.,1.)
		best = maxf(best,lerpf(widths[i].x,widths[i].y,t)-p.distance_to(a+t*ab))
	return best

static func in_glade(p: Vector2,reach: float) -> bool:
	for exit_area: Rect2 in EXITS:
		if exit_area.grow(reach).has_point(p):
			return true
	for g: Vector3 in GLADES:
		if p.distance_to(Vector2(g.x,g.y))<g.z+reach:
			return true
	return false

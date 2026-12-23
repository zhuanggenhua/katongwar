extends RefCounted
## Forest boundaries in ground coordinates. Each knot stores X, Z and half-width.
const River := preload("res://scripts/march_river.gd")
const REGION := Rect2(8,-58,116,116)
const GLADES := [Vector3(39,-44,5.2), Vector3(80,41,4.6)]
# Sweep a six-file formation from each clearing out to open ground.
const EXITS := [Rect2(34.4,-56,9.2,12),Rect2(80,36.4,10,9.2)]
const CELL := 2.16
const FEATHER := 2.8
const BELTS := [
	# A hooked ridge, open to the north. The inner hollow is free of large props.
	[Vector3(26,-55,5),Vector3(28,-41,7),Vector3(32,-35,7.5),
		Vector3(39,-34,8.8),Vector3(48,-37,6),Vector3(51,-40,3.8)],
	# Short deciduous spur, pulled away from the west bank.
	[Vector3(24,27,4),Vector3(30,30,6),Vector3(34,37,7),Vector3(27,42,4)],
	[Vector3(42,54,5),Vector3(47,58,7)],
	# Set the far north wood back from the crossing.
	[Vector3(73,-44,4),Vector3(79,-40,5),Vector3(81,-49,7),Vector3(89,-55,6)],
	# The distant skyline forks away from the road instead of lining it.
	[Vector3(114,-56,9),Vector3(107,-39,7),Vector3(108,-25,6),Vector3(117,-18,5)],
	[Vector3(116,16,4),Vector3(108,25,7),Vector3(110,32,7),Vector3(118,43,6),Vector3(104,54,6)]
]
var segments: Array[Vector4] = []
var widths: Array[Vector2] = []

func _init() -> void:
	for stroke: Array in BELTS:
		_add_belt(stroke)
	# The low tongue follows the actual river rather than a fixed world X.
	var bank := []
	for z: float in [56.,49.,42.,36.,30.,25.,22.]:
		bank.append(Vector3(River.center(z)+River.width_at(z)+4.8,z,5.8))
	_add_belt(bank)
	_add_belt([bank[-2],Vector3(79,28,6.6),Vector3(82,33,4)])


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

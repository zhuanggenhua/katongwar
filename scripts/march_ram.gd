extends MeshInstance3D
## 冲车部署模型。车头朝 -X，原点为前后车轴中点在地面的投影。
@export var toon: Shader

const OAK := Color("bc6b37")
const ASH := Color("e69950")
const HEART := Color("79402a")
const IRON := Color("433c4a")
const STEEL := Color("8b8492")
const BRASS := Color("e5b259")
const LEATHER := Color("67372a")
const HIDES: Array[Color] = [Color("ba5438"), Color("cd6541"), Color("b95236")]
const BENTS: Array[float] = [-3.12, -1.04, 1.04, 3.12]
const WHEEL_RADIUS := .76
const HAMMER := Vector3(0, 1.69, 0)
const CYCLE_SECONDS := 2.2
const CONTACT := .65
const NOSE := 5.25
const THROW := .64
const STRIKE_REACH := NOSE + THROW
const STRAP_LENGTH := 1.23
const SUSPENSION_Y := 2.91
var _surface := SurfaceTool.new()
var _rig := Skeleton3D.new()
var _axles: Array[int] = []
var _straps: Array[int] = []
var _log_joint: int

# 每个顶点刚性绑定一个转轴。网格始终保留整车，停车和会战共用同一个材质。
func _bind_part(label: String, pivot := Vector3.ZERO) -> int:
	var joint := _rig.add_bone(label)
	var rest := Transform3D(Basis.IDENTITY, pivot)
	_rig.set_bone_rest(joint, rest)
	_rig.set_bone_pose(joint, rest)
	skin.add_bind(joint, rest.affine_inverse())
	_surface.set_bones(PackedInt32Array([joint, 0, 0, 0]))
	return joint

func _ready() -> void:
	_rig.name = "Rig"
	add_child(_rig)
	skeleton = get_path_to(_rig)
	skin = Skin.new()
	_surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	_surface.set_weights(PackedFloat32Array([1., 0., 0., 0.]))
	_bind_part("Frame")
	_carriage()
	_canopy()
	_pendulum()
	var material := ShaderMaterial.new()
	material.shader = toon
	_surface.set_material(material)
	_surface.index()
	mesh = _surface.commit()
	_surface.clear()

# 传入相对初始位置的有向行程，朝 -X 推进为正，倒车减小。
# 以绝对相位求姿势，暂停、跳帧、倒带都不会累积角度误差。
func set_motion(travel_m: float, cycle: float) -> void:
	var spin := Quaternion(Vector3.BACK, fposmod(travel_m/WHEEL_RADIUS, TAU))
	for joint: int in _axles:
		_rig.set_bone_pose_rotation(joint, spin)
	var angle := _swing(clampf(cycle, 0., 1.))
	var offset := Vector3(sin(angle), 1.-cos(angle), 0.)*STRAP_LENGTH
	_rig.set_bone_pose_position(_log_joint, offset)
	for joint: int in _straps:
		_rig.set_bone_pose_rotation(joint, Quaternion(Vector3.BACK, angle))

func _swing(t: float) -> float:
	var drawn := asin(.88/STRAP_LENGTH)
	var hit := -asin(THROW/STRAP_LENGTH)
	if t < .39:
		return drawn*smoothstep(0., .36, t)
	if t < CONTACT:
		# 从静止加速，到碰撞点保留速度，随后短促回弹。
		return lerpf(drawn, hit, 1.-cos(PI*.5*inverse_lerp(.39, CONTACT, t)))
	if t < .84:
		return lerpf(hit, .135, sin(PI*.5*inverse_lerp(CONTACT, .84, t)))
	return .135*(1.-smoothstep(.84, 1., t))

func _carriage() -> void:
	for x: float in [-2.17, 2.17]:
		var center := Vector3(x, WHEEL_RADIUS, 0)
		_axles.append(_bind_part("FrontAxle" if x<0 else "RearAxle", center))
		_round(center, Vector3.BACK, -1.92, 1.92, .175, HEART)
		for side: float in [-1, 1]:
			_wheel(center, Vector3.BACK * side)

	_surface.set_bones(PackedInt32Array([0, 0, 0, 0]))
	for side: float in [-1, 1]:
		var z := side * 1.35
		_beam(Vector3(-3.42, .89, z), Vector3(3.42, .89, z), .42, .34, OAK)
		_beam(Vector3(-3.37, 2.91, z), Vector3(3.37, 2.91, z), .23, .26, HEART)
		for x: float in BENTS:
			_beam(Vector3(x, 1., z), Vector3(x, 3.07, z), .26, .27, ASH)
			_beam(Vector3(x-.11, .89, z), Vector3(x+.11, .89, z), .46, .38, IRON)
		for end: float in [-1, 1]:
			_beam(Vector3(3.12*end, 2.84, z), Vector3(1.16*end, 1.04, z), .22, .20, OAK)
		_beam(Vector3(3.18, .92, z), Vector3(3.72, 1.24, z), .24, .24, HEART)
	_round(Vector3(3.72, 1.24, 0), Vector3.BACK, -1.52, 1.52, .13, OAK)

func _wheel(axle: Vector3, outward: Vector3) -> void:
	var p := axle + outward * 1.83
	# 轮箍和木圈留空，侧面可见贯通的车轴及八辐。
	_rim(p, outward, .47, .69, .16, OAK)
	_rim(p, outward, .675, WHEEL_RADIUS, .175, IRON)
	for i in 4:
		var v := Vector3.UP.rotated(outward, PI*i/4.)*.52
		_beam(p-v, p+v, .135, .17, ASH)
	_round(p, outward, -.21, .245, .251, HEART)
	_round(p, outward, .22, .305, .237, IRON)
	_round(p, outward, .30, .39, .138, BRASS)

func _pendulum() -> void:
	# 贯通圆木悬于两根承重横梁，头端加装带斜肩的钝铁砧。
	_log_joint = _bind_part("Log")
	_round(HAMMER, Vector3.RIGHT, -4.6, 2.97, .405, OAK)
	for x: float in [-3.85, -2.93, 2.6]:
		_round(HAMMER, Vector3.RIGHT, x-.1, x+.1, .445, IRON)
	_round(HAMMER, Vector3.RIGHT, -4.74, -4.35, .51, IRON)
	_round(HAMMER, Vector3.RIGHT, -4.55, -4.43, .535, BRASS)
	_lathe(HAMMER, Vector3.RIGHT, [Vector2(-NOSE, 0), Vector2(-NOSE, .4),
			Vector2(-5.13, .58), Vector2(-4.86, .58), Vector2(-4.69, .49), Vector2(-4.69, 0)], STEEL, 10)
	for x: float in [-1.04, 1.04]:
		_round(HAMMER, Vector3.RIGHT, x-.11, x+.11, .46, LEATHER)
		for side: float in [-1, 1]:
			_round(Vector3(x, 1.7, 0), Vector3.BACK*side, .38, .51, .09, BRASS)
	for x: float in [-1.04, 1.04]:
		_straps.append(_bind_part("ForeStraps" if x<0 else "AftStraps", Vector3(x, SUSPENSION_Y, 0)))
		for side: float in [-1, 1]:
			_beam(Vector3(x, SUSPENSION_Y-STRAP_LENGTH, .414*side), Vector3(x, SUSPENSION_Y, .67*side), .175, .095, LEATHER)

func _canopy() -> void:
	# 每榀木架托起一条横向压带，张皮在架间略垂，脊木和檐口留出端头。
	for x: float in BENTS:
		var ridge := Vector3(x, 4.12, 0)
		_beam(Vector3(x, 2.86, -1.55), Vector3(x, 2.86, 1.55), .235, .28, OAK)
		for side: float in [-1, 1]:
			var eave := Vector3(x, 2.61, side*2.13)
			_beam(ridge, eave, .215, .235, HEART)
			_beam(ridge+Vector3.UP*.157, eave+Vector3.UP*.157, .15, .088, LEATHER)
			_round(eave, Vector3.BACK*side, -.024, .112, .10, BRASS)
	for side: float in [-1, 1]:
		_beam(Vector3(-3.32, 2.63, 2.04*side), Vector3(3.32, 2.63, 2.04*side), .18, .18, OAK)
		for i in HIDES.size():
			_hide(BENTS[i], BENTS[i+1], side, HIDES[i])
	_beam(Vector3(-3.4, 4.22, 0), Vector3(3.4, 4.22, 0), .22, .26, OAK)
	for x: float in BENTS:
		_beam(Vector3(x-.091, 4.22, 0), Vector3(x+.091, 4.22, 0), .255, .285, IRON)

func _hide(x0: float, x1: float, side: float, dye: Color) -> void:
	var previous := PackedVector3Array()
	for step in 5:
		var t := step*.25
		var x := lerpf(x0, x1, t)
		var dip := sin(PI*t)
		var strip := PackedVector3Array([
			Vector3(x, 4.25-.04*dip, 0),
			Vector3(x, 3.46-.115*dip, 1.11*side),
			Vector3(x, 2.73-.065*dip, 2.14*side),
			Vector3(x, 2.49-.13*dip, 2.18*side)])
		if step>0:
			for j in 3:
				var color := dye if j<2 else dye.darkened(.25)
				if side>0:
					_face(previous[j], previous[j+1], strip[j+1], strip[j], color)
				else:
					_face(previous[j], strip[j], strip[j+1], previous[j+1], color)
		previous = strip

func _beam(a: Vector3, b: Vector3, h: float, w: float, tint: Color) -> void:
	var axis := a.direction_to(b)
	var ref := Vector3.RIGHT if absf(axis.z)>.95 else Vector3.BACK
	var u := ref.cross(axis).normalized()
	var v := axis.cross(u)*w*.5
	u *= h*.5
	var ends := PackedVector3Array([u+v, -u+v, -u-v, u-v])
	for i in 4:
		var j := (i+1)%4
		_face(a+ends[i], a+ends[j], b+ends[j], b+ends[i], tint)
	_face(a+ends[3], a+ends[2], a+ends[1], a+ends[0], tint.lightened(.07))
	_face(b+ends[0], b+ends[1], b+ends[2], b+ends[3], tint.lightened(.07))

func _rim(p: Vector3, axis: Vector3, inner: float, outer: float, half: float, tint: Color) -> void:
	_lathe(p, axis, [Vector2(-half, inner), Vector2(-half, outer), Vector2(half, outer),
			Vector2(half, inner), Vector2(-half, inner)], tint, 16)

func _round(p: Vector3, axis: Vector3, a: float, b: float, r: float, tint: Color) -> void:
	_lathe(p, axis, [Vector2(a, 0), Vector2(a, r), Vector2(b, r), Vector2(b, 0)], tint, 10)

func _lathe(p: Vector3, axis: Vector3, profile: Array[Vector2], tint: Color, segments: int) -> void:
	var previous := PackedVector3Array()
	for i in segments+1:
		var radial := Vector3.UP.rotated(axis, TAU*i/segments)
		var strip := PackedVector3Array()
		for q: Vector2 in profile:
			strip.append(p+axis*q.x+radial*q.y)
		if i>0:
			for j in profile.size()-1:
				_face(previous[j], strip[j], strip[j+1], previous[j+1], tint)
		previous = strip

func _face(a: Vector3, b: Vector3, c: Vector3, d: Vector3, tint: Color) -> void:
	_surface.set_color(tint)
	if a!=b:
		_surface.set_normal((b-a).cross(c-a).normalized())
		for v: Vector3 in [a,c,b]:
			_surface.add_vertex(v)
	if c!=d:
		_surface.set_normal((c-a).cross(d-a).normalized())
		for v: Vector3 in [a,d,c]:
			_surface.add_vertex(v)

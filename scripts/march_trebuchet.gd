extends MeshInstance3D
## 固定配重投石机。枕木底面中心为原点，本地 +X 为射向，攻方整机转 180°。

const CYCLE_SECONDS := 5.2
const RELEASE_PHASE := .54
const OAK := Color("bc6b37")
const ASH := Color("e69950")
const HEARTWOOD := Color("83462d")
const IRON := Color("433c4a")
const STEEL := Color("8b8492")
const ROPE := Color("d8a460")
const LEATHER := Color("703d2a")
const PIVOT := Vector3(.30, 2.66, 0)
const AXLE := Vector3.BACK
const ARM := Vector3(-1, .39, 0)
const PIN := PIVOT - ARM*1.12
const TIP := PIVOT + ARM*2.56
const POUCH := Vector3(-1.49, .87, 0)
const REST_ANGLE := atan(-ARM.y/ARM.x)
const LIFT_ANGLE := deg_to_rad(14.)
const TRIGGER := .375
const CHAMFER: Array[Vector2] = [
	Vector2(1, -.78), Vector2(1, .78), Vector2(.78, 1), Vector2(-.78, 1),
	Vector2(-1, .78), Vector2(-1, -.78), Vector2(-.78, -1), Vector2(.78, -1)
]
@export var toon: Shader
var _surface := SurfaceTool.new()
var _rig := Skeleton3D.new()
var _arm: int
var _box: int
var _pouch: int
var _ropes: Array[int] = []
var _stone := MeshInstance3D.new()

func _ready() -> void:
	_rig.name = "Rig"
	add_child(_rig)
	skeleton = get_path_to(_rig)
	skin = Skin.new()
	_surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	_surface.set_weights(PackedFloat32Array([1.,0.,0.,0.]))
	_bind_part("Frame", Vector3.ZERO)
	_frame()
	_lever()
	_sling()
	var material := ShaderMaterial.new()
	material.shader = toon
	_surface.set_material(material)
	_surface.index()
	mesh = _surface.commit()
	_surface.clear()
	# 真实静态网格仍供部署检查，扩大渲染剔除范围覆盖投索的全行程。
	custom_aabb = AABB(Vector3(-4.3,0.,-1.3), Vector3(8.9,8.9,3.6))
	_build_stone(material)

func _build_stone(material: ShaderMaterial) -> void:
	_surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var stone_color := Color("544951")
	var ring: Array[Vector2] = []
	for i in 8:
		ring.append(Vector2.from_angle(i*TAU/8.))
	for i in range(-2,2):
		var a := i*PI*.25
		var b := (i+1)*PI*.25
		var r := maxf(.015,.30*cos(a))
		_extrude(Vector3.UP*(.30*sin(a)),Vector3.UP*(.30*sin(b)),
			Vector2.ONE*r,stone_color,maxf(.015,.30*cos(b))/r,ring)
	_surface.set_material(material)
	_surface.index()
	_stone.mesh = _surface.commit()
	_surface.clear()
	_stone.name = "Stone"
	_stone.visible = false
	add_child(_stone)

func _bind_part(label: String, pivot: Vector3) -> int:
	var joint := _rig.add_bone(label)
	var rest := Transform3D(Basis.IDENTITY,pivot)
	_rig.set_bone_rest(joint,rest)
	_rig.set_bone_pose(joint,rest)
	skin.add_bind(joint,rest.affine_inverse())
	_surface.set_bones(PackedInt32Array([joint,0,0,0]))
	return joint

# 动作按绝对相位求值，跳帧时也从同一个脱钩位置交给弹道系统。
func release_point() -> Vector3:
	var angle := _elevation(RELEASE_PHASE)
	return to_global(_tip_at(angle) + _sling_offset(angle,RELEASE_PHASE))

func set_cycle(t: float) -> void:
	t = clampf(t,0.,1.)
	var angle := _elevation(t)
	var rotation_arm := Quaternion(AXLE,REST_ANGLE-angle)
	_rig.set_bone_pose_rotation(_arm,rotation_arm)
	_pose_weight(angle,t,PIVOT + rotation_arm*(PIN-PIVOT))
	_pose_sling(angle,t)

func _pose_weight(angle: float,t: float,pin: Vector3) -> void:
	# 配重箱绕短臂销轴自由悬垂。下落时向内摆开前横枕，越过最低点后衰减。
	var lean := -.34*smoothstep(-.35,.47,angle)*(1.-smoothstep(.73,1.52,angle))
	lean *= smoothstep(0.,.14,t)*(1.-smoothstep(.87,.94,t))
	var swing := maxf(0.,t-RELEASE_PHASE)
	lean += .14*sin(swing*34.)*exp(-swing*7.)*(1.-smoothstep(.85,1.,t))
	_rig.set_bone_pose(_box,Transform3D(Basis(AXLE,lean),pin))

func _pose_sling(angle: float,t: float) -> void:
	var tip := _tip_at(angle)
	var offset := _sling_offset(angle,t)
	var cup := tip + offset
	# 皮兜沿底座滑行，离架后随绳翻转，石弹在脱钩帧消失。
	var lift := smoothstep(.456,.48,t)*(1.-smoothstep(.75,.92,t))
	var pitch := atan2(offset.x,-offset.y)*lift
	_rig.set_bone_pose(_pouch,Transform3D(Basis(AXLE,pitch),cup))
	var loose := smoothstep(RELEASE_PHASE,.60,t)*(1.-smoothstep(.73,.90,t))
	for i in 2:
		var side := 2.*i-1.
		var rim := cup+AXLE*(.32*side)
		var tie := tip+AXLE*(.19*side)
		var rest := TIP-POUCH-AXLE*(.13*side)
		var line := tie-rim
		if i==0:
			# 一侧绳圈滑脱，另一侧保持定长悬挂。
			var drift := lerpf(-.84,.48,smoothstep(.69,.76,t))
			var sway := smoothstep(.56,.62,t)*(1.-smoothstep(.76,.82,t))
			line = line.rotated(AXLE,drift*loose)+AXLE*(1.6*sway)
		_rig.set_bone_pose(_ropes[i],Transform3D(Basis(Quaternion(rest.normalized(),line.normalized())),rim))
	_stone.visible = t>=.24 and t<RELEASE_PHASE
	_stone.position = cup + Vector3(-.85,.56,0.)*(1.-smoothstep(.24,.315,t))

# 仰角从指向后方的水平线量起。先绞臂提箱，再解锁加速，过顶后回摆。
func _elevation(t: float) -> float:
	var cocked := deg_to_rad(-27.)
	var peak := deg_to_rad(110.)
	if t<TRIGGER:
		return lerpf(REST_ANGLE,cocked,smoothstep(0.,.25,t))
	if t<.59:
		return lerpf(cocked,peak,smoothstep(TRIGGER,.59,t))
	var recovery := smoothstep(.59,.94,t)
	return lerpf(peak,REST_ANGLE,recovery) - .13*sin(recovery*TAU)

func _tip_at(angle: float) -> Vector3:
	return PIVOT + (TIP-PIVOT).rotated(AXLE,REST_ANGLE-angle)

# 地面阶段由绳长解出兜的位置，腾空后按长臂转角甩索。脱钩后空兜从侧面落下。
func _sling_offset(angle: float,t: float) -> Vector3:
	var length := TIP.distance_to(POUCH)
	if t<TRIGGER or (angle<LIFT_ANGLE and t<RELEASE_PHASE):
		var drop := _tip_at(angle).y-POUCH.y
		return Vector3(sqrt(maxf(0.,length*length-drop*drop)),-drop,0.)
	var lift := -asin((_tip_at(LIFT_ANGLE).y-POUCH.y)/length)
	var whip := lift - 1.9*(angle-LIFT_ANGLE)
	var out := smoothstep(RELEASE_PHASE,.62,t)*(1.-smoothstep(.75,.88,t))
	if t>RELEASE_PHASE:
		var rest := atan2(POUCH.y-TIP.y,POUCH.x-TIP.x)-TAU
		whip = lerpf(whip,-TAU-1.68,smoothstep(RELEASE_PHASE,.70,t))
		whip = lerpf(whip,rest,smoothstep(.70,.94,t))
	# 空索沿支架外侧回收，绕开主轴端头与三角支撑。
	var z := out*1.73
	var radius := sqrt(length*length+.13*.13-(.13+z)*(.13+z))
	return Vector3(cos(whip)*radius,sin(whip)*radius,z)

func _frame() -> void:
	# 两侧三角架跨在底梁上，横枕用铁箍锁在支腿的落点。
	for side: float in [-1, 1]:
		var foot := AXLE * (.95 * side)
		var bearing := PIVOT + AXLE * (.80 * side)
		_beam(foot + Vector3(-1.85,.17,0), foot + Vector3(1.85,.17,0), .34,.36, OAK)
		for end: float in [-1, 1]:
			var shoe := foot + Vector3(1.49 * end, .36, 0)
			_beam(shoe, bearing, .28,.29, ASH if end < 0 else OAK)
			var band := foot + Vector3(1.70 * end, .18, 0)
			_beam(band - Vector3.RIGHT*.075, band + Vector3.RIGHT*.075, .36,.40, IRON)
		_beam(foot + Vector3(PIVOT.x,.30,0), bearing, .24,.24, HEARTWOOD)
		_beam(bearing - Vector3.UP*.30, bearing + Vector3.UP*.27, .45,.53, OAK)
		_rod(PIVOT + AXLE*.99*side, PIVOT + AXLE*1.14*side, .25, IRON)
		_rod(PIVOT + AXLE*1.14*side, PIVOT + AXLE*1.21*side, .14, STEEL)
	for x: float in [-1.49, 1.49]:
		var tie := Vector3(x,.37,0)
		_beam(tie - AXLE*1.20, tie + AXLE*1.20, .26,.32, OAK)
	_rod(PIVOT - AXLE, PIVOT + AXLE, .16, IRON)

func _lever() -> void:
	# 长臂朝城内抬起，短臂的独立销轴垂吊配重箱。
	_arm = _bind_part("Arm",PIVOT)
	_beam(PIVOT - ARM*1.38, PIVOT, .40,.36, ASH)
	_beam(PIVOT, PIVOT + ARM*2.76, .40,.36, ASH, .62)
	_beam(PIVOT - ARM*.23, PIVOT + ARM*.23, .51,.48, HEARTWOOD)
	for t: float in [-.26, .26, 2.56]:
		var at := PIVOT + ARM*t
		var h := .30 if t > 2.0 else .55
		_beam(at - ARM*.065, at + ARM*.065, h,h-.02, IRON)
	var pin := PIN
	_rod(pin - AXLE*.54, pin + AXLE*.54, .12, IRON)
	_rod(TIP - AXLE*.24, TIP + AXLE*.24, .08, IRON)
	_box = _bind_part("Counterweight",pin)
	var weight := Vector3(pin.x, 1.25, 0)
	for row in 3:
		var board := weight + Vector3.UP * (.27 * (row - 1))
		_beam(board - AXLE*.54, board + AXLE*.54, .265,.90, OAK if row != 1 else HEARTWOOD)
	for side: float in [-1, 1]:
		var strap := AXLE * (side*.39)
		_beam(weight + strap, pin + strap, .15,.15, IRON)
		var center := weight + strap
		_beam(center - AXLE*.068, center + AXLE*.068, .85,.94, IRON)
		_rod(pin + AXLE*.54*side, pin + AXLE*.60*side, .085, STEEL)

func _sling() -> void:
	# 双绳在长臂尾端分开，空皮兜折落在后横枕上。
	_pouch = _bind_part("Pouch",POUCH)
	for side: float in [-1, 1]:
		_beam(POUCH-Vector3.UP*.33,POUCH+AXLE*.32*side,.48,.12,LEATHER)
	for side: float in [-1, 1]:
		var rim := POUCH+AXLE*.32*side
		_ropes.append(_bind_part("Loop" if side<0 else "Cord",rim))
		_rod(TIP+AXLE*.19*side,rim,.043,ROPE)

# 直杆沿两端连线挤出。方木用削角截面，圆销与绳索用八边形。
func _beam(a: Vector3, b: Vector3, height: float, width: float, tint: Color, taper := 1.0) -> void:
	_extrude(a, b, Vector2(height,width)*.5, tint, taper, CHAMFER)

func _rod(a: Vector3, b: Vector3, radius: float, tint: Color) -> void:
	var profile: Array[Vector2] = []
	for i in 8:
		profile.append(Vector2.from_angle(i * TAU / 8.0))
	_extrude(a, b, Vector2.ONE*radius, tint, 1.0, profile)

func _extrude(a: Vector3, b: Vector3, half: Vector2, tint: Color, taper: float, profile: Array[Vector2]) -> void:
	var axis := a.direction_to(b)
	var ref := Vector3.RIGHT if absf(axis.z) > .95 else AXLE
	var up := ref.cross(axis).normalized()
	var across := axis.cross(up)
	var start := PackedVector3Array()
	var end := PackedVector3Array()
	for point in profile:
		var offset := up * (point.x * half.x) + across * (point.y * half.y)
		start.append(a + offset)
		end.append(b + offset * taper)
	_surface.set_color(tint)
	for i in profile.size():
		var j := (i+1) % profile.size()
		_surface.set_normal((end[j]-start[i]).cross(end[i]-start[i]).normalized())
		for v: Vector3 in [start[i], end[i], end[j], start[i], end[j], start[j]]:
			_surface.add_vertex(v)
	_surface.set_color(tint.lightened(.075))
	for i in range(1, profile.size()-1):
		_surface.set_normal(-axis)
		for v: Vector3 in [start[0], start[i], start[i+1]]:
			_surface.add_vertex(v)
		_surface.set_normal(axis)
		for v: Vector3 in [end[0], end[i+1], end[i]]:
			_surface.add_vertex(v)

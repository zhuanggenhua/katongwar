extends MeshInstance3D
## 攻城梯。底盘中心为地面原点，前端朝 -X，背面斜梯沿 +X 落地。
const Wall := preload("res://scripts/march_masonry.gd")
const Wood := preload("res://scripts/march_trebuchet.gd")
const LEATHER := Color("b44232")
const HUB_HEIGHT := .80
const BEAM_Z := 1.73
const LANDING := Wall.WALK + .95 + .30
const HINGE := Vector3(-4.67, LANDING - .11, 0)
const TOE := Vector3(4.98, .19, 0)
const HEAD := Vector3(-2.85, LANDING - .19, 0)
const TREAD_COUNT := 20
const WHEEL_SIDES := 12
const AXLES := [-3.68, 3.53]

# 在直墙段停车。垛顶 x=1.88，主板下的承木搁在垛顶，折板向内搭到墙道。
const STOP_X := 7.65
const LEAF := Vector3(.17, 2.61, 0)
const REACH := sqrt(LEAF.x*LEAF.x + LEAF.y*LEAF.y)
const SWING := PI - atan2(LEAF.y, LEAF.x)
const REST := STOP_X + HINGE.x - 1.88
const LIP := .22
const KNUCKLE := LEAF + Vector3(LEAF.y, -LEAF.x, 0) * (LIP / REACH)
const SLOPE := deg_to_rad(52.)
const SOLE := .075
const DROP := HINGE.y + LIP - Wall.WALK - SOLE*cos(SLOPE)
const APRON := DROP/sin(SLOPE)

@export var toon: Shader
var _surface := SurfaceTool.new()
var _rig := Skeleton3D.new()
var _wheels: Array[int] = []
var _plank: int
var _apron: int

# 车体、两根车轴和两片桥板用同一个网格。每个顶点只跟一个关节，桥面不弯曲。
func _joint(label: String, center: Vector3, parent := -1) -> int:
	var joint := _rig.add_bone(label)
	var rest := Transform3D(Basis.IDENTITY, center)
	skin.add_bind(joint, rest.affine_inverse())
	if parent >= 0:
		_rig.set_bone_parent(joint, parent)
		rest = _rig.get_bone_global_rest(parent).affine_inverse() * rest
	_rig.set_bone_rest(joint, rest)
	_rig.set_bone_pose(joint, rest)
	_surface.set_bones(PackedInt32Array([joint, 0, 0, 0]))
	return joint

func _ready() -> void:
	_rig.name = "Rig"
	add_child(_rig)
	skeleton = get_path_to(_rig)
	skin = Skin.new()
	_surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	_surface.set_weights(PackedFloat32Array([1., 0., 0., 0.]))
	_joint("Frame", Vector3.ZERO)
	_chassis()
	_mantlet()
	_steps()
	for x: float in AXLES:
		var hub := Vector3(x, HUB_HEIGHT, 0)
		_wheels.append(_joint("FrontAxle" if x<0. else "RearAxle", hub))
		_axle(hub, .145, 4.92, Wood.IRON)
		for side: float in [-1, 1]:
			_wheel(hub+Vector3.BACK*2.19*side, side)
	_plank = _joint("Drawbridge", HINGE)
	_bridge(HINGE)
	_apron = _joint("Apron", HINGE + KNUCKLE, _plank)
	_flap(HINGE + KNUCKLE, -LEAF/REACH)
	var material := ShaderMaterial.new()
	material.shader = toon
	_surface.set_material(material)
	_surface.index()
	mesh = _surface.commit()
	_surface.clear()

## 绝对行程，向 -X 前进为正。主板先搭垛，末端折板从上侧翻过，落到内侧墙道。
func set_motion(travel_m: float, bridge: float) -> void:
	var roll := fposmod(travel_m/HUB_HEIGHT, TAU)
	# 十二边形轮箍随接地点微调轮轴高度，保持轮缘着地。
	var step := TAU/WHEEL_SIDES
	var height := HUB_HEIGHT*cos(wrapf(roll, -step*.5, step*.5))
	var spin := Quaternion(Vector3.BACK, roll)
	for axle in _wheels:
		var hub := _rig.get_bone_rest(axle).origin
		hub.y = height
		_rig.set_bone_pose_position(axle, hub)
		_rig.set_bone_pose_rotation(axle, spin)
	var turn := SWING*smoothstep(0., .65, bridge)
	var unfold := (PI+SLOPE)*smoothstep(.5, 1., bridge)
	_rig.set_bone_pose_rotation(_plank, Quaternion(Vector3.BACK, turn))
	_rig.set_bone_pose_rotation(_apron, Quaternion(Vector3.BACK, unfold))

## 当前车位完全展开后的世界路线。两列中心距中线各 .74 米，待折板落地再放行。
func route(lateral: float) -> PackedVector3Array:
	var hinge_top := HINGE + Vector3.UP*.18
	var bend := HINGE + Vector3(-REACH, LIP, 0)
	var foot := bend + Vector3(-APRON*cos(SLOPE), -DROP, 0)
	# 梯段沿首末踏面中心插值。末端贴折板上表面下行，再走到墙道。
	var points := PackedVector3Array([
		Vector3(5.45, 0, 0), _step_center(0) + Vector3.UP*.115,
		_step_center(TREAD_COUNT-1) + Vector3.UP*.115,
		HEAD + Vector3(-.10, .19, 0), hinge_top, HINGE + Vector3(-REST, .12, 0),
		HINGE + Vector3(-REACH+.23, .11, 0), bend + Vector3.UP*.11,
		foot + Vector3(-sin(SLOPE), cos(SLOPE), 0)*SOLE,
		Vector3(foot.x-.11, Wall.WALK, 0)
	])
	for i in points.size():
		points[i] = to_global(points[i] + Vector3.BACK*lateral)
	return points

func _chassis() -> void:
	for s: float in [-1, 1]:
		var z := BEAM_Z*s
		_block(Vector3(-.14, .93, z), Vector3(8.62, .43, .31), Wood.HEARTWOOD)
		_beam(Vector3(-4.14, .89, z), Vector3(-4.14, LANDING, z), .33, .34, Wood.OAK)
		_beam(Vector3(-2.89, .89, z), HEAD+Vector3.BACK*z, .33, .34, Wood.OAK)
		_beam(Vector3(-2.89, 1.13, z), Vector3(.20, 4.42, z), .27, .28, Wood.ASH)
		_beam(Vector3(.20, 1.06, z), Vector3(.20, 4.44, z), .30, .31, Wood.OAK)
		for x: float in [-3.68, .20, 3.53]:
			_block(Vector3(x, .92, z), Vector3(.42, .52, .39), Wood.IRON)

func _wheel(p: Vector3, side: float) -> void:
	for i in WHEEL_SIDES:
		var a := Vector2.from_angle(TAU*i/WHEEL_SIDES)
		var b := Vector2.from_angle(TAU*(i+1)/WHEEL_SIDES)
		var spoke := Vector3(a.x, a.y, 0)
		var rim := Vector3(b.x, b.y, 0)
		var outward := (rim+spoke).normalized()
		# 铁箍外缘为十二边形，最低点恰好落在 y=0。
		var tire := p-outward*.085
		var band := p-outward*.05
		_beam(tire+spoke*HUB_HEIGHT, tire+rim*HUB_HEIGHT, .17, .43, Wood.IRON)
		_beam(band+spoke*.64, band+rim*.64, .11, .36, Wood.OAK)
		if i%2==0:
			_beam(p, p+spoke*.57, .13, .22, Wood.ASH)
	_axle(p, .26, .51, Wood.HEARTWOOD)
	_axle(p+Vector3.BACK*.29*side, .16, .13, Wood.STEEL)

func _mantlet() -> void:
	# 正面护板和两侧短翼遮住上段。下段留空，保留三角支架的轮廓。
	var h := (LANDING-1.1)/11.
	for i in 11:
		var y := 1.1+h*(i+.5)
		var tint := Wood.OAK if i%3 else Wood.OAK.darkened(.09)
		_block(Vector3(-4.39, y, 0), Vector3(.21, h-.023, 3.80), tint)
		if i>=5:
			for s: float in [-1, 1]:
				_block(Vector3(-3.50, y, 1.72*s), Vector3(1.20, h-.023, .14), tint)
	for s: float in [-1, 1]:
		_block(Vector3(-4.52, 4.33, 1.43*s), Vector3(.16, 6.5, .24), Wood.HEARTWOOD)
		_block(Vector3(-3.57, 6.38, 1.91*s), Vector3(1.70, .94, .08), LEATHER)
		for x: float in [-4.14, -2.92]:
			_axle(Vector3(x, 6.38, 1.96*s), .105, .065, Wood.IRON)
		_block(Vector3(-3.57, LANDING-.24, 1.73*s), Vector3(2.13, .38, .38), Wood.IRON)
		_block(Vector3(-3.56, LANDING+.32, 1.73*s), Vector3(1.78, .78, .24), Wood.OAK)
		_block(Vector3(-3.56, LANDING+.75, 1.73*s), Vector3(1.83, .13, .29), Wood.ASH)
	for y: float in [1.31, 4.15, LANDING-.45]:
		_block(Vector3(-4.59, y, 0), Vector3(.15, .21, 3.80), Wood.IRON)

func _step_center(i: int) -> Vector3:
	return TOE.lerp(HEAD, (i+.5)/TREAD_COUNT)

func _steps() -> void:
	for s: float in [-1, 1]:
		var lateral := Vector3.BACK*BEAM_Z*s
		_beam(TOE+lateral, HEAD+lateral, .39, .33, Wood.ASH)
		# 梯边的小挡板沿斜梁连续收口，两侧铁箍压住接缝。
		var edge := lateral+Vector3.UP*.27
		_beam(TOE+edge, HEAD+edge, .12, .34, Wood.HEARTWOOD)
		for t: float in [.045, .40, .80, .961]:
			var p := TOE.lerp(HEAD, t)+lateral+Vector3.UP*.10
			var span := TOE.direction_to(HEAD)*.108
			_beam(p-span, p+span, .66, .39, Wood.IRON)
	for i in TREAD_COUNT:
		var p := _step_center(i)
		_block(p, Vector3(.436, .19, 3.38), Wood.OAK if i%3 else Wood.ASH)
	# 平台各板之间留出暗缝，底衬连续覆盖轮轴上方。
	_block(Vector3(-3.725, LANDING-.14, 0), Vector3(1.77, .12, 3.32), Wood.HEARTWOOD)
	for i in 4:
		_block(Vector3(-3.05-.45*i, LANDING-.11, 0), Vector3(.436, .22, 3.42), Wood.ASH)

func _bridge(hinge: Vector3) -> void:
	var tip := hinge+LEAF
	_axle(hinge, .18, 3.77, Wood.IRON)
	for i in 7:
		var offset := Vector3.BACK*(i-3)*.446
		_beam(hinge+offset, tip+offset, .19, .427, Wood.ASH if i%2 else Wood.OAK)
	for t: float in [.16, .85]:
		var center := hinge.lerp(tip, t)
		_block(center, Vector3(.30, .17, 3.21), Wood.IRON)
	for s: float in [-1, 1]:
		var side := Vector3.BACK*1.65*s
		_beam(hinge+side, tip+side, .26, .18, Wood.HEARTWOOD)
		_axle(hinge+Vector3.BACK*1.94*s, .12, .13, Wood.STEEL)
	var along := LEAF/REACH
	var bearing := hinge + along*REST + Vector3.BACK.cross(along)*.13
	_beam(bearing-along*.19, bearing+along*.19, .12, 3.16, Wood.HEARTWOOD)
	_axle(hinge+KNUCKLE, .11, 3.26, Wood.IRON)

func _flap(pivot: Vector3, axis: Vector3) -> void:
	for i in 5:
		var start := pivot+axis*(APRON*i/5.)
		_beam(start, start+axis*(APRON/5.-.012), .135, 2.86, Wood.ASH if i%2 else Wood.OAK)
	for side: float in [-1, 1]:
		var edge := pivot+Vector3.BACK*1.49*side
		_beam(edge, edge+axis*APRON, SOLE*2., .13, Wood.IRON)

func _block(center: Vector3, size: Vector3, tint: Color) -> void:
	var dx := Vector3.RIGHT*size.x*.5
	_beam(center-dx, center+dx, size.y, size.z, tint)

# 杆件均落在侧立面，局部截面的两个方向分别垂直杆身和沿轮轴。
func _beam(a: Vector3, b: Vector3, height: float, width: float, tint: Color) -> void:
	var dy := Vector3.BACK.cross(a.direction_to(b))*height*.5
	var dz := Vector3.BACK*width*.5
	var run := b-a
	var p := a-dy-dz
	var q := b+dy+dz
	_face(p, dy*2., run, tint)
	_face(q, -run, -dy*2., tint)
	_face(p, run, dz*2., tint.darkened(.11))
	_face(q, -dz*2., -run, tint.lightened(.045))
	_face(p, dz*2., dy*2., tint)
	_face(q, -dy*2., -dz*2., tint)

func _axle(center: Vector3, radius: float, length: float, tint: Color) -> void:
	var depth := Vector3.BACK*length
	var a := center-depth*.5
	var b := center+depth*.5
	for i in WHEEL_SIDES:
		var u := Vector3.RIGHT.rotated(Vector3.BACK, i*TAU/WHEEL_SIDES)*radius
		var v := Vector3.RIGHT.rotated(Vector3.BACK, (i+1)*TAU/WHEEL_SIDES)*radius
		_face(a+u, v-u, depth, tint)
		_triangle(a, a+v, a+u, tint)
		_triangle(b, b+u, b+v, tint)

func _face(p: Vector3, u: Vector3, v: Vector3, tint: Color) -> void:
	_triangle(p, p+u, p+u+v, tint)
	_triangle(p, p+u+v, p+v, tint)

func _triangle(a: Vector3, b: Vector3, c: Vector3, tint: Color) -> void:
	_surface.set_color(tint)
	_surface.set_normal((b-a).cross(c-a).normalized())
	_surface.add_vertex(a)
	_surface.add_vertex(c)
	_surface.add_vertex(b)

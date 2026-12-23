extends RefCounted
## One unit-high mesh per source variant. The caller places and rotates instances.
const BARK := Color("9e603d")
const LEAF := Color("52be70")
const LIME := Color("97ca38")
var _surface := SurfaceTool.new()
var _mat := ShaderMaterial.new()

func _init() -> void:
	_mat.shader = preload("res://scripts/march_toon.gdshader")

func make(tex: Texture2D) -> ArrayMesh:
	_surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	_surface.set_material(_mat)
	match tex.resource_path.get_file().get_basename():
		"Tree_17_Green": _fir(false)
		"Tree_18_Green": _fir(true)
		"Tree_07_YellowGreen": _oak()
		"Tree_10_Green": _elm()
		"Tree_04_Green": _fork(false)
		"Tree_02_Green": _fork(true)
		"Bush_01_Green": _bush(Color("70b854"))
		"Bush_03_YellowGreen": _bush(LIME)
		"Stone_02_Gray": _rock(false)
		"Stone_05_Gray": _rock(true)
		_:
			push_error("No East March grove shape for " + tex.resource_path)
			return null
	_surface.index()
	return _surface.commit()

func _tri(a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
	_surface.set_normal((c-a).cross(b-a).normalized())
	_surface.set_color(color)
	_surface.add_vertex(a)
	_surface.add_vertex(b)
	_surface.add_vertex(c)

# Horizontal slices run clockwise from above. Join each pair once, or cap a pole.
func _band(low: PackedVector3Array, high: PackedVector3Array, color: Color) -> void:
	for i in maxi(low.size(),high.size()):
		var a := low[i % low.size()]
		var b := low[(i+1) % low.size()]
		var c := high[(i+1) % high.size()]
		var d := high[i % high.size()]
		if low.size() > 1:
			_tri(a,b,c,color)
		if high.size() > 1:
			_tri(a,c,d,color)

func _ring(center: Vector3, radius: Vector2, count: int, phase := 0.0) -> PackedVector3Array:
	var rim := PackedVector3Array()
	for i in count:
		var a := TAU*i/count+phase
		rim.append(center+Vector3(cos(a)*radius.x,0,sin(a)*radius.y))
	return rim

func _branch(start: Vector3, joint: Vector3, end: Vector3, radius: float) -> void:
	var mid := _ring(joint,Vector2.ONE*radius*.83,6)
	_band(_ring(start,Vector2.ONE*radius,6),mid,BARK.darkened(.06))
	_band(mid,_ring(end,Vector2.ONE*radius*.52,6),BARK)

func _trunk(fork: Vector3, radius: float) -> void:
	var foot := _ring(Vector3.ZERO,Vector2.ONE*radius*1.58,7)
	for i in foot.size():
		if i%2 == 0:
			foot[i] *= .73
	var root := _ring(Vector3.UP*.085,Vector2.ONE*radius,7)
	_band(foot,root,BARK.darkened(.08))
	var collar := _ring(fork,Vector2.ONE*radius*.92,7)
	_band(root,collar,BARK)
	_band(collar,[fork+Vector3.UP*radius*.37],BARK)

# Overlapping leaf clusters. Dark skirts and light caps keep tiers distinct in shadow.
func _crown(p: Vector3, r: float, color: Color, stretch := 1.0) -> void:
	var phase := p.x*6+p.z*4
	var h := Vector3.UP*r*stretch
	var bottom := _ring(p-h*.54,Vector2.ONE*r*.79,6,phase)
	var middle := _ring(p+h*.05,Vector2.ONE*r,6,phase+.33)
	var cap := _ring(p+h*.64,Vector2.ONE*r*.72,6,phase+.67)
	_band([p-h],bottom,color.darkened(.32))
	_band(bottom,middle,color.darkened(.16))
	_band(middle,cap,color)
	_band(cap,[p+h],color.lightened(.064))

func _oak() -> void:
	var fork := Vector3(.022,.24,0)
	_trunk(fork,.076)
	_branch(fork,Vector3(-.18,.36,.02),Vector3(-.24,.58,.03),.069)
	_branch(fork,Vector3(.16,.4,-.07),Vector3(.18,.67,-.1),.074)
	_branch(fork,Vector3(.03,.5,.16),Vector3(.05,.69,.19),.054)
	_crown(Vector3(-.18,.54,.01),.27,LIME.darkened(.10))
	_crown(Vector3(.19,.56,-.035),.27,LIME.darkened(.13))
	_crown(Vector3(-.05,.58,-.225),.226,LIME.darkened(.08))
	_crown(Vector3(.08,.61,.225),.23,LIME.darkened(.05))
	_crown(Vector3(-.16,.735,.11),.201,LIME)
	_crown(Vector3(.212,.765,-.066),.20,LIME)
	_crown(Vector3(-.04,.773,-.072),.227,LIME.lightened(.05))

func _elm() -> void:
	var fork := Vector3(.025,.255,0)
	_trunk(fork,.066)
	_branch(fork,Vector3(-.12,.32,.05),Vector3(-.18,.48,.075),.057)
	_branch(fork,Vector3(.16,.39,-.07),Vector3(.18,.48,-.07),.058)
	_branch(fork,Vector3(-.01,.58,0),Vector3(.091,.81,.01),.064)
	_crown(Vector3(-.15,.44,.066),.185,LEAF)
	_crown(Vector3(.138,.425,-.078),.176,LEAF.darkened(.09))
	_crown(Vector3(-.058,.505,-.14),.159,LEAF)
	_crown(Vector3(.068,.512,.122),.158,LEAF.darkened(.05))
	_crown(Vector3(.096,.80,.015),.20,LEAF)
	_crown(Vector3(.017,.771,.13),.118,LEAF.lightened(.09))
	_crown(Vector3(.037,.825,-.093),.125,LEAF.lightened(.04))

func _fork(tall: bool) -> void:
	var fork := Vector3(.02,.37,0)
	var a := Vector3(-.155,.798,.038) if tall else Vector3(.212,.752,-.028)
	var b := Vector3(.213,.578,-.039) if tall else Vector3(-.215,.595,.04)
	var r := 1.0-a.y
	var s := .165 if tall else .18
	_trunk(fork,.061)
	_branch(fork,Vector3(a.x*.86,.558,a.z),a,.061)
	_branch(fork,Vector3(b.x*.85,.46,b.z),b,.05)
	_crown(a,r,LEAF)
	_crown(a+Vector3(-.093,-.034,.083),r*.635,LEAF.darkened(.08))
	_crown(a+Vector3(.025,.047,-.107),r*.612,LEAF.lightened(.03))
	_crown(b,s,LEAF.darkened(.07))
	_crown(b+Vector3(-.02,.045,.073),s*.79,LEAF)

func _fir(narrow: bool) -> void:
	_trunk(Vector3.UP*.30,.054 if narrow else .073)
	var tiers := 5 if narrow else 4
	var width := .197 if narrow else .282
	for i in tiers:
		var t := float(i)/tiers
		var y := .19+.77*t
		var r := width*(1.0-.79*t)
		var rim := _ring(Vector3.UP*y,Vector2.ONE*r,14,.41*i)
		var neck := _ring(Vector3.UP*(y+.075),Vector2.ONE*(r*.86),14,.41*i)
		# Stagger hanging tips. Every skirt overlaps the cone immediately below.
		for j in rim.size():
			if j%2 == 1:
				rim[j] = Vector3(rim[j].x*.84,y+.043,rim[j].z*.84)
		var color := Color("139560").lerp(Color("54dfae"),t)
		_band([Vector3.UP*(y-.014)],rim,color.darkened(.38))
		_band(rim,neck,color.darkened(.105))
		_band(neck,[Vector3.UP*(1.0 if i==tiers-1 else minf(.95,y+.41))],color)

func _bush(color: Color) -> void:
	for p: Vector4 in [Vector4(-.205,.421,-.054,.306),Vector4(.212,.396,.035,.29),
			Vector4(-.03,.338,.197,.242),Vector4(.032,.644,-.099,.279)]:
		var center := Vector3(p.x,p.y,p.z)
		var base := _ring(Vector3(p.x,0,p.z),Vector2.ONE*p.w*.68,6)
		var rim := _ring(center,Vector2.ONE*p.w,6,.21)
		var cap := _ring(center+Vector3.UP*(p.w*.76),Vector2.ONE*p.w*.73,6,.48)
		_band(base,rim,color.darkened(.16))
		_band(rim,cap,color)
		_band(cap,[center+Vector3.UP*minf(1.0-p.y,p.w*1.28)],color.lightened(.09))

func _rock(flat: bool) -> void:
	var offset := -.115 if flat else .108
	var foot := _ring(Vector3.ZERO,Vector2(.505,.42),6)
	var shoulder := _ring(Vector3(offset*.4,.61,0),Vector2(.427,.40),6,.12)
	var cap := _ring(Vector3(offset,.961,-.033),Vector2(.243,.221),6,.29)
	for i in 6:
		shoulder[i].y += .18*sin(2.31*i)
		cap[i].y += .166*(cap[i].x-offset)
	var shade := Color("8496b2") if flat else Color("8396a2")
	_band(foot,shoulder,shade)
	_band(shoulder,cap,shade.lightened(.24))
	_band(cap,[Vector3(offset,1,-.033)],shade.lightened(.45))

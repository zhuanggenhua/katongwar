extends "res://scripts/atlas/homes.gd"
## 沿街住宅直接调用晴钟城住宅的屋顶、开间和门窗，院落一侧朝小巷。
const Streets := preload("res://scripts/march_streets.gd")
var _serial := 0

func _ready() -> void:
	# 门内街坊。门楼正面让给集结，两侧门面朝向巡防横街。
	_row(-29.6,27.9,0,[Form.MILLER,Form.LOFT,Form.MERCHANT])
	_row(15.95,28.7,0,[Form.LOFT,Form.HALL,Form.COTTAGE])
	_home(-10.,17.5,1,Form.LOFT)
	_home(10.1,17.5,-1,Form.MERCHANT)
	_home(-29.6,11.8,2,Form.COTTAGE)
	_home(-29.6,18.8,-1,Form.HALL)
	_home(-21.8,19.4,0,Form.MILLER)
	_home(29.6,11.3,2,Form.LOFT)
	_home(29.8,18.7,1,Form.COTTAGE)
	_row(16.2,17.7,2,[Form.HALL,Form.MILLER])
	# 锻坊以北的短街与商会后院。西侧整块留给公会。
	_home(30.,-11.8,2,Form.HALL)
	_home(15.7,-21.5,-1,Form.LOFT)
	_row(9.2,-28.5,2,[Form.COTTAGE,Form.HALL,Form.LOFT,Form.MERCHANT])
	# 两条侧街外的住宅围出短巷，交叉口四角退让。
	for side: int in [-1,1]:
		for block: int in [0,1]:
			var v := -29.5+block*40.
			var first := 51.4 if side>0 else -65.1
			_row(first,v,2,[Form.HALL,Form.COTTAGE,Form.MERCHANT] if side>0 else [Form.LOFT,Form.HALL,Form.MILLER])
			_home(50.7*side,v+8.8,-side,Form.MILLER if block==0 else Form.MERCHANT)
			_home(65.2*side,v+10.4,-side,Form.COTTAGE)
			_row(first+.6,v+18.2,0,[Form.COTTAGE,Form.LOFT,Form.HALL] if block==0 else [Form.MILLER,Form.MERCHANT,Form.LOFT])
	# 北横街后仍可看见城市延续，不从街尾直接接入林地。
	for u: float in [-64.,-29.,9.,50.]:
		_row(u,-52.,0,[Form.COTTAGE,Form.MERCHANT,Form.LOFT,Form.HALL])
		_row(u+2.2,-59.2,0,[Form.MILLER,Form.LOFT,Form.COTTAGE])
	_home(-.2,-52.5,0,Form.HALL)
	finish().name = "Terraces"

func _row(start: float,v: float,turns: int,forms: Array) -> void:
	for i in forms.size():
		_home(start+6.7*i,v+.52*sin(_serial*2.4),turns,forms[i])

func _home(u: float,v: float,turns: int,form: int) -> void:
	var first := verts.size()
	var tile: Color = TILES[(_serial*5+form*2)%TILES.size()]
	_residence(Vector3.ZERO,form,tile,_serial)
	var basis := Basis(Vector3.UP,turns*PI*.5)
	_entry_path(_threshold(form),Vector3(u,0,v),basis,turns%2==0)
	for i in range(first,verts.size()):
		verts[i] = Vector3(u,0,v)+basis*verts[i]
		norms[i] = basis*norms[i]
	_serial += 1

func _entry_path(threshold: Vector3, center: Vector3, basis: Basis, crosswise: bool) -> void:
	var outward := basis*Vector3.BACK
	var door := center+basis*threshold
	var distance := INF
	var axes := [Streets.NORTH,0.,Streets.FRONT] if crosswise else [-Streets.BYPASS,0.,Streets.BYPASS]
	for axis: float in axes:
		var ahead := (axis-door.z)*outward.z if crosswise else (axis-door.x)*outward.x
		if ahead>0.:
			distance = minf(distance,ahead-Streets.HALF_STREET-.45)
	# 只给临街住宅铺到路缘。后排住宅面向内院，不穿过前排房屋。
	if distance>.08 and distance<4.65:
		var count := ceili(distance/.83)
		var stride := distance/count
		for i in count:
			_box(threshold+Vector3(0,.013,(i+.5)*stride),Vector3(1.52,.044,stride-.028),Color("ddc5ac"))

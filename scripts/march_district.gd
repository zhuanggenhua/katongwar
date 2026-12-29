extends "res://scripts/atlas/square.gd"
## 只装配城防地块和静态外观。室内、任务和城镇交互仍由 Atlas 管理。
const Streets := preload("res://scripts/march_streets.gd")
const Guild := preload("res://scripts/atlas/guild.gd")
const Shop := preload("res://scripts/atlas/shopfronts.gd")
const Terraces := preload("res://scripts/march_terraces.gd")

func _ready() -> void:
	position.x = Streets.CENTER_X
	rotation.y = PI*.5
	rng.seed = 753
	_belfry(_ground(Streets.CLOCK))
	_fountain(_ground(Streets.FOUNTAIN))
	_market_edge()
	_street_trees()
	finish().name = "BoroughMesh"
	var hall := Guild.new()
	hall.name = "Guild"
	hall.position = _ground(Streets.GUILD_DOOR-Vector2(Places.Guild.AXIS,Places.Guild.FRONT))
	add_child(hall)
	_shop("market",Vector2(20.,-8.),0.)
	_shop("herbs",Vector2(-20.,7.8),PI)
	_shop("forge",Vector2(32.,-21.),PI*.5)
	var homes := Terraces.new()
	homes.name = "Houses"
	add_child(homes)

func _ground(p: Vector2) -> Vector3:
	return Vector3(p.x,0,p.y)

func _shop(id: String,door: Vector2,yaw: float) -> void:
	var shop := Shop.new()
	shop.kind = id
	shop.name = id
	shop.position = _ground(door)
	shop.rotation.y = yaw
	add_child(shop)

func _market_edge() -> void:
	# 摊位集中到东市街边，篷檐和摊面不越过行军道一侧的路缘。
	for i in 3:
		var p := Vector3(15.7+3.64*i,0,9.75)
		_stall(p,-1,i)
		for dx: float in [-1.32,1.32]:
			drum(p+Vector3(dx,0,0),.065,.065,2.43,TIMBER,6)
		_box(p+Vector3.UP*2.37,Vector3(3.15,.13,.2),TIMBER)
	var a := Vector3(14.1,0,9.91)
	var b := a+Vector3.RIGHT*10.48
	for post: Vector3 in [a,b]:
		drum(post,.084,.084,3.98,TIMBER)
	_garland(a+Vector3.UP*3.92,b+Vector3.UP*3.92)
	for p: Vector2 in [Vector2(-14.45,22.2),Vector2(14.45,22.2),Vector2(-7.8,13.65),
			Vector2(7.8,13.65),Vector2(27.,-7.45),Vector2(-26.15,7.7)]:
		_lantern(_ground(p))

func _street_trees() -> void:
	for p: Vector2 in [Vector2(-15.6,18.5),Vector2(12.2,-16.25),Vector2(23.5,-17.5),
			Vector2(21.6,-21.3),Vector2(-26.4,-8.9),Vector2(-21.,15.4)]:
		_linden(_ground(p),.85+.12*sin(p.x))
	for side: float in [-1.,1.]:
		# 贴墙横街两侧的植栽留在路缘后，避开梯脚。
		_linden(Vector3(16.7*side,0,47.05),.86)
		_linden(Vector3(24.7*side,0,47.15),.79)
		_planter(Vector3(19.5*side,0,46.4))
		_planter(Vector3(22.1*side,0,46.4))
		for p: Vector2 in [Vector2(56.8,15.7),Vector2(59.3,23.9),Vector2(56.8,-16.3),
				Vector2(59.9,-24.2),Vector2(39.,-53.4),Vector2(4.5,-58.1),Vector2(71.,-21.)]:
			_linden(_ground(Vector2(p.x*side,p.y)),1.06)

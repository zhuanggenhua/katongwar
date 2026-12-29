extends Node3D
## 攻方器械布置。游览和 F4 共用机位与操作手站位。共用城上配重机的网格和着色器，射向城墙。
const Plan := preload("res://scripts/march_approach.gd")
const Ram := preload("res://scripts/march_ram.gd")
const Ladder := preload("res://scripts/march_ladder.gd")
const Thrower := preload("res://scripts/march_trebuchet.gd")
const Garrison := preload("res://scripts/march_garrison.gd")
@export var toon: Shader

func _ready() -> void:
	var ram := Ram.new()
	ram.toon = toon
	_place(ram,"Ram",Plan.RAM)
	for side: int in [-1,1]:
		var ladder := Ladder.new()
		ladder.toon = toon
		_place(ladder,"Ladder%d" % (0 if side<0 else 1),Vector2(Plan.LADDER_X,side*Plan.WALL_GAP))
	for i in Plan.BATTERIES.size():
		var engine := Thrower.new()
		engine.toon = toon
		engine.rotation.y = PI
		engine.scale = Vector3.ONE*1.46
		_place(engine,"Trebuchet%d" % i,Plan.BATTERIES[i])

func _place(model: MeshInstance3D,label: String,at: Vector2) -> void:
	model.name = label
	model.position = Vector3(at.x,0.,at.y)
	add_child(model)

func crew_posts() -> Array[Vector2]:
	var posts: Array[Vector2] = []
	for side: float in [-1.,1.]:
		for axle: float in [-1.9,1.9]:
			posts.append(Plan.RAM+Vector2(axle,3.17*side))
		for dz: float in [-1.52,1.52]:
			posts.append(Vector2(Plan.LADDER_X+6.32,side*Plan.WALL_GAP+dz))
	for center: Vector2 in Plan.BATTERIES:
		posts.append(center+Vector2(-.3,-2.78))
		posts.append(center+Vector2(1.66,2.87))
	return posts

func deploy_crew(units: Garrison) -> void:
	for at in crew_posts():
		var soldier := units.spawn("raider",Vector3(at.x,0.,at.y),-1.)
		soldier.add_to_group("march_attack_crew")

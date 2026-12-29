extends SceneTree
## Godot --headless --script res://tests/march_streets_tests.gd -- --no-mcp
## 独立通行合同。用图纸范围检查最终渲染网格，避免与生成器一起把整条街缩窄。
const Scene := preload("res://scenes/east_march.tscn")
const March := preload("res://scripts/east_march.gd")
const Battle := preload("res://scripts/march_battle.gd")
const Guard := preload("res://scripts/march_garrison.gd")
const Wall := preload("res://scripts/march_masonry.gd")
const ROAD := 12.
const TURN := 16.
const PLAZA := 26.
const CENTER_X := -54.
const STOP_X := -59.15
const EPS := .001

var errors: Array[String] = []
var spaces: Dictionary[String, AABB] = {}
var blocked: Dictionary[String, bool] = {}

func _initialize() -> void:
	call_deferred("_run")

# 图纸 (u,v) = (-z, x+54)，铺地和不高于 0.1 的踏石不计为障碍。
func _reserve(label: String, u: float, v: float, width: float, depth: float) -> void:
	var size := Vector3(depth,2.,width)
	var center := Vector3(CENTER_X+v,1.1,-u)
	spaces[label] = AABB(center-size*.5,size).grow(-EPS)

func _plan() -> void:
	_reserve("进城主轴",0.,24.,ROAD,48.)
	_reserve("门内广场",0.,35.,PLAZA,PLAZA)
	_reserve("中央广场",0.,0.,PLAZA,PLAZA)
	for v: int in [39,0,-40]:
		_reserve("横街 v=%d" % v,0.,v,160. if v==39 else 136.,ROAD)
		for u: int in [-40,40]:
			_reserve("转角 (%d,%d)" % [u,v],u,v,TURN,TURN)
	for u: int in [-40,40]:
		_reserve("绕行街 u=%d" % u,u,-.5,ROAD,79.)

# 斜檐、楼梯、圆池的包围盒会跨入相邻街道。只取三角形落在净空内的部分。
func _clip(a: Vector3, b: Vector3, c: Vector3, box: AABB) -> PackedVector3Array:
	var poly := PackedVector3Array([a,b,c])
	for axis: Vector3 in [Vector3.UP,Vector3.RIGHT,Vector3.BACK]:
		poly = Geometry3D.clip_polygon(poly,Plane(axis,axis.dot(box.end)))
		if poly.is_empty():
			break
		poly = Geometry3D.clip_polygon(poly,Plane(-axis,-axis.dot(box.position)))
		if poly.is_empty():
			break
	return poly

func _check_mesh(body: MeshInstance3D) -> int:
	var points: PackedVector3Array = body.global_transform*body.mesh.get_faces()
	var incursions: Dictionary[String, Rect2] = {}
	var count := 0
	for i in range(0,points.size(),3):
		var a := points[i]
		var b := points[i+1]
		var c := points[i+2]
		var bounds := AABB(a,Vector3.ZERO).expand(b).expand(c)
		if bounds.end.y<=.1 or bounds.position.y>=2.1:
			continue
		count += 1
		for label: String in spaces:
			var box: AABB = spaces[label]
			if not box.intersects(bounds):
				continue
			for point: Vector3 in _clip(a,b,c,box):
				var uv := Vector2(-point.z,point.x-CENTER_X)
				if not incursions.has(label):
					incursions[label] = Rect2(uv,Vector2.ZERO)
				incursions[label] = incursions[label].expand(uv)
	for label: String in incursions:
		blocked[label] = true
		var area: Rect2 = incursions[label]
		errors.append("%s 侵入%s，图纸范围 %s 至 %s" % [body.get_path(),label,area.position,area.end])
	return count

func _check_streets(level: March) -> void:
	_plan()
	var meshes := 0
	var triangles := 0
	for child: Node in level.get_node("Borough").find_children("*","MeshInstance3D",true,false):
		var part := child as MeshInstance3D
		if part.is_visible_in_tree() and part.mesh!=null:
			meshes += 1
			triangles += _check_mesh(part)
	if triangles==0:
		errors.append("缺少可检查的街区网格")
	var wall := level.get_node("EastWall/Ramparts") as MeshInstance3D
	if not wall.is_visible_in_tree() or wall.mesh==null or _check_mesh(wall)==0:
		errors.append("缺少可检查的城墙网格")
	print("街区网格=",meshes," 低位三角形=",triangles," 净空=",spaces.size()-blocked.size(),"/",spaces.size())

# 除过闸队伍外，内侧岗哨的整段巡逻也不能占用广场或横街。
func _check_sentries(level: March, stats: TroopStats) -> void:
	var radius := stats.march_radius/Battle.PX
	var guards := 0
	for unit: Guard.Soldier in level.units.get_children():
		if unit.start.x>=0. or unit.start.y>2.1 or level.column.has(unit):
			continue
		guards += 1
		var start := unit.start+Vector3.UP*radius
		for label: String in spaces:
			var box := spaces[label].grow(radius)
			if box.intersects_segment(start,start+unit.patrol)!=null:
				errors.append("岗哨 %s 的巡逻占用%s" % [unit.name,label])
	if guards!=2:
		errors.append("内侧岗哨数量异常 %d" % guards)

# 各脚点绕队形中心转动。最远脚点的半径加身体半径就是任意角度的包络。
func _check_turn(stats: TroopStats, files: int) -> void:
	var troop := LegionRegiment.new()
	troop.stats = stats
	troop.initial_count = 48
	troop.columns = files
	troop.facing = Vector2.LEFT
	var span := 0.
	var reach := 0.
	for i in troop.initial_count:
		var pos := Battle.Wing.offset(troop,i)
		span = maxf(span,absf(pos.y))
		reach = maxf(reach,pos.length())
	var width := 2.*(span+stats.march_radius)/Battle.PX
	var diameter := 2.*(reach+stats.march_radius)/Battle.PX
	if width>ROAD or diameter>TURN:
		errors.append("%d 列盾卫的行军或转向空间不足" % files)
	print(files," 列盾卫占宽=",width," 转向直径=",diameter)

func _check_patrol(level: March, stats: TroopStats) -> void:
	if level.column.size()!=48 or level.FILES!=6 or level.RANKS!=8:
		errors.append("巡逻队不是六列八排")
		return
	var wall := level.wall as Wall
	wall.open = true
	var radius := stats.march_radius/Battle.PX
	var first: Guard.Soldier = level.column.front()
	var start := first.global_position.x
	var previous := start
	var arrived := false
	var nearest := start
	var returned := false
	for tick in 1600:
		wall._process(.05)
		level._patrol(.05)
		var x := first.global_position.x
		if absf(x-previous)>.2 or (x<previous-EPS if arrived else x>previous+EPS):
			errors.append("巡逻队提前折返或跳过路段，x=%s" % x)
			break
		previous = x
		nearest = minf(x,nearest)
		var at_center := absf(x-STOP_X)<EPS
		for soldier: Guard.Soldier in level.column:
			var p := soldier.global_position
			if not soldier.is_visible_in_tree() or absf(p.z)+radius>ROAD*.5 \
					or absf(p.z-soldier.start.z)>EPS or absf(p.x-x-(soldier.start.x-first.start.x))>EPS:
				errors.append("盾卫离队或越界 %s" % p)
				return
			if at_center and absf(p.x-CENTER_X)+radius>PLAZA*.5:
				errors.append("折返时尾排未进中央广场 %s" % p)
				return
		if at_center:
			arrived = true
		if arrived and absf(x-start)<EPS:
			returned = true
			break
	if not returned or absf(nearest-STOP_X)>EPS:
		errors.append("48 名盾卫未按主轴到中央广场并折返")
	print("巡逻人数=",level.column.size()," 最远 x=",nearest," 折返=",returned)

func _run() -> void:
	var level := Scene.instantiate() as March
	root.add_child(level)
	current_scene = level
	level.process_mode = Node.PROCESS_MODE_DISABLED
	await process_frame
	var stats: TroopStats = (level.units as Guard).guard.stats
	_check_streets(level)
	_check_sentries(level,stats)
	_check_turn(stats,6)
	_check_turn(stats,8)
	_check_patrol(level,stats)
	for message: String in errors:
		printerr(message)
	print("March streets failures=",errors.size())
	quit(0 if errors.is_empty() else 1)

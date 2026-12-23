extends Node3D
## A continuous frontier. The camera follows a ground anchor across the gate.
@export var trees: Array[Texture2D]
@export var bushes: Array[Texture2D]
@export var stones: Array[Texture2D]
@export var grasses: Array[Texture2D]
@onready var lens: Camera3D = $Camera3D
@onready var units: Node3D = $Garrison
@onready var wall: Node3D = $EastWall
const River := preload("res://scripts/march_river.gd")
const Woodland := preload("res://scripts/march_woodland.gd")
var target := Vector3(4.0,0,0)
var zoom := .43
var goal := .43
var yaw := 60.0
const Session := preload("res://scripts/march_session.gd")
var session: Session
var _saved_view: Array = []
var grab := Vector3.ZERO
var dragging := false
const Garrison := preload("res://scripts/march_garrison.gd")
const FILES := 8
const RANKS := 6
const WAIT_AT := 5.00
const INNER_LIMIT := -13.25
const OUTER_LIMIT := 13.25
var column: Array[Garrison.Soldier] = []
var _field_bounds: Array[Rect2] = []
var lead := OUTER_LIMIT
var direction := -1.0
var _depth := 0.0
var _idle: Garrison.Poses
var _walk: Garrison.Poses

func _ready() -> void:
	get_viewport().msaa_3d = Viewport.MSAA_4X
	$Ground.bind_contacts(wall.water_contacts)
	$Ground.material_override.set_shader_parameter("half_gate",wall.HALF_GATE)
	_camera()
	_deploy()
	_landscape()
	if "--battle" in OS.get_cmdline_user_args():
		set_battle(0)

func _deploy() -> void:
	for s: float in [-1,1]:
		# Keep the whole silhouette on the open deck between stair landings.
		for station: float in [16.90,33.6,36.5,39.5,42.4,58.0,65.0]:
			var role := "guard" if station in [39.5,58.0,65.0] else "archer"
			units.spawn(role,Vector3(-0.11,4.51,station*s),1)
		for z in [26,50]:
			for k in [-1,1]:
				units.spawn("archer",Vector3(1.25,6.54,z*s+k*1.05),1)
		var sentry := units.spawn("guard",Vector3(4.48,0,(wall.HALF_GATE+1.13)*s),1) as Garrison.Soldier
		_idle = sentry.poses
		for z: float in [1.35,3.93,6.51]:
			units.spawn("archer",Vector3(0,wall.DECK+.01,z*s),1)
		units.spawn("spear",Vector3(7.08,0,16.88*s),1,Vector3(0,0,7.1*s))
		units.spawn("guard",Vector3(-6.8,0,(wall.HALF_GATE-.15)*s),1,Vector3(-3.5,0,0))
	# 混合守军分兵种排成前后一条线。各排自身的横距按兵种取值。
	var line := Vector2(23.4,-10.2)
	var depth: float = (units.guard.stats.march_spacing.y+units.spear.stats.march_spacing.y)*.5/Session.Battle.PX
	_field_group("spear",line-Vector2.RIGHT*depth,1,5,2)
	_field_group("guard",line,1,5,1)
	_field_group("raider",Vector2(30.4,-.25),-1,6,3)
	_field_group("guard",Vector2(lead,0),-1,FILES,RANKS,true)
	_walk = column[0].poses
	_depth = column.back().position.x-lead

# 锚点取第一排正中。只在生成时取阵型，巡逻逐帧推进整队，不改角色原始朝向素材。
func _field_group(kind: String, front: Vector2, facing: int, files: int, ranks: int, patrol := false) -> void:
	var profile := units.get(kind) as Full3dUnitProfile
	var regiment := LegionRegiment.new()
	regiment.stats = profile.stats
	regiment.columns = files
	regiment.initial_count = files*ranks
	regiment.facing = Vector2(facing,0)
	var first := Session.Battle.Wing.offset(regiment,0)
	var area := Rect2(front,Vector2.ZERO)
	for i in regiment.initial_count:
		var slot := Session.Battle.Wing.offset(regiment,i)
		var at := front+Vector2(slot.x-first.x,slot.y)/Session.Battle.PX
		var foot := Vector3(at.x,terrain.surface_y(at.x,at.y),at.y)
		var motion := Vector3(6,0,0) if patrol else Vector3.ZERO
		var soldier := units.spawn(kind,foot,facing,motion) as Garrison.Soldier
		soldier.add_to_group("march_field_formation")
		if patrol:
			soldier.travel_time = 0.0
			column.append(soldier)
		else:
			area = area.expand(at)
	if not patrol:
		_field_bounds.append(area.grow(profile.stats.march_radius/Session.Battle.PX))

func _patrol(delta: float) -> void:
	# 关闸请求只拦截尚未进洞的队伍，过闸中的整队先走完。
	if lead <= INNER_LIMIT:
		direction = 1.0
	elif lead >= OUTER_LIMIT:
		direction = -1.0
	var next := clampf(lead+direction*delta*2.68,INNER_LIMIT,OUTER_LIMIT)
	if not wall.is_clear() and not wall.crossing:
		if direction<0 and lead>0:
			next = maxf(next,WAIT_AT)
		elif direction>0 and lead<0:
			next = minf(next,-WAIT_AT-_depth)
	var clip := _idle if is_equal_approx(lead,next) else _walk
	lead = next
	wall.crossing = lead<WAIT_AT and lead+_depth > -WAIT_AT
	for guard in column:
		guard.position.x = lead+(guard.start.x-OUTER_LIMIT)
		guard.facing = direction
		if guard.poses!=clip:
			guard.poses = clip
			guard.frame = -1

func _camera() -> void:
	var t := smoothstep(0.34,1.0,zoom)
	var pull := smoothstep(0.14,0.86,zoom)
	var p := deg_to_rad(31.0+pull*11.0+t*27.0)
	var a := deg_to_rad(yaw)
	var aim := target+Vector3.UP*lerpf(4.98,0,t)
	var dist := 50.0+32.0*pull
	if session != null:
		# 密集队列需要足够的地面纵深投影，保持原有远景上限。
		p = deg_to_rad(48.0 + 23.0 * smoothstep(.10,.42,zoom))
		aim = target + Vector3.UP * 0.85
	$Air.environment.fog_depth_begin = dist*0.9
	$Air.environment.fog_depth_end = dist*0.9+95
	lens.global_position = aim+Vector3(sin(a)*cos(p),sin(p),cos(a)*cos(p))*dist
	lens.look_at(aim)
	lens.fov = lerpf(14.0,21.2,minf(zoom/0.14,1.0))+21.8*pull

func _point(pixel: Vector2) -> Vector3:
	var ray := lens.project_ray_normal(pixel)
	return lens.position + ray * (lens.position.y/maxf(0.025,-ray.y))

func _process(delta: float) -> void:
	_patrol(minf(delta,0.05))
	var h := Input.get_vector("ui_left","ui_right","ui_up","ui_down")
	h.x += float(Input.is_key_pressed(KEY_D))-float(Input.is_key_pressed(KEY_A))
	h.y += float(Input.is_key_pressed(KEY_S))-float(Input.is_key_pressed(KEY_W))
	var side := lens.global_basis.x
	target += (side*h.x+side.cross(Vector3.UP)*h.y).limit_length()*delta*(10+zoom*30)*(2 if Input.is_key_pressed(KEY_SHIFT) else 1)
	target.x = clampf(target.x,-43,River.CROSSING.x+33.)
	target.z = clampf(target.z,-71,71)
	zoom = lerpf(zoom,goal,1.0-exp(-delta*9))
	_camera()

func visit(index: int) -> void:
	target = [Vector3(4.0,0,0),Vector3(3.5,0,-25),Vector3(-21,0,2),Vector3(13,0,0),Vector3(19,0,18),
		Vector3(River.CROSSING.x,0,River.CROSSING.y),Vector3(-21,0,-5),Vector3(23,0,-1),
		Vector3(39,0,River.CROSSING.y)][index]
	zoom = [.43,0.09,0.23,0.91,0.26,0.34,0.33,0.79,0.92][index]
	goal = zoom
	yaw = [60.,39.,-65.,35.,68.,56.,57.,63.,5.][index]
	_camera()

func set_battle(mode: int) -> void:
	if session != null:
		remove_child(session)
		session.free()
		session = null
	elif mode >= 0:
		_saved_view = [target, yaw, zoom, goal]
	dragging = false
	for unit in units.get_children():
		if unit.is_in_group("march_field_formation"):
			unit.visible = mode < 0
	if mode < 0:
		if not _saved_view.is_empty():
			target = _saved_view[0]
			yaw = _saved_view[1]
			zoom = _saved_view[2]
			goal = _saved_view[3]
			_saved_view.clear()
		_camera()
		return
	session = Session.new()
	add_child(session)
	target = Vector3(33.5, 0, Session.Battle.CENTER_Z)
	yaw = [11.0, 0.0, -14.0][mode]
	zoom = 0.29
	if mode == 2:
		# 为近侧交锋留出快捷键栏的高度，地图和碰撞边界不随镜头平移。
		target.z += 0.8
		zoom = 0.34
	goal = zoom
	_camera()
	await session.open(self, mode)

func _battle_key(e: InputEvent) -> bool:
	if e is InputEventKey and e.pressed and not e.echo:
		if e.keycode == KEY_B:
			set_battle(0 if session == null else -1)
			return true
		if e.keycode >= KEY_F1 and e.keycode <= KEY_F3:
			set_battle(e.keycode - KEY_F1)
			return true
		if session != null:
			if e.keycode == KEY_R:
				set_battle(session.battle.scenario)
				return true
			if e.keycode == KEY_ESCAPE:
				set_battle(-1)
				return true
	return session != null and session.input(e)

func _unhandled_input(e: InputEvent) -> void:
	if _battle_key(e):
		return
	if e is InputEventMouseButton:
		if e.button_index in [MOUSE_BUTTON_LEFT,MOUSE_BUTTON_MIDDLE]:
			dragging = e.pressed
			grab = _point(e.position)
		elif e.pressed and e.button_index == MOUSE_BUTTON_WHEEL_UP:
			goal = maxf(0,goal-0.064)
		elif e.pressed and e.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			goal = minf(1,goal+0.064)
	if e is InputEventMouseMotion:
		if dragging:
			target += grab-_point(e.position)
			_camera()
		elif e.button_mask & MOUSE_BUTTON_MASK_RIGHT:
			yaw -= e.relative.x*0.22
	if e is InputEventKey and e.pressed and not e.echo:
		if e.keycode >= KEY_1 and e.keycode <= KEY_9:
			visit(e.keycode-KEY_1)
		if e.keycode == KEY_0:
			target = Vector3(River.CREST.get_center().x,0,River.CREST.end.y)
			yaw = 22.
			goal = .31
			zoom = goal
			_camera()
		if e.keycode == KEY_HOME:
			visit(0)
		if e.keycode == KEY_G:
			wall.open = not wall.open

var _rng := RandomNumberGenerator.new()
var _batch := {}
@onready var terrain: River = $Ground
var _feet := {}
var _heights := {}
@export var foliage: Shader

func _rangef(lo: float, hi: float) -> float:
	return _rng.randf_range(lo,hi)

func _pick(pool: Array[Texture2D]) -> Texture2D:
	return pool[_rng.randi_range(0,pool.size()-1)]

# Reserve whole fields first. Adjacent rectangles keep both ends of the bridge
# clear and leave a separate route parallel to the wall beyond the wooded spurs.
const CLEAR_GROUND := [
	Rect2(8,-26,42,48), Rect2(8,-56,12,112),
	Rect2(50,-16,24,24), Rect2(74,-24,25,44),
	Rect2(87,-48,12,96)]

func _reserved(x: float,z: float,radius: float) -> bool:
	for area: Rect2 in CLEAR_GROUND:
		if area.grow(radius).has_point(Vector2(x,z)):
			return true
	return false

func _plant(tex: Texture2D,x: float,z: float,h: float, stretch := Vector3.ONE, backdrop := false) -> bool:
	if not _feet.has(tex):
		var rect := tex.get_image().get_used_rect()
		_heights[tex] = float(rect.size.y)/tex.get_height()
		_feet[tex] = float(rect.end.y-1)/tex.get_height()-0.5
	# Draw the same random values even for rejected plants to keep other groves stable.
	var tint := Color(_rangef(0.88,1.07),_rangef(0.90,1.04),_rangef(0.88,1.04),float(_rng.randi()%2))
	if backdrop and Woodland.REGION.grow(.55*h).has_point(Vector2(x,z)):
		return false
	var w: float = h*tex.get_width()/tex.get_height()
	if River.clearance(x,z)<w*0.52+0.32 or (absf(x-River.CROSSING.x)<9.5 and absf(z-River.CROSSING.y)<River.LANDING+1.1):
		return false
	if x>9.0 and absf(z-River.road_z(x))<3.0+0.46*w:
		return false
	if x < -22.0 and absf(z) <= 5.8:
		return false
	if x>0. and tex not in grasses:
		# The silhouette and the ground footprint both need to clear the field.
		var reach := .55*h if tex in trees else .54*w*maxf(stretch.x,stretch.z)
		if Woodland.in_glade(Vector2(x,z),reach) or _reserved(x,z,reach) or absf(x-River.lane_x(z))<1.65+reach:
			return false
	# Keep flat grass cards off the exposed face of the bluff.
	if tex in grasses and x>20. and x<54. and z>-18. and z< -9.:
		if absf(terrain.surface_y(x,z-.3)-terrain.surface_y(x,z+.3))>.32:
			return false
	if tex in grasses and x>9. and absf(z-River.road_z(x))<3.2+2.3*(1.-smoothstep(7.,18.,absf(x-River.CROSSING.x))):
		return false
	# Keep the border grove clear of the western row of houses.
	if tex in trees and x<=-62.0 and absf(z)<65.0 and x+h*.52>-61.65:
		return false
	if x<0 and x>-62.0 and tex in trees:
		# Doorsteps project another 0.82 m beyond the timber facades.
		var cap := 4.1 if x>-22.0 else 3.25
		if x < -33.0:
			cap = 2.42 if x > -43.0 else 2.10
		h = minf(h,cap)
		if absf(absf(z)-30.0)<3.9:
			return false
	if x>5.4 and x<11.0 and absf(z)<14.0 and absf(x-River.lane_x(z))<1.3+w*.5:
		return false
	# Low grass leans toward the camera. Use the same conservative margin at the rampart.
	# The two offsets are perpendicular. Their swept disc covers every yaw.
	var radius := Vector2(w*0.512,h*0.8).length()+0.05
	if x+radius>-11.7 and x-radius<18.0 and absf(z)<wall.HALF_GATE+radius:
		return false
	if x+radius>-6.25 and x<-2.0 and absf(z)<22.0+radius:
		return false
	if absf(x)<5.2+radius:
		var limit: float = wall.planting_limit(z,radius,signf(x))
		if absf(x)<limit:
			# Keep the road clear. Only small ground cover can move onto the outer verge.
			if x<=0 or h>1.5 or limit+radius>River.lane_x(z)-1.35:
				return false
			x = limit
	# Keep the two existing formations and the mouth of the road unobstructed.
	for area in _field_bounds:
		if area.grow(radius).has_point(Vector2(x,z)):
			return false
	if not _batch.has(tex):
		_batch[tex] = []
	var ground := terrain.surface_y(x,z)
	var p := Vector3(x,ground+h*float(_feet[tex]),z)
	var basis := Basis.IDENTITY.scaled(Vector3(w,h,1))
	if tex in trees or tex in bushes or tex in stones:
		p.y = ground
		var size := Vector3.ONE*h*float(_heights[tex]) if tex in trees else Vector3(w*.90,h*.72,w*.90)
		size *= stretch
		# Bury the wide feet of outcrops and the uphill side of roots on a grade.
		p.y -= root_depth(tex,ground,size)
		basis = Basis(Vector3.UP,tint.r*37.0).scaled_local(size)
	_batch[tex].append([Transform3D(basis,p),tint])
	return true

func root_depth(tex: Texture2D,ground: float,size: Vector3) -> float:
	if is_zero_approx(ground):
		return 0.
	var footprint := maxf(size.x,size.z)
	return minf(size.y*.34,footprint*(.055 if tex in trees else .17))

# Static contact shade from the actual trunks and boulders. Bake at upload,
# so this still works outside the light's last shadow cascade.
func _stamp(map: Image,stamps: Dictionary,at: Vector2i,radius: int) -> void:
	if not stamps.has(radius):
		var stamp := Image.create(radius*2+1,radius*2+1,false,Image.FORMAT_RGBA8)
		for y in stamp.get_height():
			for x in stamp.get_width():
				var d := Vector2(x-radius,y-radius).length()/radius
				stamp.set_pixel(x,y,Color(1.,1.,1.,1.-smoothstep(.22,1.,d)))
		stamps[radius] = stamp
	var brush: Image = stamps[radius]
	map.blend_rect(brush,Rect2i(Vector2i.ZERO,brush.get_size()),at-Vector2i.ONE*radius)

func _ground_shade() -> void:
	const BOUNDS := Rect2(0,-96,120,192)
	const RES := 5
	var map := Image.create(int(BOUNDS.size.x*RES),int(BOUNDS.size.y*RES),false,Image.FORMAT_RGBA8)
	map.fill(Color.BLACK)
	var canopy := Image.create(map.get_width(),map.get_height(),false,Image.FORMAT_RGBA8)
	canopy.fill(Color.BLACK)
	var stamps := {}
	for tex: Texture2D in _batch:
		if tex in grasses:
			continue
		for item: Array in _batch[tex]:
			var tr: Transform3D = item[0]
			var p := Vector2(tr.origin.x,tr.origin.z)
			if not BOUNDS.has_point(p):
				continue
			var scale_3d := tr.basis.get_scale()
			var size := scale_3d.y*.32 if tex in trees else maxf(scale_3d.x,scale_3d.z)*.78
			var radius := maxi(2,roundi(size*RES))
			var at := Vector2i(((p-BOUNDS.position)*RES).floor())
			_stamp(map,stamps,at,radius)
			if tex in trees:
				# Let adjacent crowns merge into a continuous litter and moss layer.
				_stamp(canopy,stamps,at,roundi((1.27+.56*scale_3d.y)*RES))
	canopy.convert(Image.FORMAT_R8)
	map.convert(Image.FORMAT_R8)
	var mat := terrain.material_override as ShaderMaterial
	mat.set_shader_parameter("canopy",ImageTexture.create_from_image(canopy))
	mat.set_shader_parameter("footprints",ImageTexture.create_from_image(map))
	mat.set_shader_parameter("shade_bounds",Vector4(BOUNDS.position.x,BOUNDS.position.y,BOUNDS.size.x,BOUNDS.size.y))

func _flush() -> void:
	_ground_shade()
	var groves := preload("res://scripts/march_groves.gd").new()
	for tex: Texture2D in _batch:
		var solid := tex in trees or tex in bushes or tex in stones
		var geometry: Mesh
		if solid:
			geometry = groves.make(tex)
		else:
			geometry = QuadMesh.new()
			var mat := ShaderMaterial.new()
			mat.shader = foliage
			mat.set_shader_parameter("art",tex)
			mat.set_shader_parameter("foot_ratio",_feet[tex])
			geometry.surface_set_material(0,mat)
		# Keep distant crowns out of the draw list when inspecting a single street.
		var cells := {}
		for item: Array in _batch[tex]:
			var p: Vector3 = item[0].origin
			var key := Vector2i(floori(p.x/44.0),floori(p.z/44.0)) if tex in trees else Vector2i.ZERO
			if not cells.has(key):
				cells[key] = []
			cells[key].append(item)
		for key: Vector2i in cells:
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_custom_data = not solid
			mm.mesh = geometry
			var data: Array = cells[key]
			mm.instance_count = data.size()
			for i in data.size():
				mm.set_instance_transform(i,data[i][0])
				if not solid:
					mm.set_instance_custom_data(i,data[i][1])
			var inst := MultiMeshInstance3D.new()
			inst.name = "%s_%d_%d" % [tex.resource_path.get_file().get_basename(),key.x,key.y]
			inst.multimesh = mm
			if not solid:
				inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			$Woodland.add_child(inst)
	_batch.clear()

func _verge(x: float,z: float) -> bool:
	var center := River.road_z(x)
	if absf(z-center)<3.1 or absf(x-River.lane_x(z))<1.7:
		return false
	if x<0 and (absf(x+9.4)<2.4 or absf(x+24)<2.8 or absf(x+46)<2.8 or absf(absf(z)-30)<2.4):
		return false
	return true

func _seed_plants() -> void:
	_rng.seed = 219937
	# Crown lines around the outer meadows; individual groves leave long clearings.
	for i in 2450:
		var x := _rangef(-132,140)
		var z := _rangef(-139,139)
		if absf(z)<80+cos(x*0.13)*7 and x>-63 and x<70+sin(z*0.089)*8:
			continue
		_plant(_pick(trees),x,z,_rangef(4,10)+sin(x*0.2)*1.5,Vector3.ONE,true)
	for s: float in [-1,1]:
		for i in 55:
			var x := _rangef(13,68)
			var z := _rangef(16,80)*s
			if sin(x*0.22)+cos(z*0.14)<-0.55:
				continue
			for j in _rng.randi_range(3,7):
				var a := x+_rangef(-4.2,4.2)
				var b := z+_rangef(-3.8,3.8)
				if _verge(a,b):
					var tex := _pick(trees)
					var h := _rangef(3.8,7.2)
					if absf(b)>54.:
						_plant(tex,a,b,h,Vector3.ONE,true)
		for z: float in [5.8,12.6,21.5,34.0,40.1,43.8,51.3,58.6,62.6,69.5]:
			for x: float in [-13.4,-27.7,-36.0,-49.42]:
				if _rng.randf()<0.8 and (x<-20 or z>15):
					# A wider crown belongs between the west shop entrances.
					var row := 49.45 if x < -43.0 and z==51.3 else z
					_plant(_pick(trees),x,row*s,_rangef(5.3,8.2))
		for i in 140:
			var z := _rangef(6.2,78)*s
			var x := _rangef(2.24,3.42)
			if absf(z)<9 or absf(fposmod(absf(z)-2.0+12,24)-12)<3.9:
				x += 1.9
			if absf(z)<16:
				continue
			_plant(_pick(bushes) if i%4 else _pick(stones),x,z,_rangef(0.42,1.24))
	for group: Vector3 in [Vector3(-6,6,-21),Vector3(-5,5,22)]:
		_plant(_pick(trees),group.x,group.z,group.y)
		for i in 5:
			_plant(_pick(bushes) if i!=1 else _pick(stones),group.x+_rangef(-1.6,1.6),group.z+_rangef(-1.5,1.5),_rangef(0.48,1.36))
	for i in 1150:
		var x := _rangef(2.6,100.0)
		var z := _rangef(-70,70)
		if i<64:
			x = _rangef(2.3,28.0)
			z = _rangef(-21,21)
		if not _verge(x,z) or (absf(z)<16 and x<15):
			continue
		var flower := i%8 == 0
		for j in _rng.randi_range(1,4):
			var tex := grasses[4] if flower and j%2 else grasses[_rng.randi_range(0,3)]
			_plant(tex,x+_rangef(-0.46,0.46),z+_rangef(-0.48,0.48),_rangef(0.13,0.276) if not flower else _rangef(0.26,0.48))
		if i%18 == 1:
			_plant(_pick(stones),x,z,_rangef(0.25,0.61))
	# Garden borders, set back from doors and the two guard patrols.
	for side: float in [-1,1]:
		for z: float in [4.83,5.72,6.62,10.75,11.54,12.27,16.74,17.48,22.12,22.91,23.75]:
			if side>0 or z>=10.0:
				_plant(_pick(bushes),-12.63,side*z,_rangef(.8,1.16))
		for z: float in [4.63,5.46,6.12,7.1,8.02]:
			_plant(_pick(bushes),-5.51,side*z,_rangef(.79,1.15))
		for z: float in [11.0,11.86,16.41,17.24]:
			_plant(_pick(bushes),-14.82,side*z,_rangef(.66,1.0))

	_valley()

# Jitter one candidate per world cell. A local edit cannot reshuffle another ridge.
func _woodland() -> void:
	var woods := Woodland.new()
	var outcrops: Array[Vector3] = []
	for rock in stones:
		for item: Array in _batch.get(rock,[]):
			var t: Transform3D = item[0]
			if t.basis.y.length()>1.:
				outcrops.append(Vector3(t.origin.x,t.origin.z,t.basis.x.length()*.53))
	var roots: Array[Vector2] = []
	var area := Woodland.REGION
	var cell := Woodland.CELL
	for j in range(floori(area.position.y/cell),ceili(area.end.y/cell)):
		for i in range(floori(area.position.x/cell),ceili(area.end.x/cell)):
			_rng.seed = hash(Vector3i(i,j,17049))
			var p := (Vector2(i,j)+Vector2(_rangef(.1,.9),_rangef(.1,.9)))*cell
			if not area.has_point(p) or River.clearance(p.x,p.y)<2.2:
				continue
			var depth := woods.depth(p)
			if depth<=0. or _rng.randf()>minf(1.,depth/Woodland.FEATHER):
				continue
			var h := _rangef(4.7,7.8)*lerpf(.68,1.16,smoothstep(0.,5.,depth))
			var conifer := _rng.randf()<(.82 if p.y<0. else (.56 if p.x>62. else .12))
			var tree := trees[0 if _rng.randf()<.7 else 5] if conifer else trees[_rng.randi_range(1,4)]

			var blocked := false
			for r in outcrops:
				if p.distance_to(Vector2(r.x,r.y))<r.z+.46:
					blocked = true
					break
			if blocked:
				continue
			for k in range(roots.size()-1,-1,-1):
				var other := roots[k]
				if p.y-other.y>2.*cell:
					break
				if p.distance_squared_to(other)<3.24:
					blocked = true
					break
			if blocked:
				continue
			if _plant(tree,p.x,p.y,h):
				roots.append(p)

func _valley() -> void:
	_rng.seed = 17049
	# Rock runs sit on slope breaks, leaving a clear meadow on the west bank.
	for bluff: Vector4 in [Vector4(35.,27.8,.27,.83),Vector4(47.,-30.5,-.46,.78),
			Vector4(77.,-36.,-.58,.72),Vector4(44.,51.,-.3,.96)]:
		var axis := Vector2.from_angle(bluff.z)
		for i in 22:
			var t := _rangef(-4.,4.)
			var foot := Vector2(bluff.x,bluff.y)+axis*t+axis.orthogonal()*_rangef(-1.3,1.3)
			var h := (1.-absf(t)*.10)*bluff.w
			if i<7:
				_plant(stones[i%2],foot.x,foot.y,h*_rangef(2.5,3.9),Vector3(1.15,.97,.73))
			elif i%3==0:
				_plant(_pick(bushes),foot.x,foot.y,h*_rangef(.82,1.65))
			else:
				_plant(_pick(stones),foot.x,foot.y,h*_rangef(.54,1.4))
	# Pearl gravel on the low bars. Thick leaves on the opposite, steeper banks.
	for side: float in [-1.,1.]:
		for i in 72:
			var z := _rangef(-85.,85.)
			if absf(z-River.CROSSING.y)<River.LANDING+2.:
				continue
			var bar := River.shoal(z,side)
			var d := _rangef(.53,1.67)
			var clump := sin(.49*z+side*1.4)+.45*cos(1.22*z)
			if clump<-.74 and i%4!=0:
				continue
			if bar>.58 and d<1.84:
				for j in _rng.randi_range(2,5):
					var b := z+_rangef(-.58,.58)
					var x := River.center(b)+side*(River.width_at(b)+d+_rangef(-.29,.29))
					_plant(_pick(stones),x,b,_rangef(.15,.50),Vector3(1.12,.60,.87))
			elif bar<.49 and i%2==0:
				for j in _rng.randi_range(2,5):
					var b := z+_rangef(-.86,.86)
					var x := River.center(b)+side*(River.width_at(b)+d+_rangef(-.6,.6))
					_plant(_pick(bushes) if j else _pick(stones),x,b,_rangef(.52,1.25))
			for j in 3:
				var b := z+_rangef(-.74,.74)
				var x := River.center(b)+side*(River.width_at(b)+d+bar*1.35+_rangef(-.67,.67))
				var blossom := clump>.63 and i%3==1
				_plant(grasses[4] if blossom else grasses[_rng.randi_range(0,3)],x,b,_rangef(.24,.53))

	_woodland()

func _landscape() -> void:
	_seed_plants()
	_flush()
	for band in 3:
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.albedo_color = [Color("4d8976"),Color("689fa4"),Color("88b9cd")][band]
		var strip := ImmediateMesh.new()
		strip.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP,mat)
		for i in 421:
			var a := TAU*i/420.0
			var h := 8+6*band+sin(17*a+band)*3.9+cos(9*a+band*3.1)*4.0+sin(43*a)*1.3
			var foot := Vector3(sin(a),0,cos(a))*(145+band*28)
			strip.surface_add_vertex(foot-Vector3.UP)
			strip.surface_add_vertex(foot+Vector3.UP*h)
		strip.surface_end()
		var hill := MeshInstance3D.new()
		hill.mesh = strip
		hill.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		$Woodland.add_child(hill)

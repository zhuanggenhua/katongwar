extends Node3D
## A continuous frontier. The camera follows a ground anchor across the gate.
@export var passage_shader: Shader
@export var trees: Array[Texture2D]
@export var bushes: Array[Texture2D]
@export var stones: Array[Texture2D]
@export var grasses: Array[Texture2D]
@onready var lens: Camera3D = $Camera3D
@onready var units: Node3D = $Garrison
@onready var wall: Node3D = $EastWall
const Streets := preload("res://scripts/march_streets.gd")
const River := preload("res://scripts/march_river.gd")
const Approach := preload("res://scripts/march_approach.gd")
const Woodland := preload("res://scripts/march_woodland.gd")
var target := Vector3(4.0,0,0)
const MarchCamera := preload("res://scripts/march_camera.gd")
const OVERVIEW_ZOOM := MarchCamera.OVERVIEW_ZOOM
var zoom := .43
var goal := .43
var yaw := 60.0
const Session := preload("res://scripts/march_session.gd")
const SiegeSession := preload("res://scripts/siege/session.gd")
var siege: SiegeSession
var session: Session
var _saved_view: Array = []
var grab := Vector3.ZERO
var dragging := false
const Garrison := preload("res://scripts/march_garrison.gd")
# 同一批 48 名盾卫使用部队的紧密间距，六列通过闸门。
const FILES := 6
const RANKS := 8
const WAIT_AT := 5.00
const INNER_LIMIT := Streets.CENTER_X-5.15
const PATROL_SPEED := 2.68
const OUTER_LIMIT := 11.20
var column: Array[Garrison.Soldier] = []
var show_attack := true
var _field_bounds: Array[Rect2] = []
var lead := OUTER_LIMIT
var direction := -1.0
var _depth := 0.0
var _idle: Garrison.Poses
var _walk: Garrison.Poses

func _ready() -> void:
	get_viewport().msaa_3d = Viewport.MSAA_4X
	$Ground.bind_contacts(wall.water_contacts)
	wall.bind_ground($Ground.material_override)
	Streets.bind_ground($Ground.material_override)
	_camera()
	_deploy()
	_landscape()
	if "--siege" in OS.get_cmdline_user_args():
		_start_siege()
	elif "--battle" in OS.get_cmdline_user_args():
		set_battle(0)

func _deploy() -> void:
	# 每个登墙口正对一名盾卫。主防段向远端依次布置四、三、两名弓手。
	for landing: float in wall.curtain_bays:
		var posts: PackedVector3Array = wall.curtain_bays[landing]
		var nearest := 0
		for i in posts.size():
			if absf(posts[i].z-landing)<absf(posts[nearest].z-landing):
				nearest = i
		units.spawn("guard",posts[nearest]+Vector3.UP*.01,1)
		if posts.size()==1:
			continue
		var count := 4 if absf(landing)<50. else (3 if absf(landing)<74. else 2)
		# 机台侧的弓手靠前一个垛口，守卫身旁留空。
		var end := maxi(0,nearest-(1 if landing<0. else 0))
		for i in range(maxi(0,end-count),end):
			units.spawn("archer",posts[i]+Vector3.UP*.01,1)
	for post: Vector3 in wall.platform_posts:
		units.spawn("archer",post+Vector3.UP*.01,1)
	for s: float in [-1,1]:
		var sentry := units.spawn("guard",Vector3(4.78,0,(wall.HALF_GATE+1.31)*s),1) as Garrison.Soldier
		_idle = sentry.poses
		units.spawn("spear",Vector3(7.08,0,16.88*s),1,Vector3(0,0,7.1*s))
		# 梯背的两处岗哨在门内广场之外，短巡逻也不踏进横街。
		units.spawn("guard",Vector3(-6.8,0,(Streets.HALF_SQUARE+1.2)*s),1,Vector3(-1.25,0,0))
	var radius: float = units.archer.stats.march_radius/Session.Battle.PX
	for post: Vector3 in wall.gate_posts(radius):
		units.spawn("archer",post+Vector3.UP*.01,1)
	# 主阵面在北坡以南，四队各有一条正面通道。中间给冲车，两翼给独立的登墙器械。
	for front: Vector2 in Approach.FRONT:
		_field_group("raider",front,-1,Approach.FILES,Approach.RANKS)
	$SiegeTrain.deploy_crew(units)
	_field_group("guard",Vector2(lead,0),-1,FILES,RANKS,true)
	_walk = column[0].poses
	_shade_patrol()
	_depth = column.back().position.x-lead

# 取当前角色的原图集，只给穿门队伍共用的材质加上门洞阴影。
func _shade_patrol() -> void:
	var source := _walk.frames[0].surface_get_material(0) as StandardMaterial3D
	var shade := ShaderMaterial.new()
	shade.shader = passage_shader
	shade.set_shader_parameter("atlas",source.albedo_texture)
	shade.set_shader_parameter("half_depth",wall.PASSAGE_HALF)
	for soldier in column:
		soldier.body.material_override = shade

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
		if patrol:
			soldier.travel_time = 0.0
			column.append(soldier)
		else:
			soldier.add_to_group("march_attack_formation")
			area = area.expand(at)
	if not patrol:
		_field_bounds.append(area.grow(profile.stats.march_radius/Session.Battle.PX))

func _patrol(delta: float) -> void:
	# 关闸请求只拦截尚未进洞的队伍，过闸中的整队先走完。
	if lead <= INNER_LIMIT:
		direction = 1.0
	elif lead >= OUTER_LIMIT:
		direction = -1.0
	var next := clampf(lead+direction*delta*PATROL_SPEED,INNER_LIMIT,OUTER_LIMIT)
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
	MarchCamera.frame(lens, $Air.environment, target, yaw, zoom, session != null)

func _point(pixel: Vector2) -> Vector3:
	var ray := lens.project_ray_normal(pixel)
	return lens.position + ray * (lens.position.y/maxf(0.025,-ray.y))

func _process(delta: float) -> void:
	if siege==null: _patrol(minf(delta,0.05))
	var h := Input.get_vector("ui_left","ui_right","ui_up","ui_down")
	h.x += float(Input.is_key_pressed(KEY_D))-float(Input.is_key_pressed(KEY_A))
	h.y += float(Input.is_key_pressed(KEY_S))-float(Input.is_key_pressed(KEY_W))
	var side := lens.global_basis.x
	target += (side*h.x+side.cross(Vector3.UP)*h.y).limit_length()*delta*(10+zoom*30)*(2 if Input.is_key_pressed(KEY_SHIFT) else 1)
	target.x = clampf(target.x,Streets.CENTER_X+Streets.NORTH,River.CROSSING.x+33.)
	target.z = clampf(target.z,-71,71)
	zoom = lerpf(zoom,goal,1.0-exp(-delta*9))
	_camera()

func visit(index: int) -> void:
	target = [Vector3(4.0,0,0),Vector3(3.5,0,-25),Vector3(-21,0,2),Vector3(13,0,0),Vector3(19,0,18),
		Vector3(River.CROSSING.x,0,River.CROSSING.y),Vector3(Streets.CENTER_X,0,0),Vector3(58,0,0),
		Vector3(52,0,6)][index]
	zoom = [.43,0.09,0.23,0.91,0.26,0.34,0.49,0.93,OVERVIEW_ZOOM][index]
	goal = zoom
	yaw = [60.,39.,-65.,35.,68.,56.,76.,75.,0.][index]
	_camera()

func _show_train(enabled: bool) -> void:
	$SiegeTrain.visible = enabled
	for unit in units.get_children():
		if unit.is_in_group("march_attack_formation") or unit.is_in_group("march_attack_crew"):
			unit.visible = enabled

func _close_siege() -> void:
	if siege==null: return
	remove_child(siege)
	siege.free()
	siege = null

func _start_siege() -> void:
	if session!=null: set_battle(-1)
	_close_siege()
	siege = SiegeSession.new()
	add_child(siege)
	siege.start(self)

func set_battle(mode: int) -> void:
	_close_siege()
	if session != null:
		remove_child(session)
		session.free()
		session = null
	elif mode >= 0:
		_saved_view = [target, yaw, zoom, goal]
	dragging = false
	_show_train(show_attack and mode<0)
	for guard in column:
		guard.visible = mode<0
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
	yaw = [11.0, 0.0, MarchCamera.FLANK_YAW][mode]
	zoom = 0.29
	if mode == 2:
		# 为近侧交锋留出快捷键栏的高度，地图和碰撞边界不随镜头平移。
		target.z += MarchCamera.FLANK_OFFSET
		zoom = MarchCamera.FLANK_ZOOM
	goal = zoom
	_camera()
	await session.open(self, mode)

func _battle_key(e: InputEvent) -> bool:
	if e is InputEventKey and e.pressed and not e.echo:
		if e.keycode==KEY_F4 or (siege!=null and e.keycode==KEY_R):
			_start_siege()
			return true
		if siege!=null and e.keycode in [KEY_ESCAPE,KEY_B]:
			_close_siege()
			return true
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
	if siege!=null: return siege.input(e)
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
			goal = minf(OVERVIEW_ZOOM if session==null else 1.,goal+0.064)
	if e is InputEventMouseMotion:
		if dragging:
			target += grab-_point(e.position)
			_camera()
		elif e.button_mask & MOUSE_BUTTON_MASK_RIGHT:
			yaw -= e.relative.x*0.22
	if e is InputEventKey and e.pressed and not e.echo:
		if e.keycode >= KEY_1 and e.keycode <= KEY_9:
			visit(e.keycode-KEY_1)
		if e.keycode == KEY_TAB and session==null:
			show_attack = not show_attack
			_show_train(show_attack)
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

func _reserved(x: float,z: float,radius: float) -> bool:
	return Approach.reserved(Vector2(x,z),radius)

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
	# 城内植栽由街区装配。林带整株退到外圈，避免树冠穿屋顶或截断支路。
	if x<0. and backdrop and Streets.CITY_BOUNDS.grow(h*.60).has_point(Vector2(x,z)):
		return false
	if x>0. and tex not in grasses:
		# The silhouette and the ground footprint both need to clear the field.
		var reach := .55*h if tex in trees else .54*w*maxf(stretch.x,stretch.z)
		if Woodland.in_glade(Vector2(x,z),reach) or _reserved(x,z,reach) or absf(x-River.lane_x(z))<1.65+reach:
			return false
	# Keep flat grass cards off the exposed face of the bluff.
	if tex in grasses and x>20. and x<54. and z>River.RIDGE_Z-18. and z<River.RIDGE_Z-9.:
		if absf(terrain.surface_y(x,z-.3)-terrain.surface_y(x,z+.3))>.32:
			return false
	if tex in grasses and x>9. and absf(z-River.road_z(x))<3.2+2.3*(1.-smoothstep(7.,18.,absf(x-River.CROSSING.x))):
		return false
	if x>5.4 and x<11.0 and absf(z)<14.0 and absf(x-River.lane_x(z))<1.3+w*.5:
		return false
	# Low grass leans toward the camera. Use the same conservative margin at the rampart.
	# The two offsets are perpendicular. Their swept disc covers every yaw.
	var radius := Vector2(w*0.512,h*0.8).length()+0.05
	if x>0. and tex in grasses and Approach.working_ground(Vector2(x,z),radius):
		return false
	if x+radius>-11.7 and x-radius<18.0 and absf(z)<wall.ROAD_HALF+radius:
		return false
	if x+radius>-6.25 and x<-2.0 and absf(z)<22.0+radius:
		return false
	if absf(x)<wall.OUTSIDE_LIMIT+radius:
		var limit: float = wall.planting_limit(z,radius,signf(x))
		if absf(x)<limit:
			# Keep the road clear. Only small ground cover can move onto the outer verge.
			if x<=0 or h>1.5 or limit+radius>River.lane_x(z)-1.35:
				return false
			x = limit
	# 低草也避开列阵脚点和阵间空隙。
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
	const BOUNDS := Rect2(0,-96,166,192)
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
	return absf(z-center)>=3.1 and absf(x-River.lane_x(z))>=1.7

func _seed_plants() -> void:
	_rng.seed = 219937
	# Crown lines around the outer meadows; individual groves leave long clearings.
	for i in 2900:
		var x := _rangef(-132,176)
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
		# 保留原城外墙脚与草甸的随机序列，城内增删住宅不再改变它们。
		_rng.state = 3029959388040221912 if s<0. else -4195056403276671256
		for i in 140:
			var z := _rangef(6.2,78)*s
			var x := _rangef(2.24,3.42)
			if absf(z)<9 or absf(fposmod(absf(z)-2.0+12,24)-12)<3.9:
				x += 1.9
			if absf(z)<16:
				continue
			_plant(_pick(bushes) if i%4 else _pick(stones),x,z,_rangef(0.42,1.24))
	_rng.state = 5954316449120311220
	for i in 1690:
		var x := _rangef(2.6,143.)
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
	_valley()
	# Partly screen the masonry foot without obscuring the door or the patrol path.
	for spot: Vector3 in [Vector3(4.1,.88,13.85),Vector3(3.8,.58,14.69),Vector3(4.68,.51,13.40),
			Vector3(3.71,1.05,-14.50),Vector3(3.59,.81,-15.46),Vector3(4.46,.58,-14.03)]:
		_plant(bushes[0] if spot.y>.84 else bushes[1],spot.x,spot.z,spot.y)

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
			var conifer := _rng.randf()<(.82 if p.y<0. else (.56 if p.x>River.CROSSING.x else .12))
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
	for bluff: Vector4 in [Vector4(30.,47.8,.27,.78),Vector4(54.,-48.,-.46,.68),
			Vector4(69.,-48.,-.58,.97),Vector4(44.,51.,-.3,.96),
			Vector4(75.,54.,-.91,.71),Vector4(121.,-34.,-.86,1.09)]:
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
			var foot := Vector3(sin(a),0,cos(a))*Vector3(181+band*28,1,151+band*28)
			strip.surface_add_vertex(foot-Vector3.UP)
			strip.surface_add_vertex(foot+Vector3.UP*h)
		strip.surface_end()
		var hill := MeshInstance3D.new()
		hill.mesh = strip
		hill.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		$Woodland.add_child(hill)

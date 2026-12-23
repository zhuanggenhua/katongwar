extends LegionBattlefield
## All positions are 2D gameplay coordinates. The root, props and Units share Y sorting.
const Ground := preload("res://scripts/elm_land.gd")
const Tower := preload("res://scripts/arrow_tower.gd")
const WALL := preload("res://assets/fortifications/siege_gate_v3_masonry.png")
const FACE := preload("res://assets/tilesets/lb_castle_walls_tileset.png")
const STANDARD := preload("res://assets/fortifications/siege_banner_plaza.png")
const WORLD := "res://assets/world/"
var land := Ground.new()
var rng := RandomNumberGenerator.new()
var gate: SiegeGate
var decks: Array[Tower]=[]
var crowns: Array[Vector2]=[]
var lots: Array[Rect2]=[]
var batches: Dictionary[String,Node2D]={}
var shade: Node2D
var litter: Node2D
var town: Node2D
var woods: Node2D
var wind := ShaderMaterial.new()
var pennant := ShaderMaterial.new()
var mill: Sprite2D
var canopy: Array[Sprite2D]=[]

func _ready() -> void:
	rng.seed=49317
	wind.shader=preload("res://scripts/elm_motion.gdshader")
	wind.set_shader_parameter("amplitude",3.6)
	pennant.shader=wind.shader
	pennant.set_shader_parameter("amplitude",32.)
	pennant.set_shader_parameter("banner",true)
	y_sort_enabled=true
	draw_river_ripples=false
	layout=BattlefieldLayout.new()
	layout.bounds=Rect2(-2640,-1600,6144,3200)
	layout.deployment_zones=[Rect2(-1600,-1190,1450,2380),Rect2(300,-1150,2170,2300)]
	layout.retreat_zones=[Rect2(-2640,-900,200,1800),Rect2(3304,-900,200,1800)]
	layout.village_square=Rect2(-1240,-223,300,310)
	layout.objective_name="风车广场"
	layout.capture_seconds=20.
	layout.ford_index=-1
	layout.spawn_points=PackedVector2Array([Vector2(-342,0),Vector2(-552,53),Vector2(-258,-457),Vector2(-258,457),
		Vector2(451,-12),Vector2(687,-285),Vector2(865,60),Vector2(691,340)])
	shade=_layer("CastShadows",-12)
	litter=_layer("MeadowDetails",-14)
	town=_layer("Borough",0,true)
	woods=_layer("Woodland",0,true)
	land.plan()
	_ramparts()
	_borough()
	_groves()
	_scatter()
	_details()
	land.paint(self,rng)
	super._ready()

func _layer(label: String, depth: int, sort := false) -> Node2D:
	var n := Node2D.new()
	n.name=label
	n.z_index=depth
	n.y_sort_enabled=sort
	add_child(n)
	return n

func _tex(asset: String) -> Texture2D:
	return load(WORLD+asset+".png") as Texture2D

func _bit(parent: Node, tex: Texture2D, p: Vector2, size: float, pivot:=Vector2(.5,.93)) -> Sprite2D:
	var s := Sprite2D.new()
	s.texture=tex
	s.position=p
	s.offset=(Vector2(.5,.5)-pivot)*tex.get_size()
	s.scale=Vector2.ONE*size/tex.get_height()
	parent.add_child(s)
	return s

func _shadow(p: Vector2, w: float, h: float, tree:=false) -> void:
	var tex := _tex("shadows/Tree_Shadow" if tree else "shadows/Shadow")
	var disk := _bit(shade,tex,p,h,Vector2(.5,.5))
	disk.scale.x=w/tex.get_width()
	disk.modulate=Color(.12,.19,.21,.38 if tree else .29)

func _cast(s: Sprite2D) -> void:
	# Project the same silhouette onto the ground, away from the upper left sun.
	var sp := Sprite2D.new()
	sp.texture=s.texture
	sp.offset=s.offset
	sp.flip_h=s.flip_h
	var t := s.global_transform
	sp.transform=Transform2D(Vector2(t.x.x,0),Vector2(-t.y.y*.42,t.y.y*.24),t.origin)
	sp.modulate=Color(.11,.17,.26,.24)
	shade.add_child(sp)

func _prop(label: String,p: Vector2,h: float, parent: Node=town) -> Sprite2D:
	var s := _bit(parent,_tex("props/"+label),p,h)
	_shadow(p+Vector2(4,-1),s.texture.get_width()*s.scale.x*1.12,h*.26)
	_cast(s)
	return s

func _obstacle(p: Vector2,size: Vector2) -> void:
	var mark := Sprite2D.new()
	mark.position=p
	mark.set_meta("footprint",size)
	mark.add_to_group("map_obstacle")
	town.add_child(mark)
	lots.append(Rect2(p-.5*size,size))

func _flag(parent: Node,p: Vector2,h: float) -> void:
	var tex := AtlasTexture.new()
	tex.atlas=STANDARD
	tex.region=Rect2(582,14,611,538)
	var flag := _bit(parent,tex,p,h,Vector2(.12,.99))
	flag.material=pennant

# Local tile origins are always the top left corner of the visible cell.
func _tiles(label: String,tex: Texture2D,start: Vector2i,count: Vector2i,unit: int,p: Vector2,size: float,depth: int) -> TileMapLayer:
	var grid := TileMapLayer.new()
	grid.name=label
	grid.position=p
	grid.scale=Vector2.ONE*size/unit
	grid.z_index=depth
	var tiles := TileSet.new()
	tiles.tile_size=Vector2i.ONE*unit
	var src := TileSetAtlasSource.new()
	src.texture=tex
	src.texture_region_size=tiles.tile_size
	src.margins=start
	tiles.add_source(src,0)
	for y in count.y:
		for x in count.x: src.create_tile(Vector2i(x,y))
	grid.tile_set=tiles
	add_child(grid)
	return grid

func _ramparts() -> void:
	# The two matching courses at source rows 270 and 894 form a repeat of thirteen 48px cells.
	var origin := Vector2(-105,0)
	var walk := _tiles("Deck",WALL,Vector2i(344,270),Vector2i(7,13),48,origin,30.,-5)
	var coping := _tiles("Parapets",WALL,Vector2i(344,270),Vector2i(7,13),48,origin,30.,-4)
	var face := _tiles("OutsideFace",WALL,Vector2i(344,270),Vector2i(7,13),48,origin,30.,-6)
	var shade_grid := _tiles("WallShadow",WALL,Vector2i(344,270),Vector2i(7,13),48,origin+Vector2(48,29),30.,-11)
	shade_grid.modulate=Color(.14,.18,.27,.43)
	for y in range(-61,61):
		if y>=-4 and y<4: continue
		for x in 7:
			var cell := Vector2i(x,y)
			var tile := Vector2i(x,posmod(y,13))
			var layer := face if x==6 else (coping if x<2 or x>3 else walk)
			layer.set_cell(cell,0,tile)
			shade_grid.set_cell(cell,0,tile)
	for sign_y: int in [-1,1]:
		for j in 2:
			var deck := Tower.new()
			deck.name=("North" if sign_y<0 else "South")+str(j+1)
			var middle := 452 if j==0 else 1192
			var span := 664 if j==0 else 816
			deck.position=Vector2(0,sign_y*middle)
			deck.deck_height=52.
			deck.entrance_offset=Vector2(-138,0)
			deck.staging_offset=Vector2(-258,0)
			deck.interaction_area=Rect2(-105,-span*.5,210,span)
			deck.set_meta("footprint",Vector2(210,span))
			deck.set_meta("fortification_name","城墙")
			for i in 9:
				deck.deck_slots.append(Vector2(-47+(i%2)*54,sign_y*((i/2-2)*55+(i%2)*20+(115 if j==0 else 0))+52))
			deck.add_to_group("map_obstacle")
			deck.add_to_group("arrow_tower")
			add_child(deck)
			decks.append(deck)
		for y in [210,842,1460]:
			_bastion(sign_y*y)
		_prop("Lamp_02",Vector2(-172,sign_y*153),81)
		_prop("Lamp_01",Vector2(155,sign_y*167),69)
	gate=SiegeGate.new()
	gate.name="OakGate"
	gate.id=&"main_gate"
	gate.start_closed=true
	gate.passage_direction=Vector2.RIGHT
	gate.passable_size=Vector2(210,240)
	gate.obstacle_size=gate.passable_size
	gate.interaction_area=Rect2(-104,-120,208,240)
	gate.appearance=Sprite2D.new()
	gate.appearance.scale=Vector2.ONE*.65
	gate.add_child(gate.appearance)
	gate.closed_texture=preload("res://assets/fortifications/siege_gate_v3_closed.png")
	gate.open_texture=preload("res://assets/fortifications/siege_gate_v3_open.png")
	gate.broken_texture=preload("res://assets/fortifications/siege_gate_v3_broken.png")
	# Broken stubs and folded leaves occupy the jambs and sit behind the moving column.
	for side: int in [-1,1]:
		_obstacle(Vector2(0,side*103),Vector2(112,60))
	gate.z_index=-1
	add_child(gate)

func _bastion(y: float) -> void:
	# Leave the projected near roof clear of the open southern leaf.
	if y==210.: y+=37.
	var top := Vector2(-135,y-90)
	var deck := _tiles("Bastion",WALL,Vector2i(344,270),Vector2i(7,13),48,top,30.,-3)
	for i in 6:
		for j in 9:
			var col: int = [0,1,2,3,2,3,4,5,6][j]
			deck.set_cell(Vector2i(j,i),0,Vector2i(col,i+4))
	var front := _tiles("Battlements",FACE,Vector2i.ZERO,Vector2i(8,6),64,top+Vector2(0,103),33.75,-2)
	front.modulate=Color(1.13,1.039,.925)
	for x in 8:
		for row in 3: front.set_cell(Vector2i(x,row),0,Vector2i(x, row if row<2 else 4))
	var rear := _tiles("Crown",FACE,Vector2i.ZERO,Vector2i(8,2),64,top-Vector2(0,23),33.75,-3)
	for x in 8:
		rear.set_cell(Vector2i(x,0),0,Vector2i(x,0))
		rear.set_cell(Vector2i(x,1),0,Vector2i(x,1))
	var post := Node2D.new()
	post.position=Vector2(-15,y+26)
	post.z_index=1
	town.add_child(post)
	if absf(y)<300.:
		post.scale=Vector2.ONE*.49
		_house_part(post,"Down_01_Ivory",Vector2(-2,2),0.)
		_house_part(post,"Roof_01_Blue",Vector2(0,-137),.257)
		_house_part(post,"Door_02",Vector2(-.2,5.2),.06)
		_windows(post)
		if y<0: _flag(post,Vector2(-2,-345),139.)
		else: _flag(post,Vector2(143,-8),139.)
	else:
		_bit(post,_tex("props/Tower_01"),Vector2(-22,5),134.)
		_flag(post,Vector2(-41,-90),65.)
		_bit(post,_tex("props/Box_01"),Vector2(43,1),42.)
	_obstacle(Vector2(0,y),Vector2(268,178))
	_shadow(Vector2(30,y+88),338,101)


# Small houses follow the Forest Village red / blue preset pivots in build_battlefield.
func _windows(house: Node2D) -> void:
	for x in [-83,83]:
		_bit(house,_tex("buildings/Window_In"),Vector2(x,-74),38.,Vector2(.5,.5))
		_bit(house,_tex("buildings/Window_01_Ivory"),Vector2(x,-74),53.,Vector2(.5,.5))

func _cottage(p: Vector2,roof: String,s: float) -> void:
	var house := Node2D.new()
	house.position=p
	house.scale=Vector2.ONE*s
	town.add_child(house)
	_house_part(house,"Down_01_Ivory",Vector2(-2,2),0.)
	_house_part(house,"Roof_01_"+roof,Vector2(0,-137),.257)
	_house_part(house,"Door_02",Vector2(-.2,5.2),.06)
	_house_part(house,"Chimney_01",Vector2(1,-265.9),.0815)
	_windows(house)
	_cast(house.get_child(1))
	if int(p.x)%3==0: _smoke(p-Vector2(0,372)*s)
	_obstacle(p+Vector2(0,-82)*s,Vector2(245,167)*s)
	_shadow(p+Vector2(13,-28)*s,355*s,161*s)
	land.shade(p,173*s)

func _house_part(house: Node2D,label: String,p: Vector2,pivot: float) -> void:
	var tex := _tex("buildings/"+label)
	_bit(house,tex,p,tex.get_height(),Vector2(.5,1.-pivot))

func _borough() -> void:
	var row := 0
	var inn := preload("res://scenes/village/wayside_inn.tscn").instantiate() as Node2D
	inn.position=Vector2(-536,-485)
	inn.scale=Vector2.ONE*.72
	town.add_child(inn)
	_obstacle(inn.position+Vector2(10,-37),Vector2(243,123))
	for p: Vector2 in [Vector2(-466,-208),Vector2(-503,-472),Vector2(-461,387),Vector2(-568,638),
		Vector2(-941,319),Vector2(-998,-354),Vector2(-1442,-364),Vector2(-1650,-334),
		Vector2(-1446,511),Vector2(-1640,472),Vector2(-1993,-290),Vector2(-2159,-243),
		Vector2(-2007,402),Vector2(-2176,429),Vector2(-369,-1060),Vector2(-627,-996),
		Vector2(-825,-922),Vector2(-1262,-1046),Vector2(-1490,-1037),Vector2(-1905,-899),
		Vector2(-2111,-933),Vector2(-2506,-867),Vector2(-2537,-277),Vector2(-2500,265),Vector2(-2486,543),
		Vector2(-1423,1054),Vector2(-1641,1013),Vector2(-1935,1050),Vector2(-2453,1236),
		Vector2(-935,1419),Vector2(-485,1420),Vector2(-1442,1374),Vector2(-1604,1458),
		Vector2(-2049,-1338),Vector2(-2385,-1260),Vector2(-467,-1404),Vector2(-749,-1390),
		Vector2(-1270,-1410),Vector2(-2367,1578),Vector2(-1908,1517)]:
		var color: String=["Red","Orange","Blue","DarkBlue","Red","Gray","Orange"][row%7]
		var scale_factor := rng.randf_range(.54,.636)
		if row!=1: _cottage(p,color,scale_factor)
		if row%3==1:_prop("Ork_01",p+Vector2(78,2),39)
		if row%4==2:_prop("Box_02",p+Vector2(-83,-3),46)
		row+=1
	var herb := preload("res://scenes/village/herbalist.tscn").instantiate() as Node2D
	herb.position=Vector2(-1448,242)
	herb.scale=Vector2.ONE*.81
	town.add_child(herb)
	mill=herb.get_node("Windmill_Wing_011")
	_obstacle(herb.position+Vector2(-55,-56),Vector2(196,120))
	for lot: Vector2 in [Vector2(-853,1047),Vector2(-2058,-428),Vector2(-1355,-591),Vector2(-464,1125)]:
		var prefab: PackedScene=preload("res://scenes/village/forge.tscn") if lot.y>0 else preload("res://scenes/village/thatch_house.tscn")
		var house := prefab.instantiate() as Node2D
		house.position=lot
		house.scale=Vector2.ONE*.78
		town.add_child(house)
		_obstacle(lot+Vector2(0,-45),Vector2(168,103))
	_bit(town,STANDARD,Vector2(-1090,-55),185.,Vector2(.5,.81))
	for p: Vector2 in [Vector2(-363,-182),Vector2(-388,151),Vector2(-834,93),Vector2(-804,-189),Vector2(-1260,-268),Vector2(-1295,111),Vector2(-1955,254),Vector2(-2230,-612),Vector2(-1310,755),Vector2(-180,-793),Vector2(-199,845),Vector2(-942,-894)]:
		_prop("Lamp_02",p,89)
	for p: Vector2 in [Vector2(-166,-276),Vector2(-174,318),Vector2(-496,-616),Vector2(-841,501),Vector2(-1941,-253),Vector2(-459,837),Vector2(-160,-1120),Vector2(-199,1053)]:
		_prop("Box_02",p,45)
		_prop("Box_01",p+Vector2(25,14),33)
		_prop("Ork_01",p+Vector2(-26,15),34)
	_prop("Carriage_01",Vector2(-652,-122),112)
	_prop("Board_01",Vector2(-616,209),69)
	_prop("Well_02",Vector2(-1538,387),94)
	_prop("Bucket_01_Water",Vector2(-1479,389),36)
	_obstacle(Vector2(-1538,366),Vector2(73,51))
	_prop("Statue_01",Vector2(-1462,-128),122)
	for pos: Vector2 in [Vector2(-774,195),Vector2(-1858,348),Vector2(-2111,-147)]:
		_bit(town,_tex("buildings/PopUpTable_01"),pos,71.)
		_bit(town,_tex("buildings/PopUpTent_03"),pos,76.,Vector2(.5,1.47))
		_obstacle(pos-Vector2(0,28),Vector2(88,46))

func _tree(p: Vector2,h: float,kind: int) -> void:
	var tex := _tex("nature/Tree_%02d_"%kind+("YellowGreen" if kind<16 and rng.randf()<.37 else "Green"))
	var tree := _bit(woods,tex,p,h,Vector2(.5,.863))
	tree.flip_h=rng.randf()<.5
	tree.modulate=Color(rng.randf_range(.87,1.08),rng.randf_range(.89,1.03),rng.randf_range(.82,.98))
	canopy.append(tree)
	tree.material=wind
	_cast(tree)
	_shadow(p+Vector2(h*.101,3.),h*.61,h*.226,true)
	_shadow(p,h*.28,h*.104)
	land.shade(p,h*.76)
	crowns.append(p)

func _groves() -> void:
	for p: Vector2 in [Vector2(-671,-443),Vector2(-678,399),Vector2(-391,615),Vector2(-1019,449),
		Vector2(-394,-598),Vector2(-1260,-588),Vector2(-1524,-546),Vector2(-1923,102),Vector2(-2140,240),
		Vector2(-1833,823),Vector2(-1090,1058),Vector2(-164,-640),Vector2(-178,672),Vector2(-631,1051),
		Vector2(-2040,-1078),Vector2(-433,-1227),Vector2(-1229,-885),Vector2(-2220,-1374),Vector2(-1856,-1374)]:
		_tree(p,rng.randf_range(152,214),rng.randi_range(6,9))
	for region: Vector3 in [Vector3(511,-565,235),Vector3(880,-825,290),Vector3(450,787,230),Vector3(925,942,287),
		Vector3(1485,-288,185),Vector3(1390,379,163),Vector3(1730,-1202,296),Vector3(1240,1405,375),
		Vector3(2310,615,421),Vector3(2780,-584,358),Vector3(3230,726,361),Vector3(3440,-1295,510),
		Vector3(2057,1543,382),Vector3(956,-1502,379),Vector3(483,-1410,244),Vector3(475,1390,217)]:
		var center := Vector2(region.x,region.y)
		var zone := Node2D.new()
		zone.position=center
		zone.set_meta(&"size",Vector2(1.42,1.03)*region.z)
		zone.add_to_group("forest_zone")
		woods.add_child(zone)
		for i in int(region.z*region.z*.00086):
			var p := center+Vector2.from_angle(rng.randf()*TAU)*Vector2(1.,.78)*region.z*sqrt(rng.randf())
			if p.x<350 or land.on_path(p,72.) or land.on_path(p-Vector2(0,105),36.): continue
			if crowns.any(func(other: Vector2) -> bool: return p.distance_squared_to(other)<5900.): continue
			var kind: int=[3,7,8,9,15,16,17,17,18,19][rng.randi_range(0,9)]
			_tree(p,rng.randf_range(168,275),kind)
	for i in 290:
		var x := rng.randf_range(-2870,3800)
		var p := Vector2(x,rng.randf_range(1680,1880) if i%2 else rng.randf_range(-1800,-1430))
		if absf(x)>315 and not land.on_path(p,100): _tree(p,rng.randf_range(175,287),rng.randi_range(16,19))
	for point: Vector2 in crowns:
		for i in rng.randi_range(1,4):
			var p := point+Vector2(rng.randf_range(-94,94),rng.randf_range(-33,54))
			if land.on_path(p,30) or absf(p.x)<158: continue
			if p.x<0 and lots.any(func(rect: Rect2) -> bool: return rect.grow(30).has_point(p)): continue
			_undergrowth(p,rng.randf_range(22,49))

func _undergrowth(p: Vector2,h: float) -> void:
	var rock := rng.randf()<.27
	var key := "Stone_%02d_Gray"%rng.randi_range(1,7) if rock else "Bush_%02d_"%rng.randi_range(1,5)+("YellowGreen" if rng.randf()<.44 else "Green")
	var tex := _tex("nature/"+key)
	if p.x>0 and p.x-tex.get_width()*h*.51/tex.get_height()<110: return
	var bit := _bit(woods,tex,p,h,Vector2(.5,.82))
	bit.flip_h=rng.randf()<.5
	_shadow(p,bit.texture.get_width()*bit.scale.x,h*.36)

func _scatter() -> void:
	for i in 190:
		var p := Vector2(rng.randf_range(131,161),rng.randf_range(-1630,1630))
		if absf(p.y)<373 or absf(absf(p.y)-842.)<135 or absf(absf(p.y)-1460.)<135 or land.on_path(p,11): continue
		_undergrowth(p,rng.randf_range(13,37))
	for i in 2750:
		var p := Vector2(rng.randf_range(-2640,3560),rng.randf_range(-1640,1660))
		if absf(p.x)<128 or land.on_path(p,9): continue
		var flower := rng.randf()<.147
		var count := rng.randi_range(2,5)
		for j in count:
			var pos := p+Vector2(rng.randf_range(-33,33),rng.randf_range(-12,12))
			if land.on_path(pos,4): continue
			var type := "Grass_%02d_Green"%rng.randi_range(1,10)
			if flower and j%2==0: type="Flower_01_"+("Yellow" if i%3 else "Blue")
			if not batches.has(type):
				var batch := Node2D.new()
				litter.add_child(batch)
				batches[type]=batch
			var bit := _bit(batches[type],_tex("nature/"+type),pos,rng.randf_range(10,20) if flower else rng.randf_range(6,14))
			bit.modulate=Color(1.04,1.01,.84,.89 if flower else .61)
			bit.flip_h=rng.randf()<.5
		if i%11==0 and p.x>300:_undergrowth(p,rng.randf_range(15,31))


func _smoke(p: Vector2) -> void:
	var smoke := CPUParticles2D.new()
	smoke.position=p
	smoke.texture=_tex("particles/HearthSmoke")
	smoke.amount=9
	smoke.lifetime=3.7
	smoke.preprocess=3.7
	smoke.direction=Vector2(.36,-1)
	smoke.spread=15
	smoke.initial_velocity_min=20.
	smoke.initial_velocity_max=28.
	smoke.gravity=Vector2(5,-3)
	smoke.scale_amount_min=.45
	smoke.scale_amount_max=.82
	smoke.color_ramp=Gradient.new()
	smoke.color_ramp.offsets=PackedFloat32Array([0,.14,1.])
	smoke.color_ramp.colors=PackedColorArray([Color(1,.94,.87,.04),Color(.97,.94,.93,.34),Color(.99,.98,.98,0)])
	smoke.z_index=4
	add_child(smoke)

func _details() -> void:
	# Gardens, paddocks and cart stops are outside the two deployment lanes.
	for p: Vector2 in [Vector2(-557,-242),Vector2(-563,358),Vector2(-877,306),Vector2(-1851,-350),Vector2(-1175,-975)]:
		_bit(town,_tex("buildings/Garden_01"),p,90.)
	for p: Vector2 in [Vector2(-548,-187),Vector2(-444,454),Vector2(-617,565),Vector2(-914,-326),Vector2(-2058,543),Vector2(-1540,-994)]:
		_bit(town,_tex("nature/Bush_03_YellowGreen"),p,46.)
		_bit(town,_tex("nature/Plant_Flower_01_Yellow"),p+Vector2(21,8),28.)
	for p: Vector2 in [Vector2(368,-194),Vector2(966,296),Vector2(-972,-629),Vector2(1889,-186)]:
		_prop("Sign_03",p,58)
	var fence := _tiles("Hedges",_tex("tiles/Woodfence"),Vector2i.ZERO,Vector2i(8,8),256,Vector2.ZERO,58.,-1)
	for segment: Vector3i in [Vector3i(-10,8,4),Vector3i(-11,-6,4),Vector3i(-17,7,3),Vector3i(-28,-5,5),
		Vector3i(-36,8,4),Vector3i(-37,-15,5),Vector3i(-28,15,5),Vector3i(-29,-16,4),
		Vector3i(8,-6,2),Vector3i(9,7,3),Vector3i(16,-5,4),Vector3i(26,6,3),Vector3i(34,-6,3)]:
		for x in range(segment.x,segment.x+segment.z):
			var cell := Vector2i(x,segment.y)
			var center := Vector2(cell)*58+Vector2(29,29)
			if not land.on_path(center,14.):
				fence.set_cell(cell,0,Vector2i(3,2))
				if x==segment.x or x==segment.x+segment.z-1:
					var shrub := _bit(woods,_tex("nature/Bush_01_YellowGreen"),center+Vector2(17,10),26.)
					_shadow(shrub.position,42,15)
	# Consecutive cliff courses from the same atlas. Keep full abutments at each end.
	for shelf: Vector3i in [Vector3i(1290,-230,6),Vector3i(2110,640,7),Vector3i(558,-1180,6),Vector3i(2720,-494,8)]:
		var pos := Vector2(shelf.x,shelf.y)
		var ledge := _tiles("Terrace",preload("res://assets/tilesets/lb_castle_elevation_tileset.png"),Vector2i.ZERO,Vector2i(4,4),128,pos-Vector2(0,312),104.,-13)
		var shader := ShaderMaterial.new()
		shader.shader=preload("res://scripts/elm_ledge.gdshader")
		shader.set_shader_parameter("origin",pos)
		shader.set_shader_parameter("width",shelf.z*104.)
		ledge.material=shader
		for x in shelf.z:
			var col := 0 if x==0 else (3 if x==shelf.z-1 else 1+x%2)
			for row in [2,3]:
				ledge.set_cell(Vector2i(x,row),0,Vector2i(col,row))
			var t := (x+.5)/shelf.z
			_obstacle(pos+Vector2(104*x+52,54+sin(t*TAU)*26+sin(t*TAU*2)*9),Vector2(104,76))
		for i in range(shelf.z*2):
			var pt := pos+Vector2(rng.randf_range(6,shelf.z*104-5),rng.randf_range(85,112))
			_undergrowth(pt,rng.randf_range(29,57))


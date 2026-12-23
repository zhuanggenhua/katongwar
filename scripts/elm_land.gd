extends RefCounted
## Distances describe coverage only. Every surface uses cells of the original 8×8 atlases.
const SHADER := preload("res://scripts/elm_land.gdshader")
const STEP := 8
const GRID := 80
const ORIGIN := Vector2(-2880,-1920)
const SIZE := Vector2(6720,3840)
var mask := Image.create(int(SIZE.x/STEP),int(SIZE.y/STEP),false,Image.FORMAT_RGB8)


func _lane(xy: Array, width: float, stone := false) -> void:
	var points := PackedVector2Array()
	for i in range(0,xy.size(),2):
		points.append(Vector2(xy[i],xy[i+1]))
	if stone: _lane(xy,width+6.)
	for i in range(1,points.size()):
		var a := points[i-1]
		var b := points[i]
		var box := Rect2(a,Vector2.ZERO).expand(b).grow(width+65)
		var start := ((box.position-ORIGIN)/STEP).floor().max(Vector2.ZERO)
		var end := ((box.end-ORIGIN)/STEP).ceil().min(SIZE/STEP)
		for y in range(int(start.y),int(end.y)):
			for x in range(int(start.x),int(end.x)):
				var p := ORIGIN+Vector2(x+.5,y+.5)*STEP
				var t := (width+180.-p.distance_to(Geometry2D.get_closest_point_to_segment(p,a,b)))/512.
				var c := mask.get_pixel(x,y)
				if stone: c.g=maxf(c.g,t)
				else: c.r=maxf(c.r,t)
				mask.set_pixel(x,y,c)

func sample(p: Vector2) -> Color:
	var pixel := Vector2i((p-ORIGIN)/STEP).clamp(Vector2i.ZERO,mask.get_size()-Vector2i.ONE)
	return mask.get_pixelv(pixel)

func on_path(p: Vector2, clearance := 0.) -> bool:
	var c := sample(p)
	return maxf(c.r,c.g)*512.-180. > -clearance

func shade(p: Vector2, radius: float) -> void:
	var start := ((p-ORIGIN-radius*Vector2.ONE)/STEP).floor().max(Vector2.ZERO)
	var end := ((p-ORIGIN+radius*Vector2.ONE)/STEP).ceil().min(SIZE/STEP)
	for y in range(int(start.y),int(end.y)):
		for x in range(int(start.x),int(end.x)):
			var delta := ORIGIN+Vector2(x+.5,y+.5)*STEP-p
			var c := mask.get_pixel(x,y)
			c.b=maxf(c.b,1.-smoothstep(.0,radius,delta.length()))
			mask.set_pixel(x,y,c)

func plan() -> void:
	# Three approaches converge onto one apron. A narrow patrol track runs along the ditch.
	_lane([-110,0, 192,0, 420,-14, 740,12, 1100,80, 1410,75, 1980,-52, 2290,-48, 2910,110, 3950,25],96)
	_lane([45,0, 190,0],139)
	_lane([192,0, 410,-78, 633,-252, 795,-340, 1110,-389, 1530,-674, 2100,-805, 2420,-1190, 2650,-1930],61)
	_lane([181,4, 362,67, 545,235, 842,413, 1260,486, 1580,665, 1820,985, 2570,1220, 3900,1220],70)
	_lane([247,-2010, 233,-974, 193,-610, 203,0, 235,470, 217,900, 263,2010],40)
	_lane([1010,-360, 1150,-528, 1260,-965, 1600,-1260, 1990,-1940],34)
	_lane([2045,-63, 2190,-490, 2170,-895],43)
	_lane([30,0,-650,0,-960,-60,-1180,-75,-1550,62,-1790,100,-2160,-45,-2580,-87,-2950,10],105,true)
	_lane([-485,0,-610,0],182,true)
	_lane([-1000,-80,-1190,-60],218,true)
	_lane([-256,-1940,-232,-890,-278,-515,-307,0,-260,375,-301,1200,-247,1980],57,true)
	_lane([-545,0,-728,-290,-825,-603,-1150,-800,-1570,-822,-1880,-605,-1840,-205,-1790,100],74,true)
	_lane([-1060,-70,-1190,-480,-1150,-800,-980,-1120,-1060,-1970],61,true)
	_lane([-565,0,-735,324,-993,583,-1440,652,-1770,530,-1790,100],74,true)
	_lane([-1090,-70,-1215,280,-1190,615,-1050,1040,-720,1260,-710,1980],59,true)
	_lane([-302,850,-665,815,-993,583],54,true)
	_lane([-260,-830,-671,-808,-825,-603],53,true)
	_lane([-1780,526,-2290,770,-2780,638],63,true)
	_lane([-1880,-605,-2300,-730,-2730,-660],54,true)
	_lane([-2290,-730,-2300,0,-2290,770,-2100,1290,-1870,2000],58,true)
	_lane([-1890,-1810,-1710,-1280,-1570,-822],62,true)


func paint(root: Node2D, rng: RandomNumberGenerator) -> void:
	var data := ImageTexture.create_from_image(mask)
	for k in 3:
		var grid := TileMapLayer.new()
		grid.name = ["Grass","Tracks","Paving"][k]
		grid.z_index = -30+k
		var tiles := TileSet.new()
		var pixels := 300 if k==2 else 256
		var step := GRID*3 if k==2 else GRID
		tiles.tile_size=Vector2i(pixels,pixels)
		var src := TileSetAtlasSource.new()
		src.texture_region_size=tiles.tile_size
		src.texture=preload("res://assets/fortifications/siege_cobble_tile.png") if k==2 else load("res://assets/world/tiles/"+["Forest_Field","Forest_Road"][k]+".png")
		tiles.add_source(src,0)
		var choices: Array[Vector2i]=[Vector2i(1,1)]
		if k==2: choices=[Vector2i.ZERO]
		if k==0: choices=[Vector2i(4,3),Vector2i(5,3),Vector2i(7,5)]
		for tile in choices: src.create_tile(tile)
		grid.tile_set=tiles
		grid.scale=Vector2.ONE*step/pixels
		grid.position=ORIGIN
		var mat := ShaderMaterial.new()
		mat.shader=SHADER
		mat.set_shader_parameter("surface",k)
		mat.set_shader_parameter("distances",data)
		mat.set_shader_parameter("extent",Vector4(ORIGIN.x,ORIGIN.y,SIZE.x,SIZE.y))
		grid.material=mat
		root.add_child(grid)
		for y in int(SIZE.y/step):
			for x in int(SIZE.x/step):
				var c := sample(ORIGIN+Vector2(x+.5,y+.5)*step)
				if k==1 and c.r<.13: continue
				if k==2 and x*step+ORIGIN.x>180: continue
				var which := rng.randi_range(0,2) if k==0 and rng.randf()<.36 else 0
				grid.set_cell(Vector2i(x,y),0,choices[which])

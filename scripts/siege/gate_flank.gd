extends RefCounted
## 梯头打通后，内侧纵列尾部沿门楼外梯反卷，前队下内梯进城。
## 与楼下共享士兵、伤害和战果，移交路径时保留越过分岔口的实际余量。
const Column := preload("res://scripts/siege/column.gd")
const Man := preload("res://scripts/siege/fighter.gd")
const Wall := preload("res://scripts/march_masonry.gd")
const DETACHMENT := 7
const INSIDE := -.85
var column: Column
var march := Column.File.new()
var stairs: Column.File
var split := -1.
var side: float
var remaining := 0
var engaged := false
var advancing := false
var assigned := 0
var sweeping := false
var street := false
const TURN_X := -10.2

func _init(wing: Column) -> void:
	column = wing
	side = wing.sign_z
	stairs = wing.files[0]
	march.path.bake_interval = .08
	march.point(Vector3(Column.WALL_X,Wall.WALK,side*Column.STAIR[0]))
	march.point(Vector3(Column.WALL_X,Wall.WALK,side*18.90))
	march.point(Vector3(Column.WALL_X,Wall.TOP,side*(Wall.TOWER_Z+Wall.CROWN_R)))
	march.point(Vector3(-.60,Wall.TOP,side*(Wall.TOWER_Z+2.25)))
	march.point(Vector3(Wall.TOWER_X,Wall.TOP,side*Wall.TOWER_Z))
	march.point(Vector3(-.60,Wall.TOP,side*(Wall.TOWER_Z-2.25)))
	march.point(Vector3(INSIDE,Wall.TOP,side*Wall.DECK_HALF))
	march.point(Vector3(INSIDE,Wall.DECK,side*Wall.REAR_STAIR))
	march.point(Vector3(INSIDE,Wall.DECK,side*.78))
	march.occupy()

# 同伴全灭才借用另一侧塔梯。延伸已有路径，保留本队前后次序、里程和间距。
func secure_far_tower() -> void:
	if sweeping or remaining==0: return
	sweeping = true
	# 反向镜像中心至外梯顶的五段路，不下到已坍塌的墙面。
	var last := march.path.point_count-1
	for i in range(last,last-6,-1):
		var p := march.path.get_point_position(i)
		p.z = -p.z
		march.point(p)
	march.occupy()

# 破墙时不能走已塌的墙面。从城内沿横街绕到门塔下，反向使用同一座内楼梯。
func from_street(gap: float) -> void:
	street = true
	stairs = column.files[0 if side>0. else column.files.size()-1]
	split = 0.
	var landing: float = side*Column.STAIR[0]
	var road := landing-side*12.88
	for p: Vector3 in [
		Vector3(Column.STAIR_X,Wall.WALK,landing),
		Vector3(Column.STAIR_X,Wall.WALK,landing-side*1.27),
		Vector3(Column.STAIR_X,0,landing-side*12.07),
		Vector3(Column.STAIR_X,0,road),
		Vector3(TURN_X,0,road),
		Vector3(TURN_X,0,side*(Wall.BAY_CENTER-1.5*gap))]:
		march.path.add_point(p,Vector3.ZERO,Vector3.ZERO,0)
	march.occupy()
	stairs.stop_line = TURN_X

func _turn_inside() -> void:
	if assigned>=DETACHMENT: return
	for man in stairs.units:
		if man.hp<=0.: continue
		if man.passed and man.pos.x<=TURN_X+.001:
			stairs.units.erase(man)
			march.units.append(man)
			assigned += 1
			man.distance = 0.
		break

func _transfer() -> void:
	if split<0.:
		split = stairs.path.get_closest_offset(march.at(0.))
		stairs.diversion = split
	var reserved := DETACHMENT-assigned
	for i in range(stairs.units.size()-1,-1,-1):
		if reserved<=0: break
		var man := stairs.units[i]
		if man.hp<=0.: continue
		reserved -= 1
		if man.distance>=split and man.distance<split+.15:
			stairs.units.remove_at(i)
			march.units.append(man)
			assigned += 1
			man.walk(march.at(man.distance-split))

func step(dt: float, bows: Array[Man]) -> void:
	if not column.open: return
	var previous := assigned
	if street: _turn_inside()
	else: _transfer()
	var stop := march.end
	remaining = 0
	engaged = false
	advancing = false
	for man in march.units:
		if man.hp<=0.: continue
		remaining += 1
		var d := man.distance-split
		if previous!=assigned and man==march.units.back():
			stop = march.spaced(d,-Column.SEPARATION)
			continue
		# 只有转入门楼的士兵能参与塔顶战斗，避免从下面隔楼板攻击。
		var fighting := false
		for enemy in bows:
			if enemy.hp<=0. or enemy.pos.y<Wall.DECK: continue
			if man.pos.distance_to(enemy.pos)<=man.profile.stats.reach/Man.PX+.35:
				fighting = true
				engaged = true
				break
		if man.swing<0. and not fighting:
			var next := maxf(d,minf(stop,d+dt*3.55))
			if not street and next<Column.SEPARATION:
				# 转角前一人刚左转下楼时，后队等他先让出路口。
				var p := march.at(next)
				for other in stairs.units:
					if other.hp>0. and other.distance>split and other.pos.distance_to(p)<Column.SEPARATION:
						next = d
						break
			if next>d+.001: advancing = true
			man.distance = split+next
			man.walk(march.at(next))
			d = next
		stop = march.spaced(d,-Column.SEPARATION)
	if street:
		# 横街转弯后才释放直行通道，下一人不能穿过刚转身的同伴。
		stairs.stop_line = TURN_X if assigned<DETACHMENT else INF
		if stop<0.: stairs.stop_line = TURN_X+Column.SEPARATION
	else:
		stairs.stop_line = split+stop

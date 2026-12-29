extends RefCounted
## 东门外部署图。坐标为世界 (x,z)，城门朝 +X，攻方从东向西。
const CROSSING := Vector2(104.,-4.)
const RAM := Vector2(45.,0.)
const LADDER_X := 48.
const WALL_GAP := 38.
const HALF_TRACK := 4.
# 爬坡和落地区在北侧车道外，崖下留一米缓冲。
const RIDGE_Z := -WALL_GAP
const FRONT := [Vector2(51.5,-12.8),Vector2(51.5,12.8),Vector2(54.5,-26.),Vector2(54.5,26.)]
const FILES := 8
const RANKS := 6
const BATTERIES := [Vector2(72.,-17.8),Vector2(72.,17.8),Vector2(75.,-28.2),Vector2(75.,28.2)]
const SERVICE := Vector2(12.,9.)
const WEST_TURN := Rect2(80,-12,16,16)
const EAST_TURN := Rect2(113,-12,16,16)

# 近墙横移、坡顶起跳、崖下会战、攻方正面、阵后横移、桥头整队。
const CLEAR_GROUND := [Rect2(8,-60,12,120),Rect2(18,RIDGE_Z-26.,32,21),
		Rect2(8,-33,74,66),Rect2(81,-44,13,88),Rect2(62,-42,27,8),Rect2(62,34,27,8),Rect2(40,-10,91,17),
		WEST_TURN,EAST_TURN,Rect2(115,-23,24,43),Rect2(128,-44,12,88)]

# 两侧靠墙时需穿过扶壁间的窄口。离开墙根后给车轮、牵引手和跟进队留出余量。
static func track(p: Vector2,r: float) -> bool:
	return p.x+r>=2.45 and p.x-r<=65. and absf(absf(p.y)-WALL_GAP)<=HALF_TRACK+r

static func reserved(p: Vector2,r: float) -> bool:
	if track(p,r):
		return true
	for area: Rect2 in CLEAR_GROUND:
		if area.grow(r).has_point(p):
			return true
	return false

static func working_ground(p: Vector2,r: float) -> bool:
	if track(p,r) or (p.x<65.+r and absf(p.y)<3.1+r):
		return true
	for center: Vector2 in BATTERIES:
		if Rect2(center-SERVICE*.5,SERVICE).grow(r).has_point(p):
			return true
	return false

static func bind_ground(material: ShaderMaterial) -> void:
	material.set_shader_parameter("ridge_z",RIDGE_Z)
	material.set_shader_parameter("siege_track",Vector2(WALL_GAP,LADDER_X))
	material.set_shader_parameter("gun_sites",Vector4(BATTERIES[1].x,BATTERIES[1].y,BATTERIES[3].x,BATTERIES[3].y))

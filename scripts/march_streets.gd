extends RefCounted
## 晴钟城的攻城切片。图纸以中央广场为原点，横轴朝东，纵轴指向城门。
## 转到战场后，图纸 (u,v) 对应世界 (CENTER_X+v, -u)。
const CENTER_X := -54.
const GATE_COURT := 35.
const FRONT := 39.
const NORTH := -40.
const BYPASS := 40.
const HALF_STREET := 6.
const HALF_TURN := 8.
const HALF_SQUARE := 13.
const END := 68.
const FRONT_END := 80.
const FOUNTAIN := Vector2(-15.7,-9.05)
const CLOCK := Vector2(0,-20.6)
const GUILD_DOOR := Vector2(-19.45,-13.65)
const CITY_BOUNDS := Rect2(-119.,-82.,118.,164.)

static func bind_ground(material: ShaderMaterial) -> void:
	material.set_shader_parameter("town_axes",Vector4(CENTER_X,FRONT,NORTH,BYPASS))
	material.set_shader_parameter("town_courts",Vector4(GATE_COURT,HALF_SQUARE,HALF_TURN,END))
	material.set_shader_parameter("town_front_end",FRONT_END)

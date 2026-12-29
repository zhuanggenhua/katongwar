class_name TroopStats
extends Resource

enum Role { GUARD, SPEAR, ARCHER, RAIDER }
enum Mobility { INFANTRY, CAVALRY }
@export var title: String = ""
@export var role: Role = Role.GUARD
@export var health: float = 100.0
@export var damage: float = 12.0
@export var speed: float = 80.0
@export var reach: float = 40.0
@export var shield: float = 40.0
@export_range(0.0, 1.0) var training: float = 0.75
@export var visual_scene: PackedScene

@export_group("原野机动")
## 与武器、职业分开。改回步兵即恢复步兵速度与近战队形。
@export var mobility: Mobility = Mobility.INFANTRY
## 仅骑兵使用。原野速度以米计，不使用其他玩法的像素速度 speed。
@export_range(1.0, 2.5, 0.05) var mounted_speed_ratio: float = 1.5

## 骑兵在侧击令下的助跑净距（肩距）、缠斗时间（秒）及重整所需主体比例。
@export_range(2., 10., .5) var mounted_runup: float = 4.
@export_range(.5, 5., .25) var mounted_melee_seconds: float = 1.5
@export_range(.5, 1., .05) var mounted_reform_share: float = .75

@export_group("东门阵线")
## 同体型步兵共用紧密阵距。x 为列距，y 为排距。仅不同体型或明确的特殊队形覆盖。
@export var march_spacing: Vector2 = Vector2(31.5, 31.5)
## 地面动作占地，只保护主体，武器及阴影可交叠。
@export_range(1.0, 26.0, 0.25) var march_radius: float = 15.75
## 相对惯性只改变挤压分摊和震退，不改变伤害或接触距离。
@export_range(0.5, 4.0, 0.05) var body_mass: float = 1.0
@export_range(1.0, 3.0, 0.05) var brace_factor: float = 1.0
## 失去同列支撑或遭侧击后恢复局部稳定的速度，每秒恢复的比例。
@export_range(0.05, 1.0, 0.05) var cohesion_recovery: float = 0.25

func is_mounted() -> bool:
	return mobility == Mobility.CAVALRY

func field_pace(infantry_speed: float) -> float:
	return infantry_speed * mounted_speed_ratio if is_mounted() else infantry_speed

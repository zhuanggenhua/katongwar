class_name TroopStats
extends Resource

enum Role { GUARD, SPEAR, ARCHER, RAIDER }
@export var title: String = ""
@export var role: Role = Role.GUARD
@export var health: float = 100.0
@export var damage: float = 12.0
@export var speed: float = 80.0
@export var reach: float = 40.0
@export var shield: float = 40.0
@export_range(0.0, 1.0) var training: float = 0.75
@export var visual_scene: PackedScene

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

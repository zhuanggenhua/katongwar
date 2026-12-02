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

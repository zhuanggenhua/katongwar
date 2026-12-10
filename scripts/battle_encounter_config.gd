class_name BattleEncounterConfig
extends Resource

@export var battlefield_scene: PackedScene
@export_range(0, 1) var player_team: int = 0
## 每项包含 stats、count、health；空数组沿用默认编制。
@export var attacker_roster: Array[Dictionary] = []
@export var defender_roster: Array[Dictionary] = []
@export var has_siege_ram: bool = false

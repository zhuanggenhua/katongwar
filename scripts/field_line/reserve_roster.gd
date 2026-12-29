extends Resource
## 两军第二梯队各八个位置。键为沿阵线从负 Z 到正 Z 的下标，空位沿用本军兵种。
const COUNT := 8
@export var left: Dictionary[int, Full3dUnitProfile] = {}
@export var right: Dictionary[int, Full3dUnitProfile] = {}

func profile(team: int, slot: int, fallback: Full3dUnitProfile) -> Full3dUnitProfile:
	var kit := (left if team == 0 else right).get(slot) as Full3dUnitProfile
	return kit if kit != null else fallback

func valid() -> bool:
	for side: Dictionary in [left, right]:
		for slot: int in side:
			if slot < 0 or slot >= COUNT: return false
			var kit := side[slot] as Full3dUnitProfile
			if kit == null: continue
			if not kit.stats or not kit.stats.visual_scene or kit.attack_clips.is_empty(): return false
	return true

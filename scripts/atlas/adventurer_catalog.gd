extends Resource
## 种族、出身和个人天赋独立于现职。角色的开局配置只引用下列条目的键。
const ATTRIBUTES := ["力量","体质","敏捷","灵巧","智力","精神","魅力","统率","幸运"]
@export var baseline: Dictionary[String, int]
@export var races: Dictionary[String, Dictionary]
@export var origins: Dictionary[String, Dictionary]
@export var talents: Dictionary[String, Dictionary]
@export var skills: Dictionary[String, Dictionary]
@export var jobs: Dictionary[String, Dictionary]
@export var leader: Dictionary
@export var companion: Dictionary

## 公开出身不含剧情限定人物。召唤、旅居或转生本身都不是剧情授权。
func common_origins() -> Array[String]:
    var result: Array[String] = []
    for key: String in origins:
        if not origins[key].get("story_only", false): result.append(key)
    return result

func allows_job(origin: String, key: String) -> bool:
    return origins.has(origin) and jobs.has(key) and jobs[key].get("requires_origin", origin) == origin

func accepts(spec: Dictionary, story: bool = false) -> bool:
    for key: String in ["id", "name", "race", "origin", "talent", "world", "arrival"]:
        if not spec.get(key) is String or String(spec[key]).strip_edges().is_empty(): return false
    # 旧讨伐场景的前两位实名成员沿用原键。其余 guard_ 编号由普通兵展开时分配。
    if spec.id.begins_with("guard_") and spec.id not in ["guard_1","guard_2"]: return false
    if not races.has(spec.race) or not talents.has(spec.talent) or not origins.has(spec.origin): return false
    if not story and origins[spec.origin].get("story_only", false): return false
    if spec.arrival not in ["本土出生", "召唤", "穿越", "跨界", "转生"]: return false
    if not spec.get("learned", []) is Array: return false
    for key: Variant in spec.get("learned", []):
        if not key is String or not allows_job(spec.origin, key): return false
    return allows_job(spec.origin, origins[spec.origin].job)

func validate() -> bool:
    if baseline.size() != ATTRIBUTES.size() or not baseline.has_all(ATTRIBUTES): return false
    for group: Dictionary in [races, origins, talents, jobs]:
        for key: String in group:
            var entry: Dictionary = group[key]
            if key.is_empty() or String(entry.get("name", "")).is_empty(): return false
            if not entry.has("bonus") and not (group == talents and entry.has("impact_scale")): return false
            if not entry.get("bonus", {}) is Dictionary: return false
            for attr: String in entry.get("bonus", {}):
                if not baseline.has(attr) or not entry.bonus[attr] is int: return false
    for origin: String in origins:
        if not origins[origin].has("job") or not allows_job(origin, origins[origin].job): return false
    for job: String in jobs:
        if jobs[job].has("requires_origin") and not origins.has(jobs[job].requires_origin): return false
        if jobs[job].has("skill") and not skills.has(jobs[job].skill): return false
    for key: String in skills:
        var node: Dictionary = skills[key]
        if not node.has_all(["name","text","icon"]): return false
        if node.has("other") and not node.has("summary"): return false
        for link: String in ["requires","other"]:
            if node.has(link) and (node[link]==key or not skills.has(node[link])): return false
        if node.has("other") and skills[node.other].get("other") != key: return false
        if node.has("requires") and skills[node.requires].get("level",0) != 1: return false
    return accepts(leader) and accepts(companion) and leader.id == "guard_1" and companion.id == "guard_2"

extends RefCounted
## 草原共用的连续变焦。人数只影响开场位置，战中不追随减员。
const SQUAD := .34
const ARMY := .65

static func frame(lens: Camera3D, target: Vector3, yaw: float, zoom: float) -> void:
    var pull := smoothstep(SQUAD, 1., zoom)
    var near := smoothstep(0., SQUAD, zoom)
    var pitch := deg_to_rad(27. - near * 3. + pull * 38.)
    var distance := 16. + 6. * near + 14. * pull
    var angle := deg_to_rad(yaw)
    var aim := target + Vector3.UP * (1.25 + near * .95 - pull * 1.45)
    lens.global_position = aim + Vector3(sin(angle)*cos(pitch), sin(pitch), cos(angle)*cos(pitch)) * distance
    lens.look_at(aim)
    lens.fov = 30. + 17. * near + 9. * pull
    lens.environment.fog_depth_begin = distance + 4.
    lens.environment.fog_depth_end = distance + 62.

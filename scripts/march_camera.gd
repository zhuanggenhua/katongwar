extends RefCounted
## 东门与遭遇战共用透视投影。战斗视角提高俯角，让相邻排的头部和脚点错开。
const OVERVIEW_ZOOM := 1.24
const FLANK_ZOOM := .34
const FLANK_YAW := -14.
const FLANK_OFFSET := .8

static func frame(lens: Camera3D, air: Environment, target: Vector3, yaw: float, zoom: float, tactical: bool) -> void:
    var t := smoothstep(.34, 1., zoom)
    var pull := smoothstep(.14, .86, zoom)
    var pitch := deg_to_rad(31. + pull * 11. + t * 27.)
    var angle := deg_to_rad(yaw)
    var aim := target + Vector3.UP * lerpf(4.98, 0., t)
    var distance := 50. + 32. * pull + 39. * smoothstep(1., OVERVIEW_ZOOM, zoom)
    if tactical:
        pitch = deg_to_rad(48. + 23. * smoothstep(.10, .42, zoom))
        aim = target + Vector3.UP * .85
    air.fog_depth_begin = distance * .9
    air.fog_depth_end = distance * .9 + 95.
    lens.global_position = aim + Vector3(sin(angle)*cos(pitch), sin(pitch), cos(angle)*cos(pitch)) * distance
    lens.look_at(aim)
    lens.fov = lerpf(14., 21.2, minf(zoom/.14, 1.)) + 21.8 * pull

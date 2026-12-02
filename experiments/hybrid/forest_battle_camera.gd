class_name ForestBattleCamera
extends Camera3D

var ground: ForestGround3D
var focus: Vector2 = Vector2(0,38)
var orbit_yaw: float = deg_to_rad(-26.0)
var pitch: float = deg_to_rad(58.0)
var distance: float = 18.45

func bind(surface: ForestGround3D) -> void:
    ground = surface
    refresh()

func refresh() -> void:
    var target: Vector3 = Vector3(focus.x,53,focus.y)*ForestGround3D.UNIT
    var offset: Vector3 = Vector3(sin(orbit_yaw)*cos(pitch),sin(pitch),cos(orbit_yaw)*cos(pitch))*distance
    position = target + offset
    look_at(target)

func zoom(step: float) -> void:
    distance = clampf(distance*step,8.2,28.0)
    refresh()

func orbit(relative: Vector2) -> void:
    orbit_yaw = wrapf(orbit_yaw-relative.x*0.007,-PI,PI)
    pitch = clampf(pitch-relative.y*0.005,deg_to_rad(36.0),deg_to_rad(73.0))
    refresh()

func pan(axes: Vector2,delta: float) -> void:
    var heading: Vector2 = Vector2(sin(orbit_yaw),cos(orbit_yaw))
    focus += (Vector2(heading.y,-heading.x)*axes.x+heading*axes.y)*delta*distance*28.0
    focus = focus.clamp(Vector2(-713,-540),Vector2(713,540))
    refresh()

func project_ground(point: Vector2, lift: float = 0.0) -> Vector2:
    return unproject_position(ground.world_point(point,lift))

func screen_torso(soldier: LegionSoldier) -> Vector2:
    return unproject_position(ground.world_point(soldier.position,0.026)+basis.y*0.32)

func pick_ground(screen: Vector2) -> Vector2:
    var source: Vector3 = project_ray_origin(screen)
    var ray: Vector3 = project_ray_normal(screen)
    var high: float = (0.62-source.y)/ray.y
    var low: float = -source.y/ray.y
    for step: int in 13:
        var middle: float = (high+low)*0.5
        var point: Vector3 = source + ray*middle
        if point.y > ground.height_at(ground.flat(point)):
            high = middle
        else:
            low = middle
    return ground.flat(source+ray*(high+low)*0.5)
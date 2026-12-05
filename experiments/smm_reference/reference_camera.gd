class_name SmmReferenceCamera
extends Full3dCamera
## 根据指定游戏实录的近大远小重新拟合；不把拟合值声称为作者源码参数。

@export var orbit_distance: float = 28.0

func _ready() -> void:
    super._ready()
    projection = Camera3D.PROJECTION_PERSPECTIVE
    sync_pose()

func sync_pose() -> void:
    focus.x = clampf(focus.x,bounds.position.x,bounds.end.x)
    focus.z = clampf(focus.z,bounds.position.y,bounds.end.y)
    var pitch: float = deg_to_rad(pitch_degrees)
    position = focus+Vector3(0.0,sin(pitch),cos(pitch)).rotated(Vector3.UP,deg_to_rad(yaw_degrees))*orbit_distance
    look_at(focus,Vector3.UP)

func plane_point(screen: Vector2) -> Vector3:
    var hit: Dictionary = ray_hit(screen,1)
    return hit["position"] as Vector3 if not hit.is_empty() else super.plane_point(screen)

func zoom_value() -> float:
    return orbit_distance

func apply_zoom(value: float) -> void:
    orbit_distance = clampf(value,zoom_min,zoom_max)

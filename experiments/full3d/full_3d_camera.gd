class_name Full3dCamera
extends Camera3D
## 镜头与世界点投影独立于战斗时钟；暂停下令时仍可平移、旋转与缩放。

@export var focus: Vector3 = Vector3(2.0,0.0,0.0)
@export var yaw_degrees: float = 35.0
@export_range(25.0,75.0) var pitch_degrees: float = 52.0
@export var zoom_min: float = 16.0
@export var zoom_max: float = 75.0
@export var pan_speed: float = 0.65
@export var bounds: Rect2 = Rect2(-60,-36,120,72)

var _rotating: bool = false
var _initial_focus: Vector3
var _initial_size: float
var _initial_yaw: float
var _initial_pitch: float

func _ready() -> void:
    projection = PROJECTION_ORTHOGONAL
    _initial_focus = focus
    _initial_size = zoom_value()
    _initial_yaw = yaw_degrees
    _initial_pitch = pitch_degrees
    sync_pose()

func _process(_delta: float) -> void:
    if not DisplayServer.window_is_focused():
        return
    var delta: float = minf(get_process_delta_time()/maxf(Engine.time_scale,0.01),0.05)
    var axis: Vector2 = Vector2(float(Input.is_physical_key_pressed(KEY_D))-float(Input.is_physical_key_pressed(KEY_A)),float(Input.is_physical_key_pressed(KEY_S))-float(Input.is_physical_key_pressed(KEY_W)))
    if not axis.is_zero_approx():
        var right: Vector3 = global_basis.x
        var forward: Vector3 = Vector3(global_basis.z.x,0.0,global_basis.z.z).normalized()
        focus += (right*axis.x+forward*axis.y).normalized()*zoom_value()*pan_speed*delta
        sync_pose()

func _unhandled_input(event: InputEvent) -> void:
    if not DisplayServer.window_is_focused() and event.device != 99:
        return
    if event is InputEventMouseButton:
        var button: InputEventMouseButton = event as InputEventMouseButton
        if button.button_index == MOUSE_BUTTON_MIDDLE:
            _rotating = button.pressed
        elif button.pressed and button.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
            var previous: Vector3 = plane_point(button.position)
            apply_zoom(zoom_value()*(0.88 if button.button_index == MOUSE_BUTTON_WHEEL_UP else 1.13636))
            sync_pose()
            var current: Vector3 = plane_point(button.position)
            if previous.is_finite() and current.is_finite():
                focus += previous-current
                sync_pose()
    elif event is InputEventMouseMotion and _rotating:
        yaw_degrees -= (event as InputEventMouseMotion).relative.x*0.30
        pitch_degrees = clampf(pitch_degrees+(event as InputEventMouseMotion).relative.y*0.20,25.0,75.0)
        sync_pose()
    elif event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_HOME:
        reset_view()

func _input(event: InputEvent) -> void:
    if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_MIDDLE and not event.pressed:
        _rotating = false

func _notification(what: int) -> void:
    if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
        _rotating = false

func reset_view() -> void:
    focus = _initial_focus
    apply_zoom(_initial_size)
    yaw_degrees = _initial_yaw
    pitch_degrees = _initial_pitch
    sync_pose()

func sync_pose() -> void:
    focus.x = clampf(focus.x,bounds.position.x,bounds.end.x)
    focus.z = clampf(focus.z,bounds.position.y,bounds.end.y)
    var pitch: float = deg_to_rad(pitch_degrees)
    position = focus+Vector3(0.0,sin(pitch),cos(pitch)).rotated(Vector3.UP,deg_to_rad(yaw_degrees))*90.0
    look_at(focus,Vector3.UP)

func zoom_value() -> float:
    return size

func apply_zoom(value: float) -> void:
    size = clampf(value,zoom_min,zoom_max)

func plane_point(screen: Vector2) -> Vector3:
    var hit: Variant = Plane(Vector3.UP,0.0).intersects_ray(project_ray_origin(screen),project_ray_normal(screen))
    return hit as Vector3 if hit != null else Vector3.INF

func ray_hit(screen: Vector2,mask: int = 1) -> Dictionary:
    var origin: Vector3 = project_ray_origin(screen)
    var query: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(origin,origin+project_ray_normal(screen)*300.0,mask)
    return get_world_3d().direct_space_state.intersect_ray(query)

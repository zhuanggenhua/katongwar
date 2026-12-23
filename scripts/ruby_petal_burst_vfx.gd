class_name RubyPetalBurstVFX
extends Node2D
## 已取得的源红螺旋与软件渲染尾迹；新旧突进共用，新版叠加独立的花瓣尾流。

@export var source_timing: Animation
@export var spiral_frames: SpriteFrames
@export var trail_frames: SpriteFrames

@onready var spiral: Sprite2D = $Spiral
@onready var trail: Sprite2D = $Trail
@onready var source_spiral_y: float = $Spiral.position.y

# Shared horizontal axis of the three spiral textures, in source pixels.
const SPIRAL_AXIS_Y := 150.0

func _ready() -> void:
    assert(source_timing != null and spiral_frames != null and trail_frames != null,
        "Petal Burst特效必须绑定动作时序与已核源帧")

func start_seconds() -> float:
    return float(source_timing.get_meta(&"spiral_start_tick")) / float(source_timing.get_meta(&"source_fps"))

func duration() -> float:
    var ticks: float = 0.0
    for index: int in spiral_frames.get_frame_count(&"default"):
        ticks += spiral_frames.get_frame_duration(&"default", index)
    return ticks / spiral_frames.get_animation_speed(&"default")

func sample(seconds: float, motion: RubyPetalBurst = null) -> void:
    var tick := snappedf(seconds * float(source_timing.get_meta(&"source_fps")), 0.0001)
    $Wind.sample(tick, motion)
    var age: float = seconds - start_seconds()
    var spiral_index: int = _frame_at(spiral_frames, age)
    var trail_index: int = _frame_at(trail_frames, age)
    var uses_burst_layers := motion == null or motion.is_flow()
    spiral.visible = uses_burst_layers and spiral_index >= 0
    trail.visible = uses_burst_layers and trail_index >= 0
    visible = spiral.visible or trail.visible or $Wind.visible
    if spiral.visible:
        spiral.texture = spiral_frames.get_frame_texture(&"default", spiral_index)
        spiral.position.y = source_spiral_y
        if motion != null and motion.is_flow():
            var body_center := motion.chest.global_position.lerp(motion.head.global_position, 0.5)
            spiral.position.y = to_local(body_center).y - (spiral.offset.y + SPIRAL_AXIS_Y) * spiral.scale.y
    if trail.visible:
        trail.texture = trail_frames.get_frame_texture(&"default", trail_index)

func _frame_at(frames: SpriteFrames, seconds: float) -> int:
    if seconds < -0.000001:
        return -1
    var tick: float = maxf(0.0, seconds) * frames.get_animation_speed(&"default") + 0.00001
    var end_tick: float = 0.0
    for index: int in frames.get_frame_count(&"default"):
        end_tick += frames.get_frame_duration(&"default", index)
        if tick < end_tick:
            return index
    return -1

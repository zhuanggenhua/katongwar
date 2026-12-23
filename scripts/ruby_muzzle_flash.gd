class_name RubyMuzzleFlash
extends Node2D
## 源模型软件渲染的八帧枪口闪光；射击时刻和挂点由动作控制器提供。

const FPS: float = 60.0
const FRAMES: Array[Texture2D] = [
    preload("res://assets/vfx/ruby_muzzle/muzzle_00.png"),
    preload("res://assets/vfx/ruby_muzzle/muzzle_01.png"),
    preload("res://assets/vfx/ruby_muzzle/muzzle_02.png"),
    preload("res://assets/vfx/ruby_muzzle/muzzle_03.png"),
    preload("res://assets/vfx/ruby_muzzle/muzzle_04.png"),
    preload("res://assets/vfx/ruby_muzzle/muzzle_05.png"),
    preload("res://assets/vfx/ruby_muzzle/muzzle_06.png"),
    preload("res://assets/vfx/ruby_muzzle/muzzle_07.png"),
]

@onready var sprite: Sprite2D = $Flash

func sample(seconds: float, shot_times: PackedFloat32Array, muzzle: Transform2D) -> void:
    var elapsed: float = -1.0
    for shot: float in shot_times:
        if seconds + 0.000001 >= shot:
            elapsed = maxf(0.0, seconds - shot)
    var frame: int = int(floor(elapsed * FPS + 0.00001))
    visible = elapsed >= 0.0 and frame < FRAMES.size()
    if not visible:
        return
    global_transform = muzzle
    sprite.texture = FRAMES[frame]

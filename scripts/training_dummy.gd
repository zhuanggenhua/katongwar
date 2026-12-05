class_name TrainingDummy
extends Node2D
## 训练假人记录伤害，沿原分件播放共享的新Hit和原命中草屑。

const IMPACT_DURATION: float = 0.18

var hits: int = 0
var total_damage: float = 0.0
var hit_elapsed: float = 0.0

@onready var animation: AnimationPlayer = $AnimationPlayer
@onready var hit_reaction: Animation = animation.get_animation(LegionSoldier.HIT_REACTION_CLIP)
@onready var visual: Node2D = $Visual
@onready var body: Sprite2D = $Visual/Body
@onready var head: Sprite2D = $Visual/Body/Head
@onready var impact: Sprite2D = $Impact

func _ready() -> void:
    hit_elapsed = hit_reaction.length
    animation.play(&"RESET")
    animation.advance(0.0)
    animation.play(&"Idle")
    animation.advance(0.0)

func face_toward(point: Vector2) -> void:
    # 只翻转原Visual层，不旋转角色，也不改变剑盾、受击特效的挂点。
    var direction: float = point.x - position.x
    if not is_zero_approx(direction):
        visual.scale.x = absf(visual.scale.x) * signf(direction)

func receive_hit(amount: float, source: Vector2) -> void:
    face_toward(source)
    hits += 1
    total_damage += amount
    hit_elapsed = 0.0
    # 与正式士兵切换动作一致，先清除待机呼吸遗留的缩放及旧部件姿势。
    animation.play(&"RESET")
    animation.advance(0.0)
    animation.play(LegionSoldier.HIT_REACTION_CLIP)
    animation.seek(0.0, true)
    var toward_source: Vector2 = position.direction_to(source)
    var chest: Vector2 = body.global_position.lerp(head.global_position, 0.35)
    impact.position = to_local(chest) + 5.0 * toward_source
    impact.flip_h = toward_source.x > 0.0
    _show_hit()

func step_visual(delta: float) -> void:
    if hit_elapsed >= hit_reaction.length:
        animation.advance(delta)
        return
    var hit_step: float = minf(delta, hit_reaction.length - hit_elapsed)
    hit_elapsed = minf(hit_elapsed + delta, hit_reaction.length)
    animation.advance(hit_step)
    _show_hit()
    if hit_elapsed >= hit_reaction.length:
        animation.play(&"Idle")
        animation.advance(delta - hit_step)

func _show_hit() -> void:
    var progress: float = minf(hit_elapsed / IMPACT_DURATION, 1.0)
    impact.visible = progress < 1.0
    impact.modulate.a = 1.0 - progress
    if impact.visible:
        var frames: int = impact.hframes * impact.vframes
        impact.frame = mini(floori(progress * frames), frames - 1)

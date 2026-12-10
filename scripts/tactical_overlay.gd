class_name LegionTacticalOverlay
extends Node2D
## 战场上层只绘制箭矢与命中表现。
const TOWER_ARROW: Texture2D = preload("res://assets/world/props/Tower_Top_Arrow_01.png")
const HIT_DURATION: float = 0.16
const IMPACT_OFFSET: Vector2 = Vector2(0, -23)

class AttackEffect:
    var origin: Vector2
    var target: Vector2
    var duration: float
    var remaining: float
    var ranged: bool
    var blocked: bool = false
    var from_tower: bool = false

    func _init(from: Vector2, to: Vector2, lifetime: float, is_ranged: bool) -> void:
        origin = from
        target = to
        duration = lifetime
        remaining = lifetime
        ranged = is_ranged

var _effects: Array[AttackEffect] = []

func show_arrow(origin: Vector2, target: Vector2, flight_time: float, from_tower: bool) -> void:
    var effect: AttackEffect = AttackEffect.new(origin, target, flight_time, true)
    effect.from_tower = from_tower
    _effects.append(effect)

func show_hit(source: Vector2, impact: Vector2, blocked: bool) -> void:
    var effect: AttackEffect = AttackEffect.new(source + IMPACT_OFFSET, impact + IMPACT_OFFSET, HIT_DURATION, false)
    effect.blocked = blocked
    _effects.append(effect)

func advance_effects(delta: float) -> void:
    for index: int in range(_effects.size() - 1, -1, -1):
        var effect: AttackEffect = _effects[index]
        effect.remaining -= delta
        if effect.remaining <= 0.0:
            _effects.remove_at(index)

func _process(_delta: float) -> void:queue_redraw()

func _draw() -> void:
    for effect: AttackEffect in _effects:
        var from: Vector2 = effect.origin
        var to: Vector2 = effect.target
        var progress: float = 1.0 - effect.remaining / effect.duration
        if effect.ranged:
            var arrow: Vector2 = from.lerp(to,progress)+Vector2(0,-sin(progress*PI)*45)
            if effect.from_tower:
                var tangent: Vector2 = to-from+Vector2(0,-PI*45.0*cos(progress*PI))
                draw_set_transform(arrow,tangent.angle()-PI/2.0)
                draw_texture_rect(TOWER_ARROW,Rect2(-4,-18,8,36),false)
                draw_set_transform(Vector2.ZERO)
            else:
                draw_line(arrow,arrow-from.direction_to(to)*19,Color("fff0ba"),2.5,true)
        else:
            draw_arc(to,14,progress*PI,progress*PI+PI*0.8,10,Color("d1f7ff") if effect.blocked else Color("ffdc98"),3,true)
            if progress<0.55:
                for i: int in range(4):
                    var direction: Vector2 = Vector2.from_angle(float(i)*TAU/4.0+0.3)
                    draw_line(to+direction*8.0,to+direction*(12.0+progress*28.0),Color("fff0be"),2.0,true)

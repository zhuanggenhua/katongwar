class_name LegionTacticalOverlay
extends Node2D
## World-space tactical information stays above art, while ground orders stay below it.
const UI_FONT: Font = preload("res://assets/fonts/ui.ttc")
const TOWER_ARROW: Texture2D = preload("res://assets/world/Tower_Top_Arrow_01.png")
const ROLE_NAMES: Array[String] = ["盾", "枪", "弓", "斧"]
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

@onready var battle: LegionBattle = get_parent()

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
    if battle == null:return
    for r: LegionRegiment in battle.regiments:
        if r.withdrawn or r.living_count()<=0:continue
        var color: Color = Color("75dcef") if r.team==0 else Color("f6ab87")
        if r.routing:color = Color("eee9d7")
        var p: Vector2 = r.center+Vector2(0,-112)
        draw_line(p+Vector2(0,20),p+Vector2(0,32),Color(color,0.8),1.5,true)
        draw_rect(Rect2(p+Vector2(-29,-20),Vector2(58,27)),Color(0.06,0.12,0.11,0.87))
        draw_string(UI_FONT,p+Vector2(-24,0),"%s %d" % [ROLE_NAMES[r.stats.role],r.living_count()],HORIZONTAL_ALIGNMENT_LEFT,-1,18,color)
        draw_rect(Rect2(p+Vector2(-29,8),Vector2(58,4)),Color("27382e"))
        draw_rect(Rect2(p+Vector2(-29,8),Vector2(58*r.morale/100.0,4)),color)
        if r.selected:draw_rect(Rect2(p+Vector2(-31,-22),Vector2(62,37)),color,false,1.5)
        if r.routing:
            draw_polygon(PackedVector2Array([p+Vector2(30,-23),p+Vector2(48,-18),p+Vector2(30,-10)]),PackedColorArray([Color.WHITE]))
    for tower in battle.arrow_towers:
        if tower.group == null:
            continue
        var count: int = tower.occupied_slots()
        var text: String = "下塔" if tower.departing else ("登塔" if count == 0 else "驻守 %d/%d" % [count,tower.CAPACITY])
        var anchor: Vector2 = tower.position + Vector2(-45,-225)
        draw_rect(Rect2(anchor-Vector2(5,17),Vector2(90,23)),Color(0.06,0.12,0.11,0.89))
        draw_string(UI_FONT,anchor,text,HORIZONTAL_ALIGNMENT_LEFT,-1,16,Color("f5edda"))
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

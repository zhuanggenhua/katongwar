extends Node2D

const FONT: Font = preload("res://assets/fonts/ui.ttc")
const ALLY: Color = Color("85efff")
const ENEMY: Color = Color("ffc0a0")
const ORDER: Color = Color("ffe39d")

@onready var battle: ForestBattle3D = get_parent().get_parent()

func _draw() -> void:
    if not is_instance_valid(battle):
        return
    for regiment: LegionRegiment in battle.regiments:
        if regiment.withdrawn or regiment.living_count()==0:
            continue
        var color: Color = ALLY if regiment.team==0 else ENEMY
        if regiment.routing:
            color = Color.WHITE
        for soldier: LegionSoldier in regiment.soldiers:
            if soldier.alive:
                _ring(soldier.position,Color(color,0.92 if regiment.selected else 0.44),11.0)
        if regiment.selected:
            _formation(regiment.center,regiment.facing,regiment.actual_columns(),regiment.living_count(),color)
            var last: Vector2 = _screen(regiment.center)
            for front: Vector2 in regiment.path:
                var next: Vector2 = _screen(front)
                draw_dashed_line(last,next,Color(ALLY,0.73),2.0,9.0,true)
                last = next
        _badge(regiment,color)
    for shot: ForestBattle3D.ShotFlight in battle.shots:
        var start: Vector3 = battle.ground.world_point(shot.origin, 0.45)
        var finish: Vector3 = battle.ground.world_point(shot.destination, 0.36)
        var t: float = clampf((battle.effect_clock - shot.begin) / ForestBattle3D.ARROW_FLIGHT_TIME, 0.0, 1.0)
        var tail_time: float = maxf(0.0,t-0.12)
        var tip: Vector2 = battle.camera.unproject_position(start.lerp(finish,t)+Vector3.UP*sin(t*PI)*0.53)
        var tail: Vector2 = battle.camera.unproject_position(start.lerp(finish,tail_time)+Vector3.UP*sin(tail_time*PI)*0.53)
        draw_line(tip,tail,ORDER,2.2,true)
    if battle.selection_drag:
        var area: Rect2 = Rect2(battle.drag_screen,battle.pointer-battle.drag_screen).abs()
        draw_rect(area,Color(ALLY,0.10))
        draw_rect(area,ALLY,false,1.4)
    if battle.order_drag:
        var selection: Array[LegionRegiment] = battle.selected_regiments()
        var orders: Array[LegionCommand] = battle.preview_orders()
        for index: int in orders.size():
            var order: LegionCommand = orders[index]
            var count: int = selection[index].living_count()
            _formation(order.point,order.front,order.columns,count,ORDER)
            for slot: int in count:
                var point: Vector2 = order.point+FormationPlanner.offset(slot,order.columns,count,order.front)
                _ring(point,ORDER if battle.ground.walkable(point) else ENEMY,8.0)
    if battle.effect_clock<battle.banner_until:
        var text_size: Vector2 = FONT.get_string_size(battle.banner,HORIZONTAL_ALIGNMENT_LEFT,-1,21)
        var origin: Vector2 = Vector2((get_viewport_rect().size.x-text_size.x)*0.5,114)
        draw_rect(Rect2(origin-Vector2(13,24),Vector2(text_size.x+26,35)),Color(0.042,0.085,0.09,0.86))
        draw_string(FONT,origin,battle.banner,HORIZONTAL_ALIGNMENT_LEFT,-1,21,ORDER)

func _badge(regiment: LegionRegiment,color: Color) -> void:
    var anchor: Vector2 = _screen(regiment.center,0.82)+Vector2(0,-22)
    draw_line(anchor+Vector2(0,8),anchor+Vector2(0,18),Color(color,0.8),1.6,true)
    draw_rect(Rect2(anchor-Vector2(29,18),Vector2(58,27)),Color(0.041,0.09,0.1,0.91))
    if regiment.selected:
        draw_rect(Rect2(anchor-Vector2(30,19),Vector2(60,29)),color,false,1.5)
    draw_string(FONT,anchor-Vector2(24,1),"%s %d" % [ForestBattle3D.ROLE_NAMES[regiment.stats.role],regiment.living_count()],HORIZONTAL_ALIGNMENT_LEFT,-1,15,color)
    draw_rect(Rect2(anchor+Vector2(-26,4),Vector2(52*regiment.morale/100.0,3)),color)

func _formation(point: Vector2,front: Vector2,columns: int,count: int,color: Color) -> void:
    var depth: Vector2 = front * (16.0*ceilf(float(count)/float(columns)))
    var side: Vector2 = front.orthogonal()*float(columns)*19.0
    var frame: PackedVector2Array = PackedVector2Array([_screen(point+depth+side),_screen(point+depth-side),_screen(point-depth-side),_screen(point-depth+side)])
    draw_colored_polygon(frame,Color(color,0.071))
    frame.append(frame[0])
    draw_polyline(frame,color,1.7,true)
    var tip: Vector2 = point+depth+front*33.0
    var base: Vector2 = tip-front*15.0
    var wing: Vector2 = front.orthogonal()*8.0
    draw_line(_screen(point+depth),_screen(tip),color,2.0,true)
    draw_colored_polygon(PackedVector2Array([_screen(tip),_screen(base+wing),_screen(base-wing)]),color)

func _ring(point: Vector2,color: Color,radius: float) -> void:
    var nodes: PackedVector2Array
    for index: int in range(13):
        nodes.append(_screen(point+Vector2.from_angle(float(index)*TAU/12.0)*radius))
    draw_polyline(nodes,color,1.35,true)

func _screen(point: Vector2,height: float = 0.018) -> Vector2:
    return battle.camera.project_ground(point,height)
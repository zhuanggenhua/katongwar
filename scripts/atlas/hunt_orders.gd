extends Node2D
## 仅画目标、当前鼠标落点和命中反馈。世界坐标由战场镜头每帧投影。
const INK := Color("183938b0")
const LIGHT := Color("fffacc")
const ORDER := Color("ffdc75")
var cursor := Vector2.INF
var destination := Vector2.INF
var origin := Vector2.ZERO
var _depth := 1.

class Flash:
    var point: Vector2
    var screen: Vector2
    var age := 0.
    var blocked: bool

var _flashes: Array[Flash] = []

func impact(at: Vector2, blocked: bool) -> void:
    var spark := Flash.new()
    spark.point = at
    spark.blocked = blocked
    _flashes.append(spark)

func advance(delta: float, project: Callable) -> void:
    if _flashes.is_empty(): return
    for i in range(_flashes.size() - 1, -1, -1):
        var flash := _flashes[i]
        flash.age += delta
        if flash.age >= .16: _flashes.remove_at(i)
        else: flash.screen = project.call(flash.point, .84)
    queue_redraw()

func sync(start: Vector2, goal: Vector2, hover: Vector2, depth: float) -> void:
    if cursor == hover and destination == goal and _depth == depth and (not goal.is_finite() or start == origin):
        return
    cursor = hover
    origin = start
    destination = goal
    _depth = depth
    queue_redraw()

func _draw() -> void:
    for flash in _flashes:
        var t := flash.age / .16
        var color := Color("fff8c7" if flash.blocked else "ffb766")
        color.a = 1. - t
        for i in 5:
            var n := Vector2.from_angle(i * TAU / 5. + flash.point.x)
            draw_line(flash.screen + n * (2. + 12.*t), flash.screen + n * (10. + 9.*t), color, 2.5, true)
    if cursor.is_finite():
        _ring(cursor, 12.0, Color(LIGHT, .87))
    if destination.is_finite():
        var span := origin.distance_to(destination)
        var dir := origin.direction_to(destination)
        if span > 52.0:
            for i in range(22, int(span) - 20, 15):
                var p := origin + dir * i
                draw_circle(p, 3.5, INK, true, -1., true)
                draw_circle(p, 2.0, LIGHT, true, -1., true)
        _ring(destination, 21.0, ORDER)
        draw_circle(destination, 5.0, INK)
        draw_circle(destination, 3.5, ORDER)

func _ring(point: Vector2, radius: float, tint: Color) -> void:
    draw_set_transform(point, 0, Vector2(1., _depth))
    draw_arc(Vector2.ZERO, radius, 0., TAU, 40, INK, 5., true)
    draw_arc(Vector2.ZERO, radius, 0., TAU, 40, tint, 2.5, true)
    draw_set_transform(Vector2.ZERO)

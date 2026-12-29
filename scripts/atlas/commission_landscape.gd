@tool
extends Control
## 任务纸上的河谷插画。共用山形，按委托切换时段、地标和近景。

const FROG: Texture2D = preload("res://assets/characters/valley_frog/Body.png")
const SAILS: Texture2D = preload("res://assets/world/buildings/Windmill_Wing_01.png")
const PAPER: Vector2 = Vector2(400, 178)

@export var delivery: bool = false:
    set(value):
        if value != delivery:
            delivery = value
            queue_redraw()

var _fit: Vector2

func _ready() -> void:
    mouse_filter = Control.MOUSE_FILTER_IGNORE
    clip_contents = true
    resized.connect(queue_redraw)
    queue_redraw()

func _draw() -> void:
    if size.x <= 0 or size.y <= 0: return
    _fit = size / PAPER
    draw_set_transform(Vector2.ZERO, 0., _fit)
    # 羊皮纸上的套色木刻。只印图形，纸色和折痕由实物表面提供。
    var ink:=Color("563827")
    var lake:=Color("996e49")
    for i in 9:
        var x:=23.+i*10.
        var y:=134.+i*3.6
        draw_line(Vector2(x,y),Vector2(400.-x+16.*sin(i*2.),y),lake,1.2,true)
    for side in [-1,1]:
        draw_set_transform(Vector2(400. if side==1 else 0.,0.)*_fit,0.,_fit*Vector2(-side,1.))
        for i in 6:
            var foot:=Vector2(40+i*9,142-i*2)
            var tip:=foot+Vector2(-16+5*sin(i*2.),-53.+26.*sin(i*1.3))
            draw_line(foot,tip,ink,1.8,true)
            if delivery:
                for k in 5:
                    var mid:=tip.lerp(foot,.085*k)
                    draw_line(mid,mid+Vector2(-6,-6),lake,4.,true)
                    draw_line(mid,mid+Vector2(3,-9),lake,4.,true)
            elif i%2==0:
                draw_line(tip,tip+Vector2(-4,-14),ink,5.,true)
            draw_colored_polygon([foot,foot+Vector2(-18,-35),foot+Vector2(-6,-21)],ink)
    if delivery:
        draw_set_transform(Vector2(-60,2)*_fit,0.,_fit)
        _windmill()
    else:
        draw_set_transform(Vector2.ZERO,0.,_fit)
        _portrait(FROG, Vector2(202,79), 279.)
    draw_set_transform(Vector2.ZERO)

# 轮廓坐标以 400 × 178 的任务纸为基准，每两个数字为一个顶点。
func _shape(tint: Color, xy: Array[int]) -> void:
    var path: PackedVector2Array = PackedVector2Array()
    for i: int in range(0, xy.size(), 2):
        path.append(Vector2(xy[i], xy[i + 1]))
    draw_colored_polygon(path, tint)

func _portrait(art: Texture2D, at: Vector2, width: float, angle: float = 0.) -> void:
    var extent: Vector2 = art.get_size() * (width * minf(_fit.x, _fit.y) / art.get_width())
    draw_set_transform(at * _fit, angle)
    draw_texture_rect(art, Rect2(-extent * .5, extent), false)
    draw_set_transform(Vector2.ZERO, 0., _fit)

func _windmill() -> void:
    # 麦风磨坊的红顶、三道木箍与左侧矮屋沿用 settlements.gd 中的地标。
    _shape(Color("ffe1a0"), [183,106, 209,91, 241,106, 241,131, 183,131])
    _shape(Color("8f392e"), [174,108, 199,84, 229,84, 244,109, 216,109, 198,93, 183,108])
    _shape(Color("ef6841"), [174,106, 198,82, 227,82, 240,102, 214,102, 198,89, 181,106])
    draw_rect(Rect2(192,110,11,13), Color("684136"))
    _shape(Color("693530"), [237,49, 285,49, 300,134, 223,134])
    _shape(Color("ffefc6"), [239,51, 283,51, 297,132, 226,132])
    _shape(Color("d5a478"), [265,52, 283,51, 297,132, 271,132])
    for y: float in [55,76,125]:
        var half: float = 25. + (y - 55.) * .16
        draw_rect(Rect2(261-half, y, 2.*half, 4), Color("783d2b"))
    _shape(Color("793533"), [220,55, 260,13, 302,55, 274,59, 248,59])
    _shape(Color("d7472e"), [226,52, 260,16, 295,52, 264,55])
    _shape(Color("ff8343"), [226,52, 260,16, 251,54])
    _shape(Color("ac3429"), [260,16, 295,52, 277,54])
    for x: float in [246,269]:
        draw_rect(Rect2(x,89,7,12), Color("563c39"))
    draw_rect(Rect2(248,106,18,28), Color("693530"))
    draw_rect(Rect2(250,108,13,26), Color("aa5831"))
    draw_circle(Vector2(259,122), 1.6, Color("ffe098"))
    _portrait(SAILS, Vector2(199,69), 126., .45)

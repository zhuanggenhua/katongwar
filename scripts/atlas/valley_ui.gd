extends RefCounted
## 晴钟旅程共用的原包图标和九切。色彩交给界面状态，纹理和轮廓统一由 Theme 提供。
const ART: Theme = preload("res://data/valley_ui.tres")
const INK := Color("073e43")
const TEAL := Color("0c5556")
const CREAM := Color("fff4d9")
const HONEY := Color("ffca39")
const MINT := Color("67e6b0")

static func health_text(hp: float) -> String:
    if hp <= 0.: return "0"
    return "<0.01" if hp < .01 else String.num(hp,2).trim_suffix(".0")

static func icon(canvas: CanvasItem, key: String, box: Rect2, tint := Color.WHITE) -> void:
    var tex := ART.get_icon(key, &"Valley")
    var extent := tex.get_size()
    extent *= minf(box.size.x/extent.x, box.size.y/extent.y)
    canvas.draw_texture_rect(tex, Rect2(box.get_center()-extent*.5,extent),false,tint)

static func patch(canvas: CanvasItem, key: String, rect: Rect2, tint: Color, border := 12.) -> void:
    if not rect.has_area(): return
    var texture := ART.get_icon(key,&"Valley")
    var margin := Vector2.ONE * minf(border,minf(rect.size.x,rect.size.y)*.49)
    RenderingServer.canvas_item_add_nine_patch(canvas.get_canvas_item(),rect,Rect2(Vector2.ZERO,texture.get_size()),
        texture.get_rid(),margin,margin,RenderingServer.NINE_PATCH_STRETCH,RenderingServer.NINE_PATCH_STRETCH,true,tint)

static func panel(canvas: CanvasItem, box: Rect2, fill: Color, edge: Color) -> void:
    if box.size.y>=70 and box.size.x>=180:
        patch(canvas,"card",box,fill,24.)
        patch(canvas,"rim",box,edge,24.)
        return
    patch(canvas,"panel",box,fill)
    patch(canvas,"edge",box,edge)

static func button(canvas: CanvasItem, box: Rect2, fill: Color, hot: bool) -> void:
    if hot: box = Rect2(box.position-Vector2(0,2),box.size)
    patch(canvas,"panel",Rect2(box.position+Vector2(0,3),box.size),Color("05283166"))
    patch(canvas,"button",box,fill.lightened(.13) if hot else fill,19.)
    patch(canvas,"edge",box.grow(-4.),Color(1,1,1,.38 if hot else .19))

extends RefCounted
## Layer Lab Light 2.0.0 CardFrame_02_BasePrefab 中的 Sliced 图层。
## Unity spriteBorder (左 下 右 上) 转成这里的 左 上 右 下。
const BG := preload("res://assets/ui/valley/muster/CardFrame_02_White_Bg.png")
const RIM := preload("res://assets/ui/valley/muster/CardFrame_02_White_Border.png")
const INNER := preload("res://assets/ui/valley/muster/CardFrame_02_White_InnerBorder.png")
const FOCUS := preload("res://assets/ui/valley/muster/CardFrame_02_White_FocusBorder.png")
const GLOW := preload("res://assets/ui/valley/muster/CardFrame_02_White_FocusGlow.png")
const FOOT := preload("res://assets/ui/valley/muster/CardFrame_02_White_BottomBar.png")
const INSETS := {
    BG: Vector4(49,25,47,27), RIM: Vector4(48,27,48,26),
    INNER: Vector4(45,22,43,23), FOCUS: Vector4(39,22,37,21),
    GLOW: Vector4(44,28,46,29), FOOT: Vector4(18,19,18,22)
}

static func slice(canvas: CanvasItem, texture: Texture2D, box: Rect2, dye: Color) -> void:
    var pads: Vector4 = INSETS[texture]
    var extent := texture.get_size()
    var near := Vector2(pads.x,pads.y)
    # 部分 Unity 九切的两侧相加正好等于原图尺寸，Godot 需留出一个可延展的像素。
    var far := Vector2(pads.z,pads.w).min(extent-near-Vector2.ONE)
    var fit := minf(1.,minf(box.size.x/extent.x,box.size.y/extent.y))
    canvas.draw_set_transform(box.position,0,Vector2.ONE*fit)
    RenderingServer.canvas_item_add_nine_patch(canvas.get_canvas_item(),Rect2(Vector2.ZERO,box.size/fit),
        Rect2(Vector2.ZERO,extent),texture.get_rid(),near,far,
        RenderingServer.NINE_PATCH_STRETCH,RenderingServer.NINE_PATCH_STRETCH,true,dye)
    canvas.draw_set_transform(Vector2.ZERO)

static func draw_card(canvas: CanvasItem, box: Rect2, base: Color, edge: Color, active: bool, hot: bool) -> void:
    if active: slice(canvas,GLOW,box.grow(9),Color("ffcb22"))
    slice(canvas,BG,Rect2(box.position+Vector2.DOWN*5,box.size),Color("13463535"))
    slice(canvas,BG,box,Color("fff0ad") if active else base.lightened(.15) if hot else base)
    slice(canvas,FOOT,Rect2(box.end-Vector2(box.size.x,45),Vector2(box.size.x,45)),Color("fffcead6"))
    slice(canvas,INNER,box.grow(-4),Color("ffffffaa"))
    slice(canvas,RIM,box,Color("aa6906") if active else edge)
    if active or hot: slice(canvas,FOCUS,box.grow(2),Color("ffcb29") if active else Color("139b8a"))

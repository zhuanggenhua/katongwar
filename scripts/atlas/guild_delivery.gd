extends RefCounted
## 货门常闭。内外使用同一门槛、门板和门框，室内坐标从地坪起算。
const G := preload("res://scripts/atlas/guild_plan.gd")

static func build(box: Callable, outside: bool) -> void:
    var face:= -1. if outside else 1.
    var p:=Vector3(G.DELIVERY_X,G.FLOOR if outside else 0.,G.BACK+face*.21)
    var w:=G.DELIVERY_WIDTH
    var h:=G.DELIVERY_HEIGHT
    var dark:=Color("422933")
    var iron:=Color("392e38")
    var plank:=Color("98502d")
    box.call(p+Vector3.UP*h*.5,Vector3(w,h,.097),dark)
    # 两扇向后巷开启，合页在外边，两把手在中缝。
    for s: float in [-1.,1.]:
        var leaf:=s*w*.25
        for i in 4:
            var x:=s*(i+.5)*w/8.
            box.call(p+Vector3(x,h*.5,face*.055),Vector3(w/8.-.018,h-.07,.042),plank.darkened(.05*(i%3)))
        box.call(p+Vector3(s*(w*.5+.09),h*.5,0),Vector3(.18,h,.26),dark)
        for y: float in [.41,h-.41]:
            box.call(p+Vector3(leaf,y,face*.093),Vector3(w*.5-.09,.12,.05),iron)
            if outside:
                box.call(p+Vector3(s*w*.5,y,face*.12),Vector3(.14,.19,.064),iron)
        box.call(p+Vector3(s*.21,1.09,face*.109),Vector3(.14,.32,.09),iron)
        box.call(p+Vector3(s*.21,1.09,face*.193),Vector3(.076,.23,.107),Color("d49640"))
    box.call(p+Vector3.UP*(h+.107),Vector3(w+.51,.214,.29),dark)

static func steps(box: Callable) -> void:
    for i in G.RISERS:
        var depth:=G.DELIVERY_STEPS.size.y-G.TREAD*i
        var height:=G.FLOOR*(i+1)/G.RISERS
        box.call(Vector3(G.DELIVERY_X,height*.5,G.BACK-depth*.5),
            Vector3(G.DELIVERY_STEPS.size.x,height,depth),Color("aa9892").darkened(.06*(2-i)))

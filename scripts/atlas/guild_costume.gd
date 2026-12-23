extends RefCounted
## LayerLab slots on a private instance of the existing rig. The sprites have
## centered pivots, 100 PPU and share one material, even with a book or food.
const LOOKS:={
    "reception":{"hair":"braid","tone":"aa4d2d","eyes":"smile","coat":"sage","item":"book"},
    "scribe":{"hair":"short","tone":"443443","eyes":"plain","coat":"blue","hat":"cap","item":"ledger"},
    "waiter":{"hair":"tail","tone":"bc542c","eyes":"smile","coat":"linen"},
    "publican":{"hair":"crop","tone":"63372a","eyes":"smile","coat":"vest","beard":"beard"},
    "scout":{"hair":"part","tone":"d6a544","eyes":"alert","coat":"tunic","hat":"hat","lean":.16},
    "hunter":{"hair":"curls","tone":"774738","eyes":"smile","coat":"travel","item":"meat","lean":-.06,"period":3.7},
    "mage":{"hair":"bob","tone":"a471a5","eyes":"green","coat":"plum","hat":"witch","item":"skewer","lean":.13,"period":4.25},
    "traveler":{"hair":"wave","tone":"945139","eyes":"alert","coat":"wine","beard":"goatee","lean":.18},
    "reader":{"hair":"bun","tone":"70402a","eyes":"warm","coat":"sage","item":"book","lean":.24},
    "council":{"hair":"wave","tone":"79534b","eyes":"plain","coat":"blue","lean":.16},
    "master":{"hair":"part","tone":"d5bda6","eyes":"alert","coat":"coal","beard":"mustache","lean":.07}
}
var sheet: Texture2D
var look: Dictionary
var body: Sprite2D
var head: Sprite2D
var item: Sprite2D
var chest: Sprite2D

func _init(atlas: Texture2D, role: String) -> void:
    sheet=atlas
    look=LOOKS[role]

func tempo(original: float) -> float:
    return look.get("period",original)

func _slot(parts: Array[Sprite2D],sprite: Sprite2D,key: String,color:=Color.WHITE) -> void:
    var tex:=AtlasTexture.new()
    tex.atlas=sheet
    tex.region=Rect2(sheet.get_meta("regions")[key])
    sprite.texture=tex
    sprite.self_modulate=color*Color("fff5e7")
    sprite.modulate=Color.WHITE
    sprite.visible=true
    parts.append(sprite)

func dress(visual: Node2D,parts: Array[Sprite2D]) -> Callable:
    parts.clear()
    body=visual.get_node("Body")
    chest=body.get_node("Chest")
    head=body.get_node("Head")
    var tone:=Color(look.tone)
    _slot(parts,body,"Body",Color("ffcf9e"))
    _slot(parts,chest,look.coat)
    _slot(parts,head,"Head",Color("ffcf9e"))
    _slot(parts,head.get_node("Eye"),look.eyes)
    _slot(parts,head.get_node("Hair"),look.hair,tone)
    if look.has("beard"): _slot(parts,head.get_node("Beard"),look.beard,tone)
    if look.has("hat"): _slot(parts,head.get_node("Helmet"),look.hat)
    if look.has("item"):
        item=visual.get_node("HandLeft/Sub_Item")
        _slot(parts,item,look.item)
    if look.has("lean"):
        visual.get_node("Shadow").scale*=Vector2(.72,.44)
        return _seated
    return _working

func _working(_phase: float) -> void:
    if item:
        item.visible=true
        item.position=Vector2(30,-27)
        item.rotation=-.18

func _seated(phase: float) -> void:
    # Body is the only lower-body part on this rig. Roll its round end
    # forward under the folded tunic. Keep the seat fixed through the idle.
    var lift:=cos(phase*TAU)
    var bite:=smoothstep(.26,.51,phase)*(1.-smoothstep(.62,.85,phase)) if look.has("period") else 0.
    var lean: float=look.lean+.033*sin(phase*TAU)+.085*bite
    body.position=Vector2(15,-13)
    body.self_modulate=Color("554354")
    body.rotation=-PI*.5
    body.scale=Vector2.ONE
    chest.rotation=.1-body.rotation
    chest.position=Vector2(-16,-6).rotated(-body.rotation)
    head.position=Vector2(-19+lean*32,-32+lift*1.15).rotated(-body.rotation)
    head.rotation=lean-body.rotation
    if item:
        item.visible=true
        if look.has("period"):
            # Rotate the edible end toward the mouth, leaving the stick
            # outside the face. The hand slot is separate from Body.
            item.position=Vector2(26-5*bite,-15+lift-2*bite)
            item.rotation=-.68-1.26*bite
        else:
            item.position=Vector2(31,-24+lift*1.4)
            item.rotation=-.18+lift*.055

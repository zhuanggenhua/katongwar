extends Node2D
## 公会任务板委托单字模与印色。
const Journey := preload("res://scripts/atlas/journey.gd")
const INK := Color("39241f")
const OX := Color("8d3022")
const TEAL := Color("155452")
const LIGHT := Color("a67846")
const SEAL := Color("a42923")
const SEAT := Vector2(712,1019)
const SEAL_SCALE := Vector2(.919,.919)
@export var kind := 0
var book: Journey
var roman := SystemFont.new()
var brush := SystemFont.new()
var seal_font := SystemFont.new()

func _ready() -> void:
    seal_font.font_names = PackedStringArray(["Microsoft YaHei","Noto Sans CJK SC","SimHei"])
    seal_font.font_weight = 700
    roman.font_names = PackedStringArray(["FangSong","SimSun","Noto Serif CJK SC","Microsoft YaHei"])
    brush.font_names = PackedStringArray(["KaiTi","STKaiti","Noto Serif CJK SC","Microsoft YaHei"])

func _print(line: String, y: float, h: int, color:=INK, x:=450., thick:=1, face:=false) -> void:
    var font: Font=brush if face else roman
    var at:=Vector2(x-font.get_string_size(line,HORIZONTAL_ALIGNMENT_LEFT,-1,h).x*.5,y)
    if thick>0: draw_string_outline(font,at,line,HORIZONTAL_ALIGNMENT_LEFT,-1,h,thick,color)
    draw_string(font,at,line,HORIZONTAL_ALIGNMENT_LEFT,-1,h,color)

func _star(p: Vector2,r: float,c: Color) -> void:
    var v:=PackedVector2Array()
    for i in 8: v.append(p+Vector2.UP.rotated(i*PI/4.)*r*(1. if i%2==0 else .31))
    draw_colored_polygon(v,c)

func _rule(y: float,tint: Color) -> void:
    for side in [-1.,1.]:
        var p:=Vector2(450+side*32,y)
        var q:=Vector2(450+side*348,y)
        draw_line(p,q,tint,3.,true)
        draw_line(p+Vector2(56*side,7),q+Vector2(0,7),tint,1.5,true)
        _star(q,12,tint)
    _star(Vector2(450,y),20,tint)

func _draw() -> void:
    if not book: return
    draw_rect(Rect2(0,0,900,1200),Color.WHITE)
    var trim:=OX if kind==0 else TEAL
    for i in [44,54]:
        draw_rect(Rect2(i,i,900-2*i,1200-2*i),trim,false,4. if i==44 else 2.,true)
    for x in [54,846]:
        for y in [54,1146]:
            var at:=Vector2(x,y)
            var axis:=Vector2(signf(450-x),signf(600-y))
            var center:=at+axis*36.
            draw_rect(Rect2(center-Vector2.ONE*36.,Vector2.ONE*72.),trim,false,3.,true)
            _star(center,29,trim)
            for d: Vector2 in [Vector2.RIGHT,Vector2.DOWN]:
                var q:=at+axis*d*72.
                draw_colored_polygon([q,q+axis*d*79.,q+axis*(Vector2.ONE-d)*32.],trim)
    _print("晴 钟 城   ·   冒 险 者 公 会",138,39,trim,450.,1)
    var hunt:=book.hunt
    _print("讨伐巨蛙" if kind==0 else Journey.DELIVERY_NAME,261,116,INK,450.,4,true)
    _rule(629,trim)
    if kind==0:
        _print("南门外的牧草地又闹蛙了！",714,51)
        _print("往东南走，带回 %d 条%s。" % [hunt.COUNT,hunt.PROOF_NAME],791,49)
        _print("小心！它们一口就能吞下人。",867,44)
    else:
        _print("公会的面粉快用尽了。",714,51)
        _print("请到城西南的麦风磨坊，",791,51)
        _print("取一袋面粉送回公会前台。",868,51)
    _rule(918,trim)
    var pay:=hunt.REWARD if kind==0 else Journey.DELIVERY_REWARD
    _print("酬金  %d 金" % pay,1030,77,trim,391.,3,true)
    var status: String
    if kind==0:
        status = "凭物领赏 · 无须先登记"
        if hunt.stage==Journey.HuntContract.Stage.PAID: status="已结清"
        elif hunt.ready_to_claim(): status="凭证已齐 · 到柜台交付"
        elif hunt.active() or hunt.proof_count()>0:
            status="随身%s  %d / %d" % [hunt.PROOF_NAME,hunt.proof_count(),hunt.COUNT]
        elif hunt.has_notice: status="已取单 · 可向前台登记"
    else:
        status = ["公会厨房 敬托","已登记 · 待取货","已取货 · 待交付","已结清"][book.stage]
    _print(status,1105,41,INK,391.,1,true)
    _guild_seal()

## 发布方印记与正文一起制版，纸张变形、折痕和照明都作用于同一层墨。
func _guild_seal() -> void:
    var slant:=-.16 if kind==0 else .09
    draw_set_transform(SEAT,slant,SEAL_SCALE)
    draw_arc(Vector2.ZERO,85.,0,TAU,100,SEAL,5.5,true)
    draw_arc(Vector2.ZERO,78.,0,TAU,100,SEAL,2.,true)
    # 中文印文需要较大的字面，缩入徽心以保持印章原有外径。
    var crest := SEAL_SCALE * .88
    draw_set_transform(SEAT,slant,crest)
    draw_circle(Vector2.ZERO,52.,SEAL,true,-1.,true)
    draw_arc(Vector2.ZERO,56.,0,TAU,92,SEAL,2.,true)
    for side: float in [-1.,1.]:
        draw_set_transform(SEAT,slant,SEAL_SCALE)
        _star(Vector2(side*63,10),10.,SEAL)
        # 徽心留出两柄交叉的剑和钟形剪影。
        draw_set_transform(SEAT,slant+side*.81,crest)
        draw_colored_polygon([Vector2(0,-48),Vector2(4,-36),Vector2(3,26),Vector2(-3,26),Vector2(-4,-36)],Color.WHITE)
        draw_line(Vector2(-11,27),Vector2(11,27),Color.WHITE,5.,true)
        draw_line(Vector2(0,27),Vector2(0,41),Color.WHITE,4.,true)
        draw_circle(Vector2(0,41),4.,Color.WHITE)
    draw_set_transform(SEAT,slant,crest)
    draw_circle(Vector2.ZERO,30.,SEAL)
    draw_arc(Vector2(0,-23),5.,0,TAU,24,Color.WHITE,4.,true)
    draw_circle(Vector2(0,21),6.,Color.WHITE)
    draw_colored_polygon([Vector2(-25,17),Vector2(-24,13),Vector2(-18,7),Vector2(-15,-10),
        Vector2(-11,-16),Vector2(-5,-20),Vector2(5,-20),Vector2(11,-16),Vector2(15,-10),
        Vector2(18,7),Vector2(24,13),Vector2(25,17)],Color.WHITE)
    draw_line(Vector2(-19,11),Vector2(19,11),SEAL,3.,true)
    _star(Vector2(0,-4),11.,SEAL)
    _legend("冒险者公会",slant,false)
    _legend("晴钟城",slant,true)
    draw_set_transform(SEAT,slant,SEAL_SCALE)
    # 干墨的细小露纸固定在纸面上，重复查看不会重新随机。
    var rng:=RandomNumberGenerator.new()
    rng.seed=187+kind
    for i in 365:
        var pos:=Vector2.UP.rotated(rng.randf()*TAU)*sqrt(rng.randf())*87.
        draw_line(pos,pos+Vector2(rng.randf_range(.6,3.6),-.5),Color(1,1,1,rng.randf_range(.18,.83)),rng.randf_range(.6,1.9),true)
    draw_set_transform(Vector2.ZERO)

func _legend(word: String, slant: float, lower: bool) -> void:
    var step:=-.61 if lower else .55
    var h:=24
    var baseline:=(seal_font.get_ascent(h)-seal_font.get_descent(h))*.5
    for i in word.length():
        var angle:=slant+(i-(word.length()-1)*.5)*step
        var base:=Vector2(0,64. if lower else -64.).rotated(angle)
        draw_set_transform(SEAT+base*SEAL_SCALE,angle,SEAL_SCALE)
        var letter:=word[i]
        var half:=seal_font.get_string_size(letter,HORIZONTAL_ALIGNMENT_LEFT,-1,h).x*.5
        draw_string(seal_font,Vector2(-half,baseline),letter,HORIZONTAL_ALIGNMENT_LEFT,-1,h,SEAL)

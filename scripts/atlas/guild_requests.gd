extends Control
## 纸张挂在公会墙上。镜头负责构图，HUD 只给出少量操作提示。
const Journey := preload("res://scripts/atlas/journey.gd")
const G := preload("res://scripts/atlas/guild_plan.gd")
const Leaf := preload("res://scripts/atlas/guild_leaf.gd")
const Dossier := preload("res://scripts/atlas/guild_dossier.gd")
const ValleyUI := preload("res://scripts/atlas/valley_ui.gd")
signal leader_changed(gear: Dictionary)
enum Page { BOARD, HUNT, DELIVERY, PARTY }
const IDS := ["board_hunt","board_delivery"]
var page:=Page.BOARD
var wall: Node3D
var camera: Camera3D
var papers: Array[Leaf]=[]
var book: Journey
var focus: String=""
var keyboard:=false
var zoom:=0.
var reading:=Page.BOARD
var _signature: Array=[]
var _before: Dictionary = {}
@onready var presses: Array[SubViewport]=[$Hunt,$Delivery]
@onready var dossier: Dossier = $Dossier

func mount(hall: Node3D, view: Camera3D, journey: Journey) -> void:
    book=journey
    camera=view
    wall=Node3D.new()
    wall.name="GuildBills"
    hall.add_child(wall)
    var origin:=G.BOARD.get_center()
    wall.position=Vector3(origin.x,1.425,origin.y)
    wall.rotation.y=PI*.5
    papers.clear()
    for i in presses.size():
        var page_mesh:=Leaf.new()
        wall.add_child(page_mesh)
        page_mesh.bind(i,presses[i])
        papers.append(page_mesh)
    _signature.clear()
    _print_updates()

func _print_updates() -> void:
    if not is_instance_valid(wall): return
    var current: Array=[book.hunt.has_notice,book.hunt.stage,book.hunt.proof_count(),book.stage]
    if _signature==current: return
    _signature=current
    for i in 2: _print_page(i)

func _print_page(i: int) -> void:
    var source:=presses[i]
    var ink:=source.get_node("Ink") as Node2D
    ink.set("book",book)
    ink.queue_redraw()
    source.render_target_update_mode=SubViewport.UPDATE_ONCE

func open(journey: Journey, desk: String, _face: Font) -> void:
    book=journey
    page=Page.PARTY if desk=="party" else Page.BOARD
    keyboard=false
    focus=""
    zoom=0.
    reading=Page.BOARD
    _print_updates()
    if page==Page.PARTY:
        _before=book.roster.gear.worn_items(book.roster.player.id)
        dossier.open(book,_face)
    show()

func close() -> void:
    hide()
    dossier.hide()
    if not _before.is_empty():
        var id := book.roster.player.id
        if _before!=book.roster.gear.worn_items(id):
            leader_changed.emit(book.roster.loadouts()[id])
        _before.clear()
    if not is_instance_valid(wall): return
    _print_updates()
    for i in 2: _pose(i,0.)

func _process(delta: float) -> void:
    if not visible or page==Page.PARTY or not is_instance_valid(wall): return
    zoom=move_toward(zoom,0. if page==Page.BOARD else 1.,delta*3.8)
    if zoom==0.: reading=Page.BOARD

func frame_board() -> void:
    if not is_instance_valid(wall): return
    var t:=smoothstep(0.,1.,zoom)
    camera.fov=47.
    camera.global_transform=wall.global_transform*Transform3D(Basis.IDENTITY,Vector3(-.74,.134,2.06-.18*t))
    camera.look_at(wall.to_global(Vector3(.225,-.04,0.)))
    for i in 2: _pose(i,t)

func _pose(i: int, t: float) -> void:
    var paper:=papers[i]
    var lift:=t if reading==Page.HUNT+i else 0.
    var look:=camera.global_transform*Transform3D(Basis.from_euler(Vector3(-.035,.06,.018)),Vector3(0,.021,-1.13))
    var held:=wall.global_transform.affine_inverse()*look
    paper.transform=paper.pin.interpolate_with(held,lift)
    var hot: bool=visible and page==Page.BOARD and focus==IDS[i]
    if hot: paper.position.z+=.008
    paper.ink.set_shader_parameter("lift",lift)
    paper.ink.set_shader_parameter("illumination",lerpf(1.03 if hot else .96,.54 if lift==0. else 1.,t))
    paper.visible=i!=0 or not book.hunt.has_notice
    paper.shade.visible=paper.visible and lift<.15

func counter_copy(at_desk: bool) -> void:
    if not at_desk or not is_instance_valid(wall) or not book.hunt.has_notice: return
    var paper:=papers[0]
    var at:=Vector3(G.CLERK.x-.12,G.FLOOR+1.104,G.DESK.get_center().y+.09)
    paper.global_transform=Transform3D(Basis.from_euler(Vector3(-PI/2.,-.21,0.))*.76,at)
    paper.ink.set_shader_parameter("lift",1.)
    paper.show()

func pick(p: Vector2) -> String:
    if page!=Page.BOARD or not is_instance_valid(wall): return ""
    for i in 2:
        if not papers[i].visible: continue
        if Geometry2D.is_point_in_polygon(p,papers[i].corners(camera)): return IDS[i]
    return ""

func focus_poster(delivery: bool) -> void:
    if page==Page.PARTY:
        choose("member_next" if delivery else "member_prev")
        return
    if page!=Page.BOARD: return
    keyboard=true
    focus=IDS[int(delivery or book.hunt.has_notice)]

func point() -> void:
    keyboard=false

func _primary() -> String:
    if page==Page.BOARD:
        if book.hunt.has_notice: return "board_delivery"
        return focus if not focus.is_empty() else "board_hunt"
    if page==Page.HUNT and book.hunt.can_take_notice():
        return "take_notice"
    if page==Page.DELIVERY and book.stage==Journey.Stage.AVAILABLE: return "delivery_accept"
    return ""

func choose(key: String) -> String:
    if page==Page.PARTY:
        return dossier.act(key)
    if key=="board_back" or key=="cancel":
        if page in [Page.HUNT,Page.DELIVERY]:
            page=Page.BOARD
            frame_board()
            return ""
        return "close"
    if key=="confirm": key=_primary()
    if page==Page.BOARD and key in IDS:
        if key=="board_hunt" and book.hunt.has_notice: return ""
        page=Page.HUNT if key=="board_hunt" else Page.DELIVERY
        if reading!=page: zoom=0.
        reading=page
        return ""
    if page!=Page.BOARD and key==_primary(): return key
    return ""

func register_inputs(hud, pointer: Vector2) -> void:
    var size_px: Vector2=hud.size
    var end:=size_px-Vector2(35,32)
    if page==Page.PARTY:
        dossier.register_inputs(hud,pointer)
        return
    var back:="退后" if page==Page.BOARD else "放回"
    prompt(hud,"board_back","Esc   "+back,Rect2(end-Vector2(195,50),Vector2(195,50)))
    if page==Page.BOARD:
        if not is_instance_valid(wall): return
        if not keyboard: focus=pick(pointer)
        for i in 2:
            if not papers[i].visible: continue
            var quad:=papers[i].corners(camera)
            var box:=Rect2(quad[0],Vector2.ZERO)
            for p in quad: box=box.expand(p)
            hud.register_target(IDS[i],box)
        var label:="点击委托单查看" if focus=="" else "阅读"+("《讨伐巨蛙》" if focus==IDS[0] else "《麦风急送》")
        prompt(hud,"",label,Rect2(36,end.y-50,254,50))
    else:
        var action:=_primary()
        if action!="":
            var label:="E   取下委托单" if action=="take_notice" else "E   接下急送"
            prompt(hud,action,label,Rect2(36,end.y-50,224,50),true)

func prompt(hud, id: String, label: String, r: Rect2, accent:=false) -> void:
    var hot:=id!="" and r.has_point(hud.pointer)
    if id.is_empty(): ValleyUI.panel(hud,r,ValleyUI.INK,ValleyUI.TEAL)
    else: ValleyUI.button(hud,r,ValleyUI.HONEY if accent else ValleyUI.TEAL,hot)
    hud._text(label,r.position.x,r.get_center().y+7.,21,ValleyUI.INK if accent else ValleyUI.CREAM,r.size.x)
    if id!="": hud.register_target(id,r)

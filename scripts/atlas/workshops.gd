extends "res://scripts/atlas/stonework.gd"
## Ground footprints use local X/Z and are shared with the walking grid.
const COUNTER := Rect2(-2.3, -4.0, 4.6, 1.0)
const BLOCKS := {
    "forge": [
        COUNTER, Rect2(-8.8, -6.62, 4.3, 2.26), Rect2(-6.65, -2.56, 2.56, 2.58),
        Rect2(-8.75, 2.10, 3.2, 1.65), Rect2(4.55, -6.59, 4.34, 1.71),
        Rect2(5.4, .75, 2.4, 2.35),
    ],
    "herbs": [
        COUNTER, Rect2(-8.6, -6.58, 4.4, 1.55), Rect2(4.1, -6.58, 4.4, 1.55),
        Rect2(-8.5, -1.95, 3.06, 2.60), Rect2(4.4, -.9, 4.3, 2.55),
        Rect2(-7.7, 3.46, 1.7, 1.7),
    ],
    "market": [
        COUNTER, Rect2(-8.66, -6.60, 5.2, 1.46), Rect2(3.46, -6.60, 5.2, 1.46),
        Rect2(-8.5, -2.1, 3.4, 2.2), Rect2(4.8, -2.05, 3.7, 2.45),
        Rect2(-7.7, 2.5, 2.7, 1.9), Rect2(5.16, 2.4, 2.8, 2.2),
    ],
}
const GUESTS := {
    "forge": [Vector2(-3.1, -1.15), Vector2(4.35, .42), Vector2(2.8, 3.8)],
    "herbs": [Vector2(-4.45, .2), Vector2(3.4, .4), Vector2(4.65, 3.35)],
    "market": [Vector2(-4.08, -.75), Vector2(3.55, -.65), Vector2(-3.35, 2.7)],
}

const OAK := Color("643a28")
const CEDAR := Color("a96738")
const EDGE := Color("d99c50")
const IRON := Color("46516b")
const STEEL := Color("a8c2cd")
const BRASS := Color("d6a755")
const FORGE_RED := Color("a44938")
const SAGE := Color("478a68")
const LAGOON := Color("2c7980")
const CRIMSON := Color("db5143")
const FRUIT := [Color("ed4b29"), Color("f1a72d"), Color("a5c743"), Color("a85187")]
const POTIONS := [Color("67c999"), Color("55bbd6"), Color("ad7fdb"), Color("e278a1"), Color("e5ab46")]

func furnish(kind: String) -> void:
    match kind:
        "forge":
            _forge()
        "herbs":
            _herbs()
        "market":
            _market()
        _:
            return
    finish()

func _center(bounds: Rect2) -> Vector3:
    var center := bounds.get_center()
    return Vector3(center.x, 0.0, center.y)

func _worktop(bounds: Rect2, height: float, trim: Color, enclosed := false) -> Vector3:
    var p := _center(bounds)
    var w := bounds.size.x
    var d := bounds.size.y
    _box(p + Vector3.UP * (height - .09), Vector3(w, .18, d), CEDAR)
    _box(p + Vector3(0, height - .055, d * .48), Vector3(w, .08, .035), EDGE)
    for edge: float in [-1.0, 1.0]:
        for end: float in [-1.0, 1.0]:
            _box(p + Vector3(edge * (w * .5 - .15), height * .45, end * (d * .5 - .12)), Vector3(.22, height * .90, .20), OAK)
    if enclosed:
        _box(p + Vector3.UP * height * .45, Vector3(w - .29, height * .83, d - .17), trim.darkened(.31))
        for i in 3:
            var x := (i - 1) * (w - .4) / 3.0
            _box(p + Vector3(x, height * .46, d * .44), Vector3((w - .48) / 3.0 - .12, height * .60, .085), trim)
            _box(p + Vector3(x, height * .46, d * .489), Vector3((w - .48) / 3.0 - .34, height * .38, .026), trim.lightened(.13))
        _box(p + Vector3(0.0, .105, d * .46), Vector3(w - .15, .14, .035), OAK)
    else:
        _box(p + Vector3(0, .25, 0), Vector3(w - .24, .13, d - .18), OAK)
    return p + Vector3.UP * height

func _service(trim: Color) -> Vector3:
    var p := _worktop(COUNTER, 1.31, trim, true)
    var folio := p + Vector3(-1.48, .0, .0)
    _book(folio, trim.darkened(.33), true)
    var bell := p + Vector3(1.62, .02, .10)
    drum(bell, .20, .20, .045, OAK, 10)
    drum(bell + Vector3.UP * .045, .155, .089, .125, BRASS, 10)
    drum(bell + Vector3.UP * .17, .055, .062, .053, GOLD, 9)
    return p

func _backcase(bounds: Rect2, height: float, trim: Color) -> Vector3:
    var p := _center(bounds)
    var w := bounds.size.x
    var d := bounds.size.y
    _box(p + Vector3(0, height * .5, -d * .34), Vector3(w - .12, height, d * .20), OAK)
    for side: float in [-1.0, 1.0]:
        _box(p + Vector3(side * (w * .5 - .16), height * .5, 0), Vector3(.23, height, d - .05), trim.darkened(.24))
    _box(p + Vector3.UP * (height + .08), Vector3(w, .16, d), trim)
    _box(p + Vector3(0, height + .115, d * .46), Vector3(w - .04, .072, .06), EDGE)
    for y: float in [.16, 1.02, 1.87, 2.73]:
        _box(p + Vector3.UP * y, Vector3(w - .18, .13, d - .19), CEDAR)
        _box(p + Vector3(0, y, d * .45), Vector3(w - .27, .10, .045), EDGE)
    return p

func _forge() -> void:
    var layout: Array = BLOCKS["forge"]
    var oven := _center(layout[1])
    _hearth(oven)
    var counter := _service(FORGE_RED)
    _shield(counter + Vector3(.69, -.71, .504), .33, IRON)
    beam(counter + Vector3(.46, .11, -.25), counter + Vector3(.98, .11, .30), .075, .06, OAK)
    _box(counter + Vector3(.47, .095, -.24), Vector3(.29, .18, .15), STEEL)
    var anvil := _center(layout[2])
    drum(anvil, .57, .51, .77, CEDAR, 10)
    drum(anvil + Vector3.UP * .09, .59, .58, .11, OAK, 10)
    drum(anvil + Vector3.UP * .61, .53, .51, .10, OAK, 10)
    _box(anvil + Vector3.UP * .86, Vector3(1.04, .18, .75), IRON)
    _box(anvil + Vector3.UP * 1.03, Vector3(.67, .26, .57), IRON)
    _box(anvil + Vector3(.12, 1.225, 0), Vector3(1.32, .19, .59), STEEL)
    var horn := anvil + Vector3(-.55, 1.25, 0)
    _tri(horn + Vector3(0, .065, -.28), horn + Vector3(-.66, .0, 0), horn + Vector3(0, .065, .28), STEEL)
    _tri(horn + Vector3(0, -.16, 0), horn + Vector3(0, .065, -.28), horn + Vector3(-.66, .0, 0), IRON)
    _tri(horn + Vector3(-.66, .0, 0), horn + Vector3(0, .065, .28), horn + Vector3(0, -.16, 0), IRON)
    beam(anvil + Vector3(-.30, 1.36, .15), anvil + Vector3(.42, 1.34, -.27), .09, .05, BRASS)
    var bench := _worktop(layout[3], 1.11, IRON)
    _box(bench + Vector3(-.93, .095, -.33), Vector3(.64, .19, .52), OAK)
    for i in 4:
        var q := bench + Vector3(-.40 + i * .43, .09, -.12 + .12 * (i % 2))
        beam(q + Vector3(0, 0, -.34), q + Vector3(.11, 0, .34), .065, .061, OAK)
        _box(q + Vector3(0, .034, -.31), Vector3(.28, .16, .14), STEEL)
    _armor_rack(layout[4])
    var water := _center(layout[5]) + Vector3(-.38, 0, .28)
    _cask(water, .65, FORGE_RED)
    drum(water + Vector3.UP * .77, .48, .48, .012, LAGOON.lightened(.19), 12)
    var coal := _center(layout[5]) + Vector3(.46, 0, -.46)
    _crate(coal, Vector2(1.20, 1.04), .49, CEDAR)
    for i in 9:
        var q := coal + Vector3((i % 3 - 1) * .28, .49, (i / 3 - 1) * .24)
        _fruit(q, .14, Color("43404c").lightened(.028 * (i % 4)))

func _hearth(p: Vector3) -> void:
    var shale := Color("807078")
    var brick := Color("a38178")
    _box(p + Vector3(0, .20, .08), Vector3(4.02, .40, 2.04), shale)
    _box(p + Vector3(0, .37, -.23), Vector3(3.84, .15, 1.40), brick)
    _box(p + Vector3(0, 1.24, -.76), Vector3(3.42, 2.28, .31), Color("44383d"))
    for side: float in [-1.0, 1.0]:
        _box(p + Vector3(side * 1.37, 1.07, -.02), Vector3(.78, 1.66, 1.69), shale)
        for i in 3:
            _box(p + Vector3(side * 1.37, .615 + i * .494, .831), Vector3(.75, .445, .11), brick.lightened(.039 * (i % 2)))
    _box(p + Vector3(0, 2.87, -.13), Vector3(3.58, .83, 1.41), shale)
    _box(p + Vector3(0, 3.31, -.15), Vector3(3.74, .19, 1.55), brick.lightened(.12))
    _box(p + Vector3(0, 4.39, -.23), Vector3(2.10, 2.07, 1.30), shale)
    for row in 4:
        for col in 3:
            var shift := (row % 2) * .15 - .075
            var tone := brick.darkened(.085 * ((row + col * 5) % 3))
            _box(p + Vector3((col - 1) * .61 + shift, 3.64 + row * .45, .45), Vector3(.576, .415, .12), tone)
    _box(p + Vector3(0, 5.42, -.22), Vector3(2.28, .20, 1.43), brick)
    for i in 9:
        var start := PI * i / 9.0 + .024
        var stop := PI * (i + 1) / 9.0 - .024
        var a := Vector3(cos(start), sin(start), 0.0)
        var b := Vector3(cos(stop), sin(stop), 0.0)
        var center := p + Vector3(0, 1.67, .892)
        _quad(center + a * .98, center + b * .98, center + b * 1.36, center + a * 1.36, brick.lightened(.058 * (i % 3)))
    _box(p + Vector3(0, .51, .25), Vector3(1.84, .135, 1.19), Color("9c3327"))
    for i in 7:
        var split := p + Vector3(-.65 + i * .216, .62, .36 + .13 * sin(i * 1.9))
        _fruit(split, .17, Color("eb5f26").lightened(.06 * (i % 3)))
    _fire(p + Vector3(0, .67, .43))

func _fire(p: Vector3) -> void:
    var embers := ImmediateMesh.new()
    var tint := StandardMaterial3D.new()
    tint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    tint.vertex_color_use_as_albedo = true
    tint.cull_mode = BaseMaterial3D.CULL_DISABLED
    embers.surface_begin(Mesh.PRIMITIVE_TRIANGLES, tint)
    for i in 7:
        var x := (i - 3) * .22
        var height := .56 + .54 * (1.0 - absf(x)) + .18 * sin(i * 7.1)
        for turn: float in [0.0, PI * .50]:
            var spread := radial(turn) * (.155 + .04 * (i % 2))
            var origin := Vector3(x, 0, .15 * sin(i * 2.24))
            _flame_triangle(embers, origin - spread, origin + spread, origin + Vector3(.17 * sin(i * 2.4), height, -.13), Color("ff5e1c"))
            _flame_triangle(embers, origin - spread * .56, origin + spread * .56, origin + Vector3(.066 * sin(i * 2.4), height * .67, .012), Color("ffc52b"))
    embers.surface_end()
    var glow := MeshInstance3D.new()
    glow.mesh = embers
    glow.position = p
    glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    glow.ready.connect(_animate_fire.bind(glow), CONNECT_ONE_SHOT)
    add_child(glow)
    var light := OmniLight3D.new()
    light.light_color = Color("ff9948")
    light.light_energy = .89
    light.omni_range = 5.0
    light.omni_attenuation = 1.32
    light.position = p + Vector3(.0, .60, .57)
    add_child(light)

func _animate_fire(glow: MeshInstance3D) -> void:
    var flicker := glow.create_tween().set_loops()
    flicker.tween_property(glow, "scale:y", .84, .31).set_trans(Tween.TRANS_SINE)
    flicker.tween_property(glow, "scale:y", 1.06, .28).set_trans(Tween.TRANS_SINE)
    flicker.tween_property(glow, "scale:y", .94, .22).set_trans(Tween.TRANS_SINE)
    flicker.tween_property(glow, "scale:y", 1., .24).set_trans(Tween.TRANS_SINE)

func _flame_triangle(mesh: ImmediateMesh, a: Vector3, b: Vector3, c: Vector3, color: Color) -> void:
    mesh.surface_set_color(color)
    mesh.surface_add_vertex(a)
    mesh.surface_add_vertex(b)
    mesh.surface_set_color(color.lightened(.12))
    mesh.surface_add_vertex(c)

func _armor_rack(bounds: Rect2) -> void:
    var p := _worktop(bounds, 1.10, FORGE_RED)
    _box(p + Vector3(0, 1.41, -.53), Vector3(4.11, 2.82, .18), OAK)
    _box(p + Vector3(0, 2.78, -.50), Vector3(4.26, .22, .31), EDGE)
    for x: float in [-1.78, 1.78]:
        _box(p + Vector3(x, 1.42, -.44), Vector3(.22, 2.89, .24), CEDAR)
    for y: float in [.56, 2.06]:
        _box(p + Vector3(0, y, -.385), Vector3(3.86, .15, .13), CEDAR)
    _shield(p + Vector3(-1.22, 1.53, -.20), .51, LAGOON)
    _shield(p + Vector3(.08, 1.28, -.18), .51, FORGE_RED)
    for i in 2:
        var s := p + Vector3(.78 + i * .61, .52 - i * .10, -.23)
        var end := s + Vector3(.24 - i * .36, 1.66, -.01)
        beam(s, end, .15 - .027 * i, .065, STEEL)
        beam(s - Vector3.RIGHT * .21, s + Vector3.RIGHT * .21, .125, .10, BRASS)
        beam(s - Vector3.UP * .32, s, .095, .067, OAK)

func _shield(p: Vector3, scale: float, dye: Color) -> void:
    var poly := [Vector2(-.93, .68), Vector2(.93, .68), Vector2(.82, -.16), Vector2(.0, -.95), Vector2(-.82, -.16)]
    for i in poly.size():
        var a: Vector2 = poly[i] * scale
        var b: Vector2 = poly[(i + 1) % poly.size()] * scale
        var da := Vector3(a.x, a.y, .036)
        var db := Vector3(b.x, b.y, .036)
        _quad(p + da * .79, p + db * .79, p + db, p + da, BRASS)
        _tri(p + Vector3.BACK * .088, p + da * .79, p + db * .79, dye.lightened(.058 * (i % 3)))
    _box(p + Vector3.BACK * .10, Vector3(scale * .23, scale * .23, .075), STEEL)

func _herbs() -> void:
    var layout: Array = BLOCKS["herbs"]
    var p := _service(SAGE)
    _bottle(p + Vector3(1.04, 0, -.18), .29, POTIONS[1], 1)
    _bottle(p + Vector3(.56, 0, .03), .21, POTIONS[2], 0)
    _bottle(p + Vector3(.90, 0, .23), .14, POTIONS[0], 2)
    for i in [1, 2]:
        var cabinet := _backcase(layout[i], 3.61, SAGE if i == 1 else LAGOON)
        for row in 4:
            for col in 7:
                var q := cabinet + Vector3((col - 3) * .52, .23 + float(row) * .85, .12 * ((col % 2) - 1))
                var size := .15 + .045 * ((row + col) % 3)
                _bottle(q, size, POTIONS[(col * 3 + row + i) % POTIONS.size()], (col + row) % 3)
        for col in 3:
            _box(cabinet + Vector3((col - 1) * .89, 3.54, .69), Vector3(.59, .175, .04), RIM)
    var apparatus := _worktop(layout[3], 1.13, LAGOON)
    var flask := apparatus + Vector3(-.30, 0, -.18)
    _bottle(flask, .87, POTIONS[1], 1)
    var vial := apparatus + Vector3(.78, 0, .49)
    _bottle(vial, .34, POTIONS[3], 2)
    beam(flask + Vector3(0, 1.59, 0), flask + Vector3(.98, 1.59, 0), .080, .065, BRASS)
    beam(flask + Vector3(.98, 1.59, 0), vial + Vector3(0, .67, 0), .080, .065, BRASS)
    _book(apparatus + Vector3(-.67, 0, .63), LAGOON, false)
    var herbs := _worktop(layout[4], 1.08, SAGE)
    for col in 4:
        var q := herbs + Vector3((col - 1.5) * .91, 0, -.24 + .27 * (col % 2))
        _plant(q, .36 + .035 * col, POTIONS[(col + 1) % POTIONS.size()], col)
    _plant(_center(layout[5]), .68, POTIONS[3], 2)

func _bottle(p: Vector3, size: float, color: Color, profile: int) -> void:
    var r := size * (.70 + .13 * (profile % 2))
    var glass := color.darkened(.34)
    var neck := p + Vector3.UP * size * 1.39
    drum(p, r * .67, r, size * .28, glass, 10)
    drum(p + Vector3.UP * size * .28, r, r * (.86 + .09 * profile), size * .62, color, 10)
    drum(p + Vector3.UP * size * .90, r * (.86 + .09 * profile), r * .37, size * .49, color.lightened(.26), 10)
    drum(neck, r * .37, r * .34, size * .28, color.lightened(.08), 10)
    drum(neck + Vector3.UP * size * .228, r * .53, r * .53, size * .11, color.lightened(.35), 10)
    drum(neck + Vector3.UP * size * .333, r * .32, r * .36, size * .14, CEDAR, 9)
    _box(p + Vector3(-r * .28, size * .65, r * .934), Vector3(.115, size * .39, .026), color.lightened(.49))
    if size < .5:
        _box(p + Vector3(0, size * .47, r * .943), Vector3(r * .76, size * .33, .028), RIM)

func _plant(p: Vector3, size: float, flowers: Color, seed: int) -> void:
    var pot := Color("ac6040")
    drum(p, size * .69, size, size * .68, pot, 10)
    drum(p + Vector3.UP * size * .60, size * 1.02, size * 1.02, size * .21, pot.lightened(.18), 10)
    drum(p + Vector3.UP * size * .81, size * .87, size * .87, .008, OAK, 10)
    for i in 7:
        var angle := TAU * i / 7 + float(seed) * .65
        var across := radial(angle)
        var wing := Vector3(across.z, .0, -across.x) * size
        var stem := p + Vector3.UP * size * .78 + across * size * .13
        var tip := p + Vector3.UP * size * (1.72 + (i % 3) * .25) + across * size * (.50 + (i % 2) * .38)
        var leaf := stem.lerp(tip, .52) + across * size * .24
        _tri(stem, leaf + wing * .23, tip, Color("498a47"))
        _tri(stem, tip, leaf - wing * .19, Color("85ae49"))
        if (i + seed) % 3 == 0:
            _fruit(tip - Vector3.UP * .055, size * .19, flowers)

func _market() -> void:
    var layout: Array = BLOCKS["market"]
    var counter := _service(LAGOON)
    _book(counter + Vector3(-.51, 0, .06), FORGE_RED, false)
    _scales(counter + Vector3(.64, .0, -.10))
    for i in 6:
        var q := counter + Vector3(-.20 + (i % 3) * .105, .013 + float(i / 3) * .017, .35 - (i % 2) * .087)
        drum(q, .056, .056, .027, GOLD, 8)
    for i in [1, 2]:
        var p := _backcase(layout[i], 3.52, CEDAR if i == 1 else LAGOON)
        for row in 4:
            for col in 5:
                var q := p + Vector3((col - 2) * .88, .23 + float(row) * .85, .03)
                if (col + row + i) % 3 == 0:
                    _cask(q, .30 + .029 * (row % 2), FRUIT[(row + col) % 4])
                elif i == 1:
                    _box(q + Vector3.UP * .13, Vector3(.70, .26, .52), FRUIT[(row + col) % 4].darkened(.10))
                    _box(q + Vector3(.10, .24, .035), Vector3(.085, .053, .46), RIM)
                else:
                    _bottle(q, .30, POTIONS[(row + col) % POTIONS.size()].darkened(.10), 2)
    _produce_display(layout[3], CRIMSON, 0)
    _produce_display(layout[4], LAGOON, 2)
    for i in [5, 6]:
        var p := _center(layout[i])
        _crate(p + Vector3(-.57, 0, .24), Vector2(1.3, 1.34), .71, CEDAR)
        _crate(p + Vector3(-.57, .71, .24), Vector2(.93, .91), .41, EDGE)
        _cask(p + Vector3(.66, 0, -.21), .58, Color("625752"))

func _produce_display(bounds: Rect2, dye: Color, offset: int) -> void:
    var p := _worktop(bounds, 1.04, dye, true)
    var w := bounds.size.x
    var d := bounds.size.y
    for side: float in [-1., 1.]:
        _box(p + Vector3(side * (w * .50 - .16), 1.40, -d * .39), Vector3(.14, 2.84, .15), OAK)
    for i in 10:
        var x := -w * .50 + w * i / 10.0
        var left := p + Vector3(x, 2.84, -d * .47)
        var right := left + Vector3.RIGHT * (w / 10.0)
        var drop := Vector3(0, -.35, d * .91)
        var stripe := dye if i % 2 == 0 else RIM
        _quad(left, right, right + drop, left + drop, stripe)
        _quad(left + drop, right + drop, right + drop - Vector3.UP * .12, left + drop - Vector3.UP * .12, stripe.darkened(.12))
        _tri(left + drop - Vector3.UP * .12, right + drop - Vector3.UP * .12, (left + right) * .5 + drop - Vector3.UP * .22, stripe)
    for row in 2:
        for col in 3:
            var q := p + Vector3((col - 1) * (w - .48) / 3.0, 0, (row - .5) * d * .47)
            _crate(q, Vector2((w - .61) / 3.0, d * .42), .21, CEDAR.lightened(.10 * row))
            for item in 6:
                var fruit := q + Vector3((item % 3 - 1) * .23, .20, (item / 3 - .5) * .23)
                _fruit(fruit, .108 + .018 * ((row + item) % 3), FRUIT[(col + row + offset) % FRUIT.size()])
            _box(q + Vector3(0, .12, d * .225), Vector3(.24, .108, .032), RIM)

func _crate(p: Vector3, size: Vector2, height: float, color: Color) -> void:
    _box(p + Vector3.UP * height * .37, Vector3(size.x, height * .74, size.y), color)
    _box(p + Vector3.UP * .064, Vector3(size.x, .128, size.y), OAK)
    for side: float in [-1.0, 1.0]:
        _box(p + Vector3(side * (size.x * .5 - .047), height * .83, 0), Vector3(.095, height * .36, size.y), EDGE)
        _box(p + Vector3(0, height * .83, side * (size.y * .5 - .050)), Vector3(size.x, height * .36, .10), EDGE)
        for x: float in [-1.0, 1.0]:
            _box(p + Vector3(x * (size.x * .5 - .09), height * .45, side * (size.y * .5 - .018)), Vector3(.13, height * .68, .04), OAK)

func _fruit(p: Vector3, radius: float, color: Color) -> void:
    drum(p, radius * .64, radius, radius * .48, color.darkened(.16), 7)
    drum(p + Vector3.UP * radius * .48, radius, radius * .69, radius * .67, color, 7)
    drum(p + Vector3.UP * radius * 1.15, radius * .69, radius * .23, radius * .27, color.lightened(.12), 7)

func _cask(p: Vector3, radius: float, inset: Color) -> void:
    drum(p, radius * .73, radius, radius * .49, CEDAR, 12)
    drum(p + Vector3.UP * radius * .49, radius, radius * .84, radius * .75, CEDAR.lightened(.09), 12)
    drum(p + Vector3.UP * radius * .32, radius * .96, radius, radius * .14, IRON, 12)
    drum(p + Vector3.UP * radius * .93, radius * .92, radius * .91, radius * .13, IRON, 12)
    drum(p + Vector3.UP * radius * 1.24, radius * .87, radius * .87, radius * .11, OAK, 12)
    drum(p + Vector3.UP * radius * 1.35, radius * .72, radius * .72, .022, inset, 12)

func _book(p: Vector3, cover: Color, open: bool) -> void:
    var span := .63 if open else .47
    _box(p + Vector3.UP * .036, Vector3(span, .072, .40), cover)
    _box(p + Vector3.UP * .09, Vector3(span - .041, .065, .37), RIM)
    if open:
        _box(p + Vector3.UP * .126, Vector3(.038, .022, .35), CEDAR)
        for side: float in [-1.0, 1.0]:
            for i in 4:
                _box(p + Vector3(side * .155, .129, (i - 1.5) * .065), Vector3(.17 - .023 * (i % 3), .009, .013), Color("a38e72"))
    else:
        _box(p + Vector3.UP * .135, Vector3(span, .026, .40), cover.lightened(.09))
        _box(p + Vector3(0, .153, .0), Vector3(.21, .012, .122), BRASS)

func _scales(p: Vector3) -> void:
    drum(p, .215, .18, .085, OAK, 10)
    drum(p + Vector3.UP * .08, .077, .051, .51, BRASS, 8)
    beam(p + Vector3(-.37, .585, 0), p + Vector3(.37, .63, 0), .066, .055, BRASS)
    for side: float in [-1.0, 1.0]:
        var pivot := p + Vector3(side * .36, .608 + .025 * side, .0)
        var plate := pivot - Vector3.UP * .34
        for i in 3:
            beam(pivot, plate + radial(TAU * i / 3) * .125, .023, .023, OAK)
        drum(plate - Vector3.UP * .034, .092, .15, .054, BRASS, 10)

extends "res://scripts/atlas/guild_fittings.gd"
## 保留后墙整跨高度。正面剖切时仍能看见梁下的彩幔和接待檐。
const WALNUT := Color("623b36")
const GILT := Color("dea958")
const SEA := Color("266467")
const MOSS := Color("3b7260")
const BERRY := Color("9e3645")

func build() -> void:
    _paving()
    finish()

func _paving() -> void:
    # 用石材嵌条标识主通道和横向通路，地面全程平齐。
    for s: float in [-1.,1.]:
        var axis:=G.AXIS+s*1.45
        var mid:=G.AISLE.get_center().y
        _box(Vector3(axis,.015,mid),Vector3(.31,.013,G.AISLE.size.y),Color("40585b"))
        for offset: float in [-.13,.13]:
            _box(Vector3(axis+offset,.024,mid),Vector3(.027,.006,G.AISLE.size.y),Color("d0af75"))
    for z: float in [G.CROSS_AISLE.position.y,G.CROSS_AISLE.end.y]:
        _box(Vector3((G.WEST+G.AXIS-1.45)*.5,.013,z),Vector3(G.AXIS-1.45-G.WEST,.017,.157),Color("637170"))
    # 织毯止于梯前横道，露出交汇处的罗盘石。
    _runner(G.AISLE.position.y+.22,G.CROSS_AISLE.position.y-.18)
    if G.AISLE.end.y-G.CROSS_AISLE.end.y>1.22: _runner(G.CROSS_AISLE.end.y+.18,G.AISLE.end.y-.34)
    var p:=Vector3(G.AXIS,.032,G.CROSS_AISLE.get_center().y)
    for i in 24:
        var a:=radial(TAU*i/24.)
        var b:=radial(TAU*(i+1)/24.)
        _quad(p+a*.85,p+b*.85,p+b*1.02,p+a*1.02,Color("475657"))
        _quad(p+a*.94,p+b*.94,p+b*.975,p+a*.975,Color("cea559"))
    for i in 8:
        var arm:=radial(TAU*i/8.)
        var left:=radial(TAU*(i+.5)/8.)*.23
        var right:=radial(TAU*(i-.5)/8.)*.23
        var tip:=arm*(.84 if i%2==0 else .6)
        _tri(p,p+left,p+tip,Color("b18452"))
        _tri(p,p+right,p+tip,Color("326567"))
    drum(p+Vector3.UP*.001,.136,.135,.006,GILT,8)


func _runner(lo: float,hi: float) -> void:
    var p:=Vector3(G.AXIS,.023,(lo+hi)*.5)
    var d:=hi-lo
    _box(p,Vector3(2.39,.023,d),PATINA)
    _box(p+Vector3.UP*.014,Vector3(1.88,.012,d-.45),Color("277783"))
    for side: float in [-1.,1.]:
        for edge: float in [.956,1.122]:
            _box(p+Vector3(side*edge,.023,0),Vector3(.037,.008,d-.147),GILT)
        var end:=p+Vector3(0,.023,(d*.5-.136)*side)
        _box(end,Vector3(2.23,.009,.058),GILT)
        for j in range(-4,5):
            var c:=end+Vector3(.212*j,.006,-side*.246)
            var arm:=Vector3.RIGHT*.083
            var tip:=Vector3.BACK*.135
            _quad(c+tip,c+arm,c-tip,c-arm,GILT if j%2==0 else SEA)

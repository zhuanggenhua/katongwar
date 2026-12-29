extends RefCounted
## 独立的编队排练。只给名册传入这份数据，不替换旅程或参加野外战斗。
const Roster := preload("res://scripts/atlas/journey_roster.gd")
const TYPES := [Roster.GUARD,preload("res://data/archers.tres"),preload("res://data/spears.tres")]

static func build(small: bool=false) -> Roster:
    var demo := Roster.new(0)
    if small:
        for j in 3: demo.enlist(TYPES[j],[42,32,24][j])
        var wounded: Dictionary = {}
        demo.companies[0].deploy(wounded)
        wounded.guard_3 = Roster.GUARD.health*.75
        wounded.guard_4 = Roster.GUARD.health*.5
        demo.companies[0].regroup(wounded)
        return demo
    for i in 42:
        var stats: TroopStats = TYPES[(i+int(i/5.))%3]
        var count: int = 5+(i*7+3)%13
        var unit := demo.enlist(stats,count)
        var hp: Dictionary = {}
        unit.deploy(hp)
        if i%4==0: hp.guard_3 = stats.health*.5
        if i%5==0: hp.guard_4 = 0.
        if i==31:
            for key: String in hp: hp[key]=0.
        unit.regroup(hp)
    return demo

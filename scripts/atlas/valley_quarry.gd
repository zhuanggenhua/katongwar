extends RefCounted
## 魔物沿草地活动，和劫匪共用寻路、观察和追击规则，各自拥有独立状态。
const March := preload("res://scripts/atlas/valley_march.gd")
const Sight := preload("res://scripts/atlas/valley_sight.gd")
const AREA := Vector2(-1.5, 16.5)
## 只为守卫这片草地而离开巡线。开阔地视距更远，能看见路人也不必追上主路。
const TERRITORY_RADIUS := 7.0
const PATROL := {"a": AREA + Vector2(-1.0, -0.5), "b": AREA + Vector2(1.0, 0.5), "seconds": 4.5}
var pursuit := March.Pursuit.new()
var watch := March.Watch.new()
var separated := true
var _last_contact := Vector2.INF
var detected := false
## 玩家当前的追踪命令和情报。pursuit.last_seen 则是巨蛙看到玩家的位置。
var following := false
var last_sighting := Vector2.INF

func stop_tracking() -> void:
    following = false
    last_sighting = Vector2.INF

func observe_target(sight: Sight) -> Vector2:
    if sight.sees(pursuit.pos):
        last_sighting = pursuit.pos
    return last_sighting if last_sighting.is_finite() else AREA

func advance(nav: March.Routes, sight: Sight, clock: float, dt: float, player: Vector2, able: bool) -> bool:
    var t := clock - pursuit.delay
    pursuit.advance(nav, clock, dt, March.at(PATROL, t), March.heading(PATROL, t))
    watch.orient(sight.terrain, pursuit.pos, pursuit.facing)
    var guarding := pursuit.state == March.Pursuit.State.PATROL
    var in_range := not guarding or player.distance_to(AREA) <= TERRITORY_RADIUS
    detected = watch.detects(player, sight.concealed) and in_range
    if dt <= 0.0 or not able: return false
    var distance := pursuit.pos.distance_to(player)
    if not separated and not following:
        if player.distance_to(_last_contact) < March.REACH + 0.6 or distance <= March.REACH: return false
        separated = true
    # 主动走近和被追上共用一个判定。在 observe 触发归队之前冻结相遇现场。
    if distance <= March.REACH: return true
    pursuit.observe(nav, clock, dt, player if detected else Vector2.INF, March.REACH)
    return false

func disengage(nav: March.Routes, clock: float, player: Vector2) -> void:
    separated = false
    _last_contact = player
    if pursuit.state in [March.Pursuit.State.CHASE, March.Pursuit.State.SEARCH]:
        pursuit._back(nav)
    pursuit.let_pass(clock)

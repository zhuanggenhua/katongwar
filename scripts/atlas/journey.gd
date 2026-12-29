extends RefCounted
## 仅保留本次出行的状态。所有快捷办理和店面入口走同一笔交易。
enum Stage { AVAILABLE, ACCEPTED, COLLECTED, PAID }
const HuntContract := preload("res://scripts/atlas/hunt_contract.gd")
const Roster := preload("res://scripts/atlas/journey_roster.gd")
const TRAINING_COST := 10
const DELIVERY_REWARD := 35
const DELIVERY_NAME := "麦风急送"
const DELIVERY_TITLE := DELIVERY_NAME + "　·　报酬 %d 金" % DELIVERY_REWARD
## 旅程随身物品，未登记时也能收取魔物掉落。公会交付直接消耗这里的库存。
var inventory: Dictionary[StringName,int] = {}
var roster := Roster.new()
var hunt := HuntContract.new(inventory, roster)
var stage := Stage.AVAILABLE
var coins := 60
var rations := 4
var potions := 0
var honed := false

func training_limit(unit: Roster.Company) -> int:
    return mini(roster.trainable(unit), floori(maxi(0, coins) / float(TRAINING_COST)))

func train(unit: Roster.Company, route: String, amount: int) -> Roster.Company:
    var count: int = mini(amount, training_limit(unit))
    if count <= 0 or not roster.instructor(route): return null
    var target: TroopStats = Roster.TRAINING[route]
    # 同一生命上限，直接保留逐档伤势。部分训练从高生命档拆出，重伤始终留队。
    if target.health != unit.stats.health:
        push_error("训练兵种的生命上限与盾卫不一致")
        return null
    var trained: Roster.Company = unit if count == unit.total() else roster.split(unit, count)
    if not trained: return null
    trained.stats = target
    coins -= count * TRAINING_COST
    return trained

func goal() -> String:
    return ["前往晴钟城 · 拜访冒险者公会","委托 · 去麦风磨坊取面粉","委托 · 回公会交付面粉","委托完成 · 麦风急送"][stage]

func hunt_goal() -> String:
    if hunt.ready_to_claim(): return "回公会交 %d 条%s领赏" % [hunt.COUNT,hunt.PROOF_NAME]
    if hunt.healthy_count() == 0: return "全员负伤 · 去公会前台疗伤"
    if hunt.has_notice: return "把巨蛙委托交给公会接待员"
    if hunt.active():
        return "%s · %s %d/%d" % [hunt.AREA, hunt.PROOF_NAME, hunt.proof_count(), hunt.COUNT]
    if hunt.stage == HuntContract.Stage.PAID: return "委托完成 · 讨伐%s" % hunt.TITLE
    return ""

func transact_hunt(desk: String, action: String) -> String:
    if action == "hunt_heal":
        if not hunt.can_heal_at(desk): return ""
    elif action != hunt.action_at(desk): return ""
    match action:
        "hunt_accept":
            hunt.has_notice = false
            hunt.stage = HuntContract.Stage.ACCEPTED
            return "已接取 · 讨伐%s" % hunt.TITLE
        "hunt_heal":
            hunt.heal()
            return "队员伤势已恢复"
        "hunt_claim":
            if not hunt.redeem(): return ""
            coins += hunt.REWARD
            return "交付%s × %d · 金币 +%d" % [hunt.PROOF_NAME,hunt.COUNT,hunt.REWARD]
    return ""

func offer(key: String) -> Array:
    match key:
        "city": return ["商路在此交汇。穿过南门便是公会广场。","步行进城"]
        "gate": return ["回到南门外，继续在河谷行军。","离开城镇"]
        "guild":
            return [
                [DELIVERY_TITLE+"\n到城西南的磨坊取一袋面粉，送回公会。","接受委托"],
                ["磨坊在城西南，出南门沿麦田向西走。",""],
                ["面粉已经收到，今晚的庆功宴有着落了。","交付并领取 %d 金" % DELIVERY_REWARD],
                ["麦风急送已结清。",""]
            ][stage]
        "mill": return ["磨坊主已经备好公会预订的面粉。","取走面粉"] if stage==Stage.ACCEPTED else ["风车沿着河谷的风向转动，面粉由公会统订。",""]
        "mine": return ["矿道暂时封闭。守卫指向河对岸的公会。",""]
        "market","village": return ["买一篮干粮，补充 3 份口粮。","花 8 金购买" if coins>=8 else ""]
        "master","notices":
            if stage==Stage.AVAILABLE: return offer("guild")
            if stage==Stage.COLLECTED: return ["把面粉送到一楼前台，接待员会结清报酬。",""]
            return offer("guild")
        "serve":
            if stage==Stage.COLLECTED: return offer("guild")
            if stage==Stage.ACCEPTED: return ["委托已登记。请将麦风磨坊的面粉带来验收。",""]
            if stage==Stage.PAID: return offer("guild")
            return ["左边木板上有新委托，看中哪张就拿来给我。",""]
        "council": return ["护卫队正在地图上核对明早的行军路线。",""]
        "bar": return ["一杯红麦啤酒，配一小碟烤面包。","花 2 金点单" if coins>=2 else ""]
        "meal": return ["热汤和烤面包，补充 2 份口粮。","花 5 金用餐" if coins>=5 else ""]
        "forge": return ["剑刃已经磨好。",""] if honed else ["请铁匠打磨领队的佩剑。","花 12 金磨剑" if coins>=12 else ""]
        "herbs": return ["购入一瓶草药。","花 6 金购买" if coins>=6 else ""]
    return ["",""]

func transact(key: String) -> String:
    if offer(key)[1]=="": return ""
    match key:
        "guild","master","notices","serve":
            if stage==Stage.AVAILABLE:
                stage=Stage.ACCEPTED
                return "已接取 · 麦风急送"
            stage=Stage.PAID
            coins+=DELIVERY_REWARD
            return "委托完成 · 金币 +%d" % DELIVERY_REWARD
        "mill":
            stage=Stage.COLLECTED
            return "已取得公会订购的面粉"
        "bar":
            coins-=2
            return "喝了一杯红麦啤酒"
        "meal":
            coins-=5
            rations+=2
            return "口粮 +2"
        "market","village":
            coins-=8
            rations+=3
            return "口粮 +3"
        "forge":
            coins-=12
            honed=true
            return "佩剑已打磨"
        "herbs":
            coins-=6
            potions+=1
            return "草药 +1"
    return ""

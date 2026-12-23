extends RefCounted
## 仅保留本次出行的状态。所有快捷办理和店面入口走同一笔交易。
enum Stage { AVAILABLE, ACCEPTED, COLLECTED, PAID }
var stage := Stage.AVAILABLE
var coins := 60
var rations := 4
var potions := 0
var honed := false

func goal() -> String:
    return ["前往晴钟城 · 拜访冒险者公会","委托 · 去麦风磨坊取面粉","委托 · 回公会交付面粉","委托完成 · 麦风急送"][stage]

func offer(key: String) -> Array:
    match key:
        "city": return ["商路在此交汇。穿过南门便是公会广场。","步行进城"]
        "gate": return ["回到南门外，继续在河谷行军。","离开城镇"]
        "guild":
            return [
                ["麦风急送　·　报酬 35 金\n到城西南的磨坊取一袋面粉，送回公会。","接受委托"],
                ["磨坊在城西南，出南门沿麦田向西走。",""],
                ["面粉已经收到，今晚的庆功宴有着落了。","交付并领取 35 金"],
                ["麦风急送已结清。今日没有其他委托。",""]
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
            return ["这里办理委托登记和素材回收。\n左手边的任务板或二楼会长都能接取委托。",""]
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
            coins+=35
            return "委托完成 · 金币 +35"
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

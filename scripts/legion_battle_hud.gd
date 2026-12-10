class_name LegionBattleHUD
extends CanvasLayer

signal start_requested
signal pause_requested
signal rally_requested
signal spell_requested
signal regiment_selected(index: int)

@export var aftermath_action_text: String = ""

var _notice_remaining: float = 0.0

@onready var _strength: Label = $Root/Top/Strength
@onready var _phase: Label = $Root/Top/Phase
@onready var _objective: Label = $Root/Top/StrengthHint
@onready var _banner: Label = $Root/Banner
@onready var _context: Label = $Root/Context
@onready var _detail: Label = $Root/Bottom/Detail
@onready var _start: Button = $Root/Bottom/Start
@onready var _pause: Button = $Root/Bottom/Pause
@onready var _rally: Button = $Root/Bottom/Rally
@onready var _spell: Button = $Root/Bottom/Spell
@onready var _cards: Array[Button] = [
    $Root/Bottom/Card1,
    $Root/Bottom/Card2,
    $Root/Bottom/Card3,
    $Root/Bottom/Card4,
]

func _ready() -> void:
    _start.pressed.connect(start_requested.emit)
    _pause.pressed.connect(pause_requested.emit)
    _rally.pressed.connect(rally_requested.emit)
    _spell.pressed.connect(spell_requested.emit)
    for index: int in _cards.size():
        _cards[index].pressed.connect(regiment_selected.emit.bind(index))

func advance_notice(delta: float) -> void:
    _notice_remaining = maxf(0.0, _notice_remaining - delta)
    if _notice_remaining <= 0.0:
        _banner.text = ""

func show_notice(text: String, duration: float) -> void:
    _banner.text = text
    _notice_remaining = duration

func refresh(battle: LegionBattle) -> void:
    var active: Array[int] = [0, 0]
    var fleeing: Array[int] = [0, 0]
    for regiment: LegionRegiment in battle.regiments:
        var living: int = regiment.living_count()
        if regiment.routing or regiment.withdrawn:
            fleeing[regiment.team] += living
        else:
            active[regiment.team] += living
    _strength.text = "我方  %02d    /    %02d  敌方" % [active[battle.player_team], active[1 - battle.player_team]]
    _objective.text = battle.village_objective_text()
    _objective.modulate = Color("ffc0a4") if battle.village_capture_elapsed > 0.0 else Color.WHITE

    var phase_text: String = "部署中"
    if battle.tactical_pause:
        phase_text = "已暂停"
    elif battle.ended:
        phase_text = "战斗结束"
    elif battle.started:
        phase_text = "交战中"
    _phase.text = "%s   %02d:%02d  ·  %.2f×" % [
        phase_text, floori(battle.elapsed / 60.0), int(battle.elapsed) % 60, battle.speed,
    ]
    _start.text = "重开 [R]" if battle.started else "开始战斗 [Enter]"
    if battle.ended and not aftermath_action_text.is_empty():
        _start.text = aftermath_action_text
    _pause.text = "继续 [Space]" if battle.tactical_pause else "暂停 [Space]"
    _spell.text = "震慑 %.0fs" % battle.spell_ready if battle.spell_ready > 0.0 else "震慑冲击 [Q]"

    var owned: Array[LegionRegiment] = []
    for regiment: LegionRegiment in battle.regiments:
        if regiment.controller_id == 0: owned.append(regiment)
    for index: int in _cards.size():
        _cards[index].visible = index < owned.size()
        if index >= owned.size(): continue
        var regiment: LegionRegiment = owned[index]
        _cards[index].text = "%d   %s\n%d / %d    士气 %d\n%s" % [
            index + 1, regiment.stats.title, regiment.living_count(), regiment.initial_count,
            int(regiment.morale), "已撤离" if regiment.withdrawn else regiment.order_text,
        ]
        _cards[index].modulate = Color("b2ecff") if regiment.selected else Color.WHITE

    _update_context(battle)
    _update_selection(battle.selected_regiments(), fleeing)

func _update_context(battle: LegionBattle) -> void:
    var regiment: LegionRegiment = battle.hover_regiment
    var point: Vector2 = battle.mouse_world
    if battle.right_down:
        _context.text = "拖拽列阵 · 金色为落点\n红圈受阻：部队会收拢通过"
    elif regiment != null:
        _context.text = "%s · %s\n%d 人  士气 %d  %s" % [
            "我军" if regiment.controller_id == 0 else "敌军", regiment.stats.title,
            regiment.living_count(), int(regiment.morale), regiment.order_text,
        ]
    elif battle.field.in_forest(point):
        _context.text = "树林：减速 / 降低箭伤"
    elif battle.field.in_ford(point):
        _context.text = "上游浅滩：窄道 / 涉水减速"
    elif not battle.started and battle.field.layout.deployment_zones[battle.player_team].has_point(point):
        _context.text = "本方部署区"
    else:
        _context.text = ""

func _update_selection(selection: Array[LegionRegiment], fleeing: Array[int]) -> void:
    if selection.size() != 1:
        _detail.text = "编队指挥\n已选 %d 支编队\n蓝方溃逃 / 离场 %d 人\n敌方溃逃 / 离场 %d 人" % [
            selection.size(), fleeing[0], fleeing[1],
        ]
        return

    var regiment: LegionRegiment = selection[0]
    var shields: int = 0
    for soldier: LegionSoldier in regiment.soldiers:
        if soldier.alive and soldier.shield > 0.0:
            shields += 1
    _detail.text = "%s\n%d 人 · %d 面盾完好\n体力 %d · 路点 %d\n%s" % [
        regiment.stats.title, regiment.living_count(), shields, int(regiment.stamina),
        regiment.commands.size(), regiment.order_text,
    ]

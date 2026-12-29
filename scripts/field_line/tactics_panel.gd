extends Control
## 仅修改会战持有的本场规则。收起后不参与战术计算或逐帧更新。
signal changed
signal close_requested

const ValleyUI := preload("res://scripts/atlas/valley_ui.gd")

const Doctrine := preload("res://scripts/field_line/doctrine.gd")
const Rule := preload("res://scripts/field_line/order_rule.gd")
const OVERVIEW := preload("res://scripts/field_line/overview.gd")
const SHEET := Vector2(1416,826)
const ROW_H := 106
const COL_W := 160
const KEYS := [&"priority",&"threshold",&"limit",&"hold"]
const HEADERS := ["优先级","触发距离（肩宽）","每岗人数上限","锁定时间（秒）"]
const DETAILS := {
	Rule.Kind.TURN: ["侧翼转向","脱战后，队心距最近敌人至少 %.1f 肩宽","转向邻近敌群，重新接敌时结束"],
	Rule.Kind.SEAL: ["封口","同一分队穿过两肩，纵深至少 %.1f 肩宽","整队拦截后援，威胁解除后释放"],
	Rule.Kind.WRAP: ["正面拦截","敌队纵深达到 %.1f 肩宽，正面队迎击","只调整队，不从邻队抽人"],
	Rule.Kind.RALLY: ["重新整队","队员到队心的平均距离达到 %.1f 肩宽","脱战者回队重排，队形收紧或接敌时结束"]
}
const MUTED := Color("b5c7d6")
const ACTIVE := Color("89ead9")

var _book: Doctrine
var _initial: Doctrine
var _limits: Dictionary[StringName,Vector3] = {}
var _buttons := Control.new()
var _font := SystemFont.new()
var _switches: Array[Button] = []
var _adjusters: Array[Button] = []
var _reset: Button
var _dispatch: Button
var _min_minus: Button
var _min_plus: Button

func _init() -> void:
	hide()
	mouse_force_pass_scroll_events = false

func bind(doctrine: Resource) -> void:
	assert(doctrine is Doctrine and doctrine.valid(), "战术表需要本场的四条有效规则")
	if doctrine!=_book:
		_book = doctrine
		_initial = _book.duplicate_deep(Resource.DEEP_DUPLICATE_ALL) as Doctrine
		# 与检查器共用范围与步长，避免战术表写出资源约束以外的值。
		for prop in _book.rules[0].get_property_list():
			var key: StringName = prop.name
			if key not in KEYS: continue
			var parts: PackedStringArray = prop.hint_string.split(",")
			_limits[key] = Vector3(parts[0].to_float(),parts[1].to_float(),parts[2].to_float())
	refresh()

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_font.font_names = PackedStringArray(["Microsoft YaHei UI","Microsoft YaHei","Noto Sans CJK SC"])
	_font.font_weight = 600
	var skin := preload("res://data/valley_controls.tres").duplicate() as Theme
	skin.default_font = _font
	skin.set_font_size("font_size","Button",19)
	_buttons.theme = skin
	_buttons.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_buttons)
	_reset = _button("恢复开战设置",Rect2(1206,26,174,48),_restore)
	for i in Rule.Kind.size():
		var y := 195+i*ROW_H
		_switches.append(_button("",Rect2(161,y,88,44),_toggle.bind(i)))
		for j in KEYS.size():
			for sign_value in [-1,1]:
				var x: int = 820+j*COL_W+sign_value*51
				var symbol := "−" if sign_value<0 else "+"
				_adjusters.append(_button(symbol,Rect2(x-20,y,40,44),_adjust.bind(i,KEYS[j],sign_value)))
	_dispatch = _button("",Rect2(36,612,208,46),_reserve_adjust.bind(0))
	_min_minus = _button("−",Rect2(478,615,40,40),_reserve_adjust.bind(-1))
	_min_plus = _button("+",Rect2(590,615,40,40),_reserve_adjust.bind(1))
	_button("返回战场   F2",Rect2(1206,739,174,52),close_requested.emit)
	resized.connect(_layout)
	_layout()
	refresh()

func _layout() -> void:
	var extent := (size-Vector2(32,24))/SHEET
	_buttons.scale = Vector2.ONE*clampf(minf(extent.x,extent.y),.01,1.)
	_buttons.position = ((size-SHEET*_buttons.scale)*.5).round()
	queue_redraw()

func _button(caption: String,area: Rect2,action: Callable) -> Button:
	var button := Button.new()
	button.text = caption
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.pressed.connect(action)
	_buttons.add_child(button)
	button.position = area.position
	button.size = area.size
	return button

func _toggle(i: int) -> void:
	var rule := _book.rules[i]
	rule.enabled = not rule.enabled
	refresh()
	changed.emit()

func _adjust(i: int,key: StringName,direction: int) -> void:
	var rule := _book.rules[i]
	var bounds := _limits[key]
	var steps := direction*(5 if Input.is_key_pressed(KEY_SHIFT) else 1)
	var value: float = rule.get(key)
	value = clampf(snappedf(value+steps*bounds.z,bounds.z),bounds.x,bounds.y)
	rule.set(key,roundi(value) if bounds.z>=1. else value)
	refresh()
	changed.emit()

func _reserve_adjust(delta: int) -> void:
	if delta==0: _book.dispatch = not _book.dispatch
	else: _book.minimum_column = clampi(_book.minimum_column+delta,4,15)
	refresh()
	changed.emit()

func _restore() -> void:
	_book.dispatch = _initial.dispatch
	_book.minimum_column = _initial.minimum_column
	for i in _book.rules.size():
		var rule := _book.rules[i]
		var original := _initial.rules[i]
		rule.enabled = original.enabled
		for key in KEYS: rule.set(key,original.get(key))
	refresh()
	changed.emit()

func refresh() -> void:
	if not _book or not _reset: return
	_dispatch.text = "预备队调度  开" if _book.dispatch else "预备队调度  关"
	_dispatch.add_theme_color_override("font_color",ACTIVE if _book.dispatch else MUTED)
	_min_minus.disabled = _book.minimum_column<=4
	_min_plus.disabled = _book.minimum_column>=15
	var dirty := _book.dispatch!=_initial.dispatch or _book.minimum_column!=_initial.minimum_column
	var index := 0
	for i in _book.rules.size():
		var rule := _book.rules[i]
		var original := _initial.rules[i]
		_switches[i].text = "已启用" if rule.enabled else "已停用"
		_switches[i].add_theme_color_override("font_color",ACTIVE if rule.enabled else MUTED)
		dirty = dirty or rule.enabled!=original.enabled
		for key in KEYS:
			var value: float = rule.get(key)
			var bounds := _limits[key]
			_adjusters[index].disabled = value<=bounds.x or is_equal_approx(value,bounds.x)
			_adjusters[index+1].disabled = value>=bounds.y or is_equal_approx(value,bounds.y)
			index += 2
			dirty = dirty or not is_equal_approx(value,original.get(key))
	_reset.disabled = not dirty
	queue_redraw()

func _label(x: int,y: int,text: String,px: int,color: Color,centre := false) -> void:
	var at := Vector2(x,y)
	if centre: at.x -= roundf(_font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x*.5)
	draw_string(_font,at,text,HORIZONTAL_ALIGNMENT_LEFT,-1,px,color)

func _draw() -> void:
	if not _book: return
	draw_rect(Rect2(Vector2.ZERO,size),Color("06121da8"))
	draw_set_transform(_buttons.position,0.,_buttons.scale)
	ValleyUI.panel(self,Rect2(Vector2.ZERO,SHEET),ValleyUI.INK,ValleyUI.HONEY)
	ValleyUI.icon(self,"fight",Rect2(33,30,46,46))
	_label(91,64,"会战战术",32,OVERVIEW.GOLD)
	_label(243,61,"双方共用。空闲预备队按优先级整队调动。同级按表中顺序执行。",21,OVERVIEW.WHITE)
	draw_rect(Rect2(1,100,SHEET.x-2,64),Color("125a5b"))
	_label(36,140,"战术规则",20,OVERVIEW.BLUE)
	_label(274,140,"触发条件与行动",20,OVERVIEW.BLUE)
	for j in HEADERS.size():
		_label(820+j*COL_W,140,HEADERS[j],19,OVERVIEW.BLUE,true)
	for i in _book.rules.size():
		var rule := _book.rules[i]
		var text: Array = DETAILS[rule.kind]
		var y := 217+i*ROW_H
		var ink := OVERVIEW.WHITE if rule.enabled else MUTED
		_label(36,y+8,text[0],23,ink)
		_label(274,y-8,text[1]%rule.threshold,20,ink)
		_label(274,y+24,text[2],19,MUTED)
		for j in KEYS.size():
			var key: StringName = KEYS[j]
			var fmt := "%d" if _limits[key].z>=1. else "%.1f"
			_label(820+j*COL_W,y+8,fmt%rule.get(key),22,ink,true)
		draw_line(Vector2(36,y+53),Vector2(1380,y+53),Color("357773"))
	_label(274,643,"敌队最少过线人数",21,OVERVIEW.WHITE)
	_label(554,643,str(_book.minimum_column),22,OVERVIEW.GOLD,true)
	_label(675,643,"观察通路   →   正面拦截   →   截后夹击   →   解除",21,ACTIVE)
	_label(36,711,"每个封口或夹击岗位调一支完整预备队。人数上限低于编制时，会跳过超额队伍。",19,MUTED)
	_label(36,771,"仅本场生效，不写入文件。返回战场后按 R 重开恢复原配置。",20,OVERVIEW.GOLD)
	_label(700,771,"按住 Shift 点击加减键可一次调 5 格。",19,MUTED)

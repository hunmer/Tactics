extends Control

signal action_requested(action: String, payload: Dictionary)

const ComponentThemeScript = preload("res://ui/theme/component_theme.gd")
const Ui = preload("res://ui/srpg/srpg_ui.gd")
const TurnCard = preload("res://ui/layouts/turn_card.tscn")

var model: Dictionary = {}
var _map_minute := -1
var _turn_order: PixelHBox
var _turn_scroll: ScrollContainer
var _selected_card: SrpgRingAvatar
var _reveal_selection := false
var _last_turn_selected_id: String = ""


func _notification(what: int) -> void:
	if what != NOTIFICATION_SCENE_INSTANTIATED:
		return
	_turn_order = %BattleTurnOrder
	_turn_scroll = %TurnScroll
	_turn_scroll.gui_input.connect(_on_turn_scroll_input)
	_turn_scroll.resized.connect(func():
		_reveal_selection = true
		_turn_order.queue_sort()
	)
	_turn_order.sort_children.connect(_reveal_turn_card, CONNECT_DEFERRED)


func set_map_time(progress: float) -> void:
	var minute := floori(progress * 1440.0 + 0.000001) % 1440
	if minute == _map_minute:
		return
	_map_minute = minute
	%MapTime.text = "%02d:%02d" % [floori(minute / 60.0), minute % 60]


func _on_turn_scroll_input(event: InputEvent) -> void:
	# 横向触控板和触屏拖动交给 ScrollContainer，普通滚轮按卡片宽度移动。
	if event is InputEventMouseButton and event.pressed and not event.shift_pressed:
		if event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			var direction := 1 if event.button_index == MOUSE_BUTTON_WHEEL_DOWN else -1
			var stride := ComponentThemeScript.SRPG_TURN_CARD_WIDTH + _turn_order.gap
			_turn_scroll.scroll_horizontal += direction * maxi(1, roundi(stride * event.factor))
			_turn_scroll.accept_event()


func _reveal_turn_card() -> void:
	if _reveal_selection and is_instance_valid(_selected_card):
		_turn_scroll.ensure_control_visible(_selected_card)
	_reveal_selection = false


func set_model(value: Dictionary) -> void:
	model = value
	%RoundNumber.text = "第 %s 轮" % str(model.get("turn", "—"))
	Ui.clear_children(_turn_order)
	var units := _ordered_units()
	_selected_card = null
	%SelectedName.text = "未选择"
	%SelectedName.tooltip_text = ""
	if units.is_empty():
		_last_turn_selected_id = ""
		_turn_order.add_child(Ui.placeholder("等待战斗单位"))
		return
	var selected_id := str(model.get("selected_unit_id", ""))
	if selected_id != _last_turn_selected_id:
		_reveal_selection = true
		_last_turn_selected_id = selected_id
	for unit: Dictionary in units:
		var unit_id := str(unit.get("id", ""))
		var avatar: SrpgRingAvatar = TurnCard.instantiate()
		avatar.reduce_motion = bool(model.get("reduce_motion", false))
		avatar.custom_minimum_size.x = ComponentThemeScript.SRPG_TURN_CARD_WIDTH
		avatar.name = "TurnUnit_%s" % unit_id
		avatar.set_unit(unit, unit_id == selected_id)
		avatar.pressed.connect(func() -> void:
			action_requested.emit("battle.select_unit", {"screen_id": "battle", "unit_id": unit_id})
		)
		_turn_order.add_child(avatar)
		if unit_id == selected_id:
			_selected_card = avatar
			%SelectedName.text = str(unit.get("name", "未命名单位"))
			%SelectedName.tooltip_text = %SelectedName.text


func _ordered_units() -> Array:
	var units: Array = model.get("units", [])
	var order: Array = model.get("turn_order", [])
	if order.is_empty():
		return units
	var by_id: Dictionary = {}
	for value: Variant in units:
		if value is Dictionary:
			by_id[str(value.get("id", ""))] = value
	var result: Array = []
	for id_value: Variant in order:
		var id := str(id_value)
		if by_id.has(id):
			result.append(by_id[id])
	return result

## srpg_battle_hud.gd — 底部行动序（与小地图同一行）、单位指令、角落信息与底部预测
@tool
class_name SrpgBattleHud
extends Control

signal action_requested(action: String, payload: Dictionary)

const ComponentThemeScript = preload("res://ui/theme/component_theme.gd")
const Palette = preload("res://scripts/ui/ui_theme.gd")
const Assets = preload("res://ui/srpg/srpg_assets.gd")
const Ui = preload("res://ui/srpg/srpg_ui.gd")
const TurnCard = preload("res://ui/layouts/turn_card.tscn")

var model: Dictionary = {}
var _map_minute := -1
var forecast: SrpgCombatForecast
var _turn_order: PixelHBox
var _turn_order_bar: Control
var _commands: PixelVBox
var _intel_open := false
var _minimap: SrpgMinimap
var _side_frame: PanelContainer
var _minimap_frame: PanelContainer
var _hover_card: PanelContainer
var _hover_portrait: TextureRect
var _hover_name: Label
var _hover_class: Label
var _turn_scroll: ScrollContainer
var _selected_card: SrpgRingAvatar
var _reveal_selection := false
var _last_turn_selected_id: String = ""


func _init() -> void:
	theme = ComponentThemeScript.create()


func _validate_property(property: Dictionary) -> void:
	# 主题由组件库构建，保存预览时不把整套主题写进场景。
	if property.name == "theme":
		property.usage = PROPERTY_USAGE_NONE


## 支持宿主在入树前注入模型。
func _bind_layout() -> void:
	_turn_order_bar = $BattleTurnOrderBar
	_turn_order = %BattleTurnOrder
	_commands = $BattleCommands
	_side_frame = $BattleTurnControls
	_minimap_frame = $BattleMinimap
	_minimap = $BattleMinimap/Map
	_hover_card = $BattleHoverUnit
	_hover_portrait = %Portrait
	_hover_name = %HoverUnitName
	_hover_class = %HoverUnitClass
	_hover_card.hide()
	forecast = $BattleForecast
	_turn_scroll = %TurnScroll
	_turn_scroll.gui_input.connect(_on_turn_scroll_input)
	_turn_scroll.resized.connect(func():
		_reveal_selection = true
		_turn_order.queue_sort()
	)
	_turn_order.sort_children.connect(_reveal_turn_card, CONNECT_DEFERRED)
	_side_frame.minimum_size_changed.connect(_layout_corners)
	_minimap.preview_changed.connect(func(cell: Vector2i) -> void:
		action_requested.emit("battle.minimap_preview", {"cell": cell})
	)
	forecast.action_requested.connect(action_requested.emit)
	%EndTurnButton.pressed.connect(func() -> void: action_requested.emit("battle.end_turn", {"screen_id": "battle"}))
	%UndoButton.pressed.connect(func() -> void: action_requested.emit("battle.undo", {"screen_id": "battle"}))
	%HostButton.pressed.connect(func() -> void:
		action_requested.emit("battle.host", {"screen_id": "battle", "enabled": not bool(model.get("hosting", false))})
	)


func set_map_time(progress: float) -> void:
	var minute := floori(progress * 1440.0 + 0.000001) % 1440
	if minute == _map_minute:
		return
	_map_minute = minute
	%MapTime.text = "%02d:%02d" % [floori(minute / 60.0), minute % 60]


func set_model(value: Dictionary) -> void:
	model = value
	_rebuild()
	if model.has("forecast") and model.get("forecast") is Dictionary:
		set_forecast(model["forecast"])
	else:
		clear_forecast()


func set_forecast(value: Dictionary) -> void:
	forecast.show_forecast(value)
	_layout_corners()


func clear_forecast() -> void:
	forecast.clear()
	_layout_corners()


func set_hovered_unit(unit: Dictionary) -> void:
	_hover_card.visible = not unit.is_empty()
	if unit.is_empty():
		return
	var portrait_value := str(unit.get("portrait", ""))
	_hover_portrait.texture = Assets.portrait(portrait_value, false)
	_hover_portrait.flip_h = Assets.should_flip(portrait_value, "left")
	_hover_name.text = str(unit["name"])
	_hover_class.text = "%s · Lv.%d" % [unit["class_name"], unit["level"]]
	_set_hover_meter(%HoverHp, %HoverHpValue, unit["hp"], unit["max_hp"])
	_set_hover_meter(%HoverMp, %HoverMpValue, unit["mp"], unit["max_mp"])
	_layout_corners()


func _set_hover_meter(bar: ProgressBar, label: Label, current: int, capacity: int) -> void:
	bar.max_value = maxi(capacity, 1)
	bar.value = current if capacity > 0 else 0
	label.text = "%d / %d" % [current, capacity]


func _notification(what: int) -> void:
	if Engine.is_editor_hint():
		return
	if what == NOTIFICATION_SCENE_INSTANTIATED:
		_bind_layout()
	elif what == NOTIFICATION_RESIZED:
		_layout_corners()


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


func set_intel_open(open: bool) -> void:
	_intel_open = open
	_side_frame.visible = not open
	_commands.visible = not open and not bool(model.get("action_menu_open", false))
	_layout_corners()


func _layout_corners() -> void:
	if forecast == null or size.y <= 0.0:
		return
	var margin := float(ComponentThemeScript.SRPG_SCREEN_MARGIN)
	_commands.reset_size()
	var bottom_limit := size.y - margin
	if forecast.visible:
		bottom_limit -= ComponentThemeScript.SRPG_FORECAST_HEIGHT + ComponentThemeScript.SPACE_SM
	var map_space := bottom_limit - _side_frame.get_rect().end.y - 3.0 * ComponentThemeScript.SPACE_SM
	_turn_order_bar.visible = not forecast.visible
	_minimap_frame.visible = not forecast.visible and not _intel_open and map_space > 0.0
	_minimap.fit_to_edge(clampf(map_space, 1.0, 160.0))
	_minimap_frame.reset_size()
	_minimap_frame.position = Vector2(size.x - margin - _minimap_frame.size.x, bottom_limit - _minimap_frame.size.y)
	# 行动序条与小地图同一行（共享底边），右边界让开小地图。
	var bar_height := float(ComponentThemeScript.SRPG_TURN_BAR_HEIGHT)
	var bar_right := size.x - margin
	if _minimap_frame.visible:
		bar_right = minf(bar_right, _minimap_frame.position.x - float(ComponentThemeScript.SPACE_SM))
	_turn_order_bar.offset_top = bottom_limit - size.y - bar_height
	_turn_order_bar.offset_bottom = bottom_limit - size.y
	_turn_order_bar.offset_right = maxf(bar_right, margin) - size.x
	var command_limit := _turn_order_bar.position.y - ComponentThemeScript.SPACE_SM - _commands.size.y
	_commands.position.y = maxf(margin, minf((size.y - _commands.size.y) * 0.5, command_limit))
	# 悬停情报卡退到行动序行上方，避免遮住头像按钮。
	_hover_card.reset_size()
	_hover_card.position = Vector2(margin, bottom_limit - bar_height - ComponentThemeScript.SPACE_SM - _hover_card.size.y)
	if _commands.visible and _commands.get_rect().intersects(_hover_card.get_rect()):
		_hover_card.position.x = _commands.get_rect().end.x + ComponentThemeScript.SPACE_SM


func _rebuild() -> void:
	_rebuild_turn_order()
	Ui.clear_children(_commands)
	_commands.visible = not _intel_open and not bool(model.get("action_menu_open", false))
	var selected_id := str(model.get("selected_unit_id", ""))
	for unit: Dictionary in model.get("units", []):
		if unit.get("id") == selected_id:
			_commands.add_child(action_heading("行动指令", str(unit.get("portrait", ""))))
			break
	var commands: Array = model.get("commands", [])
	if commands.is_empty():
		_commands.add_child(Ui.placeholder("选择单位后显示指令"))
	for value: Variant in commands:
		if not value is Dictionary:
			continue
		var command: Dictionary = value
		var command_id := str(command.get("id", ""))
		var button := Ui.button(str(command.get("label", command_id)), str(command.get("icon", "")), ComponentThemeScript.SRPG_BLADE_BUTTON)
		add_action_background(button)
		button.disabled = not bool(command.get("enabled", true)) or command_id.is_empty()
		button.pressed.connect(func() -> void:
			action_requested.emit("battle.command", {"screen_id": "battle", "command_id": command_id, "unit_id": selected_id})
		)
		_commands.add_child(button)

	var minimap: Dictionary = model.get("minimap", {})
	_minimap.set_model(minimap)
	var warning := String(minimap.get("warning", ""))
	%ReinforcementWarning.text = warning
	%ReinforcementWarning.visible = not warning.is_empty()
	%Divider.visible = warning.is_empty()
	%RoundNumber.text = "第 %s 轮" % str(model.get("turn", "—"))
	%BattleSidePhase.text = "回合 %s · %s" % [str(model.get("turn", "—")), str(model.get("phase", "未接入"))]
	%BattleSideObjective.text = str(model.get("objective", "胜利条件未接入"))
	%BattleSideObjective.tooltip_text = %BattleSideObjective.text
	%EndTurnButton.disabled = not bool(model.get("can_end_turn", false))
	%UndoButton.disabled = not bool(model.get("can_undo", false))
	%HostButton.disabled = not bool(model.get("can_host", false))
	%HostButton.text = "取消托管" if bool(model.get("hosting", false)) else "托管战斗"
	_layout_corners()


## 沿刀锋按钮的九宫格右端收口，保留金框外侧透明区域。
static func add_action_background(button: Button) -> void:
	var fill := Polygon2D.new()
	fill.name = "ActionBackground"
	fill.show_behind_parent = true
	fill.color = Color(Palette.SRPG_DEEP_INK, 0.94)
	button.add_child(fill)
	var fit := func() -> void:
		var w := button.size.x
		var h := button.size.y
		fill.polygon = PackedVector2Array([
			Vector2(0, 4), Vector2(w - 33, 4), Vector2(w - 29, h * 0.34),
			Vector2(w - 17, h * 0.5), Vector2(w - 29, h * 0.66),
			Vector2(w - 33, h - 4), Vector2(0, h - 4),
		])
	button.resized.connect(fit)
	fit.call()


static func action_heading(title: String, portrait_value: String) -> HBoxContainer:
	var header := Ui.hbox(ComponentThemeScript.SPACE_SM)
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var title_label := Ui.label(title, ComponentThemeScript.SRPG_GOLD)
	title_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title_label)
	var portrait := Ui.portrait(portrait_value, false, "left", true, Vector2.ONE * 40.0)
	portrait.name = "ActiveUnitPortrait"
	header.add_child(portrait)
	return header


func _rebuild_turn_order() -> void:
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

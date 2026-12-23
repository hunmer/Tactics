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
var forecast: SrpgCombatForecast
var _turn_order: PixelHBox
var _turn_order_bar: Control
var _commands: PixelVBox
var _minimap: SrpgMinimap
var _side_frame: PanelContainer
var _minimap_frame: PanelContainer
var _hover_card: PanelContainer
var _hover_portrait: TextureRect
var _hover_name: Label
var _hover_class: Label
var _turn_page: int = 0
var _turn_page_size: int = 1
var _turn_rebuild_queued: bool = false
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
	_turn_order_bar.resized.connect(_queue_turn_order_rebuild)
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
		_queue_turn_order_rebuild()


func _queue_turn_order_rebuild() -> void:
	if _turn_order == null or _turn_rebuild_queued:
		return
	_turn_rebuild_queued = true
	call_deferred("_rebuild_turn_order_deferred")


func _layout_corners() -> void:
	if forecast == null or size.y <= 0.0:
		return
	var margin := float(ComponentThemeScript.SRPG_SCREEN_MARGIN)
	_commands.reset_size()
	var bottom_limit := size.y - margin
	if forecast.visible:
		bottom_limit -= ComponentThemeScript.SRPG_FORECAST_HEIGHT + ComponentThemeScript.SPACE_SM
	var map_space := bottom_limit - _side_frame.get_rect().end.y - 3.0 * ComponentThemeScript.SPACE_SM
	_minimap_frame.visible = map_space > 0.0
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


func _rebuild_turn_order_deferred() -> void:
	_turn_rebuild_queued = false
	if is_instance_valid(_turn_order):
		_rebuild_turn_order()


func _rebuild() -> void:
	_rebuild_turn_order()
	Ui.clear_children(_commands)
	_commands.visible = not bool(model.get("action_menu_open", false))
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

	_minimap.set_model(model.get("minimap", {}))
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
	%SelectedName.text = "未选择"
	%SelectedName.tooltip_text = ""
	if units.is_empty():
		%TurnPage.text = "— / —"
		_last_turn_selected_id = ""
		_turn_page = 0
		_turn_order.add_child(Ui.placeholder("等待战斗单位"))
		return
	# 无横向滚动：按可用宽度分页。选中或分页容量变化时跳页，用户翻页浏览不被拉回。
	var previous_page_size := _turn_page_size
	var stride := float(ComponentThemeScript.SRPG_TURN_CARD_WIDTH + ComponentThemeScript.SPACE_XS)
	var available := _turn_order.size.x
	if units.size() * stride > available:
		available -= 144.0 # 翻页按钮及两侧间距。
	_turn_page_size = maxi(1, floori(available / stride))
	var max_page := maxi(0, int(ceil(float(units.size()) / _turn_page_size)) - 1)
	_turn_page = clampi(_turn_page, 0, max_page)
	var selected_id := str(model.get("selected_unit_id", ""))
	var selected_index := -1
	for index: int in range(units.size()):
		if str(units[index].get("id", "")) == selected_id:
			selected_index = index
			%SelectedName.text = str(units[index].get("name", "未命名单位"))
			%SelectedName.tooltip_text = %SelectedName.text
			break
	if selected_id != _last_turn_selected_id or previous_page_size != _turn_page_size:
		_last_turn_selected_id = selected_id
		if selected_index >= 0:
			_turn_page = selected_index / _turn_page_size
	%TurnPage.text = "%d / %d" % [_turn_page + 1, max_page + 1]
	var first := _turn_page * _turn_page_size
	var last := mini(units.size(), first + _turn_page_size)
	if units.size() > _turn_page_size:
		var previous := Ui.button("‹", "", ComponentThemeScript.SRPG_PLAQUE_SECONDARY)
		previous.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		previous.name = "TurnOrderPrevious"
		previous.disabled = _turn_page == 0
		previous.tooltip_text = "上一页行动顺序"
		previous.pressed.connect(func() -> void:
			_turn_page = maxi(0, _turn_page - 1)
			_rebuild_turn_order()
		)
		_turn_order.add_child(previous)
	for index: int in range(first, last):
		var unit: Dictionary = units[index]
		var unit_id := str(unit.get("id", ""))
		var avatar: SrpgRingAvatar = TurnCard.instantiate()
		avatar.custom_minimum_size.x = ComponentThemeScript.SRPG_TURN_CARD_WIDTH
		avatar.name = "TurnUnit_%s" % unit_id
		avatar.set_unit(unit, unit_id == selected_id)
		avatar.pressed.connect(func() -> void:
			action_requested.emit("battle.select_unit", {"screen_id": "battle", "unit_id": unit_id})
		)
		_turn_order.add_child(avatar)
	if units.size() > _turn_page_size:
		var next := Ui.button("›", "", ComponentThemeScript.SRPG_PLAQUE_SECONDARY)
		next.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		next.name = "TurnOrderNext"
		next.disabled = _turn_page == max_page
		next.tooltip_text = "下一页行动顺序（%d/%d）" % [_turn_page + 1, max_page + 1]
		next.pressed.connect(func() -> void:
			_turn_page = mini(max_page, _turn_page + 1)
			_rebuild_turn_order()
		)
		_turn_order.add_child(next)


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

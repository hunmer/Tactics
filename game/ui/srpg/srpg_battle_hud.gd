## srpg_battle_hud.gd — 底部行动序（与小地图同一行）、单位指令、角落信息与底部预测
@tool
class_name SrpgBattleHud
extends Control

signal action_requested(action: String, payload: Dictionary)

const ComponentThemeScript = preload("res://ui/theme/component_theme.gd")

var model: Dictionary = {}
var forecast: SrpgCombatForecast
var _turn_order_bar: Control
var _commands: PixelVBox
var _intel_open := false
var _minimap: SrpgMinimap
var _side_frame: PanelContainer
var _minimap_frame: PanelContainer
var _hover_card: PanelContainer


func _init() -> void:
	theme = ComponentThemeScript.create()


func _validate_property(property: Dictionary) -> void:
	# 主题由组件库构建，保存预览时不把整套主题写进场景。
	if property.name == "theme":
		property.usage = PROPERTY_USAGE_NONE


## 支持宿主在入树前注入模型。
func _bind_layout() -> void:
	_turn_order_bar = $BattleTurnOrderBar
	_commands = $BattleCommands
	_commands.action_requested.connect(action_requested.emit)
	_side_frame = $BattleTurnControls
	_minimap_frame = $BattleMinimap
	_minimap = $BattleMinimap/Content/Map
	_hover_card = $BattleHoverUnit
	_hover_card.hide()
	forecast = $BattleForecast
	_side_frame.minimum_size_changed.connect(_layout_corners)
	_minimap.zoom_changed.connect(_layout_corners)
	_minimap.preview_changed.connect(func(point: Vector2) -> void:
		action_requested.emit("battle.minimap_preview", {"point": point})
	)
	forecast.action_requested.connect(action_requested.emit)
	_side_frame.action_requested.connect(action_requested.emit)
	_turn_order_bar.action_requested.connect(action_requested.emit)


func set_map_time(progress: float) -> void:
	_turn_order_bar.set_map_time(progress)


func set_hovered_unit(unit: Dictionary) -> void:
	_hover_card.set_hovered_unit(unit)
	_layout_corners()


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


func _notification(what: int) -> void:
	if Engine.is_editor_hint():
		return
	if what == NOTIFICATION_SCENE_INSTANTIATED:
		_bind_layout()
	elif what == NOTIFICATION_RESIZED:
		_layout_corners()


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
	map_space -= _minimap_frame.get_theme_stylebox("panel").get_minimum_size().y
	map_space -= $BattleMinimap/Content/Zoom.get_combined_minimum_size().y + $BattleMinimap/Content.get_theme_constant("separation")
	_turn_order_bar.visible = not forecast.visible
	_minimap_frame.visible = not forecast.visible and not _intel_open and map_space > 0.0
	if _minimap_frame.visible:
		_minimap.fit_to_edge(map_space)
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
	_turn_order_bar.set_model(model)
	_side_frame.set_model(model)
	_commands.visible = not _intel_open and not bool(model.get("action_menu_open", false))
	_commands.set_model(model)
	var minimap: Dictionary = model.get("minimap", {})
	_minimap.set_model(minimap)
	_layout_corners()

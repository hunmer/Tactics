@tool
extends PixelVBox

signal action_requested(action: String, payload: Dictionary)

const Palette = preload("res://scripts/ui/ui_theme.gd")
const Ui = preload("res://ui/srpg/srpg_ui.gd")


func set_model(model: Dictionary) -> void:
	Ui.clear_children(self)
	var selected_id := str(model.get("selected_unit_id", ""))
	for unit: Dictionary in model.get("units", []):
		if unit.get("id") == selected_id:
			add_child(action_heading("行动指令", str(unit.get("portrait", ""))))
			break
	var commands: Array = model.get("commands", [])
	if commands.is_empty():
		add_child(Ui.placeholder("选择单位后显示指令"))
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
		add_child(button)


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

## 系统设置：页签、左右调值、选中项说明与恢复默认。
extends SrpgView

const Ui = preload("res://ui/srpg/srpg_ui.gd")
const Palette = preload("res://scripts/ui/ui_theme.gd")
const Bindings := preload("res://scripts/input_bindings.gd")
const TABS := {"sound": "音效", "game": "游戏", "general": "通用", "controls": "操作"}
const CONTROL_HELP := "选择键盘按键后输入新键，Esc 取消。方向键、回车与 Esc 始终可用。手柄支持测试中。"

var _active_tab := "sound"
var _tabs := {}
var _rows: PixelVBox
var _description: Label
var _reset: Button
var _focused_control := ""
var _capturing := ""


func _init() -> void:
	super._init()
	screen_id = "settings"
	var layout := preload("res://ui/layouts/settings.tscn").instantiate()
	add_child(layout)
	_touch_size(layout.get_node("%Description"), 0, 0, ComponentThemeScript.FONT_DIALOGUE)
	_rows = layout.get_node("%Rows")
	_description = layout.get_node("%Description")
	_reset = layout.get_node("%ResetSettingsButton")
	for id: String in TABS:
		var tab := layout.get_node("%SettingsTab_" + id) as Button
		tab.pressed.connect(_select_tab.bind(id))
		tab.gui_input.connect(func(event: InputEvent) -> void:
			var direction := _horizontal_direction(event)
			if direction == 0:
				return
			var keys := TABS.keys()
			var next: String = keys[wrapi(keys.find(id) + direction, 0, keys.size())]
			tab.accept_event()
			_select_tab(next)
			(_tabs[next] as Button).grab_focus()
		)
		_tabs[id] = tab
		_touch_size(tab, 84, 0, ComponentThemeScript.FONT_DIALOGUE)
	_reset.pressed.connect(func() -> void: emit_action("settings.reset"))
	layout.get_node("%BackButton").pressed.connect(func() -> void: emit_action("settings.back"))


func _rebuild() -> void:
	_reset.disabled = not bool(model.get("can_change", false))
	_select_tab(_active_tab)


func _select_tab(id: String) -> void:
	_capturing = ""
	if id != _active_tab:
		_focused_control = ""
	_active_tab = id
	for key: String in _tabs:
		var tab: SrpgButton = _tabs[key]
		tab.skin = ComponentThemeScript.SRPG_TAB_ACTIVE if key == id else ComponentThemeScript.SRPG_TAB
		tab.set_pressed_no_signal(key == id)
		tab.text = ("◆  " if key == id else "◇  ") + TABS[key]
	Ui.clear_children(_rows)
	_description.text = ""
	if id == "controls":
		_description.text = CONTROL_HELP
		for action: String in Bindings.ACTIONS:
			_add_binding(action)
		return
	for entry: Dictionary in model.get("settings", []):
		if entry.get("tab") == id:
			_add_row(entry)
	if _rows.get_child_count() == 0:
		_description.text = "当前无法读取设置。"


func _add_binding(id: String) -> void:
	var row := Ui.hbox(12)
	_rows.add_child(row)
	var label := Ui.label(Bindings.ACTIONS[id][0], ComponentThemeScript.SRPG_TITLE)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(label)
	var key := Ui.button(Bindings.label(id, false), "", ComponentThemeScript.SRPG_TAB)
	key.name = "Binding_" + id
	key.custom_minimum_size.x = 176
	key.disabled = not model.get("can_change", false)
	row.add_child(key)
	key.focus_entered.connect(func(): _focused_control = key.name)
	key.pressed.connect(func():
		_capturing = id
		_description.text = "请为「%s」按下新的键盘按键，Esc 取消。" % label.text)
	var pad := Ui.label("手柄  " + Bindings.label(id, true), ComponentThemeScript.SRPG_GOLD)
	pad.custom_minimum_size.x = 152
	pad.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(pad)
	_touch_size(key, 84, 0, ComponentThemeScript.FONT_DIALOGUE)
	_touch_size(pad, 84, 0, ComponentThemeScript.FONT_DIALOGUE)


func _input(event: InputEvent) -> void:
	if _capturing.is_empty() or not is_visible_in_tree():
		return
	if event is InputEventMouseButton and event.pressed:
		_capturing = ""
		_description.text = CONTROL_HELP
		return
	if not (event is InputEventKey or event is InputEventJoypadButton or event is InputEventJoypadMotion):
		return
	get_viewport().set_input_as_handled()
	if event.is_action_pressed("ui_cancel") and event is not InputEventKey:
		_capturing = ""
		_description.text = CONTROL_HELP
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			_capturing = ""
			_description.text = CONTROL_HELP
			return
		if event.is_command_or_control_pressed() or event.alt_pressed:
			_description.text = "请使用单个按键。"
			return
		var error: String = get_node("/root/Settings").rebind(_capturing, event.keycode)
		if not error.is_empty():
			_description.text = error + " Esc 取消。"
			return
		_rows.find_child("Binding_" + _capturing, true, false).text = Bindings.label(_capturing, false)
		_capturing = ""
		_description.text = CONTROL_HELP


func _add_row(entry: Dictionary) -> void:
	var id := str(entry["id"])
	var options: Array = entry["options"]
	var index := options.find_custom(func(option: Dictionary) -> bool: return option["id"] == entry["value"])
	index = maxi(0, index)
	var description := str(entry["description"])
	var panel := Ui.info_card(Color(Palette.SRPG_DARK_GOLD, 0.42), 3, 10)
	_rows.add_child(panel)
	var row := Ui.hbox(8)
	row.mouse_filter = Control.MOUSE_FILTER_PASS
	panel.add_child(row)
	var label := Ui.label(entry["label"], ComponentThemeScript.SRPG_TITLE)
	label.add_theme_font_size_override("font_size", 20)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(label)
	if entry["kind"] == "volume":
		var meter := Ui.progress(float(entry["value"]), 100, ComponentThemeScript.SRPG_MP_BAR, 10)
		meter.name = "Volume_" + id
		meter.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		meter.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		meter.size_flags_stretch_ratio = 2.0
		row.add_child(meter)
	var value := Ui.label(options[index]["label"], ComponentThemeScript.SRPG_GOLD)
	value.custom_minimum_size.x = 136
	_touch_size(label, 0, 0, ComponentThemeScript.FONT_TITLE)
	_touch_size(value, 0, 0, ComponentThemeScript.FONT_TITLE)
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	value.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_add_arrow(row, "◂", id + "_previous", description, entry, index, -1)
	row.add_child(value)
	_add_arrow(row, "▸", id + "_next", description, entry, index, 1)
	panel.mouse_entered.connect(func() -> void: _description.text = description)
	if _description.text.is_empty():
		_description.text = description


func _add_arrow(row: Container, glyph: String, control_id: String, description: String, entry: Dictionary, index: int, step: int) -> void:
	var arrow := Ui.button(glyph, "", ComponentThemeScript.SRPG_TAB)
	arrow.name = "Setting_" + control_id
	arrow.custom_minimum_size.x = 52
	_touch_size(arrow, 84, 100, ComponentThemeScript.FONT_DISPLAY)
	arrow.disabled = not bool(model.get("can_change", false))
	arrow.tooltip_text = description
	arrow.focus_entered.connect(func() -> void:
		_focused_control = arrow.name
		_description.text = description
	)
	arrow.mouse_entered.connect(func() -> void: _description.text = description)
	arrow.pressed.connect(_change_option.bind(arrow, entry, index, step))
	arrow.gui_input.connect(func(event: InputEvent) -> void:
		var direction := _horizontal_direction(event)
		if direction != 0 and not arrow.disabled:
			arrow.accept_event()
			_change_option(arrow, entry, index, direction)
	)
	row.add_child(arrow)


func _change_option(arrow: Button, entry: Dictionary, index: int, direction: int) -> void:
	var options: Array = entry["options"]
	var next := index + direction
	if entry["kind"] == "volume":
		next = clampi(next, 0, options.size() - 1)
	else:
		next = wrapi(next, 0, options.size())
	if next != index:
		_focused_control = arrow.name
		emit_action("settings.change", {"setting_id": entry["id"], "value": options[next]["id"]})


func _horizontal_direction(event: InputEvent) -> int:
	return int(event.is_action_pressed("ui_right", true)) - int(event.is_action_pressed("ui_left", true))


func focus_first() -> void:
	if not is_visible_in_tree():
		return
	var last := _rows.find_child(_focused_control, true, false) as Button if not _focused_control.is_empty() else null
	if last != null and not last.disabled:
		last.grab_focus()
	else:
		(_tabs[_active_tab] as Button).grab_focus()

## 存档读取页：浏览真实档案，档案操作由冒险入口处理。
extends SrpgView

const Ui = preload("res://ui/srpg/srpg_ui.gd")
const Palette = preload("res://scripts/ui/ui_theme.gd")
const EDGE := Palette.SRPG_BONE

var _list: PixelVBox
var _scroll: PixelScroll
var _summary: Label
var _read: Button
var _copy: Button
var _rename: Button
var _delete: Button
var _new: Button
var _back: Button
var _selected_id := ""
var _slots := {}
var _profiles := {}
var _group: ButtonGroup


func _init() -> void:
	super._init()
	screen_id = "saves"
	var layout := preload("res://ui/layouts/saves.tscn").instantiate()
	add_child(layout)
	_touch_size(layout.get_node("%Summary"), 0, 0, ComponentThemeScript.FONT_DIALOGUE)
	_scroll = layout.get_node("%SaveSlotsScroll")
	_list = layout.get_node("%List")
	_summary = layout.get_node("%Summary")
	_back = layout.get_node("%Back")
	_new = layout.get_node("%NewSaveButton")
	_rename = layout.get_node("%Rename")
	_copy = layout.get_node("%CopySaveButton")
	_delete = layout.get_node("%DeleteSaveButton")
	_read = layout.get_node("%LoadSaveButton")
	_back.pressed.connect(func() -> void: emit_action("saves.back", {"profile_id": _selected_id}))
	_new.pressed.connect(func() -> void: emit_action("saves.new", {"profile_id": _selected_id}))
	_rename.pressed.connect(func() -> void: emit_action("saves.rename", {"profile_id": _selected_id}))
	_copy.pressed.connect(func() -> void: emit_action("saves.copy", {"profile_id": _selected_id}))
	_delete.pressed.connect(func() -> void: emit_action("saves.delete", {"profile_id": _selected_id}))
	_read.pressed.connect(func() -> void: emit_action("saves.load", {"profile_id": _selected_id}))


func _rebuild() -> void:
	Ui.clear_children(_list)
	_slots.clear()
	_profiles.clear()
	_group = ButtonGroup.new()
	var profiles: Array = []
	for profile: Dictionary in model.get("profiles", []):
		if bool(profile.get("is_recent", false)):
			profiles.push_front(profile)
		else:
			profiles.append(profile)
	for profile: Dictionary in profiles:
		var id := str(profile.get("id", ""))
		_profiles[id] = profile
		_slots[id] = _add_slot(profile)
	for button in [_new, _copy, _rename, _delete]:
		button.visible = not model.get("load_only", false)
	_new.disabled = not _new.visible or not bool(model.get("can_create", false))
	if profiles.is_empty():
		_list.add_child(Ui.placeholder("暂无存档"))
	if not _slots.has(_selected_id):
		_selected_id = str(profiles[0].get("id", "")) if not profiles.is_empty() else ""
	select_profile(_selected_id)


func _add_slot(profile: Dictionary) -> Button:
	var id := str(profile["id"])
	var slot := Ui.button("", "", ComponentThemeScript.SRPG_ROSTER_ROW)
	slot.name = "SaveSlot_" + id
	slot.custom_minimum_size.y = 105
	_touch_size(slot, 168)
	slot.toggle_mode = true
	slot.button_group = _group
	slot.add_theme_stylebox_override("normal", Palette.flat_style(Color("1e1e24"), Color("646464"), 1, 0, 0.0))
	slot.add_theme_stylebox_override("hover", Palette.flat_style(Color("2c2c34"), EDGE.darkened(0.3), 1, 0, 0.0))
	var selected := Palette.flat_style(Color("34343f"), EDGE, 2, 0, 0.0)
	selected.border_width_left = 5
	slot.add_theme_stylebox_override("pressed", selected)
	slot.add_theme_stylebox_override("hover_pressed", selected)
	slot.pressed.connect(select_profile.bind(id))
	slot.focus_entered.connect(select_profile.bind(id))
	slot.gui_input.connect(func(event: InputEvent) -> void:
		if event.is_action_pressed("ui_accept") or event.is_action_pressed("confirm") or (
			event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.double_click
		):
			if bool(profile.get("loadable", false)):
				slot.accept_event()
				emit_action("saves.load", {"profile_id": id})
	)
	_list.add_child(slot)
	var margin := PixelMargin.new()
	margin.set_margin_all(10)
	margin.margin_left_v = 20
	margin.margin_right_v = 20
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slot.add_child(Ui.full_rect(margin))
	var row := Ui.hbox(16)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(row)
	var recent := bool(profile.get("is_recent", false))
	row.add_child(Ui.icon("icon_crown.png" if recent else "icon_flags.png", EDGE if recent else Palette.SRPG_PARCHMENT, 40))
	var chapter := str(profile.get("chapter_name", ""))
	_slot_column(row, "最近游玩" if recent else "冒险存档",
		str(profile.get("name", "")), chapter if not chapter.is_empty() else "—")
	_slot_column(row, "进度", "通关 %s / %s" % [profile.get("completed_count", 0), profile.get("level_count", 0)],
		"金币 %s" % profile.get("gold", 0))
	_slot_column(row, "保存于", str(profile.get("saved_at_text", "—")), "")
	var readable := bool(profile.get("loadable", false))
	var tag := Ui.label(str(profile.get("difficulty_label", "")) if readable else "无法读取", ComponentThemeScript.SRPG_GOLD)
	tag.custom_minimum_size.x = 88
	tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if not readable:
		tag.theme_type_variation = ComponentThemeScript.SRPG_RED
	tag.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(tag)
	_touch_labels(row)
	return slot


func _slot_column(row: Container, caption: String, value: String, extra: String) -> void:
	var column := Ui.vbox(2)
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(column)
	column.add_child(Ui.label(caption, ComponentThemeScript.SRPG_GOLD))
	var title := Ui.label(value)
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	column.add_child(title)
	if not extra.is_empty():
		var detail := Ui.label(extra, ComponentThemeScript.SRPG_MUTED)
		detail.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		column.add_child(detail)


func select_profile(id: String) -> void:
	_selected_id = id
	var profile: Dictionary = _profiles.get(id, {})
	var slot: Button = _slots.get(id)
	if slot != null:
		slot.set_pressed_no_signal(true)
	var readable := bool(profile.get("loadable", false))
	_read.disabled = not readable
	_copy.disabled = not readable
	_rename.disabled = not readable
	_delete.disabled = profile.is_empty()
	var notice := str(profile.get("notice", ""))
	if profile.is_empty():
		_summary.text = "新建冒险后，档案会出现在这里。"
	else:
		_summary.text = str(profile.get("name", "")) + ("   ·   " + notice if not notice.is_empty() else "   ·   ↑ / ↓ 选择   ·   Enter 读取")
	_summary.tooltip_text = _summary.text


func focus_first() -> void:
	var target: Button = _slots.get(_selected_id, _back if _new.disabled else _new)
	if is_visible_in_tree():
		target.grab_focus()

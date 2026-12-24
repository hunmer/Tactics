@tool
extends SrpgButton

@export var hotkey := "A":
	set(value):
		hotkey = value.to_upper()
		if is_node_ready():
			$Keycap/Key.text = hotkey


func _ready() -> void:
	super._ready()
	$Keycap/Key.text = hotkey
	# 为键帽留出空间，按钮原生文字仍可随模型变化。
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		var style := get_theme_stylebox(state).duplicate() as StyleBox
		style.content_margin_left = 41
		style.content_margin_right = 12
		add_theme_stylebox_override(state, style)


func _unhandled_input(event: InputEvent) -> void:
	if Engine.is_editor_hint() or disabled or not is_visible_in_tree():
		return
	if event is InputEventKey:
		if not event.pressed or event.echo or event.get_modifiers_mask() != 0 or event.keycode != OS.find_keycode_from_string(hotkey):
			return
	elif event is InputEventJoypadButton:
		if not event.pressed or event.button_index != JOY_BUTTON_X or hotkey != "X":
			return
	else:
		return
	var focus := get_viewport().gui_get_focus_owner()
	if focus != null and (focus is LineEdit or focus is TextEdit or not owner.is_ancestor_of(focus)):
		return
	var host := owner.get_parent()
	while host != null:
		if host.has_method("blocks_footer_input") and host.blocks_footer_input(self):
			return
		host = host.get_parent()
	get_viewport().set_input_as_handled()
	pressed.emit()

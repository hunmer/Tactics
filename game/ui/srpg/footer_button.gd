@tool
extends SrpgButton

const Bindings := preload("res://scripts/input_bindings.gd")
const PAD_SHORTCUTS := {
	"A": "accept", "B": "cancel", "X": "all_danger", "D": "danger", "I": "danger",
	"L": "danger", "H": "danger", "P": "previous", "U": "previous", "R": "previous",
	"C": "next", "S": "next",
}

@export var keycap_inset := 12
@export var hotkey := "A":
	set(value):
		hotkey = value.to_upper()
		if is_node_ready():
			_refresh_keycap()


func _refresh_keycap() -> void:
	$Keycap/Key.text = key_label(hotkey)


static func key_label(key: String) -> String:
	return Bindings.label(PAD_SHORTCUTS[key]) if Bindings.using_pad and PAD_SHORTCUTS.has(key) else key


func _ready() -> void:
	super._ready()
	if not Engine.is_editor_hint():
		Bindings.watch(self, _refresh_keycap)
	else:
		_refresh_keycap()
	set_phone_layout(false)


func set_phone_layout(phone: bool) -> void:
	$Keycap.visible = not phone
	$Keycap.position.x = keycap_inset
	# 为键帽留出空间，按钮原生文字仍可随模型变化。
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		var style := get_theme_stylebox(state).duplicate() as StyleBox
		style.content_margin_left = 12 if phone else keycap_inset + $Keycap.size.x + 7
		style.content_margin_right = 12
		add_theme_stylebox_override(state, style)


func _unhandled_input(event: InputEvent) -> void:
	handle_shortcut(self, hotkey, event)


static func handle_shortcut(button: BaseButton, key: String, event: InputEvent) -> void:
	if Engine.is_editor_hint() or button.disabled or not button.is_visible_in_tree():
		return
	if event is InputEventKey:
		if not event.pressed or event.echo or event.get_modifiers_mask() != 0 or event.keycode != OS.find_keycode_from_string(key):
			return
	elif event is InputEventJoypadButton:
		if not PAD_SHORTCUTS.has(key) or not Bindings.pressed(event, PAD_SHORTCUTS[key]):
			return
	else:
		return
	var focus := button.get_viewport().gui_get_focus_owner()
	if focus != null and (focus is LineEdit or focus is TextEdit or not button.owner.is_ancestor_of(focus)):
		return
	var host := button.owner.get_parent()
	while host != null:
		if host.has_method("blocks_footer_input") and host.blocks_footer_input(button):
			return
		host = host.get_parent()
	button.get_viewport().set_input_as_handled()
	button.pressed.emit()

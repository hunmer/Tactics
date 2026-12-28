## srpg_view.gd — 八屏视图基类：统一主题、action 信号与入场过渡
class_name SrpgView
extends Control

signal action_requested(action: String, payload: Dictionary)

const ComponentThemeScript = preload("res://ui/theme/component_theme.gd")

var screen_id: String = ""
var model: Dictionary = {}
var reduce_motion: bool = false
var _transition: Tween
var _touch_controls := {}
var _phone := false


func _init() -> void:
	theme = ComponentThemeScript.create()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _ready() -> void:
	var window := get_window()
	window.size_changed.connect(_update_layout)
	tree_exiting.connect(func() -> void: window.size_changed.disconnect(_update_layout), CONNECT_ONE_SHOT)
	_update_layout()


func _update_layout() -> void:
	var pixels := get_window().size
	var phone := pixels.x >= pixels.y and preload("res://scripts/ui/mobile_layout.gd").is_phone(pixels)
	if _phone == phone:
		return
	_phone = phone
	_layout_body()
	for control: Control in _touch_controls:
		_apply_touch_size(control)


func _layout_body() -> void:
	pass


## 只改变尺寸和字号，旋转时保留动态列表的节点、焦点和选择。
func _touch_size(control: Control, height: float, width := 0.0, font_size := 0) -> void:
	_touch_controls[control] = {
		"desktop": control.custom_minimum_size,
		"mobile": control.custom_minimum_size.max(Vector2(width, height)),
		"font": font_size,
		"original": control.get_theme_font_size("font_size") if control.has_theme_font_size_override("font_size") else 0,
	}
	control.tree_exiting.connect(func() -> void: _touch_controls.erase(control), CONNECT_ONE_SHOT)
	if _phone:
		_apply_touch_size(control)


func _touch_labels(container: Control) -> void:
	for label: Label in container.find_children("*", "Label", true, false):
		_touch_size(label, 0, 0, maxi(ComponentThemeScript.FONT_DIALOGUE, label.get_theme_font_size("font_size")))


func _apply_touch_size(control: Control) -> void:
	var sizes: Dictionary = _touch_controls[control]
	control.custom_minimum_size = sizes.mobile if _phone else sizes.desktop
	if sizes.font > 0:
		if _phone or sizes.original > 0:
			control.add_theme_font_size_override("font_size", sizes.font if _phone else sizes.original)
		else:
			control.remove_theme_font_size_override("font_size")


func set_model(value: Dictionary) -> void:
	model = value
	reduce_motion = bool(model.get("reduce_motion", false))
	_rebuild()


func _rebuild() -> void:
	pass


func emit_action(action: String, payload: Dictionary = {}) -> void:
	var event := payload.duplicate()
	event["screen_id"] = screen_id
	action_requested.emit(action, event)


func _exit_tree() -> void:
	if _transition != null:
		_transition.kill()
		_transition = null


func animate_in() -> void:
	finish_entry_transition()
	if reduce_motion:
		return
	modulate.a = 0.0
	_transition = create_tween()
	_transition.tween_property(self, "modulate:a", 1.0, ComponentThemeScript.SRPG_TRANSITION_SECONDS)


func finish_entry_transition() -> void:
	if _transition != null and _transition.is_valid():
		_transition.kill()
	modulate.a = 1.0


func focus_first() -> void:
	_focus_if_visible.call_deferred(_first_focusable(self))


func _focus_if_visible(target: Control) -> void:
	if is_instance_valid(target) and target.is_visible_in_tree():
		target.grab_focus()


func _first_focusable(node: Node) -> Control:
	if node is Control and not node.visible:
		return null
	if node is BaseButton and node.focus_mode != Control.FOCUS_NONE and not node.disabled:
		return node as Control
	for child: Node in node.get_children():
		var found := _first_focusable(child)
		if found != null:
			return found
	return null

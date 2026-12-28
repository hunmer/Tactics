## 手机操作栏与主体使用相同的窗口断点。
extends BoxContainer

const ThemeTokens := preload("res://ui/theme/component_theme.gd")

@export var compact_minimum := Vector2.ZERO
@export var phone_width := 0
@export var phone_height := 84
@export var stack_in_portrait := true
@export var stack_in_landscape := false

enum Layout { DESKTOP, COMPACT, ROW, STACK }

var _desktop_vertical: bool
var _mode := -1
var _defaults: Dictionary = {}


func _ready() -> void:
	_desktop_vertical = vertical
	for child in get_children():
		if child is BaseButton:
			_defaults[child] = {
				"minimum": child.custom_minimum_size,
				"flags": child.size_flags_horizontal,
				"font": child.get_theme_font_size("font_size") if child.has_theme_font_size_override("font_size") else 0,
			}
	var window := get_window()
	window.size_changed.connect(_adapt)
	tree_exiting.connect(func() -> void: window.size_changed.disconnect(_adapt), CONNECT_ONE_SHOT)
	_adapt()


func _adapt() -> void:
	var pixels := get_window().size
	var phone := preload("res://scripts/ui/mobile_layout.gd").is_phone(pixels)
	var stack := phone and (stack_in_portrait if pixels.y > pixels.x else stack_in_landscape)
	var compact := compact_minimum != Vector2.ZERO and (pixels.x < 1200 or pixels.y < 720)
	var mode := Layout.COMPACT if compact else Layout.DESKTOP
	if phone:
		mode = Layout.STACK if stack else Layout.ROW
	if mode == _mode:
		return
	_mode = mode
	vertical = stack if phone else _desktop_vertical
	for button: BaseButton in _defaults:
		var saved: Dictionary = _defaults[button]
		var original: Vector2 = compact_minimum if compact else saved.minimum
		button.custom_minimum_size = original.max(Vector2(phone_width, phone_height)) if phone else original
		if button is SrpgCommandTag:
			# 保留手机触控高度，避免横向拉伸让指令牌重新放大。
			button.size_flags_horizontal = Control.SIZE_SHRINK_END if stack else saved.flags
			continue
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL if phone else saved.flags
		if phone:
			button.add_theme_font_size_override("font_size", ThemeTokens.FONT_DISPLAY if stack else ThemeTokens.FONT_DIALOGUE)
		elif saved.font > 0:
			button.add_theme_font_size_override("font_size", saved.font)
		else:
			button.remove_theme_font_size_override("font_size")
		if button.has_method("set_phone_layout"):
			button.set_phone_layout(phone)

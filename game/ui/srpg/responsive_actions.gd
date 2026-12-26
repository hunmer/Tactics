## 以窗口像素判断小窗，避免 canvas_items 拉伸后逻辑短边始终 >= 800。
extends BoxContainer

const ThemeTokens := preload("res://ui/theme/component_theme.gd")

@export var phone_width := 0
@export var phone_height := 84
@export var stack_in_portrait := true

enum Layout { DESKTOP, ROW, STACK }

var _desktop_vertical: bool
var _mode := -1
var _defaults: Dictionary = {}


func _ready() -> void:
	_desktop_vertical = vertical
	for child in get_children():
		if child is Button:
			_defaults[child] = {
				"minimum": child.custom_minimum_size,
				"flags": child.size_flags_horizontal,
				"font": child.get_theme_font_size("font_size") if child.has_theme_font_size_override("font_size") else 0,
			}
	var window := get_window()
	window.size_changed.connect(_adapt)
	tree_exiting.connect(func() -> void: window.size_changed.disconnect(_adapt), CONNECT_ONE_SHOT)
	_adapt()


static func is_phone(pixels: Vector2i) -> bool:
	return OS.has_feature("mobile") or mini(pixels.x, pixels.y) <= 540


func _adapt() -> void:
	var pixels := get_window().size
	var phone := is_phone(pixels)
	var stack := phone and stack_in_portrait and pixels.y > pixels.x
	var mode := Layout.DESKTOP
	if phone:
		mode = Layout.STACK if stack else Layout.ROW
	if mode == _mode:
		return
	_mode = mode
	vertical = stack if phone else _desktop_vertical
	for button: Button in _defaults:
		var saved: Dictionary = _defaults[button]
		var original: Vector2 = saved.minimum
		button.custom_minimum_size = original.max(Vector2(phone_width, phone_height)) if phone else original
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL if phone else saved.flags
		if phone:
			button.add_theme_font_size_override("font_size", ThemeTokens.FONT_DISPLAY if stack else ThemeTokens.FONT_DIALOGUE)
		elif saved.font > 0:
			button.add_theme_font_size_override("font_size", saved.font)
		else:
			button.remove_theme_font_size_override("font_size")
		if button.has_method("set_phone_layout"):
			button.set_phone_layout(phone)

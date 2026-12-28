## 原图像素坐标只用于对齐切片。所有图层随 Art 等比缩放。
@tool
class_name SrpgCommandTag
extends TextureButton

const Footer := preload("res://ui/srpg/footer_button.gd")
const DIR := "res://assets/ui/command_tags/"
const PLATES := [preload(DIR + "key_plate.png"), preload(DIR + "menu_plate.png")]
const INSETS := [preload(DIR + "key_inset.png"), preload(DIR + "menu_inset.png")]
const DEFAULT_INSET := Color("453b5a")
const DEFAULT_INK := Color("201629")
const CAPTIONS := ["Confirm", "Back", "Switch", "Menu", "Skills", "Gear", "Items", "Map"]
const KEYS := ["A", "B", "Y", "X"]
const MENU_ICONS := [
	[preload(DIR + "skills_icon.png"), Vector2(164, 30)],
	[preload(DIR + "gear_icon.png"), Vector2(186, 14)],
	[preload(DIR + "items_icon.png"), Vector2(166, 23)],
	[preload(DIR + "map_icon.png"), Vector2(158, 20)],
]

## 留空使用画廊预设，不接管快捷键。
@export var hotkey := ""
@export_enum("A 确认", "B 返回", "Y 切换", "X 菜单", "技能", "装备", "物品", "地图") var preset := 0:
	set(value):
		preset = clampi(value, 0, CAPTIONS.size() - 1)
		_refresh()
## 留空显示预设英文名称。
@export var caption := "":
	set(value):
		caption = value
		_refresh()
@export var custom_icon: Texture2D:
	set(value):
		custom_icon = value
		_refresh()

@export_group("配色")
@export var inset_color := DEFAULT_INSET:
	set(value):
		inset_color = value
		_tint()
@export var plate_color := Color.WHITE:
	set(value):
		plate_color = value
		_tint()
@export var icon_color := Color.WHITE:
	set(value):
		icon_color = value
		_tint()
@export var text_color := DEFAULT_INK:
	set(value):
		text_color = value
		_tint()


func _ready() -> void:
	resized.connect(_fit)
	if not hotkey.is_empty() and not Engine.is_editor_hint():
		Footer.Bindings.watch(self, _refresh)
	else:
		set_process_input(false)
		set_process_unhandled_input(false)
	_refresh()
	_tint()


# A、S、D 也绑定了焦点导航，键盘快捷键需在 GUI 导航前处理。
func _input(event: InputEvent) -> void:
	if event is InputEventKey:
		Footer.handle_shortcut(self, hotkey, event)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventJoypadButton:
		Footer.handle_shortcut(self, hotkey, event)


func _refresh() -> void:
	if not is_node_ready():
		return
	var is_key := preset < KEYS.size()
	var style := 0 if is_key else 1
	$Art/Inset.texture = INSETS[style]
	$Art/Plate.texture = PLATES[style]
	$Art.size = PLATES[style].get_size()
	$Art/Key.visible = is_key and custom_icon == null
	$Art/Key.text = (KEYS[preset] if hotkey.is_empty() else Footer.key_label(hotkey)) if is_key else ""
	$Art/Symbol.visible = not $Art/Key.visible
	if is_key:
		$Art/Symbol.texture = custom_icon
		$Art/Symbol.position = Vector2(172, 48)
		$Art/Symbol.size = Vector2(128, 128)
	else:
		var parts: Array = MENU_ICONS[preset - KEYS.size()]
		var original: Texture2D = parts[0]
		$Art/Symbol.texture = original if custom_icon == null else custom_icon
		$Art/Symbol.position = parts[1]
		$Art/Symbol.size = original.get_size()
	$Art/Caption.text = CAPTIONS[preset] if caption.is_empty() else caption
	_fit()


func _fit() -> void:
	var art := $Art as Control
	var ratio := minf(size.x / art.size.x, size.y / art.size.y)
	art.scale = Vector2.ONE * ratio
	art.position = (size - art.size * ratio) * 0.5


func _tint() -> void:
	if not is_node_ready():
		return
	$Art/Inset.self_modulate = inset_color
	$Art/Plate.self_modulate = plate_color
	$Art/Symbol.self_modulate = icon_color
	$Art/Key.self_modulate = icon_color
	$Art/Caption.self_modulate = text_color


func _draw() -> void:
	match get_draw_mode():
		DRAW_DISABLED:
			$Art.modulate = Color(Color.WHITE, 0.4)
		DRAW_PRESSED, DRAW_HOVER_PRESSED:
			$Art.modulate = Color(0.8, 0.8, 0.8)
		_:
			$Art.modulate = Color(1.16, 1.16, 1.16) if is_hovered() or has_focus() else Color.WHITE

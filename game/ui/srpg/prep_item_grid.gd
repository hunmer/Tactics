extends PixelGrid

const Ui = preload("res://ui/srpg/srpg_ui.gd")
const UIThemeScript = preload("res://scripts/ui/ui_theme.gd")
const INVENTORY_CELL_SIZE := 72
const INVENTORY_MAX_COLUMNS := 6

@onready var scroll := get_parent() as ScrollContainer


func _ready() -> void:
	super()
	scroll.resized.connect(update_columns)
	scroll.get_v_scroll_bar().visibility_changed.connect(update_columns)


func fill_empty_slots() -> void:
	var style := get_theme_stylebox("normal", ComponentThemeScript.SRPG_PICKER_ROW)
	for index in range(get_child_count(), ItemData.inventory_slot_count()):
		var slot := Panel.new()
		slot.name = "EmptySlot_%d" % index
		slot.custom_minimum_size = Vector2.ONE * INVENTORY_CELL_SIZE
		slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot.add_theme_stylebox_override("panel", style)
		add_child(slot)


func update_columns() -> void:
	if not scroll.visible:
		return
	var width := scroll.size.x
	var scrollbar := scroll.get_v_scroll_bar()
	if scrollbar.visible:
		width -= scrollbar.get_combined_minimum_size().x
	if width <= 0.0:
		return
	var step := INVENTORY_CELL_SIZE + h_gap
	var target := clampi(int((width + h_gap) / step), 1, INVENTORY_MAX_COLUMNS)
	target = clampi(target, 1, maxi(1, get_child_count()))
	columns = target


func make_cell(entry: Dictionary, prefix: String) -> SrpgButton:
	var entry_id := str(entry.get("id", ""))
	var button := Ui.button("", "", ComponentThemeScript.SRPG_PICKER_ROW)
	button.name = prefix + entry_id
	button.custom_minimum_size = Vector2.ONE * INVENTORY_CELL_SIZE
	button.tooltip_text = "%s · %s" % [entry.get("name", entry_id), caption(entry)]
	var effect := str(entry.get("description", entry.get("desc", "")))
	if not effect.is_empty():
		button.tooltip_text += "\n" + effect
	var art := entry_icon(entry, "icon_potion.png", 52)
	art.name = "ItemIcon"
	button.add_child(art)
	art.set_anchors_preset(Control.PRESET_CENTER)
	art.offset_left = -art.custom_minimum_size.x / 2
	art.offset_top = -art.custom_minimum_size.y / 2
	art.offset_right = -art.offset_left
	art.offset_bottom = -art.offset_top
	var amount := Ui.label(caption(entry), ComponentThemeScript.SRPG_CAPTION)
	amount.name = "StackCount"
	amount.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	amount.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	amount.add_theme_color_override("font_color", Color.WHITE)
	amount.add_theme_color_override("font_outline_color", Color.BLACK)
	amount.add_theme_constant_override("outline_size", 4)
	button.add_child(amount)
	amount.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	amount.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	amount.grow_vertical = Control.GROW_DIRECTION_BEGIN
	amount.offset_left = -INVENTORY_CELL_SIZE + 5
	amount.offset_top = -24
	amount.offset_right = -5
	amount.offset_bottom = -3
	return button


static func caption(entry: Dictionary) -> String:
	return "×%d" % int(entry.get("count", 1))


static func entry_icon(entry: Dictionary, fallback_file: String, extent: int) -> TextureRect:
	var art := Ui.icon(fallback_file, UIThemeScript.SRPG_DARK_GOLD, extent)
	var icon: Variant = entry.get("icon", null)
	if icon is Texture2D:
		art.texture = icon
		art.self_modulate = Color.WHITE
		art.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	return art

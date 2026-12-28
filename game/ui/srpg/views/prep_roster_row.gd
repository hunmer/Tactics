extends RefCounted

const Ui := preload("res://ui/srpg/srpg_ui.gd")
const Assets := preload("res://ui/srpg/srpg_assets.gd")
const ComponentThemeScript := preload("res://ui/theme/component_theme.gd")
const PROFESSION_SIZE := 52

var _faces: Dictionary = {}


func create(unit: Dictionary, selected: bool, action := "", touch_size := Callable()) -> SrpgButton:
	var unit_id := str(unit.id)
	var skin := ComponentThemeScript.SRPG_TAB_ACTIVE if selected else ComponentThemeScript.SRPG_TAB
	var button := Ui.button("", "", skin)
	button.name = "PrepUnit_%s" % unit_id
	button.custom_minimum_size.y = 72
	if touch_size.is_valid():
		touch_size.call(button, 104)
	button.tooltip_text = str(unit.get("name", unit_id))
	var critical: bool = unit.get("critical", false) and unit.get("deployed", false)
	if critical:
		button.tooltip_text += " · 阵亡即战败"
	var row := Ui.hbox(6)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(row)
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 12
	row.offset_right = -12
	var head := _roster_icon("PrepRosterPreview_" + unit_id, face(unit), 50)
	if not unit.get("deployed", false):
		head.self_modulate = Color(1, 1, 1, 0.55)
	row.add_child(head)
	var labels := Ui.vbox(2)
	labels.mouse_filter = Control.MOUSE_FILTER_IGNORE
	labels.alignment = BoxContainer.ALIGNMENT_CENTER
	labels.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(labels)
	var tag := " · 缺席" if unit.get("absent", false) else (" · 关键" if critical else "")
	var unit_name := Ui.label(str(unit.get("name", "未命名")) + tag,
		ComponentThemeScript.SRPG_GOLD if selected else ComponentThemeScript.SRPG_TEXT)
	unit_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	labels.add_child(unit_name)
	if touch_size.is_valid():
		touch_size.call(unit_name, 0, 0, ComponentThemeScript.FONT_TITLE)
	var profession := Ui.label("Lv.%s · %s" % [unit.get("level", "—"), unit.get("class_name", "—")], ComponentThemeScript.SRPG_CAPTION)
	profession.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	profession.name = "Profession"
	labels.add_child(profession)
	if touch_size.is_valid():
		touch_size.call(profession, 0, 0, ComponentThemeScript.FONT_DIALOGUE)
	if not action.is_empty():
		row.add_child(Ui.label(action, ComponentThemeScript.SRPG_CAPTION))
	var class_id := StringName(unit.get("class_id", ""))
	if class_id != &"":
		var texture := ProfessionVisual.profession_icon(class_id)
		var badge := _roster_icon("PrepProfession_" + unit_id, texture, PROFESSION_SIZE)
		button.add_child(badge)
		badge.self_modulate.a = 0.42
		badge.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
		badge.offset_right = -5
		badge.offset_left = badge.offset_right - PROFESSION_SIZE
		badge.offset_top = -PROFESSION_SIZE * 0.5
		badge.offset_bottom = PROFESSION_SIZE * 0.5
		row.offset_right = badge.offset_left - 3
	return button


func _roster_icon(node_name: String, texture: Texture2D, side: int) -> TextureRect:
	var icon := TextureRect.new()
	icon.name = node_name
	icon.texture = texture
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.custom_minimum_size = Vector2.ONE * side
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return icon


func face(unit: Dictionary) -> Texture2D:
	var entry := FreeCharacterSheet.character_entry(unit.get("character_id", ""))
	var path := str(entry.get("expressions", ""))
	if not path.is_empty():
		if not _faces.has(path):
			var sheet := FreeCharacterSheet.Resolver.load_texture(path)
			if sheet != null and sheet.get_width() * 3 == sheet.get_height() * 4:
				var side := sheet.get_width() / 4
				var image := sheet.get_image().get_region(Rect2i(0, 0, side, side))
				image.resize(256, 256, Image.INTERPOLATE_LANCZOS)
				image.generate_mipmaps()
				_faces[path] = ImageTexture.create_from_image(image)
		if _faces.has(path):
			return _faces[path]
	var fallback := Assets.portrait(str(unit.get("portrait", unit.id)))
	return fallback if fallback != null else Assets.ui_texture("icon_helmet.png")

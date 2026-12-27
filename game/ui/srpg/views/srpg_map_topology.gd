## srpg_map_topology.gd — 归一化世界章节拓扑；仅自绘连线，节点仍为可聚焦按钮
class_name SrpgMapTopology
extends Control

signal chapter_entered(chapter_id: String)
signal chapter_selected(chapter_id: String)

const ComponentThemeScript = preload("res://ui/theme/component_theme.gd")
const UIThemeScript = preload("res://scripts/ui/ui_theme.gd")
const Ui = preload("res://ui/srpg/srpg_ui.gd")

var chapters: Array = []
var links: Array = []
var current_chapter_id: String = ""
var _nodes: Dictionary = {}
var _texture: ImageTexture
var _image_key := ""
var _markers: Array[Dictionary] = []
var _map_rect := Rect2()
var _place_name: Label


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	resized.connect(_layout_nodes)


func set_model(value: Dictionary) -> void:
	chapters = value.get("chapters", [])
	links = value.get("links", [])
	current_chapter_id = str(value.get("current_chapter_id", ""))
	for child: Node in get_children():
		remove_child(child)
		child.queue_free()
	_nodes.clear()
	_markers.clear()
	var world: Dictionary = value.get("world_map", {})
	var path := str(world.get("path", ""))
	var key := path + str(FileAccess.get_modified_time(path)) if not path.is_empty() else ""
	if key != _image_key:
		_texture = null
		_image_key = ""
		var image := Image.new()
		if not path.is_empty() and image.load_png_from_buffer(FileAccess.get_file_as_bytes(path)) == OK:
			image.generate_mipmaps()
			_texture = ImageTexture.create_from_image(image)
			_image_key = key
	if _texture != null:
		_build_markers(world.points)
		_layout_nodes()
		return
	for value_chapter: Variant in chapters:
		if not value_chapter is Dictionary:
			continue
		var chapter: Dictionary = value_chapter
		var chapter_id := str(chapter.get("id", ""))
		if chapter_id.is_empty():
			continue
		var button := Ui.button(str(chapter.get("number", chapter_id)), str(chapter.get("icon", "")), ComponentThemeScript.SRPG_PLAQUE_SECONDARY)
		button.text = "%s\n%s" % [str(chapter.get("number", "")), str(chapter.get("name", chapter_id))]
		button.custom_minimum_size = Vector2(ComponentThemeScript.SRPG_MAP_NODE_WIDTH, ComponentThemeScript.SRPG_MAP_NODE_HEIGHT)
		button.disabled = not bool(chapter.get("unlocked", str(chapter.get("status", "locked")) != "locked"))
		button.tooltip_text = str(chapter.get("summary", ""))
		button.pressed.connect(func() -> void: chapter_selected.emit(chapter_id))
		if chapter_id == current_chapter_id:
			button.skin = ComponentThemeScript.SRPG_PLAQUE_BUTTON
		add_child(button)
		_nodes[chapter_id] = {"button": button, "chapter": chapter}
	_layout_nodes()
	queue_redraw()


func _build_markers(points: Array) -> void:
	_place_name = Label.new()
	_place_name.name = "PlaceName"
	_place_name.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_place_name.z_index = 3
	_place_name.add_theme_font_size_override("font_size", 15)
	_place_name.add_theme_color_override("font_color", UIThemeScript.SRPG_BONE)
	var plaque := StyleBoxFlat.new()
	plaque.bg_color = Color("1a1a24f5")
	plaque.border_color = UIThemeScript.SRPG_DARK_GOLD
	plaque.set_border_width_all(1)
	plaque.set_corner_radius_all(4)
	plaque.set_content_margin_all(6)
	_place_name.add_theme_stylebox_override("normal", plaque)
	_place_name.hide()
	add_child(_place_name)
	var by_id := {}
	for chapter: Dictionary in chapters:
		by_id[chapter.id] = chapter
	for point: Dictionary in points:
		var chapter: Dictionary = by_id.get(point.id, {})
		var button := Button.new()
		button.custom_minimum_size = Vector2(18, 18)
		button.disabled = not chapter.get("unlocked", false)
		button.accessibility_name = point.text
		button.mouse_entered.connect(_show_place_name.bind(button, point.text))
		button.mouse_exited.connect(_place_name.hide)
		var color := Color("32323a") if button.disabled else Color("2e5e8c")
		if not button.disabled and point.id == current_chapter_id:
			color = Color("8b1a1a")
		for state in ["normal", "disabled", "hover", "pressed"]:
			var style := StyleBoxFlat.new()
			style.bg_color = color.lightened(0.2) if state == "hover" else color
			style.set_corner_radius_all(9)
			style.set_border_width_all(2)
			style.border_color = UIThemeScript.SRPG_BONE if not button.disabled else Color("acacac")
			style.shadow_color = Color("18181a99")
			style.shadow_size = 2
			button.add_theme_stylebox_override(state, style)
		# Sfx 自动为可用按钮挂接 ui_hover，避免重复播放。
		button.mouse_default_cursor_shape = Control.CURSOR_FORBIDDEN if button.disabled else Control.CURSOR_POINTING_HAND
		add_child(button)
		_markers.append({"button": button, "point": point, "chapter": chapter, "color": color})


func _show_place_name(button: Button, title: String) -> void:
	_place_name.text = title
	_place_name.reset_size()
	var pos := button.position + Vector2((button.size.x - _place_name.size.x) / 2, -_place_name.size.y - 8)
	if pos.y < 0:
		pos.y = button.position.y + button.size.y + 8
	_place_name.position = pos.clamp(Vector2.ZERO, (size - _place_name.size).max(Vector2.ZERO))
	_place_name.show()


# 优先落在原始坐标，同地的多场战斗上下错开。
func _layout_markers() -> void:
	var pixels := _texture.get_size()
	var extent := pixels * minf(size.x / pixels.x, size.y / pixels.y)
	_map_rect = Rect2((size - extent) * 0.5, extent)
	var occupied: Array[Rect2] = []
	for marker in _markers:
		var button: Button = marker.button
		var anchor: Vector2 = _map_rect.position + marker.point.position * extent
		button.size = button.get_combined_minimum_size()
		var limit := (size - button.size).max(Vector2.ZERO)
		for i in range(_markers.size() * 2 + 2):
			var row := ceilf(i / 2.0)
			var delta := row * (button.size.y + 3) * (1 if i % 2 == 1 else -1)
			var pos := anchor + Vector2(0, delta) - button.size * 0.5
			button.position = pos.clamp(Vector2.ZERO, limit)
			var rect := button.get_rect().grow(1)
			if not occupied.any(func(other: Rect2) -> bool: return rect.intersects(other)):
				break
		occupied.append(button.get_rect().grow(1))


func _chapter_position(chapter: Dictionary) -> Vector2:
	var position: Vector2 = chapter.get("position", Vector2(0.5, 0.5))
	return Vector2(clampf(position.x, 0.0, 1.0), clampf(position.y, 0.0, 1.0))


func _layout_nodes() -> void:
	if _texture != null:
		_layout_markers()
	for entry: Dictionary in _nodes.values():
		var button: SrpgButton = entry["button"]
		var point := _chapter_position(entry["chapter"]) * size
		button.position = point - Vector2(ComponentThemeScript.SRPG_MAP_NODE_WIDTH, ComponentThemeScript.SRPG_MAP_NODE_HEIGHT) * 0.5
		button.size = Vector2(ComponentThemeScript.SRPG_MAP_NODE_WIDTH, ComponentThemeScript.SRPG_MAP_NODE_HEIGHT)
	queue_redraw()


func _draw() -> void:
	if _texture != null:
		draw_texture_rect(_texture, _map_rect, false)
		for marker in _markers:
			var anchor: Vector2 = _map_rect.position + marker.point.position * _map_rect.size
			var center: Vector2 = marker.button.get_rect().get_center()
			if anchor.distance_to(center) > 1:
				draw_line(anchor, center, marker.color, 2.0, true)
		return
	for value: Variant in links:
		if not value is Dictionary:
			continue
		var from_id := str(value.get("from", ""))
		var to_id := str(value.get("to", ""))
		if not _nodes.has(from_id) or not _nodes.has(to_id):
			continue
		var from_point := _chapter_position(_nodes[from_id]["chapter"]) * size
		var to_point := _chapter_position(_nodes[to_id]["chapter"]) * size
		draw_dashed_line(from_point, to_point, Color(UIThemeScript.SRPG_DARK_GOLD, 0.68), 2.0, ComponentThemeScript.SPACE_SM, true, true)

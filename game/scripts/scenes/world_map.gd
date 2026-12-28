## 战役内由简报页注入模型。独立运行时只使用工作室临时预览数据。
extends SrpgMapTopology

const WorldData = preload("res://scripts/campaign/campaign_world_map.gd")
const Paths = preload("res://scripts/studio/archive_paths.gd")


const Travel = preload("res://scripts/scenes/world_map_travel.gd")
const Modal = preload("res://scripts/scenes/campaign_modal.gd")
const Adapter = preload("res://scripts/campaign/srpg_campaign_adapter.gd")

var _travel: Travel
var _brief: Modal


func set_model(value: Dictionary) -> void:
	if is_instance_valid(_brief):
		_brief.close("cancel")
	_travel = null
	super.set_model(value)
	if _markers.is_empty():
		return
	var start: Dictionary = _markers[0].point
	for marker in _markers:
		if not marker.button.disabled:
			start = marker.point
			break
	for marker in _markers:
		if current_chapter_id != "" and marker.point.id == current_chapter_id:
			start = marker.point
			break
	for marker in _markers:
		if value.get("start_key", "") != "" and marker.point.key == value.start_key:
			start = marker.point
			break
	_travel = Travel.new()
	_travel.look = value.get("travel_look", &"hero")
	_travel.setup(start, _markers, value.get("reduce_motion", false))
	_travel.resize_map(_map_rect)
	_travel.arrived.connect(_show_brief)
	add_child(_travel)
	move_child(_travel, 0)
	for marker in _markers:
		var button: Button = marker.button
		if button.disabled:
			continue
		button.mouse_entered.connect(_travel.hover.bind(marker))
		button.mouse_exited.connect(_travel.hover.bind({}))
		button.pressed.connect(_travel.travel.bind(marker))


func _layout_markers() -> void:
	super._layout_markers()
	if is_instance_valid(_travel):
		_travel.resize_map(_map_rect)


func _show_brief(marker: Dictionary) -> void:
	if not is_visible_in_tree() or is_instance_valid(_brief):
		return
	var layer := CanvasLayer.new()
	layer.layer = 20
	add_child(layer)
	var chapter: Dictionary = marker.chapter
	_brief = build_brief(str(marker.point.text), chapter, get_tree().current_scene)
	layer.add_child(_brief)
	_brief.chosen.connect(func(action: String) -> void:
		_brief = null
		layer.queue_free()
		if action == "enter":
			chapter_entered.emit(chapter.id)
	)
	_brief.open()


static func build_brief(title: String, chapter: Dictionary, scope: Node) -> Modal:
	var lines := PackedStringArray()
	var chapter_name := str(chapter.get("name", ""))
	if chapter_name != title and not chapter_name.is_empty():
		lines.append(chapter_name)
	var summary := str(chapter.get("summary", "")).strip_edges()
	if not summary.is_empty():
		lines.append(summary)
	if chapter.get("victory") is String and not chapter.victory.is_empty():
		lines.append("胜利条件　" + chapter.victory)
	if chapter.get("defeat") is String and not chapter.defeat.is_empty():
		lines.append("败北条件　" + chapter.defeat)
	var brief := Modal.new()
	var actions := [
		{"id": "cancel", "text": "返回地图"},
		{"id": "enter", "text": "进入关卡" if chapter.has("path") else "战前整备", "focus": true},
	]
	brief.build(title, "\n\n".join(lines), actions, scope, false, "", "", true, [], "",
		{"close_button": true})
	return brief


func _ready() -> void:
	visibility_changed.connect(func() -> void:
		if not is_visible_in_tree() and is_instance_valid(_brief):
			_brief.close("cancel")
	)
	if get_tree().current_scene != self:
		return
	get_window().title = "世界地图 · Godot 预览"
	var path := CmdArgs.get_string("studio-world-map-preview", "")
	if path.is_empty():
		var world := WorldData.read({"project_id": Paths.BUILTIN_PROJECT_ID})
		set_model({"world_map": world})
		_hint("底图预览 · 从素材编辑器启动可试玩关卡 · Esc 退出")
		return
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not data is Dictionary or not data.get("chapters") is Array or not data.get("points") is Array:
		_hint("预览数据无效 · Esc 退出")
		get_node("/root/SceneArgs").preview_failed("世界地图预览数据无效。")
		return
	start_preview(data)


func start_preview(data: Dictionary) -> void:
	var levels: Array = data.chapters
	var files := {}
	for level: Dictionary in levels:
		level.unlocked = true
		var victory: Dictionary = level.get("victory", {})
		level.victory = Adapter.victory_text(victory)
		level.defeat = Adapter.defeat_text(victory, level.get("defeat", {}))
		files[level.id] = level.path
	set_model({"world_map": WorldData.resolve_points(data, levels), "chapters": levels, "start_key": data.get("startKey", "")})
	_hint("世界地图 · %d 处标注 · %d 个可试玩关卡 · Esc 退出" % [data.points.size(), levels.size()])
	if _texture == null:
		get_node("/root/SceneArgs").preview_failed("世界地图预览失败，无法读取底图。")
	chapter_entered.connect(func(id: String) -> void:
		if not files.has(id):
			return
		var args := get_node("/root/SceneArgs")
		args.battle_args = {"studio_preview_path": files[id]}
		if get_tree().change_scene_to_file("res://scenes/Battle.tscn") != OK:
			args.battle_args = {}
			_hint("无法打开战斗场景")
			args.preview_failed("世界地图预览失败，无法打开战斗场景。")
	)


func _hint(message: String) -> void:
	var hint := Label.new()
	hint.text = message if _texture != null else "无法读取世界地图底图 · Esc 退出"
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint.add_theme_color_override("font_color", Color.WHITE)
	hint.add_theme_color_override("font_outline_color", Color("181818"))
	hint.add_theme_constant_override("outline_size", 6)
	add_child(hint)
	hint.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	hint.position.y = 12


func _unhandled_key_input(event: InputEvent) -> void:
	if not is_instance_valid(_brief) and get_tree().current_scene == self and event.is_action_pressed("ui_cancel"):
		get_tree().quit()

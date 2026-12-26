## srpg_minimap.gd — 长按预览战场缩略图；地形格与单位点由注入 model 驱动
@tool
class_name SrpgMinimap
extends Control

signal preview_changed(cell: Vector2i)

const HOLD_SECONDS := 0.25
const NO_CELL := Vector2i(-1, -1)
const ComponentThemeScript = preload("res://ui/theme/component_theme.gd")
const UIThemeScript = preload("res://scripts/ui/ui_theme.gd")

var _elapsed := 0.0
var _pointer := Vector2.ZERO
var _preview_cell := NO_CELL
var columns: int = 8
var rows: int = 7
var cells: Array = []
var objective_cell := NO_CELL
var objective_zone: Array = []
var escape_zone: Array = []
var reinforcement_cells: Array = []


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_process(false)
	custom_minimum_size = Vector2(columns, rows) * ComponentThemeScript.SRPG_MINIMAP_CELL


func _gui_input(event: InputEvent) -> void:
	if Engine.is_editor_hint():
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_pointer = event.position
			_elapsed = 0.0
			set_process(true)
		else:
			_end_preview()
		accept_event()
	elif event is InputEventMouseMotion and is_processing():
		_pointer = event.position


func _process(delta: float) -> void:
	if not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		_end_preview()
		return
	_elapsed += delta
	if _elapsed < HOLD_SECONDS:
		return
	var cell := _cell_at(_pointer)
	if cell != _preview_cell:
		_preview_cell = cell
		preview_changed.emit(cell)
		queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or (what == NOTIFICATION_VISIBILITY_CHANGED and not is_visible_in_tree()):
		_end_preview()


func _end_preview() -> void:
	set_process(false)
	if _preview_cell != NO_CELL:
		_preview_cell = NO_CELL
		preview_changed.emit(NO_CELL)
		queue_redraw()


func set_model(value: Dictionary) -> void:
	columns = maxi(1, int(value.get("columns", 8)))
	rows = maxi(1, int(value.get("rows", 7)))
	cells = value.get("cells", [])
	objective_cell = value.get("objective_cell", NO_CELL)
	objective_zone = value.get("objective_zone", [])
	escape_zone = value.get("escape_zone", [])
	reinforcement_cells = value.get("reinforcement_cells", [])
	queue_redraw()


func fit_to_edge(edge: float) -> void:
	var cell_size := minf(ComponentThemeScript.SRPG_MINIMAP_CELL, edge / maxi(columns, rows))
	custom_minimum_size = Vector2(columns, rows) * cell_size


## 大地图单格不足三像素时，按住符号边缘也要预览对应目标。
func _marker_radius(cell_size: Vector2) -> float:
	return clampf(minf(cell_size.x, cell_size.y) * 0.45, 4.0, 7.0)


func _cell_at(pointer: Vector2) -> Vector2i:
	var cell_size := size / Vector2(columns, rows)
	var cell := Vector2i((pointer / cell_size).floor()).clamp(Vector2i.ZERO, Vector2i(columns - 1, rows - 1))
	var nearest := _marker_radius(cell_size) + 1.0
	for marker: Vector2i in reinforcement_cells + [objective_cell]:
		if marker == NO_CELL:
			continue
		var distance := pointer.distance_to((Vector2(marker) + Vector2.ONE * 0.5) * cell_size)
		if distance <= nearest:
			nearest = distance
			cell = marker
	return cell


func _draw_marker(cell: Vector2i, cell_size: Vector2, warning: bool) -> void:
	var center := (Vector2(cell) + Vector2.ONE * 0.5) * cell_size
	var radius := _marker_radius(cell_size)
	var points := PackedVector2Array([center + Vector2.UP * radius])
	if warning:
		points.append(center + Vector2(1, 0.75) * radius)
		points.append(center + Vector2(-1, 0.75) * radius)
	else:
		points.append(center + Vector2.RIGHT * radius)
		points.append(center + Vector2.DOWN * radius)
		points.append(center + Vector2.LEFT * radius)
	points.append(points[0])
	var color := UIThemeScript.SRPG_EMBER if warning else UIThemeScript.SRPG_DARK_GOLD.lightened(0.3)
	draw_polyline(points, UIThemeScript.SRPG_DEEP_INK, 3.5, true)
	draw_polyline(points, color, 1.8, true)


func _draw() -> void:
	if size.x <= 0.0 or size.y <= 0.0:
		return
	var cell_size := size / Vector2(columns, rows)
	draw_rect(Rect2(Vector2.ZERO, size), Color(UIThemeScript.SRPG_DEEP_INK, 0.94), true)
	for row: int in rows:
		for column: int in columns:
			var rect := Rect2(Vector2(column, row) * cell_size, cell_size)
			draw_rect(rect, Color(UIThemeScript.SRPG_PARCHMENT, 0.16), false, 1.0)
	for value: Variant in cells:
		if not value is Dictionary:
			continue
		var cell: Dictionary = value
		var column := int(cell.get("col", cell.get("x", 0)))
		var row := int(cell.get("row", cell.get("y", 0)))
		if column < 0 or row < 0 or column >= columns or row >= rows:
			continue
		var center := (Vector2(column, row) + Vector2.ONE * 0.5) * cell_size
		var terrain := str(cell.get("terrain", ""))
		if not terrain.is_empty():
			var terrain_color := UIThemeScript.SRPG_IRON_GRAY
			if terrain in ["W", "water", "水"]:
				terrain_color = UIThemeScript.SRPG_LEY_BLUE
			elif terrain in ["F", "forest", "林"]:
				terrain_color = UIThemeScript.SRPG_EMERALD
			elif terrain in ["M", "mountain", "山"]:
				terrain_color = UIThemeScript.SRPG_PARCHMENT
			draw_rect(Rect2(Vector2(column, row) * cell_size, cell_size), Color(terrain_color, 0.34), true)
		var team := str(cell.get("team", cell.get("unit_team", "")))
		if not team.is_empty():
			var dot_color := UIThemeScript.SRPG_BLOOD_RED if team == "enemy" else UIThemeScript.SRPG_LEY_BLUE
			draw_circle(center, minf(cell_size.x, cell_size.y) * 0.28, dot_color)
			if bool(cell.get("selected", false)):
				draw_arc(center, minf(cell_size.x, cell_size.y) * 0.40, 0.0, TAU, 20, UIThemeScript.SRPG_BONE, 1.5, true)
	_draw_zone(objective_zone, cell_size, UIThemeScript.SRPG_DARK_GOLD.lightened(0.3))
	_draw_zone(escape_zone, cell_size, UIThemeScript.SRPG_BLOOD_RED.lightened(0.25))
	for cell: Vector2i in reinforcement_cells:
		_draw_marker(cell, cell_size, true)
	if objective_cell != NO_CELL:
		_draw_marker(objective_cell, cell_size, false)
	if _preview_cell != NO_CELL:
		draw_rect(Rect2(Vector2(_preview_cell) * cell_size, cell_size), UIThemeScript.SRPG_BONE, false, 1.5)


func _draw_zone(zone: Array, cell_size: Vector2, color: Color) -> void:
	if zone.size() != 4:
		return
	var origin := Vector2(zone[0], zone[1])
	var extent := Vector2(zone[2] + 1, zone[3] + 1) - origin
	var rect := Rect2(origin * cell_size, extent * cell_size)
	draw_rect(rect, Color(color, 0.18))
	draw_rect(rect, color, false, 1.5)

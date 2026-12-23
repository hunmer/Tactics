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
	var cell := Vector2i((_pointer / size * Vector2(columns, rows)).floor())
	cell = cell.clamp(Vector2i.ZERO, Vector2i(columns - 1, rows - 1))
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
	queue_redraw()


func fit_to_edge(edge: float) -> void:
	var cell_size := minf(ComponentThemeScript.SRPG_MINIMAP_CELL, edge / maxi(columns, rows))
	custom_minimum_size = Vector2(columns, rows) * cell_size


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
	if _preview_cell != NO_CELL:
		draw_rect(Rect2(Vector2(_preview_cell) * cell_size, cell_size), UIThemeScript.SRPG_BONE, false, 1.5)

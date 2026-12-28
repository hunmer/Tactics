extends HBoxContainer

signal confirmed(plan: Array)

const Ui := preload("res://ui/srpg/srpg_ui.gd")
const IsoProjection := preload("res://scripts/iso/iso_projection_3d.gd")
const Visuals := preload("res://scripts/assets/user_asset_visual_adapter.gd")
const Stream := preload("res://scripts/iso/battlefield_stream.gd")
const Models := preload("res://scripts/iso/building_models.gd")
const NONE := Vector2i(-1, -1)

@onready var tiles: Control = $Map/Tiles
@onready var column: VBoxContainer = $Sidebar/Column
@onready var roster: VBoxContainer = $Sidebar/Column/Scroll/Roster
@onready var deployed: VBoxContainer = $Sidebar/Column/Scroll/Roster/Deployed
@onready var reserve: VBoxContainer = $Sidebar/Column/Scroll/Roster/Reserve
var board: IsoBoard
var terrain: BattlefieldRenderer
var plan: Array = []
var options: Dictionary
var units := {}
var _rows := preload("res://ui/srpg/views/prep_roster_row.gd").new()
var markers: Array[Control] = []
var selected := NONE
var gamepad_cursor := NONE
var cells := {}


func setup(preview: Dictionary, members: Array) -> void:
	roster.theme = preload("res://ui/theme/component_theme.gd").create()
	var chapter: Dictionary = preview.chapter
	options = preview.options
	for unit: Dictionary in members:
		units[unit.id] = unit
	for unit: Dictionary in chapter.playerUnits:
		plan.append({"id": str(unit.id), "position": unit.position})
		var model: Dictionary = units.get(str(unit.id), {})
		if model.is_empty():
			model = {"character_id": FreeCharacterSheet.character_for_unit(unit)}
		markers.append(_create_marker(str(unit.id), model))
	for allowed: Array in options.cells.values():
		for cell: Vector2i in allowed:
			cells[cell] = true
	board = IsoBoard.new()
	terrain = BattlefieldRenderer.new()
	$Map/World.add_child(board)
	board.add_child(terrain)
	var focus: Vector2i = plan[0].position if not plan.is_empty() else Vector2i.ZERO
	board.camera.focus_position = IsoProjection.grid_to_world(focus)
	var root := str(chapter.get("studio_asset_root", ""))
	var adapter := Visuals.new() if root.is_empty() else Visuals.new(root, chapter.get("studio_blob_root", ""))
	var assets: Dictionary = chapter.get("user_assets", {})
	terrain.set_custom_props(chapter.get("props", []))
	terrain.set_building_models(Models.discover(chapter))
	if chapter.width * chapter.height >= Stream.MIN_AREA:
		terrain.stream = Stream.new(chapter, adapter, board.camera)
	else:
		terrain.set_custom_assets(adapter.visual_for_entries(chapter.get("props", []), chapter.get("tile_overrides", {}), assets, not root.is_empty()))
		terrain.set_building_visuals(adapter.visual_for_buildings(chapter.get("buildings", []), assets, not root.is_empty()), false)
	terrain.set_block_layout(chapter.get("block_layout", {}))
	terrain.setup(GridSystem.new(chapter.width, chapter.height, chapter.map))
	board.camera.focus_position = IsoProjection.grid_to_world(focus, terrain.unit_level(focus.x, focus.y))
	tiles.draw.connect(_draw_tiles)
	tiles.gui_input.connect(_map_input)
	column.get_node("Cancel").pressed.connect(queue_free)
	column.get_node("Confirm").pressed.connect(func():
		confirmed.emit(plan)
		queue_free()
	)
	column.get_node("Cancel").grab_focus()
	_refresh()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventJoypadButton and event.pressed and not cells.is_empty():
		if event.button_index in [JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER]:
			var positions := cells.keys()
			var step := -1 if event.button_index == JOY_BUTTON_LEFT_SHOULDER else 1
			gamepad_cursor = positions[wrapi(positions.find(gamepad_cursor) + step, 0, positions.size())]
			board.camera.focus_position = IsoProjection.grid_to_world(gamepad_cursor, terrain.unit_level(gamepad_cursor.x, gamepad_cursor.y))
			get_viewport().set_input_as_handled()
			return
		if event.button_index == JOY_BUTTON_X and gamepad_cursor != NONE:
			_select_cell(gamepad_cursor)
			get_viewport().set_input_as_handled()
			return
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("menu_back"):
		get_viewport().set_input_as_handled()
		queue_free()


func _create_marker(id: String, model: Dictionary) -> Control:
	var frame_size := Vector2.ONE * FreeCharacterSheet.FRAME_HEIGHT
	var marker := Ui.unit_preview(model, frame_size)
	marker.name = "PrepDeployPreview_" + id
	marker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tiles.add_child(marker)
	# 地图按战场完整帧显示，取消名册预览的裁切和偏移。
	var sprite := marker.get_node_or_null("IdleSprite") as AnimatedSprite2D
	if sprite != null:
		var texture := sprite.sprite_frames.get_frame_texture(&"idle", 0)
		sprite.offset = Vector2.ZERO
		if texture != null:
			sprite.scale = frame_size / texture.get_height()
	return marker


func _process(_delta: float) -> void:
	tiles.queue_redraw()
	var pixel_scale: float = FreeCharacterSheet.pixel_size() * IsoProjection.TILE_PIXELS * board.camera.zoom
	var foot := Vector2(FreeCharacterSheet.FRAME_WIDTH * 0.5, FreeCharacterSheet.FRAME_HEIGHT * 0.5 + FreeCharacterSheet.foot_offset().y)
	for i in plan.size():
		var cell: Vector2i = plan[i].position
		var marker := markers[i]
		marker.scale = Vector2.ONE * pixel_scale
		marker.position = terrain.top_center_for(cell.x, cell.y) - foot * marker.scale
		marker.z_index = clampi(int(marker.position.y), 1, 4000)


func _draw_tiles() -> void:
	for cell: Vector2i in cells:
		var poly := terrain.top_polygon_for(cell.x, cell.y)
		var color := Color("ffcf60") if cell == selected else Color("56dfff")
		tiles.draw_colored_polygon(poly, Color(color, 0.46))
		poly.append(poly[0])
		tiles.draw_polyline(poly, color, 2.0, true)
		if cell == gamepad_cursor:
			tiles.draw_polyline(poly, Color.WHITE, 4.0, true)


func _map_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		gamepad_cursor = NONE
	if event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_RIGHT:
		board.pan(event.relative.x, event.relative.y, event.position - event.relative)
	if event is InputEventMouseButton and event.pressed:
		if event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			board.zoom_by(0.85 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.18, event.position, tiles.size)
		elif event.button_index == MOUSE_BUTTON_LEFT:
			_select_cell(_cell_at(event.position))


func _cell_at(point: Vector2) -> Vector2i:
	var tile := NONE
	for cell: Vector2i in cells:
		if Geometry2D.is_point_in_polygon(point, terrain.top_polygon_for(cell.x, cell.y)):
			# 保留格心点击，避免前排角色挡住后排落点。
			if point.distance_to(terrain.top_center_for(cell.x, cell.y)) <= 4.0 * board.camera.zoom:
				return cell
			tile = cell
			break
	var front := -1
	for i in markers.size():
		var marker := markers[i]
		var local := marker.get_transform().affine_inverse() * point
		if marker.z_index > front and Rect2(20, 24, 24, 39).has_point(local) and plan[i].position in cells:
			front = marker.z_index
			tile = plan[i].position
	return tile


func _select_cell(cell: Vector2i) -> void:
	var source := plan.find_custom(func(row): return row.position == selected)
	if cell == selected or cell == NONE:
		selected = NONE
		column.get_node("Selected").hide()
	elif source >= 0:
		var target := plan.find_custom(func(row): return row.position == cell)
		var previous := selected
		selected = cell
		if _can_place(plan[source].id, source, target):
			_place(plan[source].id, source, target)
			return
		selected = previous
		column.get_node("Selected").text = "无法放置，请选择其他位置"
		return
	else:
		selected = cell
	_refresh()


func _can_place(id: String, source: int, target: int) -> bool:
	if selected not in options.cells.get(id, []) or (source >= 0 and source == target):
		return false
	if source < 0:
		return target >= options.required
	if target < 0:
		return true
	return plan[source].position in options.cells.get(plan[target].id, [])


func _refresh() -> void:
	var target := plan.find_custom(func(row): return row.position == selected)
	if selected != NONE:
		column.get_node("Selected").show()
		column.get_node("Selected").text = "位置 (%d, %d) · %s" % [selected.x, selected.y,
			units[plan[target].id].name if target >= 0 else "空位"]
	var focused := get_viewport().gui_get_focus_owner()
	var return_focus := focused != null and roster.is_ancestor_of(focused)
	Ui.clear_children(deployed)
	Ui.clear_children(reserve)
	for id: String in units:
		if units[id].get("absent", false):
			continue
		var source := plan.find_custom(func(row): return row.id == id)
		var action := "必出" if source >= 0 and source < options.required else ""
		var enabled := _can_place(id, source, target)
		if enabled:
			action = "替换" if source < 0 else ("换位" if target >= 0 else "移动")
		var member: Dictionary = units[id].duplicate()
		member.deployed = source >= 0
		var button := _rows.create(member, source >= 0 and source == target, action)
		if selected == NONE and source >= 0:
			button.pressed.connect(_select_cell.bind(plan[source].position))
		else:
			button.disabled = not enabled
			button.pressed.connect(_place.bind(id, source, target))
		var group := deployed if source >= 0 else reserve
		group.add_child(button)
	roster.get_node("DeployedTitle").text = "出征  %d" % deployed.get_child_count()
	roster.get_node("ReserveTitle").text = "未出征  %d" % reserve.get_child_count()
	if return_focus:
		for button: Button in deployed.get_children() + reserve.get_children():
			if not button.disabled:
				button.grab_focus()
				return
		column.get_node("Confirm").grab_focus()


func _place(id: String, source: int, target: int) -> void:
	if not _can_place(id, source, target):
		return
	if source < 0:
		plan[target].id = id
		markers[target].queue_free()
		markers[target] = _create_marker(id, units[id])
	else:
		if target >= 0:
			plan[target].position = plan[source].position
		plan[source].position = selected
	selected = NONE
	column.get_node("Selected").text = "已放置 · " + str(units[id].name)
	_refresh()

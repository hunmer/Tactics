extends SceneTree

const Adapter = preload("res://scripts/assets/user_asset_visual_adapter.gd")
const Camera = preload("res://scripts/iso/isometric_camera_3d.gd")
const Renderer = preload("res://scripts/iso/battlefield_renderer.gd")
const Iso = preload("res://scripts/iso/iso_projection_3d.gd")
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _expect(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr(message)


func _run() -> void:
	var camera := Camera.new()
	root.add_child(camera)
	await process_frame
	var renderer := Renderer.new()
	root.add_child(renderer)
	var grid := GridSystem.new(5, 2, [[&"plain", &"water", &"water", &"water", &"plain"],
		[&"water", &"water", &"water", &"water", &"water"]])
	var entry := {"asset_id": "bridge", "instance_id": "span", "x": 1, "y": 0}
	var asset := {"id": "bridge", "kind": "building", "width": 256, "height": 64, "render": {
		"mode": "full", "footprint": {"w": 3, "h": 1}, "direction_mode": "four_directions",
		"interior": {"enabled": true, "rows": ["DDD"], "bridge_deck": true, "reveal_zoom": 4, "hide_zoom": 3.9},
	}}
	var image := Image.create(256, 64, false, Image.FORMAT_RGBA8)
	image.fill(Color.WHITE)
	var visual := Adapter.new()._visual_from_image(asset, image)
	var boat := {"id": "boat", "kind": "building", "width": 256, "height": 64, "render": {
		"mode": "full", "footprint": {"w": 1, "h": 1}, "direction_mode": "four_directions",
		"water_surface": true,
	}}
	var boat_visual := Adapter.new()._visual_from_image(boat, image)
	grid.apply_buildings([entry, {"asset_id": "boat", "instance_id": "skiff", "x": 2, "y": 1}],
		{"bridge": asset, "boat": boat})
	_expect(not grid.can_stand(2, 1) and not grid.bridge_cells.has(Vector2i(2, 1)), "船只仍然阻挡站立，不算桥面")
	_expect(grid.find_path(Vector2i.ZERO, Vector2i(4, 0), &"foot", 4).size() == 5, "有桥时步兵可渡河")
	renderer.set_building_visuals([
		{"cell": Vector2i(1, 0), "visual": visual, "asset_id": "bridge", "instance_id": "span"},
		{"cell": Vector2i(2, 1), "visual": boat_visual, "asset_id": "boat", "instance_id": "skiff"},
	], false)
	renderer.setup(grid)
	var unit := UnitSprite3D.new()
	unit._level_fn = renderer.unit_level
	var terrain: Node3D = renderer._terrain_3d
	for q in 4:
		renderer.set_camera_quadrant(q)
		var decks := terrain.find_children("BridgeDeck", "MeshInstance3D", true, false)
		_expect(decks.size() == 1, "转向后保留一张桥面")
		var boats := terrain.find_children("WaterSurfaceSprite", "MeshInstance3D", true, false)
		_expect(boats.size() == 1, "转向后保留一条船")
		if boats.size() == 1 and decks.size() == 1:
			_expect(boats[0].global_basis.z.is_equal_approx(Vector3.UP), "船图应平行水面")
			_expect(boats[0].global_position.y < decks[0].global_position.y, "桥面应当遮挡下方船只")
		_expect(terrain.get_prop_block_occlusion_data(Vector2i(1, 0)).is_empty(), "桥不参与建筑遮挡淡化")
		for x in range(1, 4):
			var cell := Vector2i(x, 0)
			_expect(grid.tiles[0][x].type == &"water" and grid.tile_at(x, 0).type == &"plain", "桥下仍是水")
			_expect(unit._b2_cell_world(cell).is_equal_approx(Iso.grid_to_world(cell, 1.5)), "脚底对齐桥面中心")
			_expect(renderer._surface_level(cell) == 1.5, "拾取面与脚底同高")
	_expect(renderer.unit_level(0, 0) == 1.0, "岸边保持原高度")
	var overlay := RangeOverlay.new()
	root.add_child(overlay)
	overlay.setup_world(renderer, grid, [], Callable(), Callable(), renderer.unit_level)
	overlay.highlight_range({"2,0": 1}, {}, {})
	var vertices: PackedVector3Array = overlay._range_mesh.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	_expect(vertices.size() == 30, "单格范围包含填充和四条边线")
	var deck_y := unit._b2_cell_world(Vector2i(2, 0)).y
	for vertex in vertices:
		_expect(is_equal_approx(vertex.y, deck_y + RangeOverlay._RANGE_SURFACE_OFFSET), "移动范围贴合桥面")
	overlay.clear_range_highlight()
	_expect(overlay._range_mesh == null, "取消选中清除桥面高亮")
	overlay.free()
	grid.apply_buildings([], {})
	_expect(grid.find_path(Vector2i.ZERO, Vector2i(4, 0), &"foot", 4).is_empty(), "拆桥后不能踏水渡河")
	unit.free()
	renderer.free()
	camera.free()
	print("bridge_deck failures=", failures)
	quit(0 if failures == 0 else 1)

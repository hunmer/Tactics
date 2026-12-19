extends SceneTree
## 松风村实图巡检。复用战场预建、寻路和角色移动动画，不开启回合或写入存档。
const Loader = preload("res://scripts/core/battlefield_loader.gd")
const Iso = preload("res://scripts/iso/iso_projection_3d.gd")
const MAP := "../game-archive/game_data/projects/2d6d852c-42f8-4276-a3b7-5bcd6cf66f4a/maps/206f0f10-98e8-48dd-abdf-ebf6a63e54b4/"
const BRIDGE := "ch03_bridge_west"
const WAYPOINTS := [
	Vector2i(11, 15), Vector2i(11, 14), Vector2i(14, 14), Vector2i(14, 13),
	Vector2i(19, 13), Vector2i(19, 11), Vector2i(16, 11), Vector2i(16, 6),
	Vector2i(10, 6), Vector2i(10, 3), Vector2i(11, 3), Vector2i(11, 5),
	Vector2i(15, 5), Vector2i(15, 6), Vector2i(17, 6), Vector2i(17, 2),
	Vector2i(22, 2), Vector2i(22, 6),
]
const FPS := 24
const FRAMES_PER_CELL := 8
var failed := false
var steps := 0
var finished := false


func _initialize() -> void:
	call_deferred("_run")


func check(ok: bool, message: String) -> void:
	if not ok:
		failed = true
		printerr("FAIL: " + message)


func _route(grid, unit: Dictionary) -> Array:
	var result := []
	var start: Vector2i = unit.position
	for goal in WAYPOINTS:
		var segment: Array = grid.find_path(start, goal, unit.moveType, 99)
		check(not segment.is_empty(), "无法抵达 %s" % goal)
		result.append_array(segment.slice(1))
		start = goal
	return result


func _sprites(r: BattlefieldRenderer) -> int:
	var count := 0
	for entry in r._building_visuals:
		for block in r.cell_blocks_snapshot(entry.cell):
			if block.get("building", false):
				count += 1
	return count


func _run() -> void:
	var capture := "--record-village" in OS.get_cmdline_user_args()
	var path := ProjectSettings.globalize_path("res://").path_join(MAP).simplify_path()
	var out := ProjectSettings.globalize_path("res://").path_join("../.tmp/ch03/frames").simplify_path()
	if capture:
		check(DisplayServer.get_name() != "headless", "实拍需要图形窗口")
		DirAccess.make_dir_recursive_absolute(out)
		root.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
		root.content_scale_size = Vector2i(960, 540)
		root.size = Vector2i(480, 270)
		root.unfocusable = true
		root.title = "第三章 · 松风村 · 建筑巡检"
	var doc: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path.path_join("info.json"))).document
	doc.merge(JSON.parse_string(FileAccess.get_file_as_string(path.path_join("blocks.json"))), true)
	var loaded := Loader.load_battlefield_inline(doc)
	check(loaded.ok, loaded.get("error", "松风村加载"))
	if failed:
		quit(1)
		return
	var battle = load("res://scenes/Battle.tscn").instantiate()
	battle.prepare_prebuilt({"chapter": loaded.chapter})
	root.add_child(battle)
	await process_frame
	await process_frame
	battle.set_process(false)
	battle.board.set_process(false)
	battle.set_lighting_cycle_progress(0.455)
	var r: BattlefieldRenderer = battle.renderer
	var models = r._building_models
	var grid = battle.grid
	var unit: Dictionary = grid.unit_at(5, 15)
	var camera: Camera3D = battle.board.camera
	camera.reserved_right_px = 0
	camera.reserved_left_px = 0
	check(models.instances.size() == 12 and _sprites(r) == 0, "十二个实例全部替换，已加载 %s" % [models.instances.keys()])
	check(not unit.is_empty(), "主角出生点")
	if failed:
		battle.free()
		quit(1)
		return
	var overlay: RangeOverlay = battle.range_overlay
	for cell in [Vector2i(9, 12), Vector2i(-1, -1)]:
		var corners := overlay._cell_corners(cell.x, cell.y)
		var expected := r.top_polygon_for(cell.x, cell.y)
		for i in 4:
			check(corners[i].distance_to(expected[i]) < 0.01, "水面和越界光标应贴合投影 %s" % cell)
	var deck_y: float = models.instances[BRIDGE].to_global(Vector3(0, 0.012, 0)).y
	check(overlay._range_ground_corners(Vector2i(8, 15))[0].y > deck_y, "移动色块与描边应高于桥面铺砖")
	var actor: UnitSprite3D = battle._unit_sprites[unit.id]
	var route := _route(grid, unit)
	var occupied: Dictionary = grid.building_cells.duplicate()
	var triangles := 0
	for entry in r._building_visuals:
		var model: Node3D = models.instances[entry.instance_id]
		var size := BuildingLayout.footprint_size(entry, doc.user_assets)
		var center := Vector2(entry.cell) + (Vector2(size) - Vector2.ONE) * 0.5
		check(model.global_position.is_equal_approx(Iso.visual_to_world(center, 0)), entry.instance_id + " 台基")
		check(model.basis.z.normalized().is_equal_approx(Vector3.LEFT if entry.rotation else Vector3.BACK), entry.instance_id + " 朝向")
		for part: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
			triangles += part.mesh.get_faces().size() / 3
	for x in range(7, 12):
		check(grid.can_stand(x, 14) and grid.can_stand(x, 15) and not grid.can_stand(x, 13) and not grid.can_stand(x, 16), "石桥双通道")
		check(Vector2i(x, 15) in route, "实际经过桥面 %d" % x)
	battle._toggle_building_pilot()
	camera.zoom = 2.0
	r._sync_interiors()
	check(models.instances.is_empty() and _sprites(r) == 12, "全部切回原图")
	check(occupied == grid.building_cells and route == _route(grid, unit), "切换前后占地与寻路一致")
	camera.zoom = 4.0
	r._sync_interiors()
	check(r.interior_states_snapshot().get(BRIDGE, false), "原图仍支持桥面揭露")
	battle._toggle_building_pilot()
	r._sync_interiors()
	check(models.instances.size() == 12 and _sprites(r) == 0 and r._interior_view.visible_room_count == 0, "满倍率只显示三维桥")
	if failed:
		battle.free()
		quit(1)
		return

	var initial := {}
	for id in models.instances:
		initial[id] = models.instances[id].global_transform
	print("VILLAGE models=12 triangles=%d steps=%d" % [triangles,route.size()])
	var before := get_processed_tweens()
	var on_step := func(cell: Vector2i):
		check(route[steps] == cell and grid.can_stand(cell.x, cell.y) and grid.unit_at(cell.x, cell.y).is_empty(), "第 %d 步落点" % steps)
		check(actor.global_position.is_equal_approx(Iso.grid_to_world(cell, r.stand_level(cell.x,cell.y))), "第 %d 步脚点" % steps)
		grid.place_unit(unit, cell.x, cell.y)
		steps += 1
	actor.move_along_path(route, func(): finished = true, on_step, false, actor.STEP_SECONDS * FPS / FRAMES_PER_CELL)
	var moves := get_processed_tweens().filter(func(t): return not before.has(t))
	if moves.size() != 1:
		printerr("移动 Tween 数量异常 ", moves.size())
		battle.free()
		quit(1)
		return
	var move: Tween = moves[0]
	move.pause()
	var frames := route.size() * FRAMES_PER_CELL + 48
	var switches := 0
	var faded := {}
	for frame in frames:
		if frame >= 18 and not finished:
			move.custom_step(1.0 / FPS)
		var t := float(frame) / (frames - 1)
		if frame == 88 or frame == 252 or frame == 366:
			battle._toggle_map_projection()
			switches += 1
		camera.zoom = 2.4 + 0.43 * sin(t * TAU * 2.0)
		camera.snap_to_angle(45.0 - 360.0 * smoothstep(0.01, 0.99, t))
		camera.focus_position = actor.global_position + Vector3.UP * 0.68
		battle._sync_building_view()
		if capture:
			await RenderingServer.frame_post_draw
			var image := root.get_texture().get_image()
			check(image.get_size() == Vector2i(960, 540), "实拍分辨率")
			check(image.save_jpg(out.path_join("%04d.jpg" % frame), 0.98) == OK, "写入画面")
		else:
			r._process(1.0 / FPS)
		for id in initial:
			check(models.instances.has(id) and models.instances[id].global_transform == initial[id], "模型漂移 " + id)
			if models._views[id][0].opacity < 0.95:
				faded[id] = true
		if failed:
			break
	check(finished and steps == route.size() and unit.position == WAYPOINTS[-1], "主角沿完整路径到达")
	check(switches == 3 and not faded.is_empty() and _sprites(r) == 0, "投影切换、角色遮挡、模型无重影")
	check(not faded.has(BRIDGE) and r._building_ground.is_empty(), "过桥时桥面可见，模型不叠加地基投影")
	check(occupied == grid.building_cells, "移动不改变建筑阻挡")
	print("VILLAGE frames=%d steps=%d switches=%d faded=%s" % [frames, steps, switches, faded.keys()])
	battle.free()
	await process_frame
	quit(1 if failed else 0)

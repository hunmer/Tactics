extends SceneTree
## 暖石阶镇实图巡检。复用战场预建、寻路和角色移动动画，不开启回合或写入存档。
const Loader = preload("res://scripts/core/battlefield_loader.gd")
const Iso = preload("res://scripts/iso/iso_projection_3d.gd")
const PROJECT := "../game-archive/game_data/projects/2d6d852c-42f8-4276-a3b7-5bcd6cf66f4a/"
const MAP := PROJECT + "maps/86e0e023-6cde-4f50-81d9-b1de90179a4a/"
const WAYPOINTS := [
	Vector2i(8,14), Vector2i(8,10), Vector2i(5,10), Vector2i(5,6), Vector2i(3,6),
	Vector2i(3,5), Vector2i(5,5), Vector2i(7,5), Vector2i(7,6), Vector2i(10,6),
	Vector2i(10,1), Vector2i(8,1), Vector2i(8,2), Vector2i(8,1),
	Vector2i(10,1), Vector2i(10,6), Vector2i(10,10), Vector2i(9,10), Vector2i(9,13),
	Vector2i(13,13),
]
const FPS := 24
const FRAMES_PER_CELL := 9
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


## 直接向分块提交后的三角面投射，防止只改移动插值、地形仍为平顶。
func _check_steps(r: BattlefieldRenderer) -> void:
	var terrain = r._terrain_3d
	var samples := 0
	for cell: Vector2i in r.stair_profiles:
		var profile: Dictionary = r.stair_profiles[cell]
		var chunk: Node3D = terrain._chunks[cell / terrain.CHUNK_SIZE]
		for i: int in [-1, 0, 1]:
			var rise := 1 if i < 0 and profile.up else (-1 if i > 0 and profile.down else 0)
			var level := r.stand_level(cell.x, cell.y) + rise / 3.0
			var xz := Vector2(cell) + Vector2(profile.axis) * (i / 3.0) + Vector2(0.01, 0.005)
			var origin := Iso.visual_to_world(xz, 10)
			var surface := -INF
			for node in chunk.get_children():
				if not node is MeshInstance3D or not node.mesh is ArrayMesh:
					continue
				var v: PackedVector3Array = node.mesh.get_faces()
				for t in range(0, v.size(), 3):
					var hit = Geometry3D.ray_intersects_triangle(origin, Vector3.DOWN, v[t], v[t + 1], v[t + 2])
					if hit != null:
						surface = maxf(surface, hit.y)
			check(absf(surface - level * Iso.LEVEL_HEIGHT) < 0.0001, "踏面 %s / %d 高度 %f" % [cell, i, surface])
			samples += 1
	check(samples == 72, "阶梯网格采样数量")


func _run() -> void:
	var bgm := root.get_node_or_null("Bgm") as AudioStreamPlayer
	if bgm:
		bgm.stop()
	var capture := "--record-amber" in OS.get_cmdline_user_args()
	var path := ProjectSettings.globalize_path("res://").path_join(MAP).simplify_path()
	var out := ProjectSettings.globalize_path("res://").path_join("../.tmp/amber/frames").simplify_path()
	if capture:
		check(DisplayServer.get_name() != "headless", "实拍需要图形窗口")
		DirAccess.make_dir_recursive_absolute(out)
		root.content_scale_mode = Window.CONTENT_SCALE_MODE_VIEWPORT
		root.content_scale_size = Vector2i(960, 540)
		root.size = Vector2i(480, 270)
		root.unfocusable = true
		root.title = "暖石阶镇 · 建筑巡检"
	var doc: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path.path_join("info.json"))).document
	doc.merge(JSON.parse_string(FileAccess.get_file_as_string(path.path_join("blocks.json"))), true)
	var loaded := Loader.load_battlefield_inline(doc)
	check(loaded.ok, loaded.get("error", "暖石阶镇加载"))
	if failed:
		quit(1)
		return
	# 复用工作室预览的素材索引格式，按快照指纹解析实际入库文件。
	var project := ProjectSettings.globalize_path("res://").path_join(PROJECT).simplify_path()
	var sources := {}
	for item in doc.user_assets.values():
		var file := "content/buildings/%s/sheet.png" % item.id if item.kind == "building" else "terrain/%s.png" % item.id
		var source := project.path_join(file)
		check(FileAccess.get_sha256(source) == item.sha256, "导入素材 " + item.id)
		sources[item.sha256] = source
	var root_dir := OS.get_user_data_dir().path_join("studio-godot-preview-amber-%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(root_dir)
	var index := FileAccess.open(root_dir.path_join("sources.json"), FileAccess.WRITE)
	index.store_string(JSON.stringify(sources))
	index.close()
	loaded.chapter.studio_asset_root = root_dir
	var battle = load("res://scenes/Battle.tscn").instantiate()
	battle.prepare_prebuilt({"chapter": loaded.chapter})
	root.add_child(battle)
	await process_frame
	await process_frame
	DirAccess.remove_absolute(root_dir.path_join("sources.json"))
	DirAccess.remove_absolute(root_dir)
	battle.set_process(false)
	battle.board.set_process(false)
	battle.set_lighting_cycle_progress(0.455)
	var r: BattlefieldRenderer = battle.renderer
	var models = r._building_models
	var grid = battle.grid
	var unit: Dictionary = grid.unit_at(9, 14)
	var camera: Camera3D = battle.board.camera
	camera.reserved_right_px = 0
	camera.reserved_left_px = 0
	check(models.instances.size() == 7 and _sprites(r) == 0, "七个实例全部替换，已加载 %s" % [models.instances.keys()])
	check(not unit.is_empty(), "主角出生点")
	if failed:
		battle.free()
		quit(1)
		return
	var actor: UnitSprite3D = battle._unit_sprites[unit.id]
	var route := _route(grid, unit)
	var occupied: Dictionary = grid.building_cells.duplicate()
	var triangles := 0
	for entry in r._building_visuals:
		var model: Node3D = models.instances[entry.instance_id]
		var size := BuildingLayout.footprint_size(entry, doc.user_assets)
		var center := Vector2(entry.cell) + (Vector2(size) - Vector2.ONE) * 0.5
		check(model.global_position.is_equal_approx(Iso.visual_to_world(center, r.stand_level(entry.cell.x, entry.cell.y))), entry.instance_id + " 台基")
		check(model.basis.z.normalized().is_equal_approx(Vector3.LEFT if entry.rotation else Vector3.BACK), entry.instance_id + " 朝向")
		for part: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
			triangles += part.mesh.get_faces().size() / 3
	check(r.stair_profiles.size() == 24, "三条台阶共 8 列，每列覆盖三个格心")
	_check_steps(r)
	for pt in [Vector2i(8,12), Vector2i(4,6), Vector2i(9,1)]:
		check(pt in route and r.stair_profiles.has(pt), "经过楼梯 %s" % pt)
	battle._toggle_building_pilot()
	check(models.instances.is_empty() and _sprites(r) == 7, "原图回退")
	check(occupied == grid.building_cells and route == _route(grid, unit), "切换前后占地与寻路一致")
	battle._toggle_building_pilot()
	check(models.instances.size() == 7 and _sprites(r) == 0, "重新启用模型")
	if failed:
		battle.free()
		quit(1)
		return

	var initial := {}
	for id in models.instances:
		initial[id] = models.instances[id].global_transform
	print("AMBER models=7 triangles=%d steps=%d" % [triangles,route.size()])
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
	var levels := {}
	var previous := actor.global_position.y
	for frame in frames:
		if frame >= 18 and not finished:
			move.custom_step(1.0 / FPS)
		var h := actor.global_position.y / Iso.LEVEL_HEIGHT
		levels[roundi(h * 3.0)] = true
		check(absf(actor.global_position.y - previous) < Iso.LEVEL_HEIGHT * 0.35, "台阶移动高度突变 " + str(frame))
		check(absf(h*3.0-roundf(h*3.0)) < 0.01, "脚点未落在踏面 " + str(frame))
		previous = actor.global_position.y
		var t := float(frame) / (frames - 1)
		if frame == 88 or frame == 252 or frame == 366:
			battle._toggle_map_projection()
			switches += 1
		camera.zoom = 1.05 + 1.12 * smoothstep(0.0, 0.09, t) * (1.0 - smoothstep(0.90, 1.0, t))
		camera.snap_to_angle(45.0 - 360.0 * smoothstep(0.01, 0.99, t))
		camera.focus_position = Iso.visual_to_world(Vector2(7.5,7.5),3.5).lerp(actor.global_position + Vector3.UP * 0.68, smoothstep(0.0, 0.09, t) * (1.0 - smoothstep(0.90, 1.0, t)))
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
	check(levels.size() == 13 and r._building_ground.is_empty(), "覆盖 0 到 4 层的全部 13 处踏面高度，无双重地基")
	check(occupied == grid.building_cells, "移动不改变建筑阻挡")
	print("AMBER frames=%d steps=%d switches=%d faded=%s" % [frames, steps, switches, faded.keys()])
	battle.free()
	await process_frame
	quit(1 if failed else 0)

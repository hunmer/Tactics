extends SceneTree
## amber_city_contract.gd — 双钟河市：正交保留原画，透视换成参数化模型，流式进出区块不残留。

const Loader = preload("res://scripts/core/battlefield_loader.gd")
const Iso = preload("res://scripts/iso/iso_projection_3d.gd")
const Models = preload("res://scripts/iso/building_models.gd")
const PROJECT := "../game-archive/game_data/projects/2d6d852c-42f8-4276-a3b7-5bcd6cf66f4a/"
const MAP := PROJECT + "maps/c5a1bef7-b973-47e2-997d-6acd9af18125/"
## 城区、北侧街坊、西北城墙、南门、东侧水闸、石桥与码头。
const STOPS: Array[Vector2i] = [
	Vector2i(104, 84), Vector2i(20, 14), Vector2i(170, 212), Vector2i(212, 108), Vector2i(152, 110), Vector2i(60, 160),
	Vector2i(10, 115), Vector2i(26, 28), Vector2i(167, 167), Vector2i(94, 32), Vector2i(108, 107),
]
var failures := 0
var stops := STOPS


func _initialize() -> void:
	call_deferred("_run")


func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: " + message)


func _sprites(r: BattlefieldRenderer) -> Dictionary:
	var result := {}
	for entry in r._building_visuals:
		for block in r.cell_blocks_snapshot(entry.cell):
			if block.get("building", false):
				result[block.building_instance_id] = true
	return result


## 移动镜头并等流式加载排空。
func _settle(r: BattlefieldRenderer, focus: Vector2i) -> void:
	r.stream._camera.focus_position = Iso.grid_to_world(focus, r.stand_level(focus.x, focus.y))
	for i in 1500:
		await process_frame
		# 引擎每帧只装一个区块，这里连续推进以缩短等待。
		for step in 8:
			r.stream.advance(r)
		if i > 2 and r.stream._pending.is_empty() and r.stream._retire.is_empty() and r.stream._jobs.is_empty() \
				and not r.stream._waiting.keys().any(func(id): return r.stream._wanted.has(id)):
			return
	check(false, "流式加载超时 %s" % focus)


func _run() -> void:
	# 默认全部巡检。--stop=N 只看一处，便于分进程并行。
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--stop="):
			stops = [STOPS[int(arg.trim_prefix("--stop="))]]
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(640, 400)
	var base := ProjectSettings.globalize_path("res://")
	var path := base.path_join(MAP).simplify_path()
	var doc: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path.path_join("info.json"))).document
	doc.merge(JSON.parse_string(FileAccess.get_file_as_string(path.path_join("blocks.json"))), true)
	var loaded := Loader.load_battlefield_inline(doc)
	check(loaded.ok, loaded.get("error", "双钟河市加载"))
	if failures:
		quit(1)
		return
	# 同名素材按快照指纹解析到项目内的实际文件。
	var project := base.path_join(PROJECT).simplify_path()
	var sources := {}
	for item in doc.user_assets.values():
		var file := project.path_join("content/buildings/%s/sheet.png" % item.id)
		if item.kind == "building":
			check(FileAccess.get_sha256(file) == item.sha256, "原画指纹 " + item.id)
			sources[item.sha256] = file
	var root_dir := OS.get_user_data_dir().path_join("studio-godot-preview-city-%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(root_dir)
	var index := FileAccess.open(root_dir.path_join("sources.json"), FileAccess.WRITE)
	index.store_string(JSON.stringify(sources))
	index.close()
	loaded.chapter.studio_asset_root = root_dir

	var mapping := Models.discover(loaded.chapter)
	check(mapping.size() == doc.buildings.size(), "全部 %d 处建筑已识别，实际 %d" % [doc.buildings.size(), mapping.size()])
	var other: Dictionary = loaded.chapter.duplicate()
	other.id = "other"
	check(Models.discover(other).keys() == mapping.keys(), "换地图仍按素材发现模型")
	for entry: Dictionary in loaded.chapter.buildings:
		check(mapping[entry.instance_id].sha256 == doc.user_assets[entry.asset_id].sha256, "原画指纹 " + entry.asset_id)

	var battle = load("res://scenes/Battle.tscn").instantiate()
	battle.prepare_prebuilt({"chapter": loaded.chapter})
	root.add_child(battle)
	for i in 3:
		await process_frame
	var r: BattlefieldRenderer = battle.renderer
	var camera: Camera3D = battle.board.camera
	var models = r._building_models
	var occupied: Dictionary = r.grid.building_cells.duplicate()
	check(r.stream != null, "大地图走流式加载")
	await _settle(r, stops[0])
	var art := _sprites(r)
	check(models.instances.is_empty() and art.size() == r._building_visuals.size() and not art.is_empty(), "正交视角使用原画 %d" % art.size())

	var began := Time.get_ticks_usec()
	battle._toggle_map_projection()
	print("CITY ready %d ms, toggle %.1f ms" % [began / 1000, (Time.get_ticks_usec() - began) / 1000.0])
	check(camera.projection == Camera3D.PROJECTION_PERSPECTIVE, "进入透视")
	var seen := {}
	var dump := {}
	var pending := stops.duplicate()
	# 固定停靠点只能覆盖素材种类。再依次移到未巡检实例，验证流式加载后的实际替换。
	var remaining: Array = doc.buildings.duplicate()
	while not pending.is_empty():
		var stop: Vector2i = pending.pop_front()
		await _settle(r, stop)
		check(not r._building_visuals.is_empty(), "%s 附近有建筑" % stop)
		var missing := r._building_visuals.filter(func(e): return not models.instances.has(e.instance_id)) \
			.map(func(e): return "%s@%s" % [e.asset_id, e.cell])
		check(missing.is_empty(), "%s 未换成模型 %s" % [stop, missing])
		check(_sprites(r).is_empty(), "%s 原画与模型不重叠" % stop)
		check(models.instances.size() == r._building_visuals.size(), "%s 卸载后无残留模型" % stop)
		for entry in r._building_visuals:
			seen[entry.asset_id] = true
			if not models.instances.has(entry.instance_id):
				continue
			var model: Node3D = models.instances[entry.instance_id]
			var size := BuildingLayout.footprint_size(entry, doc.user_assets)
			var center := Vector2(entry.cell) + (Vector2(size) - Vector2.ONE) * 0.5
			check(model.global_position.is_equal_approx(Iso.visual_to_world(center, r.stand_level(entry.cell.x, entry.cell.y))), entry.instance_id + " 台基")
			var t := model.global_transform
			dump[entry.instance_id] = [entry.asset_id, t.basis.x.x, t.basis.x.y, t.basis.x.z, t.basis.y.x, t.basis.y.y, t.basis.y.z,
				t.basis.z.x, t.basis.z.y, t.basis.z.z, t.origin.x, t.origin.y, t.origin.z]
			if entry.asset_id.contains("wall"):
				# 墙段沿墙长铺满占地，相邻段在格线上相接。
				var bounds := AABB()
				for part: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
					bounds = part.global_transform * part.get_aabb()
				check(absf(maxf(bounds.size.x, bounds.size.z) - maxi(size.x, size.y) * Iso.GRID_STEP) < 0.01, entry.instance_id + " 墙长")
		began = Time.get_ticks_usec()
		for i in 20:
			models.advance(0.016, camera, [] as Array[Sprite3D], r.atmosphere)
		print("CITY %s models=%d advance=%.2f ms" % [stop, models.instances.size(), (Time.get_ticks_usec() - began) / 20000.0])
		if pending.is_empty() and stops.size() == STOPS.size():
			while not remaining.is_empty():
				var next: Dictionary = remaining.pop_back()
				if not dump.has(next.instance_id):
					pending.append(Vector2i(next.x, next.y))
					break
	if stops.size() == STOPS.size():
		check(dump.size() == mapping.size(), "实际替换 %d/%d" % [dump.size(), mapping.size()])
		print("CITY GLB %d/%d" % [dump.size(), mapping.size()])
	# 单栋淡化只换自己的材质，恢复后归还共用材质。
	var ids: Array = models._views.keys()
	var view = models._views[ids[0]][0]
	var pooled: Material = view.part.get_surface_override_material(0)
	view.opacity = 0.5
	view.advance(0.0, camera, [] as Array[Sprite3D], r.atmosphere)
	check(view.part.get_surface_override_material(0) != pooled and view.materials[0].get_shader_parameter("opacity") == 0.5, "遮挡时单栋淡化")
	view.advance(10.0, camera, [] as Array[Sprite3D], r.atmosphere)
	check(view.part.get_surface_override_material(0) == pooled and view.materials.is_empty(), "离开后归还共用材质")
	for asset: String in doc.user_assets:
		if doc.user_assets[asset].kind != "building":
			continue
		check(stops.size() < STOPS.size() or seen.has(asset), "巡检未覆盖 " + asset)
	if stops.size() < STOPS.size():
		print("CITY seen ", " ".join(seen.keys()))
	if "--dump" in OS.get_cmdline_user_args():
		FileAccess.open(base.path_join("../.tmp/amber_city/dump_%d.json" % STOPS.find(stops[0])).simplify_path(), FileAccess.WRITE).store_string(JSON.stringify(dump))

	battle._toggle_map_projection()
	check(camera.projection == Camera3D.PROJECTION_ORTHOGONAL and models.instances.is_empty(), "切回正交卸下模型")
	check(_sprites(r).size() == r._building_visuals.size(), "切回正交恢复原画")
	check(occupied == r.grid.building_cells, "占地不变")
	battle.free()
	DirAccess.remove_absolute(root_dir.path_join("sources.json"))
	DirAccess.remove_absolute(root_dir)
	if failures == 0:
		print("AMBER CITY PASS")
	quit(1 if failures else 0)

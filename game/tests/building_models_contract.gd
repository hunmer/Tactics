extends SceneTree

const Iso = preload("res://scripts/iso/iso_projection_3d.gd")
const Models = preload("res://scripts/iso/building_models.gd")
const Sample = preload("res://scenes/test/BuildingSample.tscn")
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: " + message)


func sprite_count(renderer: BattlefieldRenderer) -> int:
	var blocks := renderer.cell_blocks_snapshot(Vector2i(5, 5))
	return blocks.filter(func(block): return block.get("building", false)).size()


func _run() -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1280, 800)
	root.add_child(viewport)
	var sample := Sample.instantiate()
	viewport.add_child(sample)
	var r: BattlefieldRenderer = sample.renderer
	var camera: Camera3D = sample.camera
	var models = r._building_models
	check(models.instances.size() == 1 and sprite_count(r) == 0, "只绘制一个模型")
	if failures:
		quit(1)
		return
	var model: Node3D = models.instances.house
	var world := model.global_transform
	var occupied := r.grid.building_cells.duplicate()
	var path := r.grid.find_path(Vector2i(4, 8), Vector2i(11, 8), &"foot", 40)
	check(occupied.size() == 36 and path.size() > 8, "6×6 阻挡和绕行")
	var corners := {}
	var surfaces := 0
	for node: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		for index in node.mesh.get_surface_count():
			surfaces += 1
			var material := node.get_active_material(index) as BaseMaterial3D
			check(material != null and material.albedo_texture != null, "内嵌纹理可读")
			for vertex: Vector3 in node.mesh.surface_get_arrays(index)[Mesh.ARRAY_VERTEX]:
				if absf(vertex.y) < 0.001 and absf(absf(vertex.x) - 4.12) < 0.001 and absf(absf(vertex.z) - 4.12) < 0.001:
					var cell := Vector2(4.5 if vertex.x < 0 else 10.5, 4.5 if vertex.z < 0 else 10.5)
					corners[cell] = [node, vertex]
	check(surfaces == 9 and corners.size() == 4, "九组材质及四个实际台基顶点")
	var error := 0.0
	for pass_index in 3:
		if pass_index:
			camera.toggle_map_projection()
		for i in 16:
			camera.snap_to_angle(45.0 + i * 22.5)
			camera.zoom = 2.0 + i * 0.1
			camera.focus_position = Iso.visual_to_world(Vector2(7 + i * 0.07, 7.5), 1)
			sample._update_view()
			check(models.instances.size() == 1 and models.instances.house == model and model.global_transform == world, "象限与投影不改变模型")
			for cell: Vector2 in corners:
				var pair: Array = corners[cell]
				var point := camera.unproject_position(pair[0].to_global(pair[1]))
				error = maxf(error, point.distance_to(camera.unproject_position(Iso.visual_to_world(cell, 1))))
			var pick := Vector2i(4, 8)
			check(r.pick_cell(camera.unproject_position(Iso.grid_to_world(pick, 1)), viewport.size) == pick, "同一空格可选中")
	print("1280×800 / 48 views / max error = %.6f px" % error)
	check(error <= 2.0 and camera.projection == Camera3D.PROJECTION_ORTHOGONAL, "台基误差 ≤ 2 px 并切回正交")
	for key in ["path", "sha256", "asset_id"]:
		var bad: Dictionary = sample.sample_models.duplicate(true)
		bad.house[key] = "res://absent.glb"
		r.set_building_models(bad)
		check(models.instances.is_empty() and sprite_count(r) == 1, "映射失效回退一次 " + key)
	r.set_building_models(sample.sample_models)
	r.grid.tiles[6][6] = TerrainData.get_tile(&"mountain")
	r.refresh_cell(6, 6)
	check(models.instances.is_empty() and sprite_count(r) == 1, "跨高度回退")
	r.grid.tiles[6][6] = TerrainData.get_tile(&"plain")
	r.rebuild_all()
	check(models.instances.size() == 1 and sprite_count(r) == 0, "地图刷新恢复单模型")
	var entries := r.building_visuals_snapshot()
	entries[0].cell = Vector2i(1, 1)
	var second: Dictionary = entries[0].duplicate(true)
	second.cell = Vector2i(9, 9)
	second.instance_id = "other"
	second.rotation = 1
	r.set_building_visuals([entries[0], second])
	check(models.instances.size() == 1 and r.cell_blocks_snapshot(second.cell).any(func(b): return b.get("building", false)), "同素材仅映射指定实例")
	r.set_building_models({"house": sample.sample_models.house, "other": sample.sample_models.house})
	check(models.instances.size() == 2 and models.instances.other.basis.z.normalized().is_equal_approx(Vector3.LEFT), "共享素材独立旋转")
	entries[0].cell = sample.ORIGIN
	r.set_building_visuals(entries)
	r.set_building_models({})
	check(models.instances.is_empty() and sprite_count(r) == 1 and not is_instance_valid(model), "关闭后无残影")
	check(occupied == r.grid.building_cells and path == r.grid.find_path(Vector2i(4, 8), Vector2i(11, 8), &"foot", 40), "占地与路径一致")
	# 独立检查反推 GLB 的档案加载结果，松风村试投见 cedar_pilot_contract。
	var cedar := models.load_model("buildings/ch03_cedar_cottage/model.glb") as PackedScene
	check(cedar != null, "杉木屋 GLB 可加载")
	if cedar != null:
		var instance := cedar.instantiate()
		var roles := 0
		var triangles := 0
		for part: MeshInstance3D in instance.find_children("*", "MeshInstance3D", true, false):
			roles += part.mesh.get_surface_count()
			triangles += part.mesh.get_faces().size() / 3
			for surface in part.mesh.get_surface_count():
				var mat := part.get_active_material(surface) as BaseMaterial3D
				check(mat != null and mat.albedo_texture != null, "杉木屋内嵌纹理")
		check(roles == 9 and triangles == 398, "杉木屋 398 个三角面和 9 个材质")
		instance.free()
	# 新地图、新实例和未标定素材，无需手写映射。
	var asset := String(sample.sample_models.house.asset_id)
	var chapter := {
		"buildings": [{"instance_id": "house", "asset_id": asset},
			{"instance_id": "absent", "asset_id": "no_such_building"},
			{"instance_id": "unsafe", "asset_id": "../spacious_house"}],
		"user_assets": {asset: {"sha256": sample.sample_models.house.sha256}},
	}
	var auto_models := Models.discover(chapter)
	check(auto_models.keys() == ["house"] and auto_models.house.path == "buildings/spacious_house/model.glb", "自动发现同目录模型")
	r.set_building_models(auto_models)
	check(models.instances.has("house") and sprite_count(r) == 0, "未标定模型自动适配占地")
	for key: String in Models.CALIBRATION:
		var specs := Models.discover({"buildings": [{"asset_id": key, "instance_id": "test"}]})
		check(specs.has("test") and models.load_model(specs.test.path) != null, "已有模型仍能加载 " + key)
	viewport.free()
	quit(1 if failures else 0)

extends SceneTree

const Loader = preload("res://scripts/core/battlefield_loader.gd")
const Iso = preload("res://scripts/iso/iso_projection_3d.gd")
const MAP := "../game-archive/game_data/projects/2d6d852c-42f8-4276-a3b7-5bcd6cf66f4a/maps/206f0f10-98e8-48dd-abdf-ebf6a63e54b4/"
const NORTH := "ch03_cedar_north"
const SOUTH := "ch03_cedar_south"
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		printerr("FAIL: " + message)


func _sprites(renderer: BattlefieldRenderer) -> Dictionary:
	var result := {}
	for entry in renderer._building_visuals:
		for block in renderer.cell_blocks_snapshot(entry.cell):
			if block.get("building", false):
				result[block.building_instance_id] = block.building_direction
	return result


func _run() -> void:
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	root.size = Vector2i(640, 512)
	var path := ProjectSettings.globalize_path("res://").path_join(MAP).simplify_path()
	var doc: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path.path_join("info.json"))).document
	doc.merge(JSON.parse_string(FileAccess.get_file_as_string(path.path_join("blocks.json"))), true)
	var loaded := Loader.load_battlefield_inline(doc)
	check(loaded.ok, loaded.get("error", "松风村加载"))
	if failures:
		quit(1)
		return
	var battle = load("res://scenes/Battle.tscn").instantiate()
	battle.prepare_prebuilt({"chapter": loaded.chapter})
	root.add_child(battle)
	await process_frame
	await process_frame
	var r: BattlefieldRenderer = battle.renderer
	var models = r._building_models
	# 保留北屋单实例对照，完整地图走 village_walk 契约。
	battle._building_pilot = {NORTH: battle._building_pilot[NORTH]}
	r.set_building_models(battle._building_pilot)
	check(models.instances.keys() == [NORTH], "松风村只替换北屋")
	if failures:
		battle.free()
		quit(1)
		return
	var model: Node3D = models.instances[NORTH]
	var world := model.global_transform
	var occupied := r.grid.building_cells.duplicate()
	var path_before := r.grid.find_path(Vector2i(5, 4), Vector2i(10, 4), &"foot", 99)
	check(path_before.size() > 5, "绕过北屋")
	check(world.origin.is_equal_approx(Iso.visual_to_world(Vector2(7.5, 4.5), 0)), "北屋锚点")
	var calibrated := 59.515 * 128.0 * 0.96 / 425.0 / Iso.TILE_PIXELS
	check(world.basis.is_equal_approx(Basis.IDENTITY.scaled(Vector3.ONE * calibrated)), "原图像素标尺与门朝向")
	for y in range(3, 7):
		for x in range(6, 10):
			check(r.grid.is_building_cell(x, y), "北屋保留 4×4 占地")
	var camera: Camera3D = battle.board.camera
	camera.reserved_right_px = 0
	camera.reserved_left_px = 0
	camera.focus_position = world.origin + Vector3.UP * 0.91
	camera.zoom = 3.4
	camera.snap_to_angle(45.0)
	var part := model.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	var ridge := INF
	for vertex: Vector3 in part.mesh.get_faces():
		ridge = minf(ridge, camera.unproject_position(part.to_global(vertex)).y)
	print("北屋 640×512 首帧屋脊 y=%.2f，原图 y=15" % ridge)
	check(absf(ridge - 15.0) <= 3.0, "首帧屋脊投影误差 ≤ 3 px")
	var roof := part.get_surface_override_material(part.mesh.surface_find_by_name("roof")) as ShaderMaterial
	var pane := part.get_surface_override_material(part.mesh.surface_find_by_name("window")) as ShaderMaterial
	check(roof.get_shader_parameter("pixel_grid") == Vector2(100, 42) and roof.get_shader_parameter("shingles"), "屋面像素格")
	check(pane.get_shader_parameter("panel") and pane.get_shader_parameter("pixel_grid") == Vector2(16, 16), "窗框描边")
	battle.set_lighting_cycle_progress(0.5)
	r._process(0.1)
	check(pane.get_shader_parameter("window_pane") and pane.get_shader_parameter("night") == 0.0, "正午关灯")
	battle.set_lighting_cycle_progress(0.0)
	r.atmosphere.set_weather("snow")
	r.atmosphere.advance(16.0)
	r._process(0.1)
	check(pane.get_shader_parameter("night") == 1.0, "午夜窗灯")
	check(roof.get_shader_parameter("roof") and roof.get_shader_parameter("snow_cover") == 1.0, "屋面积雪")
	var target := Sprite3D.new()
	target.texture = pane.get_shader_parameter("facade")
	var targets: Array[Sprite3D] = [target]
	battle.board.add_child(target)
	for projection in 2:
		camera.snap_to_angle(45.0)
		var center := world.origin + Vector3.UP * 1.45
		var back := (camera.global_position - center).normalized() if projection else camera.global_basis.z
		target.global_position = center - back * 2.2
		models.advance(1.0, camera, targets, r.atmosphere)
		check(is_equal_approx(roof.get_shader_parameter("opacity"), 0.2), "屋后单位触发淡化")
		target.global_position = center + back * 2.2
		models.advance(1.0, camera, targets, r.atmosphere)
		check(roof.get_shader_parameter("opacity") == 1.0, "屋前单位不触发淡化")
		for i in 8:
			camera.snap_to_angle(45.0 + 45.0 * i)
			camera.zoom = 2.0 if i % 2 else 3.5
			battle._sync_building_view()
			var sprites := _sprites(r)
			check(sprites.size() == 11 and not sprites.has(NORTH) and sprites.has(SOUTH), "其余 11 栋保留四向图")
			if i % 2 == 0:
				check(sprites.get(SOUTH) == i / 2, "南屋按象限切帧")
			check(models.instances.get(NORTH) == model and model.global_transform == world, "改变镜头不重建或移动北屋")
		battle._toggle_map_projection()
	# 复现原录屏 6.45 秒，屋脊只遮两名角色的脚部。
	battle._toggle_map_projection()
	_orbit(battle, 129)
	check(is_equal_approx(roof.get_shader_parameter("opacity"), 0.2), "透视下只挡住脚部也淡化")
	_orbit(battle, 138)
	check(roof.get_shader_parameter("opacity") == 1.0, "角色离开模型轮廓后恢复")
	battle.mode = battle.Mode.IDLE
	var key := InputEventKey.new()
	key.keycode = KEY_B
	key.pressed = true
	battle._unhandled_input(key)
	var originals := _sprites(r)
	check(models.instances.is_empty() and not is_instance_valid(model), "切回原图移除模型")
	check(originals.size() == 12 and originals.get(NORTH) == originals.get(SOUTH), "两屋原图同向")
	check(occupied == r.grid.building_cells and path_before == r.grid.find_path(Vector2i(5, 4), Vector2i(10, 4), &"foot", 99), "切换不影响寻路")
	_orbit(battle, 120)
	var north := Vector2i(6, 3)
	var entry: Dictionary = r._terrain_3d.get_prop_block_occlusion_data(north)[0]
	check(entry.texture.get_image().get_size() == Vector2i(512, 512), "河面倒影保留原图分辨率")
	check(not r._building_occlusion._occluded.has(north), "四向图透明角不误触")
	_orbit(battle, 129)
	check(r._building_occlusion._occluded.has(north), "同机位原图也检测到遮挡")
	originals = _sprites(r)
	battle._unhandled_input(key)
	var restored := _sprites(r)
	check(models.instances.keys() == [NORTH] and not restored.has(NORTH), "重新启用北屋")
	check(restored.get(SOUTH) == originals.get(SOUTH), "南屋保持当前帧")
	battle.free()
	await process_frame
	quit(1 if failures else 0)


func _orbit(battle: Node, frame: int) -> void:
	var progress := smoothstep(5.3, 9.45, frame / 20.0)
	battle.board.camera.zoom = 3.4 - 0.68 * sin(PI * progress)
	battle.board.camera.snap_to_angle(225.0 + 180.0 * progress)
	battle._sync_building_view()
	battle.renderer._process(1.5)

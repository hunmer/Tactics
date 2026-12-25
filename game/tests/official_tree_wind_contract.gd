extends SceneTree

const Resolver = preload("res://scripts/studio/seed_content_resolver.gd")
const Adapter = preload("res://scripts/assets/user_asset_visual_adapter.gd")
const Renderer = preload("res://scripts/iso/battlefield_renderer.gd")
const Field = preload("res://scripts/iso/battle_environment.gd")
const Rig = Field.Vegetation.TreeRig

var failed := false


func check(ok: bool, label: String) -> void:
	if not ok:
		push_error(label)
		failed = true


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var renderer := Renderer.new()
	var camera := preload("res://scripts/iso/isometric_camera_3d.gd").new()
	root.add_child(camera)
	camera.make_current()
	root.add_child(renderer)
	var adapter := Adapter.new()
	var image := Resolver.load_texture("res://tiles/trees/autumn_maple_tree.png").get_image()
	var maple := adapter.build_visual({"kind": "plant", "id": "plant_trees_autumn_maple_tree"}, image)
	var cell := Vector2i.ZERO
	check(not renderer._asset_block_for(cell, maple).has("canopy"), "编辑器保持静态")
	renderer.enable_environment()
	renderer.set_cell_asset(cell, "prop", maple)
	var expected := {maple.texture: Rig.MAPLE}
	check(Field.Vegetation.tree_rig("pine_tree") == Rig.PINE and Field.Vegetation.tree_rig("blue_spruce_tree") == Rig.SPRUCE,
		"松树和蓝云杉使用不同骨架")
	check(Field.Vegetation.tree_rig("cherry_blossom_tree") == Rig.CHERRY and Field.Vegetation.tree_rig("banyan_tree") == Rig.BANYAN,
		"樱花与榕树使用不同骨架")
	var row := [&"plain"]
	for file in DirAccess.get_files_at(Resolver.SeedPack.source_dir().path_join("tiles/trees")):
		if not file.ends_with(".png") or file == "autumn_maple_tree.png":
			continue
		var path := "res://tiles/trees/" + file
		var texture := Resolver.load_texture(path)
		var rig := Field.Vegetation.tree_rig(file)
		check(rig != Rig.NONE, file + " 有专属骨架")
		expected[texture] = rig
		renderer.set_cell_prop(Vector2i(row.size(), 0), path)
		row.append(&"plain")
	check(expected.size() == 25, "覆盖全部官方树木")
	var agave := Resolver.load_texture("res://tiles/plants/agave_small.png")
	for descriptor in [
		{"kind": "plant", "id": "plant_plants_agave_small"},
		{"kind": "plant", "source_file": "official/tiles/plants/agave_small.webp"},
	]:
		var plant := adapter.build_visual(descriptor, agave.get_image())
		expected[plant.texture] = Rig.AGAVE_SMALL
		var prop := renderer._asset_block_for(cell, plant)
		check(prop.has("plant_wind") and not prop.has("tree_root") and not prop.has("canopy"), "龙舌兰无树影与落叶")
		renderer.set_cell_asset(Vector2i(row.size(), 0), "prop", plant)
		row.append(&"plain")
	expected[agave] = Rig.AGAVE_SMALL
	renderer.set_cell_prop(Vector2i(row.size(), 0), "res://tiles/plants/agave_small.png")
	row.append(&"plain")
	var plants := {}
	for file in DirAccess.get_files_at(Resolver.SeedPack.source_dir().path_join("tiles/plants")):
		if not file.ends_with(".png"):
			continue
		var name := file.get_basename()
		var texture := Resolver.load_texture("res://tiles/plants/" + file)
		var visual := adapter.build_visual({
			"kind": "plant", "source_file": "official/tiles/plants/%s.webp" % name,
		}, texture.get_image())
		var binding: Array = Field.Vegetation.PLANT_RIGS.get(name, [])
		check(not binding.is_empty(), name + " 缺失植物骨架")
		if binding.is_empty():
			continue
		var prop := renderer._asset_block_for(cell, visual)
		check(prop.has("plant_wind") and not prop.has("canopy") and not prop.has("tree_root"), name + " 独立风动")
		plants[visual.texture] = binding[1]
		expected[visual.texture] = binding[0]
		renderer.set_cell_asset(Vector2i(row.size(), 0), "prop", visual)
		row.append(&"plain")
	check(plants.size() == 39 and plants.size() == Field.Vegetation.PLANT_RIGS.size(), "覆盖全部官方植物")
	var other := adapter.build_visual({"kind": "plant", "id": "plant_plants_unknown"}, agave.get_image())
	check(not renderer._asset_block_for(cell, other).has("plant_wind"), "未配置植物保持静态")
	var unknown := adapter.build_visual({"kind": "plant", "id": "plant_trees_unknown"}, image)
	expected[unknown.texture] = Rig.NONE
	renderer.set_cell_asset(Vector2i(row.size(), 0), "prop", unknown)
	row.append(&"plain")
	renderer.setup(GridSystem.new(row.size(), 1, [row]))
	var field := renderer.atmosphere
	var rigs := []
	for node in renderer._terrain_3d.find_children("*", "MultiMeshInstance3D", true, false):
		var quad := node.multimesh.mesh as QuadMesh
		if quad == null or not quad.material in field.vegetation.canopies.values():
			continue
		var rig: int = quad.material.get_shader_parameter("rig")
		if rig >= Rig.AGAVE_SMALL:
			check(node.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "小型植物不额外投影")
		var texture: Texture2D = quad.material.get_shader_parameter("leaves")
		if plants.has(texture):
			check(quad.material.get_shader_parameter("plant_binding") == plants[texture], "植物根部与摆角参数")
		check(expected.get(texture, -1) == rig, "批次骨架与树种一致 " + texture.resource_path)
		expected.erase(texture)
		rigs.append(rig)
		var subdivisions := 0 if rig == Rig.NONE else 15
		check(quad.subdivide_width == subdivisions and quad.subdivide_depth == subdivisions, "按需细分树冠")
		if rig != Rig.NONE:
			check(quad.material.get_shader_parameter("rest_size") == quad.size, "骨骼与网格尺寸一致")
	check(expected.is_empty(), "所有树木和植物生成批次")
	for rig in Rig.values():
		check(rig in rigs, "覆盖骨架或回退 %d" % rig)
	check(rigs.count(Rig.SNOW_PINE) == 5 and rigs.count(Rig.PINE) == 3, "覆雪松与普通松树分组")
	check(field.layers.MapleLeaves.multimesh.instance_count == 3, "秋枫三片错相落叶")
	check(field.layers.Leaves.multimesh.instance_count == 20, "普通落叶排除秋枫和覆雪松")
	check(field.steps._prop_grass.size() == 10, "仅草束、圆草丛和覆雪草参与拨草")
	var grass: Field.Steps.GrassPatch = field.steps._prop_grass.values()[0]
	var distant: Field.Steps.GrassPatch = field.steps._prop_grass.values().back()
	var walker := UnitSprite3D.new()
	root.add_child(walker)
	field.units = {"walker": walker}
	walker.position = grass.anchor + Vector3.UP * Field.Iso.LEVEL_HEIGHT
	field.advance(0.05)
	walker.position.x += 0.15
	field.advance(0.05)
	check(grass.response().is_zero_approx(), "上层角色不触碰下层草丛")
	walker.position.y = grass.anchor.y
	walker.position.z -= 0.4
	field.advance(0.05)
	check(not field.layers.has("Clippings"), "非跑步姿态不扬起草屑")
	walker._pose = CharacterSheet.POSE_RUN
	walker.strolling = true
	walker.position.z += 0.2
	field.advance(0.05)
	check(not field.layers.has("Clippings"), "散步不扬起草屑")
	walker.strolling = false
	walker.position.z -= 0.2
	field.advance(0.2)
	check(not field.layers.has("Clippings"), "低速移动不扬起草屑")
	walker.position.z += 0.8
	field.advance(0.05)
	check(field.steps._clippings.size() == 3, "官方草丛跑动触发三片草屑")
	check(grass.mesh.use_custom_data and grass.response().x < 0.0, "官方草丛向远离脚步方向倾斜")
	check(distant.response().is_zero_approx(), "同类远处草丛保持自然风动")
	walker.position.z -= 0.16
	field.advance(0.04)
	check(field.steps._clippings.size() == 3, "短距离连续接触不重复扬起草屑")
	walker.free()
	field.advance(0.45)
	check(grass.response().is_zero_approx(), "角色移除仍能回弹")
	var jumper := Node3D.new()
	root.add_child(jumper)
	field.units = {"jumper": jumper}
	jumper.position = grass.anchor - Vector3.RIGHT * 1.5
	field.advance(0.05)
	jumper.position = distant.anchor
	field.advance(0.05)
	check(grass.response().is_zero_approx() and distant.response().z == 1.0, "瞬移仅压落点草丛")
	check(field.steps._clippings.is_empty(), "瞬移不扬起草屑")
	renderer.rebuild_all()
	check(not field.layers.has("Clippings"), "重建回收草屑批次")
	check(field.steps._prop_grass.size() == 10 and field.steps._pressed.is_empty(), "重建清除旧实例并恢复草丛注册")
	jumper.free()
	field.set_night(1.0)
	var material: ShaderMaterial = field.layers.MapleLeaves.material_override
	check(material.get_shader_parameter("maple") == true and material.get_shader_parameter("night") == 1.0, "枫叶夜间着色")
	var block := renderer._asset_block_for(cell, maple)
	check(block.has("tree_root") and block.get("shed_leaves", false), "秋枫保留树影并落叶")
	check(block.get("canopy") == renderer.atmosphere.vegetation.canopy(maple.texture), "复用风场材质")
	renderer.atmosphere.advance(0.2)
	check(renderer.atmosphere.vegetation.canopy(maple.texture).get_shader_parameter("wind") == renderer.atmosphere.wind, "风力同步")
	check(not renderer._asset_block_for(cell, maple, true).has("canopy"), "地块保持静态")
	for name in ["snowy_pine_large", "birch_tree_slender", "tree_stump", "rock"]:
		var folder := "rocks" if name == "rock" else "trees"
		var visual := adapter.build_visual({
			"kind": "plant", "source_file": "official/tiles/%s/%s.webp" % [folder, name],
		}, image)
		var prop := renderer._asset_block_for(cell, visual)
		check(prop.has("canopy") == (name in ["snowy_pine_large", "birch_tree_slender"]), name)
		check(prop.get("shed_leaves", false) == (name == "birch_tree_slender"), name + " 落叶")
	renderer.free()
	camera.free()
	quit(1 if failed else 0)

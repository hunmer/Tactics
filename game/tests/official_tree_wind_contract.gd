extends SceneTree

const Adapter = preload("res://scripts/assets/user_asset_visual_adapter.gd")
const Renderer = preload("res://scripts/iso/battlefield_renderer.gd")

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
	var image := preload("res://tiles/trees/autumn_maple_tree.png").get_image()
	var maple := adapter.build_visual({"kind": "plant", "id": "plant_trees_autumn_maple_tree"}, image)
	var cell := Vector2i.ZERO
	check(not renderer._asset_block_for(cell, maple).has("canopy"), "编辑器保持静态")
	renderer.enable_environment()
	renderer.set_cell_asset(cell, "prop", maple)
	renderer.setup(GridSystem.new(2, 1, [[&"plain", &"forest"]]))
	var field := renderer.atmosphere
	check(field.layers.MapleLeaves.multimesh.instance_count == 3, "秋枫三片错相落叶")
	check(field.layers.Leaves.multimesh.instance_count == 1, "普通树不混入秋枫落叶")
	field.set_night(1.0)
	var material: ShaderMaterial = field.layers.MapleLeaves.material_override
	check(material.get_shader_parameter("maple") == true and material.get_shader_parameter("night") == 1.0, "枫叶夜间着色")
	var block := renderer._asset_block_for(cell, maple)
	check(block.has("tree_root") and block.get("shed_leaves", false), "秋枫保留树影并落叶")
	check(block.get("canopy") == renderer.atmosphere.canopy(maple.texture), "复用风场材质")
	renderer.atmosphere.advance(0.2)
	check(renderer.atmosphere.canopy(maple.texture).get_shader_parameter("wind") == renderer.atmosphere.wind, "风力同步")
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

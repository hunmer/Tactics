extends SceneTree

const Adapter = preload("res://scripts/assets/user_asset_visual_adapter.gd")
const Renderer = preload("res://scripts/iso/battlefield_renderer.gd")

var failed := false


func check(ok: bool, label: String) -> void:
	if not ok:
		push_error(label)
		failed = true


func _initialize() -> void:
	var renderer := Renderer.new()
	renderer.grid = GridSystem.new(1, 1, [[&"plain"]])
	var adapter := Adapter.new()
	var image := preload("res://tiles/trees/autumn_maple_tree.png").get_image()
	var maple := adapter.build_visual({"kind": "plant", "id": "plant_trees_autumn_maple_tree"}, image)
	var cell := Vector2i.ZERO
	check(not renderer._asset_block_for(cell, maple).has("canopy"), "编辑器保持静态")
	renderer.enable_environment()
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
	quit(1 if failed else 0)

extends SceneTree

const Workspace := preload("res://scripts/studio/workspace_scenes.gd")
const Paths = preload("res://scripts/studio/archive_paths.gd")
const Overlay = preload("res://scripts/battle/studio_dialogue_overlay.gd")
const Adapter = preload("res://scripts/battle/srpg_battle_adapter.gd")
const Assets = preload("res://ui/srpg/srpg_assets.gd")
const ID := "unit_wyvern_rider"
const MAP := "maps/667a819f-57b7-4bac-a51d-3727217a8597"


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	quit(1)
	var project := Paths.data_root().path_join("projects/" + Paths.BUILTIN_PROJECT_ID)
	var doc := Workspace.read_document(project.path_join(MAP))
	var rider: Dictionary = doc.enemyUnits.filter(func(u): return u.get("asset_id") == ID).front()
	var unit := {"assetId": StringName(rider.asset_id), "classId": StringName(rider["class"]), "name": rider.name}
	var model := Adapter.unit_hud_model(unit)
	assert(not model.portrait_placeholder and model.portrait.ends_with("/%s.webp" % ID))
	var card := preload("res://ui/layouts/turn_card.tscn").instantiate()
	card.set_unit(model)
	var bust: Texture2D = card.get_node("Window/Portrait").texture
	var bounds := bust.get_image().get_used_rect()
	assert(bounds.position.x > 0 and bounds.end.x < bust.get_width() and bounds.end.y == bust.get_height())
	var avatar := Assets.portrait(model.portrait, false)
	assert(avatar.get_size() == Vector2(512, 512))
	card.free()

	# 模拟工作室预览的 sources.json，直接读地图快照所指向的素材。
	var preview := ProjectSettings.globalize_path("user://studio-godot-preview-rider-%s" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(preview)
	var sources := {}
	var profile: Dictionary = doc.user_assets[ID].profile
	for slot in profile.expressions.values() + [profile.avatar, profile.turnaround]:
		var path := project.path_join(slot.source_file)
		assert(FileAccess.get_sha256(path) == slot.sha256)
		sources[slot.sha256] = path
	var index := preview.path_join("sources.json")
	var file := FileAccess.open(index, FileAccess.WRITE)
	file.store_string(JSON.stringify(sources))
	file.close()
	var hashes := {}
	var view := preload("res://ui/srpg/views/srpg_dialogue_view.gd").new()
	root.add_child(view)
	for emotion in ["neutral", "smile", "happy", "smirk", "sad", "cry", "angry", "stern", "shock", "alert", "shy", "flustered"]:
		var texture := Overlay.resolve_portrait(preview, doc.user_assets, ID + "#expression:" + emotion)
		assert(texture != null and texture.get_size() == avatar.get_size())
		view.set_model({"speaker": rider.name, "left_texture": texture, "text": emotion})
		assert(view._left.texture == texture)
		hashes[profile.expressions[emotion].sha256] = true
	view.free()
	DirAccess.remove_absolute(index)
	DirAccess.remove_absolute(preview)
	assert(hashes.size() == 12)
	print("WYVERN_PORTRAIT_OK")
	quit(0)

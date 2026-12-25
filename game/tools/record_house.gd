## 自由港与老酒馆的工作台预览。固定随机种子，使用原有寻路与出入口信号。
extends "res://tools/record_game.gd"

const Iso = preload("res://scripts/iso/iso_projection_3d.gd")
const Paths = preload("res://scripts/studio/archive_paths.gd")
const Workspace = preload("res://scripts/studio/workspace_scenes.gd")


func _record(_args: PackedStringArray) -> void:
	var loaded := Workspace.load_scene("fr_moonbay_freeport")
	if not loaded.ok:
		push_error(loaded.error)
		quit(1)
		return
	# 与工作台预览使用同一素材索引，临时目录由录制工具清理。
	var data := Paths.data_root()
	var project := data.path_join("projects").path_join(Paths.BUILTIN_PROJECT_ID)
	var library: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(
		data.path_join("assets").path_join(Paths.BUILTIN_PROJECT_ID).path_join("library.json")))
	var sources := {}
	for asset in library.assets:
		if asset.has("source_file") and asset.has("sha256"):
			sources[asset.sha256] = project.path_join(asset.source_file)
	var index := FileAccess.open(preview.path_join("sources.json"), FileAccess.WRITE)
	index.store_string(JSON.stringify(sources))
	index.close()
	loaded.chapter.studio_asset_root = preview
	var battle = load("res://scenes/Battle.tscn").instantiate()
	battle._studio_map_preview = true
	battle.chapter = loaded.chapter
	battle.chapter.playerUnits[0].position = Vector2i(23, 8)
	root.add_child(battle)
	var transition = battle._room_transition
	var rng := RandomNumberGenerator.new()
	for i in 1000:
		rng.seed = i
		if rng.randi_range(0, 2) == 0 and rng.randi_range(1, 2) == 1 and rng.randi_range(1, 2) == 1 and rng.randi_range(1, 2) == 1:
			transition._rng.seed = i
			break
	for i in 30:
		await process_frame
	var last := -1
	var count := 0
	for crossing in 4:
		var entering := crossing % 2 == 0
		for tick in 3 * fps:
			var active = battle.get_node("Town")
			active._hint.get_parent().hide()
			active.get_node("EnvironmentControls").hide()
			if active.chapter.get("indoor", false):
				active._follow_actor = false
				active.board.camera.focus_position = Iso.grid_to_world(Vector2i(7, 6)) + Vector3.UP * 0.5
				active.board.camera.zoom = 2.4
			else:
				active.board.camera.zoom = 1.8
			if tick == fps:
				var cell := Vector2i(24, 8) if entering else Vector2i(8, 10)
				active.walk_to_screen(active.renderer.top_center_for(cell.x, cell.y))
			if transition._style != last:
				last = transition._style
				print("ROOM style=", last, " frame=", frame)
				if last != count % 3:
					quit(1)
					return
				count += 1
			if not await capture_frame():
				return
		var arrived = battle.get_node("Town")
		var expected := Vector2i(8, 9) if entering else Vector2i(23, 8)
		var target := "in_moonbay_tavern" if entering else "fr_moonbay_freeport"
		if str(arrived.chapter.id) != target or arrived.hero.position != expected or arrived._sunlight.sun.visible == entering or transition.busy:
			push_error("地图或出入口错误 %s %s" % [arrived.chapter.id, arrived.hero.position])
			quit(1)
			return
	if count != 4:
		quit(1)
		return
	finish_recording()

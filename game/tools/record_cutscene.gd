## 由 tools/record_cutscene.py 以固定帧率驱动，直接采集游戏视口。
extends SceneTree

const Loader := preload("res://scripts/core/battlefield_loader.gd")
const ArchivePaths := preload("res://scripts/studio/archive_paths.gd")
const Overlay := preload("res://scripts/battle/story_captions_overlay.gd")

func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.get_node("Bgm").stop()
	root.get_node("FpsDisplay").hide()
	var args := OS.get_cmdline_user_args()
	if args.size() != 4:
		quit(1)
		return
	var folder := ArchivePaths.data_root().path_join("projects/%s/maps/%s" % [ArchivePaths.BUILTIN_PROJECT_ID, args[0]])
	var info: Variant = JSON.parse_string(FileAccess.get_file_as_string(folder.path_join("info.json")))
	var blocks: Variant = JSON.parse_string(FileAccess.get_file_as_string(folder.path_join("blocks.json")))
	if not info is Dictionary or not info.get("document") is Dictionary or not blocks is Dictionary:
		push_error("地图读取失败 " + folder)
		quit(1)
		return
	var document: Dictionary = info.document
	document.merge(blocks, true)
	var loaded := Loader.load_battlefield_inline(document)
	if not loaded.ok:
		push_error(loaded.error)
		quit(1)
		return
	var town = load("res://scripts/scenes/campaign_town.gd").new()
	town.chapter = loaded.chapter
	var preview := args[2].replace("\\", "/")
	var project := ArchivePaths.BUILTIN_PROJECT_ID
	var library := ArchivePaths.data_root().path_join("assets/%s/library.json" % project)
	var sources := {}
	_index_sources(JSON.parse_string(FileAccess.get_file_as_string(library)), sources)
	if sources.is_empty():
		push_error("素材索引为空 " + library)
		quit(1)
		return
	var index := FileAccess.open(preview.path_join("sources.json"), FileAccess.WRITE)
	index.store_string(JSON.stringify(sources))
	index.close()
	town.chapter.studio_asset_root = preview
	town.studio_preview = true
	town.cutscene_auto_advance = 2.2
	root.add_child(town)
	await RenderingServer.frame_post_draw
	await process_frame
	var fps := int(args[3])
	var frame := 0
	var box_frames := 0
	town.play_cutscene(args[1])
	while town.is_staging() and frame < fps * 120:
		await RenderingServer.frame_post_draw
		var path := args[2].path_join("%06d.jpg" % frame)
		if root.get_texture().get_image().save_jpg(path, 0.97) != OK:
			push_error("写帧失败 " + path)
			quit(1)
			return
		frame += 1
		await process_frame
		for child in town.get_children():
			if child is Overlay and not child.is_queued_for_deletion():
				box_frames += 1
				if box_frames >= fps * 4:
					box_frames = 0
					child._view.emit_action("dialogue.advance", {})
				break
	if frame == 0 or town.is_staging():
		push_error("剧场未启动或超时 " + args[1])
		quit(1)
		return
	print("CUTSCENE_DONE ", frame)
	quit()

# 与 Studio 预览使用相同的 sha256 → 本地源文件索引，包括嵌套的方向图和法线图。
func _index_sources(value: Variant, sources: Dictionary) -> void:
	if value is Dictionary:
		var path := str(value.get("source_file", ""))
		if value.has("sha256") and (path.begins_with("content/") or path.begins_with("terrain/")) and not ".." in path:
			sources[value.sha256] = ArchivePaths.source_path(ArchivePaths.BUILTIN_PROJECT_DIR.path_join(path))
		for entry: Variant in value.values():
			_index_sources(entry, sources)
	elif value is Array:
		for entry: Variant in value:
			_index_sources(entry, sources)

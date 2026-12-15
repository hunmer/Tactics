## 世界地图只解析坐标与关卡引用，解锁状态由当前战役提供。
extends RefCounted

const Paths = preload("res://scripts/studio/archive_paths.gd")
const Local = preload("res://scripts/studio/studio_local_sync.gd")


static func read(source: Dictionary) -> Dictionary:
	if source.is_empty():
		return {}
	var packed: Variant = source.get("campaign_document", {}).get("worldMap", {})
	var data := {}
	# 源码工作室的实时视图和旧版安装包可补读同项目草稿。
	if source.get("version") == Local.LIVE_VERSION or not packed is Dictionary or packed.is_empty():
		data = _draft(str(source.get("project_id", "")))
	if data.is_empty() and packed is Dictionary and packed.get("points") is Array:
		for file: Dictionary in source.get("manifest", {}).get("files", []):
			if file.path != "campaign/world_map.png" or file.sha256 != packed.get("sha256"):
				continue
			var root := str(source.get("version_dir", ""))
			var path := root.path_join(file.path)
			if source.get("local", false):
				if source.version != Local.LIVE_VERSION:
					root = Paths.releases_root(source.root)
				path = root.path_join("blobs").path_join(file.sha256)
			data = {"path": path, "points": packed.points}
			break
	if data.is_empty() or not FileAccess.file_exists(data.path):
		return {}
	return resolve_points(data, source.get("manifest", {}).get("levels", []))


static func resolve_points(data: Dictionary, levels: Array) -> Dictionary:
	var ids := {}
	for level: Dictionary in levels:
		var map_id := str(level.get("mapId", ""))
		if not map_id.is_empty() and not ids.has(map_id):
			ids[map_id] = level.get("id", "")
	var markers := []
	for p: Variant in data.points:
		if not p is Dictionary or typeof(p.get("x")) not in [TYPE_FLOAT, TYPE_INT] or typeof(p.get("y")) not in [TYPE_FLOAT, TYPE_INT]:
			continue
		var map_id: String = data.get("maps", {}).get(p.get("flowId", ""), p.get("mapId", ""))
		markers.append({"text": str(p.get("text", "")), "position": Vector2(p.x, p.y).clamp(Vector2.ZERO, Vector2.ONE),
			"id": ids.get(map_id, ""), "key": p.get("key", ""), "routes": p.get("routes", [])})
	return {"path": data.path, "points": markers}


static func _draft(project: String) -> Dictionary:
	if project != Paths.BUILTIN_PROJECT_ID:
		return {}
	var root := Paths.data_root()
	if root.is_empty():
		return {}
	var dir := root.path_join("resources").path_join(project).path_join("world_map")
	var image := dir.path_join("map.png")
	if not FileAccess.file_exists(image) or not FileAccess.file_exists(dir.path_join("points.json")):
		return {}
	var points: Variant = JSON.parse_string(FileAccess.get_file_as_string(dir.path_join("points.json")))
	if not points is Array:
		return {}
	var story_path := root.path_join("projects").path_join(project).path_join("story.json")
	var maps := {}
	if FileAccess.file_exists(story_path):
		var story: Variant = JSON.parse_string(FileAccess.get_file_as_string(story_path))
		if story is Dictionary:
			for flow: Dictionary in story.get("document", {}).get("flows", []):
				for node: Dictionary in flow.get("nodes", []):
					if node.kind == "map":
						maps[flow.id] = node.refId
						break
	return {"path": image, "points": points, "maps": maps}

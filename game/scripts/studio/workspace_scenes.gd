## workspace_scenes.gd — 按地图文档 id 从 game-archive 工作区读取场景地图。
## 供无头平衡测试和 studio 场景测试跨图切换使用：预览快照只含当前地图，走进出入口时再读目标图的
## 已保存版本。冒险模式一律走已安装战役（CampaignSession.load_scene_map），不经过这里。
extends RefCounted

const ArchivePaths := preload("res://scripts/studio/archive_paths.gd")
const BattlefieldLoaderScript := preload("res://scripts/core/battlefield_loader.gd")
const MAP_PARTS := ["buildings.json", "units.json", "battle.json", "cutscenes.json", "portals.json",
	"assets-building.json", "assets-character.json", "assets-terrain.json", "assets-other.json"]

## 地图根目录 → { 地图文档 id: 地图目录 }。预览进程内只扫描一次。
static var _index := {}


static func has(map_id: String, maps_root := "") -> bool:
	return _maps(maps_root).has(map_id)


static func map_directory(map_id: String, maps_root := "") -> String:
	return _maps(maps_root).get(map_id, "")


## → 与 BattlefieldLoader 相同的 { ok, chapter } 或 { ok:false, error }。
static func load_scene(map_id: String, maps_root := "") -> Dictionary:
	return _load_map(map_id, maps_root, true)


## 无头平衡测试保留原始阵容与胜负条件。
static func load_battle(map_id: String, maps_root := "") -> Dictionary:
	return _load_map(map_id, maps_root, false)


## 与工作台 map-storage.mjs 一致，旧草稿没有 parts，素材快照按 id 合并。
static func read_document(directory: String) -> Dictionary:
	var info: Variant = JSON.parse_string(FileAccess.get_file_as_string(directory.path_join("info.json")))
	var blocks: Variant = JSON.parse_string(FileAccess.get_file_as_string(directory.path_join("blocks.json")))
	if not info is Dictionary or not info.get("document") is Dictionary or not blocks is Dictionary:
		return {}
	var document: Dictionary = info.document
	if not info.get("parts", []) is Array:
		return {}
	for file in info.get("parts", []):
		if file not in MAP_PARTS:
			return {}
		var part: Variant = JSON.parse_string(FileAccess.get_file_as_string(directory.path_join(file)))
		if not part is Dictionary:
			return {}
		if file.begins_with("assets-"):
			if not part.get("user_assets") is Dictionary:
				return {}
			document.get_or_add("user_assets", {}).merge(part.user_assets, true)
		else:
			document.merge(part, true)
	document.merge(blocks, true)
	return document


static func _load_map(map_id: String, maps_root: String, as_scene: bool) -> Dictionary:
	var directory := map_directory(map_id, maps_root)
	if directory.is_empty():
		return {"ok": false, "error": "工作区没有地图 %s" % map_id}
	var document := read_document(directory)
	if document.is_empty():
		return {"ok": false, "error": "地图文件损坏：%s" % map_id}
	if not as_scene:
		return BattlefieldLoaderScript.load_battlefield_inline(document)
	if document.get("mapType") != "scene":
		# 战斗地图当场景走时不带敌人；只保留已有居民。
		document["mapType"] = "scene"
		document["enemyUnits"] = []
		document["npcUnits"] = document.get("npcUnits", [])
	if document.get("playerUnits") is Array:
		document["playerUnits"] = document.playerUnits.slice(0, 1)
	for key in ["victory", "defeat", "reinforcements", "difficultyUnits", "deploymentLimit", "initialRoster"]:
		document.erase(key)
	return BattlefieldLoaderScript.load_battlefield_inline(document)


## maps_root 由工作台启动参数 --studio-maps 给出；命令行直接试播时退回内置项目。
static func _maps(maps_root: String) -> Dictionary:
	var root := maps_root
	if root.is_empty():
		var data := ArchivePaths.data_root()
		if data.is_empty():
			return {}
		root = data.path_join("projects").path_join(ArchivePaths.BUILTIN_PROJECT_ID).path_join("maps")
	if not _index.has(root):
		var found := {}
		for entry in DirAccess.get_directories_at(root):
			var info: Variant = JSON.parse_string(FileAccess.get_file_as_string(root.path_join(entry).path_join("info.json")))
			if info is Dictionary and info.get("document") is Dictionary:
				found[String(info.document.get("id", ""))] = root.path_join(entry)
		_index[root] = found
	return _index[root]

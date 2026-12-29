## campaign_project.gd — 绑定工作室战役身份、安装来源与关卡加载器，管理版本激活和存档迁移。
extends RefCounted

const CampaignConfigScript := preload("res://scripts/campaign/campaign_config.gd")
const Route := preload("res://scripts/campaign/campaign_route.gd")
const StudioLocalSyncScript := preload("res://scripts/studio/studio_local_sync.gd")

var installed: Dictionary
var identity: Array
var _loader: Callable


func _init(source: Dictionary = {}, loader := Callable()) -> void:
	installed = source.duplicate()
	identity = identity_for(source) if not source.is_empty() else []
	_loader = loader


func is_bound() -> bool:
	return _loader.is_valid()


static func identity_for(source: Dictionary) -> Array:
	return [str(source.get("server_id", "")), str(source.get("project_id", "")), str(source.get("version", ""))]


## 标题、项目列表与存档按项目共享。规则缓存和旧目录额外区分版本。
static func project_key(server: String, project: String) -> String:
	return JSON.stringify([server, project]).sha256_text()


static func _version_key(ids: Array) -> String:
	return JSON.stringify(ids).sha256_text()


static func store_dir(root: String, ids: Array) -> String:
	return root.path_join("studio").path_join(project_key(ids[0], ids[1]))


func open(root: String) -> Dictionary:
	if not installed.get("ok", false) or installed.get("kind") != "campaign" or not is_bound():
		return {"ok": false, "error": "缺少已安装的战役版本。"}
	if identity.has("") or not installed.get("campaign_document") is Dictionary:
		return {"ok": false, "error": "战役版本标识不完整。"}
	var supplement := _story_supplement()
	if not supplement.is_empty():
		installed["story_source"] = supplement
	var migration := _migrate_saves(root, identity)
	if not migration.ok:
		return migration
	return activate()


## 首次安装、热更提交和回滚都必须同时切换规则快照、战役文档与关卡加载器。
func activate() -> Dictionary:
	var scope := _version_key(identity)
	var options := {"source_loader": _loader, "manifest_levels": installed.get("manifest", {}).get("levels", [])}
	if installed.has("deferred_sources"):
		options["deferred_sources"] = installed.deferred_sources
	var document: Dictionary = installed.campaign_document
	if installed.has("story_source"):
		document = document.duplicate()
		document.opening = installed.story_source.campaign_document.opening
	return GameContentContext.with_snapshot(installed.get("content_snapshot", {}), scope, func() -> Dictionary:
		return CampaignConfigScript.set_context(document, scope, options)
	, true)


func download_source(story: bool) -> Dictionary:
	if story and installed.has("story_source"):
		return installed.story_source
	return installed if installed.has("deferred_sources") else {}


func live_source(attempt: Dictionary) -> Dictionary:
	if not is_bound() or attempt.is_empty() or not installed.get("local", false):
		return {}
	if String(installed.get("version", "")) != StudioLocalSyncScript.LIVE_VERSION:
		return {}
	var out: Dictionary = installed.duplicate()
	out["level_id"] = str(attempt.get("level_id", ""))
	return out


static func clean_versions(root: String, installer: StudioInstaller, server: String, project: String) -> Dictionary:
	var versions := installer.installed_versions(server, project)
	versions.sort_custom(func(a: String, b: String) -> bool: return a.to_int() > b.to_int())
	for version: String in versions:
		var result := _migrate_saves(root, [server, project, version])
		if not result.ok:
			return result
	return installer.retain_latest(server, project)


## 版本只隔离内容缓存。旧目录按新版优先迁入，保留备份和剧情标记，避免删档后再次导入。
static func _migrate_saves(root: String, ids: Array) -> Dictionary:
	var legacy := root.path_join("studio").path_join(_version_key(ids))
	if not DirAccess.dir_exists_absolute(legacy):
		return {"ok": true}
	var target := store_dir(root, ids)
	if DirAccess.make_dir_recursive_absolute(target) != OK:
		return {"ok": false, "error": "无法创建档案存档目录。"}
	for file in DirAccess.get_files_at(legacy):
		var dest := target.path_join(file)
		if not FileAccess.file_exists(dest) and DirAccess.copy_absolute(legacy.path_join(file), dest) != OK:
			return {"ok": false, "error": "迁移存档失败：%s" % file}
	if DirAccess.rename_absolute(legacy, legacy + ".migrated") != OK:
		return {"ok": false, "error": "无法备份原存档目录。"}
	return {"ok": true}


## 仅在旧包确实断线时补读。已发布的剧情、地图与存档身份不跟随工作室草稿变化。
func _story_supplement() -> Dictionary:
	if installed.version == StudioLocalSyncScript.LIVE_VERSION:
		return {}
	var packed: Dictionary = installed.campaign_document.get("opening", {})
	var old := Route.groups_for(packed)
	if not packed.is_empty() and Route.missing_groups(old).is_empty():
		return {}
	var path := str(installed.get("root", ""))
	var local := StudioLocalSyncScript.new(path if not path.is_empty() else StudioLocalSyncScript.studio_root())
	if packed.is_empty():
		return local.live_opening_source(installed.server_id, installed.project_id)
	var supplement := local.published_story_source(installed.server_id, installed.project_id, str(installed.version))
	if supplement.is_empty():
		return {}
	var candidate: Dictionary = supplement.campaign_document.opening
	var groups := Route.groups_for(candidate)
	if candidate.get("flow") != packed.flow or not Route.missing_groups(groups).is_empty():
		return {}
	for id in old:
		if groups.get(id) != old[id]:
			return {}
	for chapter in packed.get("chapters", []):
		if not candidate.get("chapters", []).has(chapter):
			return {}
	for kind in ["videos", "backgrounds"]:
		for id in packed.get(kind, {}):
			if candidate.get(kind, {}).get(id) != packed[kind][id]:
				return {}
	var maps := {}
	for entry: Dictionary in installed.manifest.get("levels", []):
		maps[entry.get("mapId", "")] = true
	for group: Dictionary in groups.values():
		for node: Dictionary in group.get("nodes", []):
			if node.get("kind") == "map" and not maps.has(node.get("refId")):
				return {}
	return supplement


func campaign_opening() -> Dictionary:
	var source: Dictionary = installed.get("story_source", installed)
	if source.is_empty():
		return {}
	var raw: Variant = source.get("campaign_document", {}).get("opening")
	if not raw is Dictionary or raw.is_empty() or not raw.get("videos", {}) is Dictionary:
		return {}
	var opening: Dictionary = raw.duplicate(true)
	var paths := {}
	for file: Dictionary in source.manifest.files:
		var path := str(file.path)
		if path not in ["campaign/videos/%s.mp4" % file.sha256, "campaign/videos/%s.ogv" % file.sha256, "campaign/backgrounds/%s.img" % file.sha256]:
			continue
		var physical := str(source.version_dir).path_join(path)
		if source.get("local", false):
			var root := preload("res://scripts/studio/archive_paths.gd").releases_root(str(source.root))
			if source.version == StudioLocalSyncScript.LIVE_VERSION:
				root = source.version_dir
			physical = root.path_join("blobs").path_join(file.sha256)
		paths[path] = physical if physical.begins_with("res://web_data/") else ProjectSettings.globalize_path(physical)
	for kind in ["videos", "backgrounds"]:
		var resolved := {}
		if opening.get(kind) is Dictionary:
			for id in opening[kind]:
				resolved[id] = paths.get(opening[kind][id], "")
		opening[kind] = resolved
	opening["battle_maps"] = CampaignConfigScript.load_config().get("config", {}).get("battle_maps", {})
	return opening


## 旧安装包可补读剧情，但只允许进入当前版本实际发布的地图。
func story_map_target(map_id: String) -> Dictionary:
	for entry: Dictionary in installed.manifest.get("levels", []):
		if entry.get("mapId") != map_id:
			continue
		for level: Dictionary in installed.campaign_document.levels:
			if level.source == entry.get("path"):
				return level
	return {}

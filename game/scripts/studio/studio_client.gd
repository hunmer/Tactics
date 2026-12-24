## studio_client.gd — 战棋远程安装客户端（SDK HTTP 传输 + 战棋安装器门面）。
## 通用下载管线（目录/清单/分片 blob 哈希复核、帧驱动等待、取消、偏好记忆）在
## SDK：addons/game_content_sdk/transfer/http_client.gd。本类负责装配和关卡补齐：
## 注入 StudioInstaller（含战棋 entry 策略与历史默认目录），继承
## signal download_progress、install_release、fetch_catalog、cancel、
## list_installed、load_installed_chapter 与 static 工具函数。

class_name StudioClient
extends "res://addons/game_content_sdk/transfer/http_client.gd"

const InstallerScript := preload("res://scripts/studio/studio_installer.gd")


func _init() -> void:
	installer = InstallerScript.new()


## 按进入的流程收集视频和对白背景。未选分支及后续章节的媒体不提前下载。
func ensure_opening(base_url: String, installed: Dictionary, flow_id: String) -> Dictionary:
	_begin()
	var opening: Dictionary = installed.campaign_document.get("opening", {})
	var paths := {}
	var scenes := {}
	for group: Dictionary in [opening.get("flow", {})] + opening.get("nextFlows", []):
		if group.get("id") != flow_id:
			continue
		for node: Dictionary in group.get("nodes", []):
			if node.kind == "video":
				paths[opening.get("videos", {}).get(node.refId, "")] = true
			elif node.kind == "scene":
				scenes[node.refId] = true
	for chapter: Dictionary in opening.get("chapters", []):
		for scene: Dictionary in chapter.get("scenes", []):
			if not scenes.has(scene.id):
				continue
			for line: Dictionary in scene.get("lines", []):
				if line.has("background"):
					paths[opening.get("backgrounds", {}).get(line.background, "")] = true
	var files: Array = installed.manifest.files.filter(func(file): return paths.has(file.path) and InstallerScript.is_opening_file(file))
	if installed.has("story_reader"):
		for i in files.size():
			if not await _checkpoint("检查剧情素材", i, files.size()):
				return _err_cancelled()
			if not installed.story_reader.verify_story_file(files[i]):
				return _err("本机剧情素材缺失或损坏：%s" % files[i].path)
		return {ok = true}
	return await _prepare_files(_normalize_base_url(base_url), files, {}, installed.version_dir)


## 按已安装版本的固定清单补齐单关，不重查目录，不切换版本。建档只需要初始队伍数据。
func ensure_level(base_url: String, installed: Dictionary, source: String, roster: Array = [], data_only := false) -> Dictionary:
	_begin()
	if not installed.get("deferred_sources", {}).has(source):
		return _err("关卡未登记：%s" % source)
	var base := _normalize_base_url(base_url)
	var manifest: Dictionary = installed.manifest
	var dir: String = installed.version_dir
	var files: Array = [installer._file_entry(manifest, source)]
	var needs_assets: bool = not data_only and InstallerScript.ASSETS_CAPABILITY in manifest.requires
	if needs_assets:
		files.append(installer._file_entry(manifest, InstallerScript.AssetsScript.LIBRARY_PATH))
	var ready := await _prepare_files(base, files, {}, dir)
	if not ready.ok:
		return ready
	var loaded: Dictionary = installer.load_campaign_level(installed, source, true)
	if not loaded.ok or not needs_assets:
		return loaded
	var read := func(file: Dictionary) -> PackedByteArray:
		return FileAccess.get_file_as_bytes(dir.path_join(file.path))
	var library := InstallerScript.AssetsScript.read_library(manifest, read)
	if not library.ok:
		return library
	var error := InstallerScript.AssetsScript.validate_chapter(loaded.chapter, library.descriptors)
	if not error.is_empty():
		return _err(error)
	var refs := preload("res://scripts/studio/studio_live_diff.gd").collect_refs(loaded.document)
	for unit: Dictionary in roster:
		var id := str(unit.get("assetId", ""))
		if library.descriptors.has(id) and not refs.has(id):
			refs.append(id)
	var plan := InstallerScript.AssetsScript.required_files(library, refs)
	if not plan.ok:
		return plan
	ready = await _prepare_files(base, plan.files, {}, dir)
	if not ready.ok:
		return ready
	error = await InstallerScript.AssetsScript.validate_assets(library, refs, read, _checkpoint)
	return {ok = true} if error.is_empty() else _err(error)

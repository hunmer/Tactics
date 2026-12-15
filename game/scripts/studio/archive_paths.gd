## archive_paths.gd — 从 Godot 源码工程定位仓库同级的 game-archive。
extends RefCounted

const BUILTIN_PROJECT_ID := "2d6d852c-42f8-4276-a3b7-5bcd6cf66f4a"
const BUILTIN_PROJECT_DIR := "game_data/projects/" + BUILTIN_PROJECT_ID


static func checkout_root() -> String:
	var game_root := ProjectSettings.globalize_path("res://").trim_suffix("/")
	# 导出包也可能有绝对资源目录；只有盘上有源码工程时才查找同仓库数据。
	if not game_root.is_absolute_path() or not FileAccess.file_exists(game_root.path_join("project.godot")):
		return ""
	return game_root.get_base_dir()


static func source_path(relative: String) -> String:
	var repo := checkout_root()
	if repo.is_empty():
		return ""
	return repo.path_join("game-archive").path_join(relative)


static func _setting(key: String) -> String:
	if OS.has_environment(key):
		return OS.get_environment(key).strip_edges()
	var path := source_path(".env")
	if not FileAccess.file_exists(path):
		return ""
	for line in FileAccess.get_file_as_string(path).split("\n"):
		var parts := line.split("=", true, 1)
		if parts.size() != 2 or parts[0].strip_edges() != key:
			continue
		var value := parts[1].strip_edges()
		if value.begins_with('"') or value.begins_with("'"):
			return value.substr(1).get_slice(value.left(1), 0)
		return value.get_slice("#", 0).strip_edges()
	return ""


static func _absolute(value: String) -> String:
	var path := value.replace("\\", "/")
	return (path if path.is_absolute_path() else source_path(path)).simplify_path()


static func data_root() -> String:
	if checkout_root().is_empty():
		return ""
	var database := _setting("STUDIO_DATABASE")
	return _absolute(database if not database.is_empty() else "game_data/projects.json").get_base_dir()


# 工作室快照不随项目同步。显式选择的独立数据包可携带自身的 releases。
static func releases_root(database_root: String) -> String:
	if database_root.simplify_path() != data_root().simplify_path():
		return database_root.path_join("releases")
	var custom := _setting("STUDIO_RELEASES_ROOT")
	if not custom.is_empty():
		return _absolute(custom)
	var home := OS.get_environment("USERPROFILE" if OS.get_name() == "Windows" else "HOME")
	if home.is_empty():
		home = OS.get_data_dir()
	return home.replace("\\", "/").path_join(".tactics/studio/releases")



# 预览进程只保存临时路径索引，不复制媒体。安装包仍按清单读取。
static var _preview_files := {}

static func image_path(root: String, sha: String) -> String:
	if root.get_file().begins_with("studio-godot-preview-"):
		if not _preview_files.has(root):
			var index: Variant = JSON.parse_string(FileAccess.get_file_as_string(root.path_join("sources.json")))
			_preview_files[root] = index if index is Dictionary else {}
		return String(_preview_files[root].get(sha, ""))
	return "%s/blobs/%s/%s" % [root, sha.substr(0, 2), sha]

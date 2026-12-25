## studio_local_sync.gd — 本地同步模式：原位读取 game-archive 服务器磁盘上的权威文件（宿主门面）。
##
## 通用原位读取管线（catalog / 清单校验与身份核对 / 字节校验 / 入口验证
## 回调 / 关卡文档惰性读取 / 结果组装）在 SDK：
## addons/game_content_sdk/providers/local_source.gd（零业务依赖，空白项目可用）。
## 本类注入战棋策略与业务：
##   - manifest 校验策略（StudioManifest 能力白名单 / campaign 入口类型）
##   - entry_validator = StudioInstaller.validate_release_entry（复用战役及素材校验管线，
##     不经 HTTP、不写入 user://studio_projects，无第二份安装副本）
##   - 固定内置档案置顶（FIXED_PROJECT_ID）
##   - load_level 的战场业务解析（BattlefieldLoader）与素材根注入（baked_base）
##   - 根目录解析与旧路径改写（user://、STUDIO_SYNC_ROOT、remap_legacy_root）
##
## 素材解析：数字发布版本的素材字节存于 <root>/releases/blobs/<sha>（共享扁平
## 内容寻址库）；live 实时视图的字节（含草稿独占哈希）自包含于
## <root>/releases/<pid>/live/blobs/<sha> 私有库——由 chapter.studio_blob_root
## （字符串路径，可序列化进存档）交给运行时适配器原位读取；
## chapter.studio_asset_root 指向 user://studio_local/<作用域>/，仅承载烘焙派生缓存
## （与远程安装模式把烘焙图写进安装目录同一语义，不构成内容副本）。
## 已捕获 live 清单的会话按需读旧代字节：live 私有 blob 永不自动回收，旧会话不断供。
##
## 兼容面（签名与返回键不变）：catalog / load_project / load_level /
## baked_base / LIVE_VERSION（继承自 SDK）/ FIXED_* /
## static default_root、user_data_root、remap_legacy_root、remap_path_to_current_root、is_local_path。
## 默认使用系统用户数据目录下的 Tactics/game-archive，可由 STUDIO_SYNC_ROOT 覆盖。
class_name StudioLocalSync
extends "res://addons/game_content_sdk/providers/local_source.gd"

const Manifest := preload("res://scripts/studio/studio_manifest.gd")
const Installer := preload("res://scripts/studio/studio_installer.gd")
const LoaderScript := preload("res://scripts/core/battlefield_loader.gd")
const ArchivePaths := preload("res://scripts/studio/archive_paths.gd")

## 固定内置档案 UUID（与 game-archive/server/seed-builtin.mjs 同一契约，勿改）。
const FIXED_PROJECT_ID := ArchivePaths.BUILTIN_PROJECT_ID
const FIXED_PROJECT_NAME := "内置战棋内容"
const DEFAULT_BASE_URL := "http://127.0.0.1:4318"
const SYNC_ROOT_ENV := "STUDIO_SYNC_ROOT"
const USER_DATA_SUBDIR := "Tactics/game-archive"

## 本地烘焙缓存根（测试可指向隔离目录）。
var baked_base := "user://studio_local"

var _installer: StudioInstaller


func _init(p_root := "") -> void:
	super(p_root)
	_installer = Installer.new()
	known_capabilities = Manifest.KNOWN_CAPABILITIES
	entry_kinds = Manifest.ENTRY_KINDS
	entry_kind_error = Manifest.ENTRY_KIND_ERROR
	entry_validator = Callable(_installer, "validate_release_entry")
	fixed_project_id = FIXED_PROJECT_ID


# ============================================================
# 根目录解析
# ============================================================

func releases_directory() -> String:
	return ArchivePaths.releases_root(root)


static func studio_root() -> String:
	# 与同仓库 Studio 的 game_data 发布目录对齐，显式路径和环境变量仍优先。
	var checkout := ArchivePaths.data_root()
	if OS.get_environment(SYNC_ROOT_ENV).strip_edges().is_empty() and not checkout.is_empty() \
			and FileAccess.file_exists(checkout.path_join("projects.json")):
		return checkout
	return default_root()


static func default_root() -> String:
	var override := OS.get_environment(SYNC_ROOT_ENV).strip_edges()
	return override if not override.is_empty() else user_data_root()


static func user_data_root() -> String:
	var data_home := OS.get_data_dir()
	if OS.get_name() == "Windows":
		var appdata := OS.get_environment("APPDATA")
		if not appdata.is_empty():
			data_home = appdata
	return data_home.replace("\\", "/").path_join(USER_DATA_SUBDIR)


## 将旧存档中已失效的仓库素材路径改写到用户数据目录。
static func remap_legacy_root(path: String) -> String:
	return remap_path_to_current_root(path, ArchivePaths.source_path("server_data"), user_data_root())


## remap_legacy_root 的纯逻辑核（拆出便于契约注入任意根测试）：path 已消失且
## 位于 from_root 之下（或正好等于 from_root）→ 前缀改写到 to_root；仅当改写
## 结果当前存在才采用，其余情况（path 仍存在 / 不属于 from_root / to_root 不可
## 用）原样返回。
static func remap_path_to_current_root(path: String, from_root: String, to_root: String) -> String:
	if path.is_empty() or DirAccess.dir_exists_absolute(path):
		return path
	if from_root.is_empty() or to_root.is_empty() or from_root == to_root:
		return path
	if path != from_root and not path.begins_with(from_root + "/"):
		return path
	var remapped := to_root + path.substr(from_root.length())
	if not DirAccess.dir_exists_absolute(remapped):
		return path
	return remapped


## 地址栏文本是否应按本地根目录理解（绝对路径开头）。
static func is_local_path(text: String) -> bool:
	var value := text.strip_edges()
	return value.begins_with("/") or value.begins_with("~") or value.match("?:/*")


## 根目录检查（战棋安装提示文案：环境变量与默认根目录）。
func _require_root() -> String:
	if root.is_empty():
		return "本地同步目录尚未初始化（默认 %s；可用环境变量 %s 或在地址栏输入绝对路径）。" % [user_data_root(), SYNC_ROOT_ENV]
	if not DirAccess.dir_exists_absolute(root):
		return "本地同步目录不存在：%s" % root
	return ""


# ============================================================
# 战棋业务
# ============================================================

## 未带开场的旧包沿用开发环境的本地预览。
func live_opening_source(server: String, project: String) -> Dictionary:
	return _story_source(server, project, LIVE_VERSION)


## 只有开发环境允许从本机同项目的较新推荐发布中补读断线章节，不能混入未发布草稿。
func published_story_source(server: String, project: String, installed_version: String) -> Dictionary:
	if not OS.is_debug_build() or not OS.has_feature("editor") or OS.has_feature("template") or OS.has_feature("standalone"):
		return {}
	if not _is_uuid(project) or not _is_release_version(installed_version) or server_id() != server:
		return {}
	var catalog := _read_json(releases_directory().path_join(project).path_join("catalog.json"))
	var version := str(catalog.get("json", {}).get("recommendedVersion", ""))
	if not _is_release_version(version) or version.to_int() <= installed_version.to_int():
		return {}
	return _story_source(server, project, version)


func _story_source(server: String, project: String, version: String) -> Dictionary:
	if not _is_uuid(project) or server_id() != server:
		return {}
	var result := _read_manifest(project, version)
	if not result.get("ok", false):
		return {}
	var manifest: Dictionary = result.manifest
	if manifest.entry.kind != "campaign":
		return {}
	_activate_blob_dirs(manifest)
	var entry := _read_file_bytes(_file_entry(manifest, manifest.entry.path))
	if entry.is_empty():
		return {}
	var doc: Variant = JSON.parse_string(entry.get_string_from_utf8())
	if not doc is Dictionary or not doc.get("opening") is Dictionary:
		return {}
	# 固定本次读取的清单。媒体只在进入相应剧情时按清单校验。
	return {"campaign_document": doc, "manifest": manifest, "local": true,
		"root": root, "version": version, "version_dir": _asset_blob_root(manifest),
		"story_reader": self}


func verify_story_file(file: Dictionary) -> bool:
	return _sdk_get_verified(file).ok


## 原位加载战役（通用管线在 SDK local_source.load_project；此处附加战棋
## pack_dir 防线——本地同步暂不支持角色图集目录）。
func load_project(project_id: String, version := "") -> Dictionary:
	var result := super.load_project(project_id, version)
	if not bool(result.get("ok", false)):
		return result
	var snapshot: Dictionary = result.get("content_snapshot", {})
	var characters: Variant = snapshot.get("characters", {})
	if characters is Dictionary and not String((characters as Dictionary).get("pack_dir", "")).is_empty():
		return {"ok": false, "error": "本地同步暂不支持带角色图集目录（pack_dir）的项目快照。"}
	return result


## 战役关卡惰性加载：source（如 campaign/levels/2.json）→ {ok, chapter}。
## 与 installer.load_campaign_level 同一语义，但字节来自扁平 blob。
func load_level(loaded: Dictionary, source: String) -> Dictionary:
	var document := read_level_document(loaded, source)
	if not bool(document.get("ok", false)):
		return document
	var battle: Dictionary = LoaderScript.load_battlefield_inline(document["document"], source)
	if not bool(battle.get("ok", false)):
		return battle
	var chapter: Dictionary = battle["chapter"]
	_attach_asset_roots(chapter, loaded["manifest"])
	return {"ok": true, "chapter": chapter, "read_channel": document.get("read_channel", "")}


# ============================================================
# 素材根
# ============================================================

## chapter 附加本地同步素材根：studio_blob_root 指向该清单的字节库目录（原位读：
## live → releases/<pid>/live，适配器续拼 blobs/<sha>；数字版本 → releases），
## studio_asset_root 指向本地烘焙缓存目录。仅在发布带素材库时注入。
func _attach_asset_roots(chapter: Dictionary, m: Dictionary) -> void:
	if not ("user_assets.v1" in m.get("requires", [])):
		return
	var scope := Installer._safe_dir("%s_%s_%s" % [server_id(), String(m.get("project_id", "")), String(m.get("version", ""))])
	chapter["studio_asset_root"] = baked_base.path_join(scope)
	chapter["studio_blob_root"] = _asset_blob_root(m)

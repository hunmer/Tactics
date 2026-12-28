## http_client.gd — SDK 远程发布下载与安装客户端（UI 挂载的 Node 子节点，纯传输）。
## 依赖宿主 server 的传输接口（releases.mjs）：
##   GET /api/v1/catalog                                             → { schemaVersion, serverId, projects }
##   GET /api/v1/catalog/:projectId/releases/:version/manifest       → 不可变清单
##   GET /api/v1/blobs/:sha256                                       → 原始字节
## 设计：下载与安装分层——优先复用哈希缓存和旧版文件，异步下载其余 blob（限大小/超时/可取消），
## 再从已校验缓存分帧安装，网络层永不进入安装层。
## installer 为注入的 ContentSdkInstaller（宿主配置策略），类型由宿主保证。
## UI 约定接口：await fetch_catalog(base_url)、await install_release(...)、cancel()；
## 离线接口：list_installed(server_id)、load_installed_chapter(server_id, project_id, version)。

class_name ContentSdkHttpClient
extends Node

const SdkManifest := preload("res://addons/game_content_sdk/storage/manifest.gd")

signal download_progress(current: int, total: int, path: String)
## 当前阶段进度。下载时为单文件字节数，其余为条目数，total 为 0 表示不定进度。
signal install_progress(stage: String, current: int, total: int)

const CATALOG_PATH := "/api/v1/catalog"
const MANIFEST_PATH_FMT := "/api/v1/catalog/%s/releases/%s/manifest"
const BLOB_PATH_FMT := "/api/v1/blobs/%s"
const TIMEOUT_SECONDS := 15
const AWAIT_TIMEOUT_MS := 20000
const WORK_SLICE_MS := 8
const CATALOG_BODY_LIMIT := 256 * 1024
# 清单逐项登记关卡和素材，随战役规模增长。
const MANIFEST_BODY_LIMIT := 4 * 1024 * 1024
const PREFERENCES := "user://studio_projects.cfg"

static var _UUID_RE := RegEx.create_from_string("^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$")
static var _VERSION_RE := RegEx.create_from_string("^[1-9][0-9]{0,9}$")

## 安装器由本节点持有；测试可用 configure() 注入临时目录。
var installer
var request_timeout := float(TIMEOUT_SECONDS)

var _http: HTTPRequest
var _cancelled := false
var _result: Array = []
var _slice_start := 0


func _ready() -> void:
	_http = HTTPRequest.new()
	_http.max_redirects = 0
	_http.accept_gzip = false
	add_child(_http)
	_http.request_completed.connect(_on_request_completed)


## 测试注入：安装目录与缓存目录（默认 installer 自身的 user://content_sdk/*）。
func configure(projects_dir: String, cache_dir: String) -> void:
	installer.projects_dir = projects_dir
	installer.cache.base_dir = cache_dir


## 读取远端目录：{ok:true, catalog, server_id} / {ok:false, error}。
func fetch_catalog(base_url: String) -> Dictionary:
	_begin()
	var base := _normalize_base_url(base_url)
	if base.is_empty():
		return _err("基础地址无效。")
	var got := await _get_json(base + CATALOG_PATH, CATALOG_BODY_LIMIT)
	if not got.ok:
		return got
	var d: Dictionary = got.data
	if not SdkManifest.is_json_int(d.get("schemaVersion")) or int(d["schemaVersion"]) != 1:
		return _err("目录协议版本不受支持。")
	var sid := str(d.get("serverId", ""))
	if sid.is_empty():
		return _err("目录缺少服务器 ID。")
	if not (d.get("projects") is Array):
		return _err("目录缺少项目列表。")
	return {ok = true, catalog = d, server_id = sid}


static func source_url(preferences: ConfigFile, server_id: String) -> String:
	var url := str(preferences.get_value("servers", server_id.sha256_text(),
		preferences.get_value("catalog", "url", "http://127.0.0.1:4318"))).strip_edges()
	return url if url.begins_with("http://") or url.begins_with("https://") else ""


static func remember_campaign(path: String, installed: Dictionary) -> void:
	var preferences := ConfigFile.new()
	preferences.load(path)
	preferences.set_value("startup", "campaign", [installed.server_id, installed.project_id, installed.version])
	preferences.set_value("startup", "local_root", installed.get("root", "") if installed.get("local", false) else "")
	preferences.save(path)


## 只接受原服务器为同一项目推荐的较新数字版本。
static func available_update(catalog: Dictionary, server_id: String, project_id: String, current: String) -> Dictionary:
	if not catalog.get("ok", false) or catalog.get("server_id") != server_id or not _VERSION_RE.search(current):
		return {}
	for item: Variant in catalog.catalog.projects:
		if item is not Dictionary or item.get("id") != project_id:
			continue
		var version: Variant = item.get("recommendedVersion")
		if version is String and _VERSION_RE.search(version) and version.to_int() > current.to_int():
			return {"name": str(item.get("name", project_id)), "version": version}
	return {}


static func progress_text(stage: String, current: int, total: int) -> String:
	if total <= 0:
		return stage + "…"
	if stage.begins_with("下载文件"):
		return "%s · %s / %s" % [stage, String.humanize_size(current), String.humanize_size(total)]
	return "%s  %d/%d" % [stage, current, total]


static func update_message(project_name: String, current: String, latest: String) -> String:
	return "「%s」已发布 v%s，当前使用 v%s。先更新基础文件，进入关卡时再补齐所需内容。" % [project_name, latest, current]


static func update_actions(latest: String) -> Array:
	return [
		{"text": "稍后更新", "semantic": 1, "id": "cancel", "focus": true},
		{"text": "更新到 v%s" % latest, "semantic": 0, "id": "update"},
	]


## 下载并安装指定发布版本：{ok:true, reused, version, entry_path, campaign_document, ...} /
## {ok:false, stage: "manifest"|"download"|<installer 阶段>, error}。网络失败不改变旧安装。
func install_release(base_url: String, server_id: String, project_id: String, version: String, previous: Dictionary = {}, on_demand := false) -> Dictionary:
	_begin()
	var base := _normalize_base_url(base_url)
	if base.is_empty():
		return _err("基础地址无效。")
	if server_id.is_empty():
		return _err("缺少服务器 ID。")
	if not _UUID_RE.search(project_id):
		return _err("项目 ID 必须是 UUID。")
	if not _VERSION_RE.search(version):
		return _err("版本号必须是不带前导零的正整数。")
	# 1) 读取发布清单并校验协议/能力/路径/大小。
	install_progress.emit("读取清单", 0, 0)
	var got := await _get_json(base + (MANIFEST_PATH_FMT % [project_id, version]), MANIFEST_BODY_LIMIT)
	if not got.ok:
		return got
	var raw: Dictionary = got.data
	# 2) 身份匹配：清单必须与请求的项目和版本一致，防止错配内容进入安装层。
	if str(raw.get("projectId", "")) != project_id or str(raw.get("version", "")) != version:
		return {ok = false, stage = "manifest", error = "发布清单与请求的项目或版本不符。"}
	var v: Dictionary = installer.validate_manifest(raw)
	if not v.ok:
		return {ok = false, stage = "manifest", error = "清单校验失败：" + v.error}
	var m: Dictionary = v.manifest
	if on_demand:
		m["on_demand"] = true
	var installed_files := {}
	if previous.get("ok", false) and previous.get("server_id") == server_id and previous.get("project_id") == project_id:
		for file: Dictionary in previous.manifest.files:
			installed_files[file.sha256] = previous.version_dir.path_join(file.path)
	var prepared := await _prepare_files(base, installer.installation_files(m), installed_files)
	if not prepared.ok:
		return prepared
	return await installer.install_cached(server_id, raw, m, _checkpoint)


## 初装只准备缓存。关卡补齐时先核对版本目录，再尝试缓存，最后才访问服务器。
func _prepare_files(base: String, files: Array, installed_files := {}, version_dir := "") -> Dictionary:
	for i in files.size():
		if not await _checkpoint("检查文件", i, files.size()):
			return _err_cancelled()
		var f: Dictionary = files[i]
		var path := version_dir.path_join(f.path)
		if version_dir.is_empty() or not _matches_file(path, f):
			var ready := await _cache_file(base, f, installed_files, i, files.size())
			if not ready.ok:
				return {ok = false, stage = "download", error = "%s：%s" % [f.path, ready.error]}
			if not version_dir.is_empty():
				var tmp := path + ".part"
				if DirAccess.make_dir_recursive_absolute(path.get_base_dir()) != OK \
						or DirAccess.copy_absolute(installer.cache.path_for(f.sha256), tmp) != OK \
						or not _matches_file(tmp, f) or DirAccess.rename_absolute(tmp, path) != OK:
					DirAccess.remove_absolute(tmp)
					return _err("无法写入关卡文件：%s" % f.path)
		download_progress.emit(i + 1, files.size(), f.path)
	if not files.is_empty():
		install_progress.emit("文件就绪", files.size(), files.size())
	return _err_cancelled() if _cancelled else {ok = true}


func _matches_file(path: String, file: Dictionary) -> bool:
	if not FileAccess.file_exists(path):
		return false
	var bytes := FileAccess.get_file_as_bytes(path)
	return bytes.size() == int(file["size"]) and SdkManifest.sha256_hex(bytes) == file.sha256


func _cache_file(base: String, f: Dictionary, installed_files: Dictionary, i: int, total: int) -> Dictionary:
	var sha: String = f.sha256
	if installer.cache.has_blob(sha):
		return {ok = true}
	if installed_files.has(sha) and FileAccess.file_exists(installed_files[sha]):
		var local_bytes := FileAccess.get_file_as_bytes(installed_files[sha])
		if installer.cache.store(sha, local_bytes).get("ok", false):
			return {ok = true}
	if base.is_empty():
		return _err("缺少下载地址，请重新读取服务器目录。")
	var stage := "下载文件 %d/%d" % [i + 1, total]
	var bg := await _get_bytes(base + (BLOB_PATH_FMT % sha), func(received: int) -> void:
		install_progress.emit(stage, received, int(f["size"])))
	if not bg.ok:
		return bg
	if bg.bytes.size() != int(f["size"]):
		return _err("文件大小与清单不符。")
	# store 在落盘前校验哈希。
	return installer.cache.store(sha, bg.bytes)


## 阶段切换或耗尽本帧预算时让出主线程，缓存全命中也能刷新界面和取消。
func _checkpoint(stage: String, current: int, total: int) -> bool:
	if _cancelled or not is_inside_tree():
		return false
	if current == 0 or Time.get_ticks_msec() - _slice_start >= WORK_SLICE_MS:
		install_progress.emit(stage, current, total)
		await get_tree().process_frame
		_slice_start = Time.get_ticks_msec()
	return not _cancelled and is_inside_tree()


## 取消进行中的 fetch_catalog / install_release；下一次 await 点返回取消错误。
func cancel() -> void:
	_cancelled = true
	if is_instance_valid(_http):
		_http.cancel_request()


func list_installed(server_id := "") -> Dictionary:
	return installer.list_installed(server_id)


## 离线读取已安装战役。version 为空时取当前激活战役版本。
func load_installed_chapter(server_id: String, project_id: String, version := "") -> Dictionary:
	return installer.load_entry_chapter(server_id, project_id, version)


func _begin() -> void:
	_cancelled = false


func _normalize_base_url(base_url: String) -> String:
	var base := base_url.strip_edges()
	while base.ends_with("/"):
		base = base.substr(0, base.length() - 1)
	if not (base.begins_with("http://") or base.begins_with("https://")):
		return ""
	return base


func _on_request_completed(result: int, response_code: int, headers: PackedStringArray, body: PackedByteArray) -> void:
	_result = [result, response_code, headers, body]


## 目录和清单限制总耗时，大文件只在持续无数据时超时，避免慢速连接反复重下。
func _get_raw(url: String, body_limit: int, progress := Callable()) -> Dictionary:
	if _cancelled:
		return _err_cancelled()
	_result = []
	_http.timeout = 0.0 if progress.is_valid() else request_timeout
	_http.body_size_limit = body_limit
	var err := _http.request(url)
	if err != OK:
		return _err("请求发起失败（错误码 %d）。" % err)
	var received := -1
	var deadline := Time.get_ticks_msec() + AWAIT_TIMEOUT_MS
	while _result.is_empty():
		if _cancelled:
			_http.cancel_request()
			return _err_cancelled()
		if progress.is_valid() and _http.get_downloaded_bytes() > received:
			received = _http.get_downloaded_bytes()
			deadline = Time.get_ticks_msec() + (int(request_timeout * 1000) if request_timeout > 0 else AWAIT_TIMEOUT_MS)
			progress.call(received)
		if Time.get_ticks_msec() > deadline:
			_http.cancel_request()
			return _err("网络请求超时，请检查连接后重试。")
		await get_tree().process_frame
		if not is_inside_tree():
			return _err_cancelled()
	var result: int = _result[0]
	var code: int = _result[1]
	var body: PackedByteArray = _result[3]
	if _cancelled:
		return _err_cancelled()
	if result == HTTPRequest.RESULT_TIMEOUT:
		return _err("网络请求超时，请检查连接后重试。")
	if result == HTTPRequest.RESULT_BODY_SIZE_LIMIT_EXCEEDED:
		return _err("响应大小超过客户端上限（%d KiB）。" % (body_limit >> 10))
	if result != HTTPRequest.RESULT_SUCCESS:
		return _err("网络请求失败（result=%d）。" % result)
	return {ok = true, code = code, body = body}


## GET + JSON：非 200 或解析失败均报错。返回 {ok:true, data} / {ok:false, error}。
func _get_json(url: String, body_limit: int) -> Dictionary:
	var got := await _get_raw(url, body_limit)
	if not got.ok:
		return got
	if int(got.code) != 200:
		return _err("HTTP %d：%s" % [int(got.code), url])
	var body: PackedByteArray = got.body
	var parsed := JSON.new()
	if parsed.parse(body.get_string_from_utf8()) != OK:
		return _err("响应不是有效 JSON。")
	if not (parsed.data is Dictionary):
		return _err("响应不是 JSON 对象。")
	return {ok = true, data = parsed.data}


## GET + 字节：响应缓冲不设内容预算（语音样本等大文件直下），仅防内存炸裂。
const DOWNLOAD_BODY_LIMIT := 256 * 1024 * 1024


func _get_bytes(url: String, progress: Callable) -> Dictionary:
	var got := await _get_raw(url, DOWNLOAD_BODY_LIMIT, progress)
	if not got.ok:
		return got
	if int(got.code) != 200:
		return _err("HTTP %d：%s" % [int(got.code), url])
	return {ok = true, bytes = got.body}


func _err(message: String) -> Dictionary:
	return {ok = false, error = message}


func _err_cancelled() -> Dictionary:
	return {ok = false, error = "已取消。"}

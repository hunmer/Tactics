## 仅由 Web 样章构建注册。启动包在音频等常驻节点初始化前挂载。
extends Node

const SAMPLE := "res://web_data/sample.json"
var _packs: Dictionary
var _mounted := {}
var _busy := false
var _browser: JavaScriptObject


func _enter_tree() -> void:
	_browser = JavaScriptBridge.get_interface("window")
	# 只降低战场 3D 内部分辨率，保持文字和二维控件清晰。
	get_viewport().scaling_3d_scale = 0.65
	if ProjectSettings.load_resource_pack("/base.zip", false):
		_packs = JSON.parse_string(FileAccess.get_file_as_string("res://web_data/packs.json"))


func open_sample(session: Node) -> Dictionary:
	if not FileAccess.file_exists(SAMPLE):
		return {"ok": false, "error": "样章资源未加载，请刷新网页重试。"}
	var source: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SAMPLE))
	return session.open_installed_campaign(StudioInstaller.new(), source)


func ensure_content(level_id: String, kind: String, screen: Node) -> String:
	if kind == "roster":
		return ""
	if _busy:
		return "正在下载资源，请稍后再试。"
	for key: String in ["cast", level_id if kind == "opening" else "battle"]:
		if _mounted.has(key) or not _packs.has(key):
			continue
		_busy = true
		screen.show_loading("正在加载战场…" if key == "battle" else "正在加载剧情…", true)
		var failure := await _download(key)
		_browser.webStage("", 0)
		screen.hide_loading()
		_busy = false
		if not failure.is_empty():
			push_warning("WebSample %s: %s" % [key, failure])
			return "资源加载失败，请检查网络后重试。\n%s" % failure
		_mounted[key] = true
	return ""


func _download(key: String) -> String:
	var pack: Dictionary = _packs[key]
	var path := "/%s.zip" % key
	var label := "正在下载战场" if key == "battle" else ("正在下载角色与配乐" if key == "cast" else "正在下载剧情")
	var transfer = _browser.loadSamplePack(pack.file, path, pack.bytes, pack.sha256, label)
	if transfer == null:
		return "网页加载器不可用，请刷新页面。"
	while not transfer.done:
		await get_tree().process_frame
	if not str(transfer.error).is_empty():
		return str(transfer.error)
	if not ProjectSettings.load_resource_pack(path, false):
		return "无法挂载 " + path
	return ""


func stage(label: String, fraction: float) -> void:
	_browser.webStage(label, fraction)
	await get_tree().process_frame


func finish() -> void:
	_browser.webStage("", 0)

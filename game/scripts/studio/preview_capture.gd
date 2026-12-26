## 仅用于工作室独立预览。输出跟随本次预览的临时快照，不写入游戏存档。
extends Logger

const FLAGS := ["studio-map-preview", "studio-world-map-preview", "studio-stage-preview",
	"studio-effect-preview", "story-flow-preview"]

var _directory: String
var _viewport: Viewport
var _lock := Mutex.new()
var _first_error := ""
var _published := false


static func requested_directory() -> String:
	var directory := CmdArgs.get_string("studio-debug-capture", "").replace("\\", "/")
	if not directory.is_absolute_path() or directory.contains("://"):
		return ""
	directory = directory.simplify_path()
	if not directory.get_file().begins_with("studio-godot-preview-") or not DirAccess.dir_exists_absolute(directory):
		return ""
	for flag in FLAGS:
		var path := CmdArgs.get_string(flag, "").replace("\\", "/")
		if path.ends_with(".json") and path.simplify_path().get_base_dir() == directory:
			return directory
	return ""


func _init(directory: String, viewport: Viewport) -> void:
	_directory = directory
	_viewport = viewport


func _log_error(_function: String, file: String, line: int, _code: String, _rationale: String,
		_editor_notify: bool, error_type: int, _backtrace: Array[ScriptBacktrace]) -> void:
	# 不把系统证书、端口占用等引擎诊断误报为试玩失败。错误详情可能包含用户路径。
	if error_type == ERROR_TYPE_SCRIPT:
		var name := file.replace("\\", "/").get_file()
		report("预览脚本执行失败（%s 第 %d 行）。" % [name, line])


func report(summary: String) -> void:
	# Logger 可能在工作线程回调，视口和文件操作统一交给主线程。
	_lock.lock()
	if _first_error.is_empty():
		_first_error = summary
		_capture.call_deferred()
	_lock.unlock()


func _capture() -> void:
	if _published:
		return
	if DisplayServer.get_name() == "headless":
		publish(null, "无窗口模式，无法截取预览画面。")
		return
	RenderingServer.frame_post_draw.connect(_on_draw, CONNECT_ONE_SHOT)
	_viewport.get_tree().create_timer(2.0, true, false, true).timeout.connect(
		publish.bind(null, "预览窗口未完成绘制。"))


func _on_draw() -> void:
	if not _published:
		var texture := _viewport.get_texture()
		publish(texture.get_image() if texture else null, "")


func close() -> void:
	# 关卡加载失败等路径可能在首帧绘制前就退出。
	if not _first_error.is_empty():
		publish(null, "预览窗口已关闭，未能截取画面。")


func publish(image: Image, capture_error: String) -> void:
	if _published:
		return
	_published = true
	var result := {"error": _first_error}
	if image == null or image.is_empty():
		result.captureError = capture_error if capture_error else "预览画面为空。"
	else:
		var scale := minf(1280.0 / image.get_width(), 720.0 / image.get_height())
		if scale < 1.0:
			image.resize(maxi(1, floori(image.get_width() * scale)), maxi(1, floori(image.get_height() * scale)))
		image.convert(Image.FORMAT_RGB8)
		if image.save_png(_directory.path_join("failure.png")) != OK:
			result.captureError = "无法保存预览截图。"
	# 工作室以 failure.json 的出现作为截图可读的信号。
	var path := _directory.path_join("failure.json")
	var file := FileAccess.open(path + ".tmp", FileAccess.WRITE)
	if file == null:
		return
	file.store_string(JSON.stringify(result))
	file.close()
	DirAccess.rename_absolute(path + ".tmp", path)

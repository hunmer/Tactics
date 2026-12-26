## Compile selected shader files under Godot 4.7's headless renderer.
## A Shader can load even when the compiler reports an error on first use.
extends SceneTree


class CompileLog extends Logger:
	var failed := false

	func _log_error(
		_function: String, _file: String, _line: int, _code: String, _reason: String,
		_notify: bool, kind: int, _trace: Array[ScriptBacktrace]
	) -> void:
		if kind != ERROR_TYPE_WARNING:
			failed = true


func _initialize() -> void:
	var paths := OS.get_cmdline_user_args()
	if paths.is_empty():
		printerr("Pass shader paths after --, e.g. -- res://shaders/weather_overlay.gdshader")
		quit(2)
		return
	var log_capture := CompileLog.new()
	OS.add_logger(log_capture)
	var failed := 0
	for path in paths:
		if path.get_extension() != "gdshader":
			printerr("Expected a .gdshader file: ", path)
			failed += 1
			continue
		log_capture.failed = false
		var shader := load(path) as Shader
		if shader != null:
			shader.get_shader_uniform_list()
		if shader == null or log_capture.failed:
			failed += 1
			printerr("BROKEN ", path)
	OS.remove_logger(log_capture)
	print("Shaders checked: %d, broken: %d" % [paths.size(), failed])
	quit(1 if failed else 0)

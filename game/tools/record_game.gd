## 固定帧率录制基类。专用演示继承并覆盖 _record，用函数驱动场景。
extends SceneTree

var fps: int
var frame := 0
var preview: String
var _size: Vector2i


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 3 or not args[2].begins_with("--record-size="):
		return
	var dims := args[2].trim_prefix("--record-size=").split("x")
	_size = Vector2i(int(dims[0]), int(dims[1]))
	if OS.has_feature("movie"):
		# 引擎在初始化场景树之前从项目设置读取影片尺寸，须跟随本次 --resolution。
		ProjectSettings.set_setting("display/window/size/window_width_override", _size.x)
		ProjectSettings.set_setting("display/window/size/window_height_override", _size.y)


func _initialize() -> void:
	_start.call_deferred()


func _start() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 2:
		quit(1)
		return
	root.get_node("Bgm").stop()
	root.get_node("FpsDisplay").hide()
	preview = args[0].replace("\\", "/")
	fps = int(args[1])
	if _size != Vector2i.ZERO:
		args.remove_at(2)
		# Windows 可能限制启动窗口高度，创建后再设置客户区尺寸。
		root.size = _size
	# 录制切换场景时只更新临时副本，不改变开发者下次启动的场景。
	var config = root.get_node("SceneArgs").startup_config
	var config_path := preview.path_join("startup.cfg")
	if FileAccess.file_exists(config.path) and DirAccess.copy_absolute(config.path, config_path) != OK:
		push_error("复制启动配置失败")
		quit(1)
		return
	config.path = config_path
	await _record(args.slice(2))


func _record(args: PackedStringArray) -> void:
	if args.size() != 2 or change_scene_to_file(args[0]) != OK:
		quit(1)
		return
	await scene_changed
	for i in range(roundi(float(args[1]) * fps)):
		if not await capture_frame():
			return
	finish_recording()


func capture_frame(wait_for_draw := true) -> bool:
	if wait_for_draw or not OS.has_feature("movie"):
		await RenderingServer.frame_post_draw
	# 有声录制由引擎按同一固定时钟写出画面和混音，避免再从视口复制一份。
	if OS.has_feature("movie"):
		if (frame + 1) % fps == 0:
			var marker := FileAccess.open(preview.path_join("progress.txt"), FileAccess.WRITE)
			if marker != null:
				marker.store_string(str(frame + 1))
	else:
		var path := preview.path_join("%06d.jpg" % frame)
		if root.get_texture().get_image().save_jpg(path, 0.97) != OK:
			push_error("写帧失败 " + path)
			quit(1)
			return false
	frame += 1
	await process_frame
	return true


func finish_recording() -> void:
	var marker := FileAccess.open(preview.path_join("frames.txt"), FileAccess.WRITE)
	if marker == null or frame == 0:
		quit(1)
		return
	marker.store_string(str(frame))
	marker.close()
	quit()

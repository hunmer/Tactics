## 固定帧率录制基类。专用演示继承并覆盖 _record，用函数驱动场景。
extends SceneTree

var fps: int
var frame := 0
var preview: String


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


func capture_frame() -> bool:
	await RenderingServer.frame_post_draw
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

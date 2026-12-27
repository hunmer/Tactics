extends "res://tools/record_game.gd"
## 剧情舞台实录驱动，配合 tools/record_game.py --driver 使用。自动按字数停留并推进台词。

const LIMIT_SECONDS := 300


func _record(_args: PackedStringArray) -> void:
	if not root.is_node_ready():
		await root.ready
	await process_frame
	root.mode = Window.MODE_WINDOWED
	root.size = _size
	for layer in root.find_children("*", "CanvasLayer", true, false):
		if str(layer.get_path()).to_lower().begins_with("/root/panku"):
			layer.hide()
	var player = load("res://scenes/StoryFlowPreview.tscn").instantiate()
	root.add_child(player)
	var line := ""
	var hold := 0.0
	while player.state != "finished":
		if player.state == "error" or frame >= fps * LIMIT_SECONDS:
			push_error("剧情舞台出错或超时")
			quit(1)
			return
		# macOS 窗口被遮挡时仍要为采集提供每一帧。
		if OS.get_name() == "macOS" and not OS.has_feature("movie"):
			RenderingServer.force_draw.call_deferred(true, 1.0 / fps)
		if not await capture_frame():
			return
		if player.state != "dialogue" or not is_instance_valid(player._dialogue):
			continue
		var view = player._dialogue._view
		if not view.visible or not view.model.get("can_advance", true):
			continue
		var text := str(view.model.get("text", ""))
		if text != line:
			line = text
			hold = 0.0
			print("LINE %.2fs %s" % [frame / float(fps), text.left(24)])
		elif not view.is_processing():
			hold += 1.0 / fps
			if hold >= 0.7 + text.length() * 0.05:
				view._request("dialogue.advance")
	finish_recording()

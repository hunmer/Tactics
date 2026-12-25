extends SceneTree
## 由 play_story.mjs 启动：自动推进一幕剧情舞台，有 --shots 时逐句截图。

const LIMIT_FRAMES := 6000


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var prefix := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--shots="):
			prefix = arg.trim_prefix("--shots=")
	root.get_node("SceneArgs").startup_config.path = OS.get_temp_dir().path_join("story_stage_startup_%d.cfg" % OS.get_process_id())
	root.get_node("FpsDisplay").hide()
	for layer in root.find_children("*", "CanvasLayer", true, false):
		if str(layer.get_path()).to_lower().begins_with("/root/panku"):
			layer.hide()
	var player = load("res://scenes/StoryFlowPreview.tscn").instantiate()
	root.add_child(player)
	# 只在截图时绘制，走位按固定步长推进，软件渲染也能较快跑完。
	RenderingServer.render_loop_enabled = false
	var last := ""
	var lines := 0
	for frame in LIMIT_FRAMES:
		await process_frame
		if player.state in ["finished", "error"]:
			break
		if player.state != "dialogue" or not is_instance_valid(player._dialogue):
			continue
		if player._stage == null:
			printerr("WARNING: [story] 舞台没有打开，退回了全屏对话")
			break
		var view = player._dialogue.get_child(0)
		var text := str(view.model.get("text", ""))
		if not view.visible or not view.model.get("can_advance", true) or text == last:
			continue
		last = text
		if view.is_processing():
			view._request("dialogue.advance")
		if not prefix.is_empty():
			for i in 4:
				await process_frame
			RenderingServer.render_loop_enabled = true
			await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("%s_%02d.png" % [prefix, lines])
			RenderingServer.render_loop_enabled = false
		lines += 1
		view._request("dialogue.advance")
	print("STAGE_END %s lines=%d" % [player.state, lines])
	quit()

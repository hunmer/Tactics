## 无窗口契约仅替换视口采集。沿用实际驱动、固定帧率、命令行和完成标记，不生成媒体。
extends "res://tools/record_studio_story.gd"

var _trace := {"video": 0, "lines": [], "steps": [], "staged": 0, "bubble": 0, "controls": false}


func _record(args: PackedStringArray) -> void:
	if args[1].get_file() == "near-limit.json":
		frame = fps * 600 - 1
	await super._record(args)


func capture_frame(_wait_for_draw := true) -> bool:
	_prepare_frame()
	var stage := town
	if story != null:
		if story.state == "video" and story._video.is_playing():
			_trace.video += 1
		if not _trace.steps.has(story.current_step):
			_trace.steps.append(story.current_step)
		stage = story._stage
		_note_line(story._dialogue)
	if stage != null:
		_trace.staged += 1
		var bubble := stage.get_node_or_null("CutsceneBubble") as Control
		if bubble != null and bubble.visible and bubble.position.y >= stage._letterbox.get_node("Top").get_rect().end.y:
			_trace.bubble += 1
		for child in stage.get_children():
			if child is Overlay and not child.is_queued_for_deletion():
				_note_line(child)
	frame += 1
	await process_frame
	return true


func _note_line(overlay: Overlay) -> void:
	if overlay != null and overlay._view.visible:
		var view = overlay._view
		if view._advance.is_visible_in_tree() or view._advance_mark.visible or view._choices.visible:
			_trace.controls = true
		var text: String = view._text.text
		if not _trace.lines.has(text):
			_trace.lines.append(text)


func finish_recording() -> void:
	var output := FileAccess.open(preview.path_join("trace.json"), FileAccess.WRITE)
	output.store_string(JSON.stringify(_trace))
	output.close()
	super.finish_recording()

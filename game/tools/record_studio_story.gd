## 用 Studio 的临时预览快照录制章回或地图剧场，音视频编码沿用 record_game.py。
extends "res://tools/record_game.gd"

const Player := preload("res://scripts/scenes/story_flow_preview.gd")
const Overlay := preload("res://scripts/battle/story_captions_overlay.gd")
const Loader := preload("res://scripts/core/battlefield_loader.gd")
const Cutscene := preload("res://scripts/story/cutscene_script.gd")
const LIMIT_SECONDS := 600
const BUBBLE_HOLD_SECONDS := 2.2

var story: Player
var town: Node2D
var _hold := 0.0
var _next_step := {}


# 脚本异常不会自动让 Godot 以非零码退出。录制时也不能把剧场跳过的坏步骤当作成片。
class PlaybackErrors extends Logger:
	var message := ""

	func _log_error(_function: String, file: String, line: int, code: String, rationale: String,
			_notify: bool, kind: int, _backtrace: Array[ScriptBacktrace]) -> void:
		if not message.is_empty():
			return
		if kind == ERROR_TYPE_SCRIPT:
			message = "剧情脚本执行失败（%s 第 %d 行）。" % [file.get_file(), line]
		elif kind == ERROR_TYPE_WARNING and (rationale.begins_with("[cutscene]") or code.begins_with("[cutscene]")):
			message = rationale if not rationale.is_empty() else code


func _record(args: PackedStringArray) -> void:
	if args.size() != 3 or args[0] not in ["story", "cutscene"] or not args[1].is_absolute_path() or args[1].contains("://") \
			or args[2] != "--studio-assets-root=" + args[1].get_base_dir():
		_fail("无效的剧情录制参数。")
		return
	var payload: Variant = JSON.parse_string(FileAccess.get_file_as_string(args[1]))
	if not payload is Dictionary:
		_fail("无法读取剧情录制快照。")
		return
	if payload.has("route") and (args[0] != "story" or payload.has("nodeId")):
		_fail("只有完整剧情流程可以指定路线。")
		return
	for layer in root.find_children("*", "CanvasLayer", true, false):
		if str(layer.get_path()).to_lower().begins_with("/root/panku"):
			layer.hide()
	var errors := PlaybackErrors.new()
	OS.add_logger(errors)
	RenderingServer.frame_pre_draw.connect(_prepare_frame)
	var failure := _start_story(payload) if args[0] == "story" else _start_cutscene(payload)
	while failure.is_empty() and errors.message.is_empty():
		if story != null:
			if story.state == "choice":
				story._on_panel_action("dialogue.choice", {"choice_id": _next_step[story.current_step]})
			if story.state == "finished":
				break
			if story.state == "error":
				failure = str(story._panel.model.get("text", "剧情播放失败。"))
				break
			if story.state == "dialogue" and story._stage == null \
					and payload.get("stages", {}).has(story._flow.steps[story.current_step].refId):
				failure = "剧情舞台加载失败，请检查地图和绑定的剧场。"
				break
		elif not town.is_staging() and frame > 0:
			break
		if frame >= fps * LIMIT_SECONDS:
			failure = "录制超过 10 分钟，请缩短剧情或分段导出。"
			break
		# 固定帧率录制可能远快于异步 MP4 解码，限制影片段的采集速度，避免跳帧、反复 seek。
		var pace_video := story != null and story.state == "video" and story._video.stream.is_class("FFmpegVideoStream")
		var started := Time.get_ticks_usec()
		if not await capture_frame():
			OS.remove_logger(errors)
			return
		if pace_video:
			var remaining := roundi(1000000.0 / fps) - (Time.get_ticks_usec() - started)
			if remaining > 0:
				OS.delay_usec(remaining)
		_advance_dialogue()
	OS.remove_logger(errors)
	if not errors.message.is_empty() or not failure.is_empty():
		_fail(errors.message if not errors.message.is_empty() else failure)
		return
	if frame == 0:
		_fail("没有可录制的剧情画面，请检查起始位置。")
		return
	finish_recording()


# 空键对应起点，其余键是已播放的节点。选择面板和对白末行共用同一份路线。
func _plan_route(payload: Dictionary) -> String:
	var flow := Player.FlowData.new(payload)
	if not flow.error.is_empty():
		return flow.error
	var custom := payload.has("route")
	var route: Variant = payload.get("route")
	if custom and (not route is Array or route.is_empty()):
		return "剧情路线必须为非空节点列表。"
	var allowed := flow.starts.duplicate()
	var seen := {}
	var previous := ""
	while not allowed.is_empty():
		if custom and seen.size() == route.size():
			return "剧情路线提前结束，请选择到流程终点。"
		var id: Variant = route[seen.size()] if custom else allowed[0]
		if not id is String or id not in allowed:
			return "剧情路线起点无效。" if previous.is_empty() else "剧情路线中存在未连接的步骤。"
		if seen.has(id):
			return "剧情路线存在循环，请检查步骤连线。"
		_next_step[previous] = id
		seen[id] = true
		previous = id
		allowed.clear()
		for option in flow.next_for(id):
			allowed.append(option.id)
	if custom and seen.size() != route.size():
		return "剧情路线在终点之后仍有步骤。"
	return ""


func _start_story(payload: Dictionary) -> String:
	var failure := _plan_route(payload)
	if not failure.is_empty():
		return failure
	story = load("res://scenes/StoryFlowPreview.tscn").instantiate()
	root.add_child(story)
	# 静音导出必须在设置视频流前禁用音轨，否则 Theora 会等待音频时钟，拉长固定帧率的影片。
	if not OS.has_feature("movie"):
		story._video.audio_track = -1
	# 保留预览分支响应，隐藏起点选择、结束提示和视频跳过按钮。
	story._panel.modulate.a = 0.0
	story._video_toolbar.modulate.a = 0.0
	# 舞台也可显式指定气泡。必须在剧场启动前设置，才能推进第一句。
	story.child_entered_tree.connect(func(child: Node) -> void:
		if child == story._stage:
			child.cutscene_auto_advance = BUBBLE_HOLD_SECONDS
			# 预览舞台的输入锁也会隐藏剧场气泡。录制进程没有玩家输入。
			child.input_blocked = Callable()
	)
	story.start_preview(payload)
	return ""


func _start_cutscene(payload: Dictionary) -> String:
	var document: Variant = payload.get("document")
	if not document is Dictionary or document.get("mapType") != "scene":
		return "剧场录制需要场景地图。"
	var loaded := Loader.load_battlefield_inline(document)
	if not loaded.ok:
		return loaded.error
	var id := str(payload.get("cutscene", ""))
	var script := Cutscene.find(loaded.chapter.get("cutscenes", []), id)
	var start := int(document.get("previewStartStep", 0))
	if script.is_empty() or start < 0 or start >= script.steps.size():
		return "找不到要录制的剧场或起始步骤。"
	if script.steps.any(func(step): return step.has("line")):
		var chapter: Variant = loaded.chapter.get("cutscene_captions", {}).get(script.captions.chapter)
		if not chapter is Dictionary or not StoryCaptions.parse_document(chapter).ok:
			return "剧场引用的字幕缺失或无效，请检查台词绑定。"
	town = load("res://scripts/scenes/campaign_town.gd").new()
	town.chapter = loaded.chapter
	town.chapter.studio_asset_root = CmdArgs.get_string("studio-assets-root", "")
	town.studio_preview = true
	town.story_stage = true
	town.cutscene_auto_advance = BUBBLE_HOLD_SECONDS
	root.add_child(town)
	town.play_cutscene(id, start)
	return ""


func _dialogue_overlay() -> Overlay:
	if story != null:
		return story._dialogue
	if town != null:
		for child in town.get_children():
			if child is Overlay and not child.is_queued_for_deletion():
				return child
	return null


# 气泡在 _process 跟随演员，电影黑边还会随补间移动。以绘制前的实际可见区域为准。
func _prepare_frame() -> void:
	var overlay := _dialogue_overlay()
	if overlay != null:
		var view = overlay._view
		view._auto_enabled = false
		view._advance.get_parent().hide()
		view._advance_mark.hide()
		view._choices.hide()
	var stage := story._stage if story != null else town
	if stage == null:
		return
	var bubble := stage.get_node_or_null("CutsceneBubble") as Control
	if bubble == null or not bubble.visible:
		return
	var bars: Control = stage._letterbox
	var top: float = bars.get_node("Top").get_rect().end.y if bars.visible else 0.0
	var bottom: float = bars.get_node("Bottom").position.y if bars.visible else bars.size.y
	bubble.position.x = clampf(bubble.position.x, 8.0, bars.size.x - bubble.size.x - 8.0)
	bubble.position.y = clampf(bubble.position.y, top + 8.0, bottom - bubble.size.y - 18.0)


func _advance_dialogue() -> void:
	var overlay := _dialogue_overlay()
	if overlay == null:
		return
	var view = overlay._view
	if not view.visible or view._typing or not view.model.get("can_advance", true) or overlay._transition != null:
		return
	_hold += 1.0 / fps
	if _hold < 0.9 + str(view.model.text).length() * 0.07:
		return
	if OS.has_feature("movie") and view.voice_player != null and view.voice_player.playing:
		return
	_hold = 0.0
	var choices: Array = view.model.get("choices", [])
	if choices.is_empty():
		view.emit_action("dialogue.advance", {})
	else:
		var id: String = _next_step[story.current_step] if story != null else choices[0].id
		view.emit_action("dialogue.choice", {"choice_id": id})


func _fail(message: String) -> void:
	push_error("[studio-record] " + message)
	quit(1)

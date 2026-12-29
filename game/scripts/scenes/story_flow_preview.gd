## 章回流程播放器，支持工作台独立预览与战役开场。
extends Control

const Modal := preload("res://scripts/scenes/campaign_modal.gd")
const FlowData := preload("res://scripts/story/story_flow_preview_data.gd")
const Overlay := preload("res://scripts/battle/story_captions_overlay.gd")
const DialogueView := preload("res://ui/srpg/views/srpg_dialogue_view.gd")
const BattlefieldLoaderScript := preload("res://scripts/core/battlefield_loader.gd")
const CutsceneScript := preload("res://scripts/story/cutscene_script.gd")
## 舞台与上一步之间的黑场渐变。
const STAGE_FADE_SECONDS := 0.45
const VIDEO_FADE_SECONDS := 2.0
signal completed(success: bool)
signal first_group_finished
signal scene_finished(chapter_id: String, scene_id: String)
signal choice_made(chapter_id: String, choice_id: String)

var embedded := false
var party_names: Array = []
var prepare_group: Callable
var save_step: Callable
## (stage: Dictionary) -> chapter。战役由主界面补齐资源并读取舞台地图，独立预览的文档已内嵌。
var load_stage: Callable
var current_group := ""
var next_group := ""
var state := "idle"
var current_step := ""
var destination_map := ""
var chapter_name := ""
var _payload: Dictionary
var _groups := {}
var _group_options: Array[Dictionary] = []
var _visited := {}
var _flow: FlowData
var _panel: DialogueView
var _dialogue: Overlay
@onready var _subtitles := $VideoFrame/PreviewVideo/VideoSubtitles
var _video: VideoStreamPlayer
var _video_length := 0.0
var _video_volume := 1.0
var _video_frame: AspectRatioContainer
var _video_toolbar: Control
var _allowed_choices: Dictionary = {}
var _dialogue_choice := ""
## 当前舞台地图（campaign_town）。相邻两幕用同一张地图时沿用，不重新加载。
var _stage: Node2D
var _stage_key := ""
var _curtain: Tween


func _ready() -> void:
	_video_frame = $VideoFrame
	_video = $VideoFrame/PreviewVideo
	_video_volume = _video.volume
	set_process(false)
	_video.finished.connect(_complete_step)
	_video_frame.hide()
	_video_toolbar = $VideoToolbar
	$VideoToolbar/Skip.pressed.connect(_complete_step)
	_video_toolbar.hide()
	_panel = DialogueView.new()
	_panel.name = "PreviewStatus"
	_panel.action_requested.connect(_on_panel_action)
	add_child(_panel)
	if embedded:
		return
	var input_path := CmdArgs.get_string("story-flow-preview", "")
	if input_path.is_empty():
		_show_panel("章回流程预览", "请从游戏档案工作台启动预览。")
		return
	var input := FileAccess.open(input_path, FileAccess.READ)
	if input == null:
		_fail("无法打开预览文件。")
		return
	var payload: Variant = JSON.parse_string(input.get_as_text())
	if not payload is Dictionary:
		_fail("预览文件不是合法的 JSON 对象。")
		return
	start_preview(payload)


func start_preview(payload: Dictionary) -> void:
	if state != "idle":
		return
	_payload = payload.duplicate()
	if embedded:
		for group: Dictionary in payload.get("nextFlows", []):
			_groups[group.id] = group
	_start_group(payload.get("flow", {}), payload.get("skipFirst", false))


func _start_group(group: Dictionary, skip := false) -> void:
	_panel.hide()
	_payload.flow = group
	_group_options.clear()
	chapter_name = str(group.get("name", ""))
	if embedded:
		var id := str(group.get("id", ""))
		current_group = id
		current_step = ""
		next_group = str(_payload.get("resume_next", "")) if _visited.is_empty() else ""
		if _visited.has(id):
			_fail("章节连线形成循环：%s" % chapter_name)
			return
		_visited[id] = true
		if not skip and prepare_group.is_valid():
			state = "transition"
			var failure: String = await prepare_group.call(id)
			if not failure.is_empty():
				_fail(failure)
				return
		var playable := false
		for node: Dictionary in group.get("nodes", []):
			if node.kind in FlowData.PLAYABLE:
				playable = true
			elif node.kind == "map" and destination_map.is_empty():
				destination_map = str(node.refId)
		if destination_map.is_empty():
			for edge: Dictionary in group.get("transitions", []):
				var next: Dictionary = _groups.get(edge.to, {})
				_group_options.append({"id": edge.to, "label": edge.get("label", next.get("name", edge.to))})
		if skip or not playable:
			state = "transition"
			_finish_group.call_deferred()
			return
	_flow = FlowData.new(_payload)
	if not embedded:
		get_window().title = "章回流程预览 · %s" % _flow.title
	# The project's default looping BGM is an autoload. Keep it out of cinematic audio;
	# a caption scene can still override it through the normal overlay and Music bus.
	var bgm := get_tree().root.get_node_or_null("Bgm") as AudioStreamPlayer
	if bgm != null and not embedded:
		bgm.stop()
	if not _flow.error.is_empty():
		_fail(_flow.error)
	elif embedded and _visited.size() == 1 and _flow.steps.has(_payload.get("resume_step")):
		_play(_payload.resume_step)
	elif _flow.starts.size() == 1:
		_play(_flow.starts[0])
	else:
		var choices: Array[Dictionary] = []
		for id: String in _flow.starts:
			choices.append({"id": id, "label": _flow.label_for(id)})
		_show_picker("选择起点", "请选择要播放的起点。", choices)


func _play(id: String) -> void:
	_panel.hide()
	current_step = id
	var step: Dictionary = _flow.steps[id]
	var ref_id := str(step.get("refId", ""))
	if save_step.is_valid():
		var failure: String = save_step.call(current_group, "play", id, next_group)
		if not failure.is_empty():
			_fail(failure)
			return
	if step["kind"] == "video":
		# 在连续影片开始前建好下一幕，避免在播放中或片尾同步创建整张地图。
		var upcoming := _next_video_stage(id)
		if upcoming.is_empty():
			_close_stage()
		else:
			state = "loading"
			await _open_stage(upcoming)
			if state != "loading" or not is_inside_tree():
				return
			if _stage != null:
				_stage.hide()
				_stage.process_mode = Node.PROCESS_MODE_DISABLED
		_play_video(ref_id)
		return
	# 序章没有战场，按原连线播完。战斗章节只播战前幕，其余交给战斗事件。
	if embedded and _payload.get("battle_maps", {}).has(destination_map):
		var trigger := str(_flow.scene_info(ref_id).get("trigger", ""))
		# 放行支线播完后沿章节出口前进。读档从这一步继续时也不会误入截击战。
		if trigger == "choice_allow_convoy" and current_group == "ch10":
			destination_map = ""
			for edge: Dictionary in _payload.flow.get("transitions", []):
				_group_options.append({"id": edge.to, "label": edge.get("label", edge.to)})
		if not trigger.is_empty() and trigger not in StoryActScheduler.PRE_TRIGGERS and not trigger.begins_with("choice_"):
			state = "transition"
			_finish_group.call_deferred()
			return
	var result := _flow.dialogue(ref_id)
	if not result.get("ok", false):
		_fail(str(result.get("error")))
		return
	var stage: Variant = _payload.get("stages", {}).get(ref_id)
	if embedded and stage == null and ref_id in _payload.get("battleActs", {}).get(destination_map, []) \
			and _flow.next_for(id).size() <= 1 and result.captions.scenes[0].get("choices", []).is_empty():
		# 留给战斗的战前调度器。专用剧情舞台和选项仍由这里播放。
		state = "transition"
		_finish_group.call_deferred()
		return
	if stage is Dictionary:
		state = "loading"
		var ready: bool = await _open_stage(stage)
		# 加载期间预览可能已经关闭。
		if state != "loading" or not is_inside_tree():
			return
		if not ready:
			stage = null
	if not stage is Dictionary:
		_close_stage()
	else:
		_stage.process_mode = Node.PROCESS_MODE_INHERIT
		_stage.show()
	state = "dialogue"
	_dialogue_choice = ""
	_dialogue = Overlay.new()
	_dialogue.name = "PreviewDialogue"
	add_child(_dialogue)
	_dialogue.finished.connect(_complete_step)
	_dialogue.choice_selected.connect(_on_dialogue_choice)
	var captions: Dictionary = result["captions"]
	var options := _flow.next_for(id)
	_dialogue.staged = _stage != null
	var scene: Dictionary = captions.scenes[0]
	if embedded and not party_names.is_empty():
		scene = StoryCaptions.for_party(scene, party_names)
	_dialogue.play(captions, scene, "结束" if options.is_empty() and _group_options.is_empty() else "继续", {
		"choices": options if options.size() > 1 else [],
		"start_line": 0 if embedded else int(_payload.get("startLine", 0)),
	})
	var start_step := int(stage.get("startStep", 0)) if not embedded and _stage != null and _payload.has("startLine") else 0
	_payload.erase("startLine")
	if _stage != null:
		_perform(_dialogue, str(stage.cutscene), start_step)


## 找不到地图或剧场时返回 false，这一幕退回全屏对话，不阻断流程。
func _open_stage(stage: Dictionary) -> bool:
	var document: Variant = stage.get("document")
	var key := str(document.get("id", "")) if document is Dictionary else str(stage.get("level", ""))
	if _stage == null or _stage_key != key:
		_close_stage()
		var chapter := {}
		if document is Dictionary:
			var loaded := BattlefieldLoaderScript.load_battlefield_inline(document)
			if loaded.ok:
				chapter = loaded.chapter
				chapter["studio_asset_root"] = CmdArgs.get_string("studio-assets-root", "")
		elif load_stage.is_valid():
			chapter = await load_stage.call(stage)
			if state != "loading" or not is_inside_tree():
				return false
		if chapter.is_empty():
			push_warning("[story] 舞台地图不可用，改用全屏对话：%s" % key)
			return false
		_stage = load("res://scripts/scenes/campaign_town.gd").new()
		_stage.name = "StoryStage"
		_stage.chapter = chapter
		_stage.story_stage = true
		_stage.input_blocked = func(): return true
		_stage_key = key
		add_child(_stage)
		move_child(_stage, 0)
	if CutsceneScript.find(_stage.cutscenes(), str(stage.get("cutscene", ""))).is_empty():
		push_warning("[story] 地图 %s 没有剧场 %s，改用全屏对话" % [key, stage.get("cutscene", "")])
		return false
	return true


func _perform(dialogue: Overlay, cutscene: String, start_step: int) -> void:
	_stage.story_dialogue = dialogue
	dialogue.skip_requested.connect(_stage.cutscene_skip)
	_stage.play_cutscene(cutscene, start_step)
	_draw_curtain(0.0)
	if _stage.is_staging():
		await _stage.cutscene_finished
	if state != "dialogue" or _dialogue != dialogue or not is_inside_tree():
		return
	await _draw_curtain(1.0).finished
	if state == "dialogue" and _dialogue == dialogue:
		_stage.story_dialogue = null
		dialogue.stop()


func _draw_curtain(alpha: float) -> Tween:
	if _curtain != null:
		_curtain.kill()
	_curtain = create_tween()
	_curtain.tween_property($Backdrop, "modulate:a", alpha, STAGE_FADE_SECONDS)
	return _curtain


func _close_stage() -> void:
	if _curtain != null:
		_curtain.kill()
	$Backdrop.modulate.a = 1.0
	_stage_key = ""
	if _stage != null:
		remove_child(_stage)
		_stage.queue_free()
		_stage = null


func _next_video_stage(id: String) -> Dictionary:
	var seen := {}
	while not seen.has(id):
		seen[id] = true
		var options := _flow.next_for(id)
		if options.size() != 1:
			break
		id = options[0].id
		var step: Dictionary = _flow.steps[id]
		if step.kind == "scene":
			return _payload.get("stages", {}).get(step.refId, {})
	return {}


func _play_video(ref_id: String) -> void:
	var path: Variant = _flow.videos.get(ref_id)
	# Web 样章的剧情媒体由已校验的资源包挂载，其余来源仅允许本地绝对路径。
	var packed := embedded and OS.has_feature("web_sample") and path is String \
		and str(path).get_base_dir() == "res://web_data/campaign/videos" and str(path).ends_with(".ogv")
	if not path is String or not path.is_absolute_path() or (path.contains("://") and not packed) \
			or (not embedded and path.get_extension().to_lower() not in ["mp4", "ogv"]) or not FileAccess.file_exists(path):
		_fail("找不到可播放的剧情视频：%s" % ref_id)
		return
	# 已发布的本地版本使用无后缀的 SHA 文件，格式取自剧情资源引用。
	var extension := str(path).get_extension()
	if embedded and extension.is_empty():
		extension = ref_id.get_extension()
	var stream: VideoStream
	if extension.to_lower() == "mp4":
		if not ClassDB.can_instantiate("FFmpegVideoStream"):
			_fail("未加载 MP4 解码扩展，请重新启动 Godot：%s" % ref_id)
			return
		stream = ClassDB.instantiate("FFmpegVideoStream") as VideoStream
	else:
		stream = VideoStreamTheora.new()
	stream.file = path
	_video.stream = stream
	# The decoder reads the stream headers on assignment. `is_playing()` alone can still
	# be true for a corrupt container with no decoded video stream.
	var texture := _video.get_video_texture()
	if texture == null or texture.get_height() <= 0 or texture.get_width() <= 0:
		_fail("无法解码剧情视频：%s" % ref_id)
		return
	_video_frame.ratio = float(texture.get_width()) / float(texture.get_height())
	state = "video"
	_video_length = _video.get_stream_length()
	set_process(_video_length > 0.0)
	_subtitles.load_srt(_payload.get("subtitles", {}).get(ref_id, ""))
	_video_frame.show()
	_video_toolbar.show()
	_video.play()
	if not _video.is_playing():
		_fail("无法播放剧情视频：%s" % ref_id)


func _process(_delta: float) -> void:
	if state == "video":
		_fade_video(_video.stream_position)


func _fade_video(position_seconds: float) -> void:
	var duration := minf(VIDEO_FADE_SECONDS, _video_length * 0.5)
	var remaining := _video_length - position_seconds
	if remaining > duration or duration <= 0.0:
		return
	# 只压暗影片本身，字幕和跳过按钮保持清晰。
	var gain := smoothstep(0.0, duration, remaining)
	_video.self_modulate = Color(gain, gain, gain)
	_video.volume = _video_volume * gain


func _complete_step() -> void:
	if state not in ["video", "dialogue"]:
		return
	if embedded and state == "dialogue":
		var scene := _flow.scene_info(_flow.steps[current_step].refId)
		scene_finished.emit(scene.chapter_id, scene.id)
	state = "transition"
	_dialogue = null
	# Let the player exit its native finished callback before releasing its stream.
	# The same defer prevents the closing input from activating the next step.
	_follow_route.call_deferred()


func _follow_route() -> void:
	if state != "transition":
		return
	_clear_video()
	var options := _flow.next_for(current_step)
	if not _dialogue_choice.is_empty():
		var choice := _dialogue_choice
		_dialogue_choice = ""
		_follow_choice(choice)
	elif options.is_empty():
		state = "finished"
		if embedded:
			_finish_group()
			return
		_show_preview_end()
	elif options.size() == 1:
		_play(options[0]["id"])
	else:
		_show_picker("选择下一步", "请选择要继续的路线。", options)


static func build_preview_end(scope: Node, has_next: bool) -> Modal:
	var modal := Modal.new()
	var actions := []
	if has_next:
		actions.append({"id": "next", "text": "下一场景", "focus": true})
	actions.append({"id": "cancel", "text": "关闭预览"})
	modal.build("预览结束", "当前场景已播放完毕。" if has_next else "已到达预览路线的末尾。", actions, scope)
	return modal


func _show_preview_end() -> void:
	var options: Array[Dictionary] = []
	if _payload.has("nodeId"):
		# 单幕模式不自动沿连线播放，结束后才查询完整路线。
		var full := _payload.duplicate()
		full.erase("nodeId")
		var graph := FlowData.new(full)
		for option in graph.next_for(current_step):
			var step: Dictionary = graph.steps[option.id]
			var available := graph.videos.has(step.refId) if step.kind == "video" else not graph.scene_info(step.refId).is_empty()
			if available:
				options.append(option)
	var modal := build_preview_end(self, not options.is_empty())
	modal.chosen.connect(func(action: String) -> void:
		if action != "next":
			_exit_preview()
		elif options.size() == 1:
			_play(options[0].id)
		else:
			_show_picker("选择下一场景", "请选择要继续的路线。", options)
	)
	add_child(modal)
	modal.open()


func _finish_group() -> void:
	_close_stage()
	if _visited.size() == 1 and not _group_options.is_empty() and not _payload.get("skipFirst", false):
		first_group_finished.emit()
	if _group_options.is_empty():
		state = "finished"
		completed.emit(true)
	elif not next_group.is_empty():
		_next_group(next_group)
	elif _group_options.size() == 1:
		_next_group(_group_options[0].id)
	else:
		_show_picker("选择章节", "请选择要进入的章节。", _group_options)
		state = "chapter_choice"


func _next_group(id: String) -> void:
	if not _groups.has(id):
		_fail("当前版本缺少后续章节 %s，请更新档案。" % id)
		return
	_start_group(_groups[id])


func _on_dialogue_choice(id: String) -> void:
	_dialogue_choice = id


func _follow_choice(id: String) -> void:
	if embedded and not current_step.is_empty():
		var choice := _flow.choice_for(current_step, id)
		if not choice.is_empty():
			choice_made.emit(choice.chapter, choice.id)
			for edge: Dictionary in _payload.flow.get("transitions", []):
				if edge.to == choice.next:
					next_group = edge.to
					break
	_play(id)


func _show_picker(heading: String, description: String, choices: Array[Dictionary]) -> void:
	state = "choice"
	_allowed_choices.clear()
	for choice: Dictionary in choices:
		_allowed_choices[choice["id"]] = true
	_show_panel(heading, description, choices)


func _show_panel(heading: String, description: String, choices: Array = []) -> void:
	_panel.show()
	_panel.set_model({
		"show_history": false,
		"chapter_title": _flow.title if _flow != null else "章回流程预览",
		"speaker": heading,
		"text": description,
		"choices": choices,
		"hint": "Esc 关闭预览" if not embedded and not choices.is_empty() else "",
		"show_back": false,
		"show_skip": false,
		"advance_text": "继续" if embedded else "关闭预览",
	})
	_panel.focus_first()


func _on_panel_action(action: String, payload: Dictionary) -> void:
	if not _panel.visible:
		return
	if state in ["choice", "chapter_choice"] and action == "dialogue.choice":
		var id := str(payload.get("choice_id", ""))
		if _allowed_choices.has(id):
			if state == "chapter_choice":
				_next_group(id)
			else:
				_follow_choice(id)
	elif action == "dialogue.back" or (action == "dialogue.advance" and state not in ["choice", "chapter_choice"]):
		_exit_preview()


func _fail(message: String) -> void:
	state = "error"
	_clear_video()
	_close_stage()
	printerr("[story-flow-preview] ", message)
	_show_panel("开场播放失败" if embedded else "无法完成预览", message)
	if not embedded:
		var reason := message.get_slice("：", 0)
		if reason.contains("/") or reason.contains("\\"):
			reason = "无法播放当前步骤。"
		get_node("/root/SceneArgs").preview_failed("剧情预览失败，" + reason.left(100))


func _clear_video() -> void:
	set_process(false)
	_subtitles.load_srt("")
	_video_frame.hide()
	_video_toolbar.hide()
	if _video.stream != null:
		_video.stop()
		_video.stream = null
	_video.self_modulate = Color.WHITE
	_video.volume = _video_volume


func _exit_preview() -> void:
	var exit_code := 1 if state == "error" else 0
	state = "closed"
	_clear_video()
	if is_instance_valid(_dialogue):
		_dialogue.stop()
	if embedded:
		completed.emit(false)
	else:
		get_tree().quit(exit_code)


func _unhandled_input(event: InputEvent) -> void:
	if not embedded and event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_exit_preview()

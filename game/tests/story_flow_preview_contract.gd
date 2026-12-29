## story_flow_preview_contract.gd — 真实 Theora 与章回对话混播、路线选择和隔离。
extends SceneTree

const Preview := preload("res://scenes/StoryFlowPreview.tscn")
const Data := preload("res://scripts/story/story_flow_preview_data.gd")
const Player := preload("res://scripts/scenes/story_flow_preview.gd")
# Synthetic 64 × 48 color clip, generated with FFmpeg's color source and libtheora.
const VIDEO := "res://tests/fixtures/story_flow_preview.ogv"

var _fails := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var payload := _payload()
	var data := Data.new(payload)
	_check(data.error.is_empty() and data.starts == ["video"], "explicit edges determine start, not node order")
	_check(data.next_for("video")[0]["id"] == "dialogue", "legacy map bridges without playback")
	_check(data.next_for("dialogue") == [{"id": "left", "label": "走左边"}, {"id": "right", "label": "路线乙"}], "choice and explicit edge labels")
	_check(data.dialogue("dialogue")["ok"], "flow accepts non-battle scene trigger")
	_check(payload["chapters"][0]["scenes"][0]["trigger"] == "mid_event", "never mutate chapter source")
	var order_payload := payload.duplicate(true)
	order_payload["flow"]["edges"] = []
	var ordered := Data.new(order_payload)
	_check(ordered.insertion_order and ordered.starts == ["right"], "unlinked steps follow insertion order")
	_check(ordered.next_for("right")[0]["id"] == "video", "unlinked order omits legacy nodes")
	var start_payload := payload.duplicate(true)
	start_payload["flow"]["nodes"].append({"id": "extra", "kind": "scene", "refId": "left"})
	_check(Data.new(start_payload).starts == ["video", "extra"], "linked paths preserve disconnected starts")

	var chain := {
		"flow": {"id": "prologue", "nodes": [{"id": "a", "kind": "scene", "refId": "left"}], "edges": [], "transitions": [{"to": "first"}]},
		"nextFlows": [{"id": "first", "name": "第一章", "nodes": [
			{"id": "b", "kind": "scene", "refId": "right"},
			{"id": "m", "kind": "map", "refId": "ford"},
			{"id": "battle", "kind": "scene", "refId": "dialogue"},
		], "edges": []}],
		"battle_maps": {"ford": true},
		"chapters": payload.chapters,
	}
	for skip in [false, true]:
		var run: Player = Preview.instantiate()
		run.embedded = true
		var seen := []
		run.scene_finished.connect(func(chapter: String, scene: String): seen.append([chapter, scene]))
		root.add_child(run)
		chain.skipFirst = skip
		run.start_preview(chain)
		if not skip:
			_check(run.current_step == "a", "新存档从序章开始")
			run._dialogue.get_child(0).emit_action("dialogue.advance", {})
		await process_frame
		await process_frame
		_check(run.state == "dialogue" and run.chapter_name == "第一章" and run.current_step == "b", "序章结束或旧档接续后进入第一章")
		_check(run.destination_map == "ford", "沿用第一章地图")
		run._dialogue.get_child(0).emit_action("dialogue.skip" if skip else "dialogue.advance", {})
		await process_frame
		await process_frame
		_check(run.state == "finished" and seen == ([["chapter", "right"]] if skip else [["chapter", "left"], ["chapter", "right"]]),
			"正常播放和跳过均在战前结束，战中对白留给战斗调度器")
		run.free()

	var branch := _payload()
	branch.flow.nodes = branch.flow.nodes.filter(func(node): return node.kind == "scene")
	branch.flow.edges = branch.flow.edges.slice(2)
	branch.flow.transitions = [{"to": "north"}, {"to": "south"}]
	branch.nextFlows = [{"id": "north", "nodes": [{"kind": "map", "refId": "ford"}]},
		{"id": "south", "nodes": [{"kind": "map", "refId": "road"}]}]
	branch.chapters[0].scenes[0].choices[0].effects = {"next_chapter": "south"}
	var route: Player = Preview.instantiate()
	route.embedded = true
	var choices := []
	route.choice_made.connect(func(chapter: String, choice: String): choices.append([chapter, choice]))
	root.add_child(route)
	route.start_preview(branch)
	route._dialogue.get_child(0).emit_action("dialogue.advance", {})
	route._dialogue.get_child(0).emit_action("dialogue.choice", {"choice_id": "left"})
	await process_frame
	await process_frame
	route._dialogue.get_child(0).emit_action("dialogue.advance", {})
	await process_frame
	await process_frame
	_check(route.state == "finished" and route.destination_map == "road" and choices == [["chapter", "left_choice"]],
		"对白选项指向已连线章节时记录原选项并直达，无需二次选择")
	route.free()

	# Use a process-specific external path as the archive endpoint does; don't load an imported resource.
	var temp_path := ProjectSettings.globalize_path("user://story-flow-preview-test-%s.ogv" % OS.get_process_id())
	var copy := FileAccess.open(temp_path, FileAccess.WRITE)
	if copy == null:
		_check(false, "open temporary video path")
		quit(1)
		return
	copy.store_buffer(FileAccess.get_file_as_bytes(VIDEO))
	copy.close()
	payload["videos"] = {"clip": temp_path}
	payload["subtitles"] = {"clip": "1\r\n00:00:00,000 --> 00:00:00,800\r\n上行\r\n下行\r\n\r\n2\n00:00:01,000 --> 00:00:02,000\n下一句"}
	var player := _player(payload)
	_check(player.state == "video" and player.current_step == "video", "real Theora stream starts")
	var subs = player._subtitles
	_check(subs.visible and subs.text == "上行\n下行", "播放时显示多行字幕")
	var fade := minf(Player.VIDEO_FADE_SECONDS, player._video_length * 0.5)
	player._fade_video(player._video_length - fade * 0.5)
	_check(is_equal_approx(player._video.self_modulate.r, 0.5) and is_equal_approx(player._video.volume, 0.5), "片尾画面和音量同步渐隐")
	player._fade_video(player._video_length)
	_check(player._video.self_modulate == Color.BLACK and is_zero_approx(player._video.volume) and subs.visible, "片尾黑场静音，字幕独立显示")
	player._fade_video(player._video_length - fade)
	subs.show_at(0.8)
	_check(not subs.visible, "间隔隐藏字幕")
	subs.show_at(1.0)
	_check(subs.text == "下一句", "起始时间切换字幕")
	await process_frame
	await process_frame
	var toolbar := player._video_toolbar as PixelMargin
	var skip := toolbar.get_child(0) as Control
	_check(toolbar.get_child_count() == 1, "视频播放时只显示跳过按钮")
	_check(skip.get_rect().end.is_equal_approx(toolbar.size - Vector2(toolbar.margin_right_v, toolbar.margin_bottom_v)), "跳过按钮位于右下角")
	var deadline := Time.get_ticks_msec() + 3500
	while player.state in ["video", "transition"] and Time.get_ticks_msec() < deadline:
		await create_timer(0.02).timeout
	_check(player.state == "dialogue" and player.current_step == "dialogue", "native finished starts dialogue automatically")
	_check(player._video.self_modulate == Color.WHITE and is_equal_approx(player._video.volume, 1.0), "影片结束恢复音量和画面")
	_check(not subs.visible and subs.text.is_empty(), "影片结束清空字幕")
	var dialogue := player.get_node_or_null("PreviewDialogue")
	if dialogue != null:
		var view := dialogue.get_child(0) as SrpgView
		_check(view.model["text"] == "1st line", "uses real SRPG dialogue view with first line")
		view.emit_action("dialogue.advance", {})
		_check(view.model["text"] == "2nd line" and view.model["choices"].size() == 2, "last line offers the authored routes")
		view.emit_action("dialogue.choice", {"choice_id": "right"})
		await process_frame
		await process_frame
		_check(player.state == "dialogue" and player.current_step == "right", "choosing a route starts only its target")
		var next := player._dialogue.get_child(0) as SrpgView
		next.emit_action("dialogue.advance", {})
		await process_frame
		await process_frame
		_check(player.state == "finished", "terminal node ends preview")
		_check(player.has_node("CampaignModal") and not player._panel.visible
			and player.find_child("Action_next", true, false) == null, "路线末尾只显示关闭弹窗")
	player.free()
	_check_recording(payload)
	DirAccess.remove_absolute(temp_path)

	var isolated := payload.duplicate(true)
	isolated["nodeId"] = "dialogue"
	player = _player(isolated)
	_check(player.current_step == "dialogue", "isolated action ignores earlier video")
	var isolated_view := player.get_node("PreviewDialogue").get_child(0) as SrpgView
	isolated_view.emit_action("dialogue.advance", {})
	_check(isolated_view.model["choices"].is_empty(), "isolated dialogue does not offer graph branches")
	isolated_view.emit_action("dialogue.advance", {})
	await process_frame
	await process_frame
	_check(player.state == "finished", "isolated action never follows graph links")
	player.find_child("Action_next", true, false).pressed.emit()
	_check(player.state == "choice", "单幕结束后手动进入路线选择")
	player._panel.emit_action("dialogue.choice", {"choice_id": "left"})
	_check(player.current_step == "left" and player.state == "dialogue", "进入选中的下一幕")
	player.free()

	isolated.flow.edges.pop_back()
	isolated["startLine"] = 1
	player = _player(isolated)
	_check(player._dialogue.get_child(0).model.text == "2nd line", "独立回放从指定的台词开始")
	_check(isolated.chapters[0].scenes[0].lines.size() == 2, "回放保留全部台词及原行号")
	player._dialogue.get_child(0).emit_action("dialogue.advance", {})
	await process_frame
	await process_frame
	player.find_child("Action_next", true, false).pressed.emit()
	_check(player.current_step == "left" and player._dialogue.get_child(0).model.text == "Left", "续播从下一幕第一句开始")
	player.free()

	player = _player(payload)
	_check(player.state == "error", "missing video reports an error instead of pausing or silently advancing")
	player.free()
	var invalid := FileAccess.open(temp_path, FileAccess.WRITE)
	if invalid != null:
		invalid.store_string("Not an Ogg file")
		invalid.close()
		player = _player(payload)
		_check(player.state == "error", "invalid Theora file reports an error")
		player.free()
		DirAccess.remove_absolute(temp_path)
	else:
		_check(false, "create invalid video for negative case")
	await _check_mp4()
	await _check_stage()
	await _check_campaign_routes()
	await _check_failure_capture()
	if _fails == 0:
		print("STORY_FLOW_PREVIEW_CONTRACT_OK")
	quit(0 if _fails == 0 else 1)


func _check_mp4() -> void:
	var payload := _payload()
	var path := ProjectSettings.globalize_path("res://tests/fixtures/story_flow_preview.mp4")
	payload.videos = {"clip": path}
	payload.subtitles = {"clip": "1\n00:00:00,000 --> 00:00:00,750\n字幕"}
	var player := _player(payload)
	_check(player.state == "video" and absf(player._video_length - 0.8) < 0.1 and player._subtitles.visible, "MP4 带音轨、时长与字幕")
	var deadline := Time.get_ticks_msec() + 3500
	var advanced := false
	while player.state in ["video", "transition"] and Time.get_ticks_msec() < deadline:
		if player.state == "video" and player._video.stream_position > 0.3:
			advanced = true
		await create_timer(0.02).timeout
	_check(advanced and player.state == "dialogue", "MP4 播放完自动进入对话")
	player.free()


func _check_recording(payload: Dictionary) -> void:
	var trace := _record_snapshot("story", payload)
	_check(trace.get("video", 0) > 2 and trace.steps == ["video", "dialogue", "left"]
		and trace.lines == ["1st line", "2nd line", "Left"], "录制完整视频、逐句对白和首条分支")
	_check_recording_route(payload)
	# 短夹具不含音轨。内置 cv02 同时含 H.264 和 AAC，视频轨时长 46.083 秒。
	var paths := preload("res://scripts/studio/archive_paths.gd")
	var video := paths.source_path("game_data/resources/%s/videos/cv02_ch01_silver_tear_fire_hw_3danime_480p.mp4" % paths.BUILTIN_PROJECT_ID)
	trace = _record_snapshot("story", {"flow": payload.flow, "nodeId": "video", "videos": {"clip": video}})
	_check(absf(trace.get("video", 0) - 46.083 * 30) < 5, "带音轨的视频以原速导出，时长不受音频时钟影响")
	var clip := payload.duplicate(true)
	clip.nodeId = "dialogue"
	clip.startLine = 1
	var script := {"id": "talk", "trigger": "story", "captions": {"chapter": "chapter", "scene": "dialogue"},
		"cast": {"hero": "@leader"}, "steps": [{"op": "say", "line": 0}, {"op": "camera", "focus": "hero", "seconds": 0.2},
		{"op": "say", "line": 1}, {"op": "move", "actor": "hero", "to": [3, 1]},
		{"op": "cinematic", "on": true}, {"op": "wait", "seconds": 0.5},
		{"op": "say", "style": "bubble", "actor": "hero", "text": "到达"}]}
	var document := {"id": "set", "mapType": "scene", "rows": [".....", ".....", "....."],
		"playerUnits": [{"class": "swordsman", "x": 0, "y": 1}], "cutscenes": [script]}
	clip.stages = {"dialogue": {"document": document, "cutscene": "talk", "startStep": 1}}
	trace = _record_snapshot("story", clip)
	_check(trace.get("lines") == ["2nd line"] and trace.steps == ["dialogue"] and trace.staged > 170 and trace.bubble > 60,
		"录制单幕从指定台词起播，保留走位、等待与闭幕渐变")
	for scene: Dictionary in clip.chapters[0].scenes:
		scene.trigger = "pre_battle"
	document.cutscene_captions = {"chapter": clip.chapters[0]}
	document.previewStartStep = 1
	trace = _record_snapshot("cutscene", {"document": document, "cutscene": "talk"})
	_check(trace.get("lines") == ["2nd line"] and trace.staged > 150 and trace.bubble > 60,
		"地图剧场按指定镜头起播，读取内嵌字幕并播完气泡")
	_record_snapshot("story", {"flow": {"nodes": [{"kind": "scene", "id": "a", "refId": "left"}],
		"edges": [{"from": "a", "to": "a"}]}}, "循环")
	_record_snapshot("story", {"flow": payload.flow}, "视频")
	_record_snapshot("story", payload, "超过 10 分钟", "near-limit.json")
	_record_snapshot("cutscene", {"document": document, "cutscene": "absent"}, "起始步骤")


func _check_recording_route(payload: Dictionary) -> void:
	# 次起点 → 视频后第二项（经旧地图节点）→ 末句第二项。字幕自带的 choice.id 不参与寻路。
	var branch := payload.duplicate(true)
	branch.flow.nodes.push_front({"kind": "scene", "id": "other", "refId": "left"})
	branch.flow.edges.push_front({"from": "video", "to": "left"})
	branch.route = ["video", "dialogue", "right"]
	var trace := _record_snapshot("story", branch)
	_check(trace.get("steps") == branch.route and trace.lines == ["1st line", "2nd line", "Right"],
		"自订录制路线控制起点、视频出口和对白分支")
	for invalid in [
		[[], "非空节点列表"], [["dialogue", "right"], "起点无效"], [["video", "right"], "未连接"],
		[["video"], "提前结束"], [["video", "left", "right"], "终点之后"],
	]:
		branch.route = invalid[0]
		_record_snapshot("story", branch, invalid[1])
	branch.flow.edges.append({"from": "right", "to": "right"})
	branch.route = ["video", "dialogue", "right", "right"]
	_record_snapshot("story", branch, "循环")
	branch.nodeId = "dialogue"
	branch.route = ["dialogue"]
	_record_snapshot("story", branch, "完整剧情流程")


func _record_snapshot(kind: String, payload: Dictionary, failure := "", filename := "input.json") -> Dictionary:
	var folder := DirAccess.create_temp("studio-godot-preview-")
	var path := folder.get_current_dir()
	var snapshot := path.path_join(filename)
	var file := FileAccess.open(snapshot, FileAccess.WRITE)
	file.store_string(JSON.stringify(payload))
	file.close()
	var output := []
	var log_path := path.path_join("record.log")
	var status := OS.execute(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"),
		"--log-file", log_path, "--fixed-fps", "30", "--quit-after", "1600", "--script", "res://tests/fixtures/record_studio_frames.gd",
		"--", path, "30", kind, snapshot, "--studio-assets-root=" + path], output, true)
	var logs := FileAccess.get_file_as_string(log_path) if folder.file_exists("record.log") else "\n".join(output)
	var ok := status == 0 and folder.file_exists("frames.txt") and folder.file_exists("trace.json")
	if not failure.is_empty():
		ok = status == 1 and not folder.file_exists("frames.txt") and logs.contains("[studio-record]") and logs.contains(failure)
	_check(ok and not logs.contains("SCRIPT ERROR:"), "录制 " + kind + failure + (" 完成" if ok else logs.right(1000)))
	if ok and failure.is_empty():
		var trace: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path.path_join("trace.json")))
		_check(not trace.controls, "录制时姓名与字幕保留，操作按钮隐藏")
		return trace
	return {}


func _check_failure_capture() -> void:
	var capture_script = load("res://scripts/studio/preview_capture.gd")
	_check(capture_script != null and capture_script.can_instantiate(), "可加载失败截图组件")
	if capture_script == null or not capture_script.can_instantiate():
		return
	var folder := DirAccess.create_temp("studio-godot-preview-")
	var other := DirAccess.create_temp("studio-godot-preview-")
	var path := folder.get_current_dir()
	var snapshot := path.path_join("story.json")
	var file := FileAccess.open(snapshot, FileAccess.WRITE)
	file.store_string("{}")
	file.close()
	var report := path.path_join("failure.json")
	var png := path.path_join("failure.png")
	var base := ["--headless", "--path", ProjectSettings.globalize_path("res://"), "--quit-after", "5",
		"res://scenes/StoryFlowPreview.tscn", "--", "--story-flow-preview=" + snapshot]
	for directory in ["", other.get_current_dir(), path]:
		var extra := [] if directory.is_empty() else ["--studio-debug-capture=" + directory]
		var output := []
		var status := OS.execute(OS.get_executable_path(), base + extra, output, true)
		var logs := "\n".join(output)
		_check(status == 0 and logs.contains("[story-flow-preview]") and not logs.contains("SCRIPT ERROR:"), "真实剧情预览进入错误面板")
		_check(FileAccess.file_exists(report) == (directory == path), "仅为同一预览临时目录写入报告")
		_check(not other.file_exists("failure.json"), "不写入其他预览目录")
	if FileAccess.file_exists(report):
		var result: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(report))
		_check(result.error.contains("剧情") and result.captureError.contains("无窗口"), "无窗口报告明确说明没有画面")
		_check(not FileAccess.file_exists(png), "无窗口不伪造截图")
		DirAccess.remove_absolute(report)

	# 直接给编码器输入测试帧，不从 headless 视口构造假截图。
	var capture = capture_script.new(path, root)
	var traces: Array[ScriptBacktrace] = []
	capture._log_error("f", path.path_join("test.gd"), 12, snapshot, "", false, Logger.ERROR_TYPE_WARNING, traces)
	capture._log_error("f", path.path_join("test.gd"), 34, snapshot, "", false, Logger.ERROR_TYPE_SCRIPT, traces)
	capture.report("后续失败不覆盖首次故障")
	var frame := Image.create(1600, 1200, false, Image.FORMAT_RGB8)
	frame.fill(Color.RED)
	capture.publish(frame, "")
	await process_frame
	var encoded := Image.load_from_file(png)
	_check(encoded != null and encoded.get_size() == Vector2i(960, 720) and encoded.get_pixel(0, 0) == Color.RED, "PNG 等比缩放并保留画面")
	var summary: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(report))
	_check(summary.keys() == ["error"] and summary.error.contains("test.gd") and summary.error.contains("34") and not summary.error.contains(path),
		"忽略非脚本警告，只发布首个脚本错误，不写完整路径")
	_check(not FileAccess.file_exists(report + ".tmp"), "报告原子落盘")


func _check_campaign_routes() -> void:
	var paths := preload("res://scripts/studio/archive_paths.gd")
	var routes := preload("res://scripts/campaign/campaign_route.gd")
	var folder := paths.data_root().path_join("projects").path_join(paths.BUILTIN_PROJECT_ID)
	var board: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(folder.path_join("story.json"))).document
	var groups := {}
	var battles := {}
	for group: Dictionary in board.flows:
		groups[group.id] = group
		for node: Dictionary in group.nodes:
			if node.kind == "map":
				battles[node.refId] = true
	var chapters := []
	var options := {}
	for file in DirAccess.get_files_at(folder.path_join("story/captions")):
		if not file.ends_with(".json"):
			continue
		var chapter: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(folder.path_join("story/captions").path_join(file)))
		chapters.append(chapter)
		var parsed := StoryCaptions.parse_document(chapter)
		_check(parsed.ok, "内置字幕与分支回复可解析 " + file)
		for scene: Dictionary in chapter.scenes:
			if scene.has("choices"):
				options[chapter.chapter_id] = scene.choices
	for chapter_id: String in ["ch15a", "ch15b"]:
		var cursor := {"flow": chapter_id, "stage": "after"}
		var pending := routes.pending_finale(cursor, chapters, func(_key): return [])
		_check(pending.scenes[0].choices.size() == (3 if chapter_id == "ch15a" else 4),
			"在结算时退出，读档还原对应路线的终局抉择")
		if chapter_id == "ch15a":
			_check(pending.scenes[0].choices[0].reply.size() == 2, "中断时保留选项答复")
		for choice: Dictionary in options[chapter_id]:
			_check(routes.pending_finale(cursor, chapters, func(_key): return [choice.id]).is_empty(), "已选结局不再询问")
			var finale := routes.epilogue(groups.ch16, chapters, func(key): return [choice.id] if key == chapter_id else [])
			var target: String = choice.get("ending_id", choice.get("next_scene"))
			var preview := Data.new({"flow": finale, "chapters": chapters})
			_check(preview.starts == [target] and preview.next_for(target).is_empty() and preview.dialogue(target).ok,
				"终战抉择仅播所选尾声 " + choice.id)
	var legacy := routes.epilogue(groups.ch16, chapters, func(_key): return [])
	_check(Data.new({"flow": legacy, "chapters": chapters}).starts.size() == 4,
		"缺少终局标记的旧档显式选一次结局")
	var staged: Player = Preview.instantiate()
	staged.embedded = true
	root.add_child(staged)
	var battlefield: String = groups.ch04.nodes.back().refId
	var marked := []
	staged.scene_finished.connect(func(_chapter, scene): marked.append(scene))
	staged.start_preview({"flow": groups.ch04, "battle_maps": battles, "chapters": chapters,
		"battleActs": {battlefield: ["ch04_pre_blood_altar"]}})
	await process_frame
	await process_frame
	_check(staged.state == "finished" and staged.destination_map == battlefield and marked.is_empty(),
		"战场演出移交前不标记已读")
	staged.free()
	for branch: String in ["ch10_branch_allow", "ch10_branch_intercept", "ch11_branch_route_a_clash", "ch11_branch_route_b_clash"]:
		var key := branch.left(4)
		var run: Player = Preview.instantiate()
		run.embedded = true
		root.add_child(run)
		run.start_preview({"flow": groups[key], "nextFlows": board.flows, "battle_maps": battles, "chapters": chapters})
		var view: Node = run._dialogue.get_child(0)
		for i in 6:
			view.emit_action("dialogue.advance", {})
		view.emit_action("dialogue.choice", {"choice_id": branch})
		await process_frame
		await process_frame
		_check(run.current_step == branch, "选项跳转 " + branch)
		run._dialogue.get_child(0).emit_action("dialogue.skip", {})
		await process_frame
		await process_frame
		if branch.ends_with("_allow"):
			_check(run.current_group == "ch11" and run.current_step == "ch11_pre_battle", "放行车队免战")
		else:
			_check(run.current_group == key and run.state == "finished" and battles.has(run.destination_map), "战前交接 " + branch)
			if key == "ch11":
				_check(run.next_group == ("ch12a" if branch.contains("route_a") else "ch12b"), "保留出口 " + branch)
		run.free()


## 绑定了地图剧场的幕在舞台上演出，对话框全程留在底部。地图坏掉时退回全屏对话。
func _check_stage() -> void:
	var payload := _payload()
	payload.flow = {"id": "stage", "nodes": [{"id": "a", "kind": "scene", "refId": "dialogue"}, {"id": "b", "kind": "scene", "refId": "left"}],
		"edges": [{"id": "1", "from": "a", "to": "b"}]}
	payload.chapters[0].scenes[0].erase("choices")
	var cutscene := {"id": "talk", "trigger": "story", "captions": {"chapter": "chapter", "scene": "dialogue"}, "cast": {"a": "路人", "hero": "@leader"},
		"steps": [{"op": "place", "actor": "hero", "to": null}, {"op": "say", "line": 0},
			{"op": "move", "actor": "a", "to": [4, 1]}, {"op": "say", "line": 1}]}
	payload.stages = {"dialogue": {"cutscene": "talk", "document": {
		"id": "stage_map", "mapType": "scene", "rows": ["......", "......", "......"],
		"playerUnits": [{"class": "swordsman", "x": 0, "y": 2}], "npcUnits": [{"class": "soldier", "name": "路人", "x": 2, "y": 1}],
		"cutscenes": [cutscene]}}, "left": {"cutscene": "talk", "document": {"id": "broken", "mapType": "scene", "rows": []}}}
	var intro := payload.duplicate(true)
	intro.flow.nodes.push_front({"id": "v", "kind": "video", "refId": "clip"})
	intro.flow.edges.push_front({"id": "intro", "from": "v", "to": "a"})
	intro.videos = {"clip": ProjectSettings.globalize_path(VIDEO)}
	var player := _player(intro)
	var stage: Node2D = player._stage
	_check(player.state == "video" and stage != null and not stage.visible and not stage.can_process(), "影片播放时预建舞台，不提前演出")
	player._video_toolbar.get_node("Skip").pressed.emit()
	await process_frame
	await process_frame
	_check(stage != null and stage == player._stage and stage.visible and stage.can_process(), "跳过影片后立即复用预建舞台")
	_check(stage != null and stage.is_staging() and player.state == "dialogue", "绑定的幕在地图上演出")
	if stage == null:
		player.free()
		return
	var overlay := player.get_node("PreviewDialogue")
	var view := overlay.get_child(0) as SrpgView
	_check(await _until(func(): return view.visible and view.model.get("text") == "1st line"), "地图台词走底部对话框")
	_check(not stage.actor.visible, "退场的演员不显示")
	view._request("dialogue.advance")
	view._request("dialogue.advance")
	await process_frame
	_check(view.visible and view.model.text == "1st line" and view._advance.disabled, "走位期间对话框保留上一句且不能推进")
	_check(await _until(func(): return view.model.text == "2nd line"), "走位结束接下一句")
	var npc: Dictionary = stage.chapter.npcUnits[0]
	_check(npc.position == Vector2i(4, 1), "演员走到目标格")
	view._request("dialogue.advance")
	view._request("dialogue.advance")
	_check(await _until(func(): return player.current_step == "b" and player.state == "dialogue"), "演完进入下一幕")
	_check(player._stage == null and player.get_node("Backdrop").modulate.a == 1.0, "坏地图退回全屏对话")
	player.free()

	payload.stages.erase("left")
	player = _player(payload)
	overlay = player.get_node("PreviewDialogue")
	view = overlay.get_child(0)
	await _until(func(): return view.visible)
	view._request("dialogue.skip")
	_check(await _until(func(): return player.current_step == "b"), "跳过整幕直接进入下一幕")
	player.free()

	payload.nodeId = "a"
	payload.startLine = 1
	payload.stages.dialogue.startStep = 3
	player = _player(payload)
	_check(await _until(func(): return player._dialogue.get_child(0).model.get("text") == "2nd line"),
		"从指定台词开始时不播放前面的对白")
	_check(player._stage != null and not player._stage.actor.visible and player._stage.chapter.npcUnits[0].position == Vector2i(4, 1),
		"从指定台词开始时恢复舞台和演员落点")
	player.free()


func _until(done: Callable) -> bool:
	var deadline := Time.get_ticks_msec() + 15000
	while Time.get_ticks_msec() < deadline:
		if done.call():
			return true
		await process_frame
	return false


func _player(payload: Dictionary) -> Player:
	var player: Player = Preview.instantiate()
	root.add_child(player)
	player.start_preview(payload)
	return player


func _payload() -> Dictionary:
	return {
		"flow": {
			"id": "flow", "name": "Mixed media",
			"nodes": [
				{"id": "right", "kind": "scene", "refId": "right"},
				{"id": "legacy", "kind": "map", "refId": "old_map"},
				{"id": "video", "kind": "video", "refId": "clip"},
				{"id": "dialogue", "kind": "scene", "refId": "dialogue"},
				{"id": "left", "kind": "scene", "refId": "left"},
			],
			"edges": [
				{"id": "1", "from": "video", "to": "legacy"},
				{"id": "2", "from": "legacy", "to": "dialogue"},
				{"id": "3", "from": "dialogue", "to": "left"},
				{"id": "4", "from": "dialogue", "to": "right", "label": "路线乙"},
			],
		},
		"chapters": [{
			"chapter_id": "chapter", "speakers": {"a": {"name": "Speaker"}},
			"scenes": [
				{"id": "dialogue", "trigger": "mid_event", "lines": [
					{"speaker": "a", "text": "1st line"}, {"speaker": "a", "text": "2nd line"},
				], "choices": [{"id": "left_choice", "label": "走左边", "next_scene": "left"}]},
				{"id": "left", "lines": [{"speaker": "a", "text": "Left"}]},
				{"id": "right", "lines": [{"speaker": "a", "text": "Right"}]},
			],
		}],
	}


func _check(ok: bool, label: String) -> void:
	if not ok:
		_fails += 1
		push_error("story_flow_preview: " + label)

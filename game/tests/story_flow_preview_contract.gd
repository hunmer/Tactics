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
	var player := _player(payload)
	_check(player.state == "video" and player.current_step == "video", "real Theora stream starts")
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
	player.free()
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
	await _check_stage()
	if _fails == 0:
		print("STORY_FLOW_PREVIEW_CONTRACT_OK")
	quit(0 if _fails == 0 else 1)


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
	var player := _player(payload)
	var stage: Node2D = player._stage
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

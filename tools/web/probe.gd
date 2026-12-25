## 仅 --probe 构建注册。使用独立浏览器上下文，走真实建档、剧情、出征与恢复入口。
extends Node

var phase := "title"
var videos := 0
var chapter := 1
const Runner = preload("res://scripts/battle/automation/battle_runner.gd")


func _process(_delta: float) -> void:
	var scene := get_tree().current_scene
	if scene == null:
		return
	# 首次启动由 Game 承载 Campaign，战后结算直接返回 Campaign 根场景。
	var main := scene if scene.scene_file_path == "res://scenes/Campaign.tscn" else scene.get_node_or_null("Campaign")
	if main != null:
		if phase == "title" and main._srpg_screen_id == "title":
			var levels := CampaignConfig.levels()
			var route := CampaignConfig.story_route()
			if levels.size() != 2 or route.groups.size() != 3 or not route.groups.ch02.transitions.is_empty():
				_fail("route")
				return
			var second := CampaignConfig.load_level_source(levels[1].source)
			if not second.ok or second.chapter.victory.type != &"rout":
				_fail("ch02")
				return
			var saves := CampaignSession.list_profiles()
			if saves.is_empty():
				if not _quality_checks(main):
					_fail("quality")
					return
				phase = "opening"
				main._create_adventure(CampaignSession, "regular", {})
			else:
				if saves[0].completed_count == 0 and WebCampaign.quality.preset != "low":
					_fail("quality preference")
					return
				WebCampaign.quality.choose("auto")
				phase = "resume"
				main._load_profile(CampaignSession, saves[0].id)
			print("WEB_PROBE ", phase)
		elif phase == "resume" and main.modal_open():
			var record := CampaignSession.get_interrupted_battle()
			if not record.has("chapter") or record.state.turn_number != 1:
				_fail("snapshot")
				return
			phase = "restoring"
			main._modal_layer.get_child(-1).close("resume")
		elif phase == "resume" and main._srpg_screen_id == "prep":
			_fail("missing interrupted battle prompt")
		elif phase == "resume" and main._srpg_screen_id == "worldmap" and CampaignSession.story_position().get("stage") == "end":
			# 通关存档从空的内存文件系统直接重开第二章，不能依赖上一关残留。
			phase = "replay"
			await main._enter_chapter(CampaignSession, CampaignConfig.levels()[1].id)
			if main._srpg_screen_id != "prep" or FileAccess.file_exists("res://archive_content/characters/riding/wyvern.webp"):
				_fail("cold replay")
				return
			print("WEB_PROBE WARDROBE")
			await main._on_srpg_action("prep.tab", {"tab": "wardrobe"})
			if main.find_child("Wardrobe", true, false) == null or not FileAccess.file_exists("res://archive_content/characters/riding/wyvern.webp"):
				_fail("wardrobe")
				return
			print("WEB_PROBE REPLAY")
			set_process(false)
		elif phase == "result" and main._srpg_screen_id == "results":
			var cursor := CampaignSession.story_position()
			if CampaignSession.get_last_result().get("result") != "win" or cursor.has("error"):
				_fail("settlement")
				return
			if chapter == 2:
				if cursor.stage != "end" or cursor.flow != "ch02":
					_fail("ending")
					return
				print("WEB_PROBE CLEARED")
				set_process(false)
				return
			print("WEB_PROBE NEXT")
			chapter = 2
			phase = "opening"
			main._on_srpg_action("results.continue", {})
		elif phase == "opening":
			var story := main.find_child("StoryFlowPreview", true, false)
			if story != null:
				if story.state == "video":
					videos += 1
					story._complete_step()
				elif story.state == "dialogue":
					story._dialogue._finish()
				elif story.state == "error":
					_fail("story")
			elif main._srpg_screen_id == "prep":
				if chapter == 1 and videos != 3:
					_fail("videos")
					return
				var button := main.find_child("PrepLaunchButton", true, false) as Button
				if button == null or not button.is_visible_in_tree() or button.disabled:
					_fail("launch button")
					return
				phase = "enter"
				# 等两个布局帧，交给 Chromium 做真实指针命中测试。
				await get_tree().process_frame
				await get_tree().process_frame
				var center := button.get_global_rect().get_center()
				print("WEB_PROBE LAUNCH %d %d %d" % [chapter, roundi(center.x), roundi(center.y)])
	if scene.scene_file_path == "res://scenes/Battle.tscn":
		if is_instance_valid(scene._story_flow) and is_instance_valid(scene._story_flow._active_act):
			scene._story_flow._active_act._finish()
			return
		if phase in ["enter", "restoring"]:
			scene.battle_ready.connect(_check.bind(scene, phase == "restoring"), CONNECT_ONE_SHOT)
			phase = "battle"
		if phase == "battle" and is_instance_valid(scene._startup._tutorial_overlay):
			var card: Node = scene._startup._tutorial_overlay
			if not is_instance_valid(card._skip_btn):
				_fail("tutorial")
				return
			card._skip_btn.pressed.emit()
		if phase == "battle" and scene.battle_ui != null and scene.battle_ui.is_showing_objectives():
			scene.battle_ui.result_presentation.confirm_opening()


func _quality_checks(main: Node) -> bool:
	var quality := WebCampaign.quality
	var viewport := get_viewport()
	var canvas := viewport.get_visible_rect()
	var rows: Array = main._build_srpg_model("settings").settings
	if not rows.any(func(row): return row.id == "web_quality" and row.options.size() == 4):
		return false
	for key in ["low", "medium", "high", "auto"]:
		main._apply_setting({"setting_id": "web_quality", "value": key})
		if quality.preset != key or viewport.get_visible_rect() != canvas:
			return false
		if key != "auto":
			quality.sample_fps(10.0)
			if viewport.scaling_3d_scale != {"low": 0.5, "medium": 0.75, "high": 1.0}[key]:
				return false
	for i in 4:
		quality.sample_fps(10.0)
	if viewport.scaling_3d_scale != 0.5:
		return false
	quality.sample_fps(60.0)
	quality.sample_fps(60.0)
	if viewport.scaling_3d_scale != 0.5:
		return false
	quality.sample_fps(60.0)
	if viewport.scaling_3d_scale != 0.625:
		return false
	quality.choose("auto")
	print("WEB_PROBE QUALITY")
	return true


func _check(scene: Node, resumed: bool) -> void:
	if not FileAccess.file_exists("res://assets/audio/voice/voice_registry.json") or scene._sfx._voices.is_empty():
		_fail("voice registry")
		return
	if chapter == 2:
		if scene.turn.victory.type != &"rout" or CampaignSession.story_position().flow != "ch02":
			_fail("ch02 launch")
			return
		_play_to_result.call_deferred(scene)
		return
	if scene.turn.victory.type != &"defend_turns" or scene.turn.victory.turns != 6 or scene.turn.turn_number != 1:
		_fail("ch01")
		return
	scene._save.commit(scene.chapter, &"")
	if not CampaignSession.get_interrupted_battle().has("chapter"):
		_fail("save")
		return
	print("WEB_PROBE ", "RESTORED" if resumed else "SAVED")
	if resumed:
		_play_to_result.call_deferred(scene)
	else:
		set_process(false)


func _play_to_result(scene: Node) -> void:
	var id := "ch0%d" % chapter
	var run := Runner.run({
		"version": 1, "id": id, "source": id, "seed": 1 + 100000 * (chapter - 1), "chapter": scene.chapter,
		"factions": {
			&"player": {"mode": &"ai", "ai_pref": {"difficulty": "normal"}},
			&"enemy": {"mode": &"ai", "ai_pref": {"difficulty": scene._args_difficulty}},
		},
		"overrides": {}, "limits": {"max_turns": 50, "max_steps": 2000},
		"stop_after_steps": 0, "assertions": [],
	})
	var outcome: Dictionary = run.result.outcome
	print("WEB_PROBE OUTCOME ", id, " ", outcome)
	if run.exit_code != 0 or not outcome.battle_over or outcome.winner != &"player":
		_fail("defeat " + id)
		return
	phase = "result"
	scene._on_result_presentation_finished(&"win", true)


func _fail(reason: String) -> void:
	push_error("WEB_PROBE FAIL " + reason)
	set_process(false)

## 仅 --probe 构建注册。使用独立浏览器上下文，走真实建档、剧情、出征与恢复入口。
extends Node

var phase := "title"
var videos := 0


func _process(_delta: float) -> void:
	var scene := get_tree().current_scene
	if scene == null:
		return
	var main := scene.get_node_or_null("Campaign")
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
				phase = "opening"
				main._create_adventure(CampaignSession, "regular", {})
			else:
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
				if videos != 3:
					_fail("videos")
					return
				phase = "enter"
				main.request_battle(CampaignConfig.first_level_id())
	if scene.scene_file_path == "res://scenes/Battle.tscn":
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


func _check(scene: Node, resumed: bool) -> void:
	if scene.turn.victory.type != &"defend_turns" or scene.turn.victory.turns != 6 or scene.turn.turn_number != 1:
		_fail("ch01")
		return
	scene._save.commit(scene.chapter, &"")
	if not CampaignSession.get_interrupted_battle().has("chapter"):
		_fail("save")
		return
	print("WEB_PROBE ", "RESTORED" if resumed else "SAVED")
	set_process(false)


func _fail(reason: String) -> void:
	push_error("WEB_PROBE FAIL " + reason)
	set_process(false)

extends SceneTree

var failed := false

func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		failed = true
		printerr(label)


func _check_nature(ambience) -> void:
	var camp := {
		"map": [[&"forest", &"water", &"grass"]],
		"user_assets": {"hearth": {"tags": ["fire"]}},
		"buildings": [{"asset_id": "hearth", "x": 0, "y": 0},
			{"asset_id": "pine_pine", "x": 12, "y": 0},
			{"asset_id": "house_cold_fireplace", "x": 24, "y": 0}],
	}
	ambience.setup(camp)
	ambience.advance(Vector2.ZERO, camp, false, 1.0, 0.0)
	for layer: AudioStreamPlayer in [ambience.fire, ambience.leaves, ambience.birds, ambience.water]:
		_check(layer.playing and layer.stream.loop, "白天林边营火与流水共存 " + layer.name)
	_check(not ambience.crickets.playing, "白天没有夜虫")
	ambience.advance(Vector2.ZERO, camp, false, 1.0, 0.5)
	_check(ambience.crickets.playing and ambience.birds.playing, "黄昏鸟虫交替")
	ambience.advance(Vector2.ZERO, camp, false, 1.0, 1.0)
	_check(ambience.crickets.playing and ambience.crickets.stream.loop and not ambience.birds.playing, "入夜只留虫鸣和环境底声")
	ambience.advance(Vector2(12, 0), camp, false, 1.0)
	_check(ambience.leaves.playing and not ambience.fire.playing, "独立松树附近有风声，远离营火停播")
	ambience.advance(Vector2(24, 0), camp, false, 1.0)
	_check(not ambience.fire.playing and not ambience.leaves.playing, "冷壁炉无火声")
	ambience.advance(Vector2.ZERO, camp, false, 1.0)
	ambience.stop()
	for layer: AudioStreamPlayer in ambience.get_children():
		_check(not layer.playing, "停止所有环境音 " + layer.name)


func _run() -> void:
	var loaded := BattlefieldLoader.load_battlefield_inline({
		"mapType": "scene", "rows": ["......", "......", "......", "....w."],
		"playerUnits": [{"class": "swordsman", "x": 0, "y": 1}],
		"npcUnits": [
			{"class": "soldier", "name": "村民", "asset_id": "npc_villager", "x": 0, "y": 0},
			{"class": "soldier", "name": "商人", "asset_id": "npc_merchant", "x": 4, "y": 1},
			{"class": "soldier", "name": "信使", "asset_id": "npc_messenger", "x": 4, "y": 2},
		],
	})
	var main = load("res://scenes/Campaign.tscn").instantiate()
	main.srpg_ui = false
	root.add_child(main)
	main.srpg_ui = true
	var session := root.get_node("CampaignSession")
	session._state = {"id": "test", "name": "test", "gold": 400, "inventory": [],
		"roster": [], "completed_levels": [], "story_cursor": {}, "saved_at": 0.0}
	var town = load("res://scripts/scenes/campaign_town.gd").new()
	town.chapter = loaded.chapter
	town.facility_requested.connect(main._use_facility)
	town.dialogue_mount = main.mount_overlay
	main._town = town
	main._screens.add_child(town)
	main._show_town()
	await process_frame
	await process_frame
	var ambience = town._ambience
	_check_nature(ambience)
	ambience.setup(town.chapter)
	ambience.advance(Vector2(0, 1), town.chapter, false, 1.0)
	for layer: AudioStreamPlayer in [ambience.chatter, ambience.water]:
		_check(layer.playing and layer.stream.loop and layer.bus == &"Effects", "附近环境音在音效总线循环")
	var distant_water: float = ambience.water.volume_linear
	ambience.advance(Vector2(4, 2), town.chapter, false, 1.0)
	_check(ambience.water.volume_linear > distant_water, "走近水边流水增强")
	var normal: float = ambience.chatter.volume_linear
	ambience.advance(Vector2(4, 2), town.chapter, true, 1.0)
	_check(ambience.chatter.volume_linear < normal, "对白期间压低交谈声")
	ambience.advance(Vector2(4, 2), {"map": town.chapter.map}, false, 1.0)
	_check(not ambience.chatter.playing and ambience.water.playing, "没有居民时仅保留流水")
	ambience.advance(Vector2(20, 20), town.chapter, false, 0.1)
	_check(ambience.water.playing, "远离时逐渐淡出")
	ambience.advance(Vector2(20, 20), town.chapter, false, 1.0)
	_check(not ambience.water.playing, "淡出后停播")
	var camera: Camera3D = town.board.camera
	for sprite: UnitSprite3D in town._portrait_origins:
		var foot: Vector2 = camera.unproject_position(sprite.portrait.global_position)
		foot.y += town._portrait_origins[sprite].y * root.get_visible_rect().size.y / camera.size
		var shadow := camera.unproject_position(sprite.get_node("FootShadow").global_position)
		_check(foot.distance_to(shadow) < 1.0, "角色脚点对齐地面阴影")
		_check(sprite.portrait.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "立绘不重复投影")
	_check(not town.step(Vector2i.UP), "队长不能踩进居民格")
	var markers = town._markers
	var villager = town._unit_sprites[town.chapter.npcUnits[0].id]
	_check(markers.prompt.is_visible_in_tree() and markers.prompt_target == villager, "相邻村民头顶显示互动提示")
	var prompt: AnimatedSprite2D = markers.prompt
	_check(prompt.sprite_frames.get_frame_count(&"default") == 45, "互动提示使用 45 张序列帧")
	prompt.frame = 44
	await create_timer(0.1).timeout
	_check(prompt.is_playing() and prompt.frame < 44, "互动提示从最后一帧循环播放")
	town.interact()
	await process_frame
	await process_frame
	_check(not prompt.visible and not prompt.is_playing() and prompt.frame == 0, "交谈期间隐藏并重置互动提示")
	var modal = main._modal_layer.get_child(0)
	_check(markers.is_visible_in_tree() and markers.z_index < modal.z_index, "交谈时头顶标志保留在对话框下层")
	_check(modal.model.choices.is_empty(), "村民没有商店")
	_check("麦子" in modal.find_child("DialogueText", true, false).text, "村民有专属对白")
	var before: Dictionary = town._waits.duplicate()
	town.poll_movement(10.0)
	_check(town._waits == before and not town.step(Vector2i.DOWN), "对话暂停移动")
	modal._advance.pressed.emit()
	session._state.roster = [{"characterId": "hero"}, {"characterId": "best_friend"}]
	session._state.completed_levels = ["ch01"]
	session._state.supports = {"points": {"best_friend:hero": 20}}
	town.interact()
	modal = main._modal_layer.get_child(0)
	_check(modal.model.choices.any(func(c): return c.id == "supports"), "达标后显示支援会话")
	modal.close("supports")
	main._modal_layer.get_child(0).close("play")
	modal = main._modal_layer.get_child(0)
	_check(modal.model.advance_text == "继续" and not modal.model.text.is_empty(), "支援会话首句")
	modal._advance.pressed.emit()
	modal._advance.pressed.emit()
	modal = main._modal_layer.get_child(0)
	modal._open_history()
	_check(modal.history_lines.size() == 2 and modal.history_lines[0].avatar == null
		and modal.history_lines[1].avatar != null, "支援会话保留旁白，按角色 ID 显示第二句头像")
	modal._close_history()
	main._modal_layer.get_child(0).close("cancel")
	_check(not main.modal_open() and session.available_supports().size() == 1, "中途退出不标已读")
	session._state.roster = []
	session._state.completed_levels = []
	session._state.supports = {}
	var trader: Dictionary = town.chapter.npcUnits[1]
	var messenger: Dictionary = town.chapter.npcUnits[2]
	town.grid.building_cells["5,2"] = "tent"
	town.walk_to_screen(town.renderer.top_center_for(4, 1))
	_check(town._target_npc == trader and town._route.back() == Vector2i(3, 1), "点击商人走到相邻格")
	town._wander(10.0)
	_check(messenger.position == Vector2i(3, 2) and town.grid.unit_at(3, 2) == messenger, "居民避开水面、建筑和商人")
	_check(trader.position == Vector2i(4, 1), "交谈目标等待队长")
	var until := Time.get_ticks_msec() + 3500
	while not main.modal_open() and Time.get_ticks_msec() < until:
		await process_frame
		if town.hero.position == Vector2i(2, 1):
			_check(markers.prompt_target == null and not markers.prompt.visible, "远离居民不显示互动提示")
	if not main.modal_open():
		printerr("未自动打开商人对话")
		quit(1)
		return
	modal = main._modal_layer.get_child(0)
	_check(modal.model.choices[0].id == "shop", "显示交易入口")
	modal._choice_list.get_child(0).pressed.emit()
	_check(main.srpg_screen_id() == "shop" and main._srpg_state.shop_return == "town", "进入营地商店")
	var loading := root.get_node("LoadingScreen")
	var transitions := []
	loading.visibility_changed.connect(func(): transitions.append(loading.visible))
	var actor = town.actor
	main._on_srpg_action("shop.back", {})
	_check(main.srpg_screen_id() == "town" and town.visible and town.hero.position == Vector2i(3, 1), "返回原位置")
	await process_frame
	await process_frame
	# 信使在下、商人在右，返回后按原有交谈顺序选中信使。
	_check(markers.prompt.is_visible_in_tree() and markers.prompt_target == town._unit_sprites[messenger.id], "多人相邻时提示跟随当前交谈对象")
	town.get_node("LeftShortcuts/evolution").pressed.emit()
	_check(main.srpg_screen_id() == "evolution" and not town.visible, "营地快捷键进入独立进化界面")
	var evolution = main._srpg.get_view("evolution")
	_check(not evolution._tabs.visible and not evolution._launch.visible, "进化页隐藏整备页签和出击操作")
	evolution._back.pressed.emit()
	_check(main.srpg_screen_id() == "town" and town.visible, "进化返回原营地")
	main._use_facility("inventory")
	_check(main.srpg_screen_id() == "prep" and not town.visible, "从营地打开整备")
	var prep = main._srpg.get_view("prep")
	var camp_button := prep.find_child("PrepTownButton", true, false) as SrpgCommandTag
	_check(not camp_button.visible and prep._back.caption == "返回营地", "营地整备只显示一个返回营地入口")
	_check(not ambience.chatter.playing and not ambience.water.playing, "隐藏营地停止环境音")
	main._on_srpg_action("prep.shop", {})
	main._on_srpg_action("shop.back", {})
	_check(main.srpg_screen_id() == "prep" and not town.visible, "整备中的商店先返回整备")
	main._on_srpg_action("prep.back", {})
	_check(main.srpg_screen_id() == "town" and town.visible, "整备返回营地")
	main.show_srpg("prep")
	_check(camp_button.is_visible_in_tree() and prep._back.caption == "返回沙盘", "战前整备可分别返回营地或沙盘")
	camp_button.pressed.emit()
	_check(main.srpg_screen_id() == "town" and main._town == town and town.visible
		and town.hero.position == Vector2i(3, 1), "战前整备直接返回原营地并保留站位")
	main.show_srpg("worldmap")
	session._last_result = {"result": "win"}
	await main._continue_results(session)
	_check(main.srpg_screen_id() == "town" and town.visible and session.get_last_result().is_empty(), "胜利结算返回营地")
	_check(main._town == town and town.actor == actor and town.hero.position == Vector2i(3, 1), "复用营地、角色及原站位")
	_check(transitions.is_empty() and not loading.is_loading_shown(), "返回已有营地不触发加载遮罩")
	town.interact()
	_check(main.modal_open(), "返回后可以再次交谈")
	if main.modal_open():
		main._modal_layer.get_child(0).close("cancel")
	main.queue_free()
	# 等待音频线程释放最后一次交谈和移动的播放实例。
	await create_timer(0.25).timeout
	quit(1 if failed else 0)

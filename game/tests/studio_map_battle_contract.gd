extends SceneTree

const SNAPSHOT := "user://studio_map_battle_contract.json"


func _initialize() -> void:
	call_deferred("_run")


func _click_button(button: Button) -> void:
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.position = button.get_global_rect().get_center()
	click.pressed = true
	root.push_input(click, true)
	click.pressed = false
	root.push_input(click, true)


func _shows_level(town: Node, expected: int) -> bool:
	var level := town.get_node("EnvironmentControls/Rows/Lantern/WeatherLevel") as HBoxContainer
	var atmosphere: Node3D = town.renderer.atmosphere
	var button := town.get_node("EnvironmentControls/Rows/Row/" + atmosphere.weather) as Button
	return level.visible and atmosphere.weather_level == expected and level.get_node("Slider").value == expected \
		and level.get_node("Caption").text == "%s %d 级" % [button.text, expected]


func _run() -> void:
	if not _check_preview_window():
		push_error("测试窗口尺寸未恢复或未适配小屏幕")
		quit(1)
		return
	CmdArgs._parse_once()
	CmdArgs._args["studio-map-preview"] = {"value": SNAPSHOT, "explicit": true}
	CmdArgs._args["cutscene"] = {"value": "replay", "explicit": true}
	var file := FileAccess.open(SNAPSHOT, FileAccess.WRITE)
	file.store_string(JSON.stringify({
		"name": "场景测试", "mapType": "scene", "rows": ["....", "....", "...."],
		"weather": "fog", "weather_level": 2, "time_of_day": 10,
		"previewStartStep": 1,
		"cutscenes": [
			{"id": "replay", "steps": [{"op": "wait", "seconds": 20}, {"op": "camera", "focus": [1, 1], "seconds": 0}]},
			{"id": "sandstorm", "steps": [{"op": "weather", "mode": "sandstorm", "level": 4}]},
			{"id": "fog", "steps": [{"op": "weather", "mode": "fog"}]},
		],
		"playerUnits": [{"classId": "swordsman", "x": 0, "y": 1}],
		"enemyUnits": [{"classId": "berserker", "x": 3, "y": 1}],
	}))
	file.close()
	var preview = load("res://scenes/Battle.tscn").instantiate()
	root.add_child(preview)
	var town = preview.get_node_or_null("Town")
	if town == null or preview.turn != null or town.turn != null or town.grid.units.size() != 2:
		push_error("含 NPC 的场景应进入自由移动模式")
		quit(1)
		return
	await process_frame
	await process_frame
	if town.is_staging() or town.chapter.get("previewStartStep") != 1:
		push_error("地图剧场未从指定镜头起播")
		quit(1)
		return
	CmdArgs._args.erase("cutscene")
	if town.get_node("EnvironmentControls").visible:
		push_error("漫步调节栏应默认隐藏")
		quit(1)
		return
	_click_button(town.get_node("RightShortcuts/environment"))
	await process_frame
	var controls = town.get_node("EnvironmentControls/Rows/Row")
	var lights := town.get_node("EnvironmentControls/Rows/Lantern") as HBoxContainer
	var level := lights.get_node("WeatherLevel") as HBoxContainer
	var fog_rect: Rect2 = controls.get_node("fog").get_global_rect()
	var environment_ok: bool = controls.get_node("fog").button_pressed and _shows_level(town, 2)
	environment_ok = environment_ok and controls.get_node("Clock").text.ends_with("10:00") and root.get_visible_rect().encloses(controls.get_global_rect())
	_click_button(controls.get_node("clear"))
	await process_frame
	environment_ok = environment_ok and controls.get_node("clear").button_pressed and not level.visible \
		and controls.get_node("fog").get_global_rect() == fog_rect
	var adjusted := {"rain": 2, "snow": 4, "fog": 1, "sandstorm": 5}
	for mode in ["rain", "snow"]:
		_click_button(controls.get_node(mode))
		environment_ok = environment_ok and controls.get_node(mode).button_pressed and _shows_level(town, 3)
		level.get_node("Slider").value = adjusted[mode]
		environment_ok = environment_ok and town._route.is_empty() and _shows_level(town, adjusted[mode])
	controls.get_node("Time").value = 1320
	if not environment_ok or town.renderer.atmosphere.weather != "snow" or town.renderer.atmosphere.night < 0.99 or not controls.get_node("Clock").text.ends_with("22:00"):
		push_error("漫步控件初始状态=%s 区域=%s 视口=%s 天气=%s 夜色=%s 时间=%s" % [
			environment_ok, controls.get_global_rect(), root.get_visible_rect(), town.renderer.atmosphere.weather,
			town.renderer.atmosphere.night, controls.get_node("Clock").text])
		quit(1)
		return
	for mode in ["sandstorm", "fog"]:
		var previous: String = town.renderer.atmosphere.weather
		if not await town.play_cutscene(mode) or town.renderer.atmosphere.weather != mode \
				or not controls.get_node(mode).button_pressed or controls.get_node(previous).button_pressed \
				or not _shows_level(town, 4 if mode == "sandstorm" else 3):
			push_error("剧场切换天气后应同步漫步面板 " + mode)
			quit(1)
			return
		var target_level: int = adjusted[mode]
		level.get_node("Slider").value = target_level
		if not _shows_level(town, target_level):
			push_error("滑条未同步天气等级 " + mode)
			quit(1)
			return
	for mode in ["sandstorm", "rain", "clear", "snow", "fog"]:
		_click_button(controls.get_node(mode))
		var level_ok := not level.visible if mode == "clear" else _shows_level(town, adjusted[mode])
		if not level_ok or town.renderer.atmosphere.weather != mode or not controls.get_node(mode).button_pressed or not town._route.is_empty():
			push_error("天气按钮应分别记住等级且不触发寻路 " + mode)
			quit(1)
			return
	var lamp: OmniLight3D = town._lantern
	var fade := controls.get_node("BuildingFade") as CheckButton
	var defaults := Vector2(lamp.light_energy, lamp.omni_range)
	var fade_ok := fade.button_pressed and bool(town.renderer.building_fade_enabled)
	fade.button_pressed = false
	fade_ok = fade_ok and not town.renderer.building_fade_enabled
	fade.button_pressed = true
	if not fade_ok or not town.renderer.building_fade_enabled or defaults != Vector2(lamp.light_energy, lamp.omni_range):
		push_error("建筑半透明开关应默认开启、独立控制遮挡且不修改灯光")
		quit(1)
		return
	var original_color := lamp.light_color
	lights.get_node("Energy").value = 3.2
	lights.get_node("Range").value = 5.5
	lights.get_node("Color").color_changed.emit(Color.BLUE)
	controls.get_node("Time").value = 720
	var off := not lamp.visible and lamp.light_energy == 0.0
	controls.get_node("Time").value = 1320
	if not off or not lamp.visible or not Vector2(lamp.light_energy, lamp.omni_range).is_equal_approx(Vector2(3.2, 5.5)) or lamp.light_color != Color.BLUE or not root.get_visible_rect().encloses(lights.get_global_rect()):
		push_error("随身灯参数应跨昼夜保留，控件应在视口内")
		quit(1)
		return
	lights.get_node("Reset").pressed.emit()
	if not Vector2(lamp.light_energy, lamp.omni_range).is_equal_approx(defaults) or lamp.light_color != original_color:
		push_error("随身灯重置失败")
		quit(1)
		return
	for sprint in [true, false]:
		var existing := get_processed_tweens()
		var key := InputEventKey.new()
		key.keycode = KEY_D if sprint else KEY_A
		key.shift_pressed = sprint
		key.pressed = true
		# push_input 只分发事件，不会更新 Input 的持续按键状态。
		var hold_speed: bool = sprint and InputMap.has_action("tactics_speed")
		if hold_speed:
			Input.action_press("tactics_speed")
		root.push_input(key, true)
		if hold_speed:
			Input.action_release("tactics_speed")
		key.pressed = false
		root.push_input(key, true)
		var target := Vector2i(1, 1) if sprint else Vector2i(0, 1)
		var duration := UnitSprite3D.STEP_SECONDS * (0.5 if sprint else 1.0)
		# 手动推进本步动画，避免依赖测试机帧率。
		for tween in get_processed_tweens():
			if tween not in existing:
				tween.custom_step(duration - 0.001)
		if not town.moving or town.hero.position != target:
			push_error("Shift 移动未启动或提前结束")
			quit(1)
			return
		for tween in get_processed_tweens():
			if tween not in existing:
				tween.custom_step(0.002)
		if town.moving:
			push_error("移动耗时不符合预期：%s 秒" % duration)
			quit(1)
			return
	preview.queue_free()
	await process_frame

	file = FileAccess.open(SNAPSHOT, FileAccess.WRITE)
	file.store_string(JSON.stringify({
		"name": "地图测试", "rows": ["....", "....", "...."], "weather": "fog", "weather_level": 5,
		"playerUnits": [], "initialRoster": [{"classId": "swordsman", "name": "队长"}],
		"deploymentLimit": 1, "enemyUnits": [{"classId": "berserker", "x": 3, "y": 1}],
		"victory": {"type": "defend_turns", "turns": 3},
	}))
	file.close()
	var battle = load("res://scenes/Battle.tscn").instantiate()
	root.add_child(battle)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SNAPSHOT))
	if battle.turn == null:
		push_error("仅有候补队长时也应进入战斗")
		quit(1)
		return
	await battle.battle_ready
	var ok: bool = battle.grid.units.size() == 2 and battle.chapter.playerUnits[0].name == "队长" \
		and battle.renderer.atmosphere.weather == "fog" and battle.renderer.atmosphere.weather_level == 5 \
		and not battle.renderer.atmosphere.layers.has("Weather") \
		and battle.turn.victory.type == &"defend_turns" and battle.turn.victory.turns == 3 \
		and battle.is_processing_unhandled_input() and battle._save_identity.is_empty()
	if not ok:
		push_error("测试战斗未正确部署、应用胜利条件或启用操作")
	else:
		print("STUDIO_MAP_BATTLE_CONTRACT_OK")
	battle.queue_free()
	await process_frame
	await process_frame
	quit(0 if ok else 1)


func _check_preview_window() -> bool:
	var settings := root.get_node("Settings")
	var path := "user://studio_window_contract.cfg"
	var window := Window.new()
	window.size = Vector2i(1120, 720)
	settings._save_preview_window(window, path)
	window.size = Vector2i(640, 400)
	settings._restore_preview_window(window, Rect2i(0, 0, 1920, 1080), path)
	var restored := window.size == Vector2i(1120, 720)
	var small := Rect2i(50, 40, 960, 660)
	settings._restore_preview_window(window, small, path)
	var fits := small.encloses(Rect2i(window.position, window.size))
	window.mode = Window.MODE_MAXIMIZED
	var size_before := window.size
	settings._restore_preview_window(window, Rect2i(0, 0, 1920, 1080), path)
	var preserved := window.mode == Window.MODE_MAXIMIZED and window.size == size_before
	window.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	return restored and fits and preserved

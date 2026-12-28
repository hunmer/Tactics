extends SceneTree

const Workspace = preload("res://scripts/studio/workspace_scenes.gd")
var failures := 0

func _initialize() -> void:
	_run.call_deferred()


func check(value: bool, message: String) -> void:
	if not value:
		push_error(message)
		failures += 1


func _run() -> void:
	var loaded := Workspace.load_scene("fr_moonbay_freeport")
	if not loaded.ok:
		push_error(loaded.error)
		quit(1)
		return
	var battle = load("res://scenes/Battle.tscn").instantiate()
	battle.chapter = loaded.chapter
	battle._studio_map_preview = true
	root.add_child(battle)
	await process_frame
	var previous := -1
	for i in 4:
		var town = battle.get_node("Town")
		var entering := i % 2 == 0
		var portal: Dictionary = town._portal_at(Vector2i(24, 8) if entering else Vector2i(8, 10))
		if portal.is_empty():
			check(false, "缺少门点")
			break
		var old_grid = town.grid
		town.board.camera.zoom = 3.0
		await process_frame
		check(town.grid == old_grid and not battle._room_transition.busy, "缩放不触发切图")
		var sfx := root.get_node("Sfx")
		sfx._last_play_at.erase(&"spotlight")
		town._enter_portal(portal)
		await process_frame
		var played_at: float = sfx._last_play_at.get(&"spotlight", -1.0)
		check(played_at >= 0.0, "进入门点闭幕时播放聚焦音效")
		var deadline := Time.get_ticks_msec() + 5000
		while Time.get_ticks_msec() < deadline:
			if not battle._room_transition.busy and battle.get_node("Town").grid != old_grid:
				break
			await process_frame
		var next = battle.get_node("Town")
		check(sfx._last_play_at.get(&"spotlight") == played_at, "揭幕不重复播放聚焦音效")
		check(next.grid != old_grid and str(next.chapter.id) == portal.map and next.hero.position == portal.arrival, "独立地图与到达格")
		var style: int = battle._room_transition._style
		check(style in [0, 1, 2] and previous != style and not battle._room_transition.busy, "随机转场完成且连续不重复")
		previous = style
		next.set_lighting_cycle_progress(0.0)
		check(next._sunlight.moon.is_visible_in_tree() != entering and next.renderer.atmosphere.visible != entering, "月光与环境恢复")
		next.set_lighting_cycle_progress(0.5)
		check(next._sunlight.sun.is_visible_in_tree() != entering, "日光随进出室内切换")
		for mode in ["rain", "snow", "fog", "sandstorm"]:
			check(next.get_node("EnvironmentControls/Rows/Row/" + mode).visible != entering, "天气控制随地图切换 " + mode)
			next.set_weather(mode, 4)
			check(next.get_node("EnvironmentControls/Rows/Lantern/WeatherLevel").visible != entering, "仅室外显示天气等级 " + mode)
		if entering:
			check(next.board.camera.environment.background_mode == Environment.BG_COLOR, "室内无远景")
			check(not next.renderer.atmosphere.can_process(), "室内天气停止更新")
	battle.queue_free()
	await process_frame
	print("BUILDING_INTERIOR_VISUAL failures=", failures)
	quit(int(failures > 0))

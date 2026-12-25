extends SceneTree

const Demo = preload("res://tools/house_demo.gd")
const Loader = preload("res://scripts/core/battlefield_loader.gd")
var failures := 0

func _initialize() -> void:
	_run.call_deferred()


func check(value: bool, message: String) -> void:
	if not value:
		push_error(message)
		failures += 1


func _run() -> void:
	var doc := Demo.document()
	var loaded := Loader.load_battlefield_inline(JSON.parse_string(JSON.stringify(doc)))
	if not loaded.ok:
		push_error(loaded.error)
		quit(1)
		return
	var town = load("res://scripts/scenes/campaign_town.gd").new()
	town.chapter = loaded.chapter
	town.studio_preview = true
	root.add_child(town)
	await process_frame
	var router = town._room_transition
	town.board.camera.zoom = 4.0
	await process_frame
	check(town.renderer._terrain_3d.get_prop_block_occlusion_data(Vector2i(5, 3)).size() == 1, "放大仍保留房屋外观")
	check(router.current == town and not town.grid.can_stand(8, 8), "房屋占地不进入室内")
	for cycle in 2:
		for i in (2 if cycle == 0 else 1):
			check(town._start_step(Vector2i.UP), "走向正门")
			await create_timer(0.32).timeout
		await create_timer(0.65).timeout
		var room = router.current
		check(room != town and room.grid != town.grid and room.board.camera.get_world_3d() != town.board.camera.get_world_3d(), "切换到独立地图")
		if room == town:
			break
		check(room.grid.width == 9 and room.grid.height == 6 and room.hero.position == Vector2i(4, 4), "按目标地图尺寸和命名入口落位")
		check(not room._sunlight.sun.visible and not room.renderer.atmosphere.visible and not room.renderer.atmosphere.can_process(), "室内关闭日照和天气")
		check(not room.renderer.atmosphere.get_node("Valley").visible, "室内关闭背景")
		check(room._start_step(Vector2i.DOWN), "走向返回门")
		await create_timer(1.0).timeout
		check(router.current == town and town.hero.position == Vector2i(8, 10) and not router.busy, "原图指定落点恢复")
		check(town.renderer.atmosphere.weather == "rain" and town.renderer.atmosphere.can_process(), "原地图天气恢复")
	town.queue_free()
	await process_frame
	await _campaign_round_trip()
	await _battle_round_trip()
	print("DOOR_MAP failures=", failures)
	quit(0 if failures == 0 else 1)


func _campaign_round_trip() -> void:
	var town = load("res://scripts/scenes/campaign_town.gd").new()
	town.chapter = Loader.load_battlefield_inline(Demo.document()).chapter
	root.add_child(town)
	var router = town._room_transition
	await router.travel(town.chapter.doors[0], town.hero)
	check(router.current != town and not router.current.studio_preview, "冒险房间保留正式交互")
	town.hide()
	check(not router.current.can_process(), "离开冒险页时暂停房间")
	town.show()
	check(router.current.can_process() and not town.can_process(), "只恢复当前地图")
	router.go_back()
	await create_timer(0.7).timeout
	check(router.current == town and town.can_process(), "返回冒险地图")
	town.queue_free()
	await process_frame


func _battle_round_trip() -> void:
	var doc := Demo.document()
	doc.erase("mapType")
	doc.enemyUnits = [{"class": "berserker", "x": 0, "y": 0}]
	var loaded := Loader.load_battlefield_inline(doc)
	if not loaded.ok:
		check(false, loaded.error)
		return
	var battle = load("res://scenes/Battle.tscn").instantiate()
	battle.prepare_prebuilt({"chapter": loaded.chapter})
	root.add_child(battle)
	await process_frame
	await process_frame
	var unit: Dictionary = battle.chapter.playerUnits[0]
	var director = battle.turn_director
	battle._select_unit(unit)
	battle._perform_move(unit, Vector2i(8, 9))
	await create_timer(1.5).timeout
	var router = battle._room_transition
	check(router.current != battle and not battle.can_process(), "手动移动进门后暂停原战斗")
	if router.current != battle:
		router.current._start_step(Vector2i.DOWN)
		await create_timer(1.0).timeout
		check(router.current == battle and unit.position == Vector2i(8, 10), "战棋返回指定格")
		check(battle.turn_director == director and battle.battle_ui.has_open_menu(), "保留原回合并继续行动菜单")
	battle.queue_free()
	await process_frame

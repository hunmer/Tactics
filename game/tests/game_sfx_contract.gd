## tests/game_sfx_contract.gd — Sfx autoload 契约：素材完整性、cue 播放、
## 地形脚步映射、UI 按钮自动挂接。headless 运行：
##   godot --headless --path . --script res://tests/game_sfx_contract.gd
extends SceneTree

const Resolver := preload("res://scripts/studio/seed_content_resolver.gd")

var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _expect(condition: bool, message: String) -> void:
	if condition:
		print("  ok: %s" % message)
	else:
		failures += 1
		printerr("  FAIL: %s" % message)


func _run() -> void:
	var sfx: Node = root.get_node_or_null("/root/Sfx")
	_expect(sfx != null, "Sfx autoload 已注册")
	if sfx == null:
		_finish()
		return

	# 1) 素材完整性：每个 cue 的资源都存在且可加载。
	print("game_sfx_contract: 素材完整性")
	var cues: Dictionary = sfx.CUES
	_expect(cues.size() >= 40, "cue 表共 %d 条（期望 ≥40）" % cues.size())
	for cue in cues:
		var entry: Array = cues[cue]
		var path := "res://assets/audio/sfx/" + String(entry[0])
		_expect(Resolver.exists(path), "素材存在: %s -> %s" % [String(cue), path])
		var stream: AudioStream = Resolver.load_audio(path)
		_expect(stream != null, "可加载: %s" % String(cue))
		if stream != null and String(cue).begins_with("step_"):
			_expect(stream.get_length() > 0.0 and stream.get_length() <= 0.25,
				"脚步应为单次落脚短音: %s" % String(cue))

	# 2) play()：所有 cue 均能成功播放（headless dummy 音频驱动下仍返回 true）。
	print("game_sfx_contract: 播放")
	var all_played := true
	for cue in cues:
		if not sfx.play(cue):
			all_played = false
			printerr("  FAIL: play(%s) 返回 false" % String(cue))
	_expect(all_played, "全部 cue play() 成功")

	# 3) 地形脚步映射（先清节流表，避免与第 2 节播放冲突）。
	print("game_sfx_contract: 脚步映射")
	sfx._last_play_at.clear()
	_expect(sfx.play_step(&"plain") == true, "step plain")
	_expect(sfx.play_step(&"forest") == true, "step forest")
	_expect(sfx.play_step(&"snow") == true, "step snow")
	_expect(sfx.play_step(&"mountain") == true, "step mountain")
	_expect(sfx.play_step(&"water") == true, "step water")
	sfx._last_play_at.clear()
	_expect(sfx.play_step(&"unknown_terrain") == true, "未知地形回退 plain")

	# 4) 世界脚步（Dictionary 形式 CellContext；先清节流表）。
	sfx._last_play_at.clear()
	_expect(sfx.play_world_step({"is_water": true, "biome_id": &"temperate", "landform_id": &""}) == true,
		"world step water")
	_expect(sfx.play_world_step({"is_water": false, "biome_id": &"snow_field", "landform_id": &""}) == true,
		"world step snow")
	sfx._last_play_at.clear()
	_expect(sfx.play_world_step(null) == true, "world step null 回退 plain")

	# 5) UI 按钮自动挂接：node_added 后 pressed/mouse_entered 已连接。
	print("game_sfx_contract: UI 自动挂接")
	var button := Button.new()
	button.name = "ContractTestButton"
	root.add_child(button)
	await process_frame
	await process_frame
	_expect(button.has_meta(sfx.UI_ATTACH_META), "按钮已挂接音效 meta")
	var connected_pressed := false
	var connected_hover := false
	for signal_item in button.pressed.get_connections():
		connected_pressed = true
	for signal_item in button.mouse_entered.get_connections():
		connected_hover = true
	_expect(connected_pressed, "pressed 已连接")
	_expect(connected_hover, "mouse_entered 已连接")
	button.queue_free()

	_test_tactics(sfx)
	_expect(await preload("res://tests/fixtures/sfx_cleanup.gd").release(self), "音频实例已释放")

	_finish()


func _test_tactics(sfx: Node) -> void:
	var overlay := preload("res://scripts/battle/range_overlay.gd").new()
	root.add_child(overlay)
	overlay._parent = overlay
	var path := [Vector2i.ZERO, Vector2i.RIGHT]
	overlay.show_path(path, Color.WHITE)
	var first: float = sfx._pool[sfx._pool_cursor - 1].pitch_scale
	path.append(Vector2i(2, 0))
	overlay.show_path(path, Color.WHITE)
	var second: float = sfx._pool[sfx._pool_cursor - 1].pitch_scale
	_expect(is_equal_approx(first, 1.0) and is_equal_approx(second, pow(2.0, 1.0 / 12)), "路线逐格升调")
	var cursor: int = sfx._pool_cursor
	overlay.show_path(path, Color.WHITE)
	overlay.show_path(path.slice(0, 2), Color.WHITE)
	_expect(sfx._pool_cursor == cursor, "重绘及缩短路线不响")
	overlay.free()

	var room := {"indoor": true, "tile_overrides": {"0,0": {"asset_id": "room_imarble"}}}
	var pitches := {}
	for i in 6:
		sfx._last_play_at.clear()
		sfx.play_map_step(&"plain", room, Vector2i.ZERO)
		pitches[sfx._pool[sfx._pool_cursor - 1].pitch_scale] = true
	_expect(pitches.size() > 1 and sfx._last_play_at.has(&"step_stone"), "大理石脚步随机变调")
	sfx.play_map_step(&"plain", room, Vector2i.RIGHT)
	_expect(sfx._last_play_at.has(&"step_wood"), "默认木地板")

	var battle := load("res://scripts/battle/battle_sfx.gd").new() as Node
	root.add_child(battle)
	battle.setup(GridSystem.new(1, 1, [[&"plain"]]))
	sfx._last_play_at.clear()
	battle.play_impact({hit = true, damage = 0, support_action = true, has_pixel_audio = true})
	battle.play_impact({hit = false, damage = 0, has_pixel_audio = true})
	_expect(not sfx._last_play_at.has(&"shield"), "辅助和闪避不触发格挡")
	battle.play_impact({hit = true, damage = 0, has_pixel_audio = true})
	_expect(sfx._last_play_at.has(&"shield") and not sfx._last_play_at.has(&"zero"), "零伤命中只播盾牌格挡音")
	sfx._last_play_at.clear()
	battle.play_impact({hit = true, damage = 2, weakness = true, has_pixel_audio = true})
	_expect(sfx._last_play_at.has(&"shield"), "弱点击破")
	battle.on_presentation_sound(&"loot")
	_expect(sfx._last_play_at.has(&"ui_chest"), "揭晓战利品")
	battle.free()

	var amb: Node = sfx.ambience
	var old := Node.new()
	_expect(amb.landscape(room) == &"", "室内静音")
	for pair in [[&"plain", &"plain"], [&"forest", &"forest"], [&"water", &"river"], [&"fort", &"castle"]]:
		_expect(amb.landscape({map = [[pair[0]]]}) == pair[1], "地形选轨 %s" % pair[1])
		amb.select(old, pair[1])
		amb._process(2.0)
		_expect(amb._tracks[pair[1]].stream.loop, "循环 %s" % pair[1])
	amb.select(sfx, &"night")
	amb.release(old)
	old.free()
	amb._process(0.7)
	_expect(is_equal_approx(amb._tracks.night.volume_linear, amb.GAIN / 2) and is_equal_approx(amb._tracks.castle.volume_linear, amb.GAIN / 2), "新旧地图交叉淡化")
	amb._process(1.0)
	_expect(amb._tracks.size() == 1 and amb._tracks.has(&"night"), "旧地图释放不影响新地图")
	amb.release(sfx)
	amb._process(2.0)
	_expect(amb._tracks.is_empty(), "离开地图淡出并释放")



func _finish() -> void:
	if failures == 0:
		print("game_sfx_contract: ALL PASS")
	else:
		printerr("game_sfx_contract: %d FAILURES" % failures)
	quit(1 if failures > 0 else 0)

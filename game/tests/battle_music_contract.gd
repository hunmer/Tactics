extends SceneTree

const Music := preload("res://scripts/battle/battle_music.gd")
const Player := preload("res://scripts/audio/game_bgm.gd")
const Overlay := preload("res://scripts/battle/story_captions_overlay.gd")
const Loader := preload("res://scripts/story/story_captions_loader.gd")
const Bindings := preload("res://scripts/story/story_bindings.gd")

var failures: Array[String] = []


func _initialize() -> void:
	_run.call_deferred()


func _expect(value: bool, label: String) -> void:
	if not value:
		failures.append(label)


func _run() -> void:
	_check_tracks()
	_check_selection()
	await _check_player(root.get_node("Bgm"))
	_check_test_music(root.get_node("Bgm"))
	for label in failures:
		push_error(label)
	if failures.is_empty():
		print("BATTLE_MUSIC_CONTRACT_OK")
	quit(0 if failures.is_empty() else 1)


func _check_tracks() -> void:
	var archive := ProjectSettings.globalize_path("res://../game-archive").simplify_path()
	var files: Array = Bindings.load_bindings().bindings.values()
	files.append({"captions_file": "ch16_epilogue_endings.json"})
	var scenes := 0
	var tracks := {}
	for binding: Dictionary in files:
		var loaded := Loader.load_for_binding(binding, archive)
		_expect(loaded.ok, binding.captions_file)
		if not loaded.ok:
			continue
		for scene: Dictionary in loaded.captions.scenes:
			scenes += 1
			var track := Player.story_track(scene.bgm)
			_expect(not track.is_empty(), scene.id)
			tracks[track] = true
	_expect(scenes == 84, "应覆盖全部 84 幕，实际 %d" % scenes)
	for track in ["bgm_battle_player_adv", "bgm_battle_player_dis", "bgm_battle_enemy",
			"bgm_battle_boss", "bgm_result_victory", "bgm_result_defeat"]:
		tracks[track] = true
	for track: String in tracks:
		var stream := Player.Resolver.load_audio(Player.TRACK_PATH % track)
		_expect(stream is AudioStreamMP3 and stream.get_length() > 0.0, "音频可解码 " + track)


func _check_selection() -> void:
	var hero := {"faction": &"player", "hp": 10, "stats": {"hp": 40}, "isDead": false}
	var boss := {"faction": &"enemy", "is_boss": true, "isDead": false}
	var chapter := {"playerUnits": [hero], "enemyUnits": [boss]}
	_expect(Music.track(chapter, "ch05", &"enemy") == "bgm_battle_player_adv", "25% 血量、前五章敌方不切曲")
	_expect(Music.track(chapter, "ch12a", &"enemy") == "bgm_battle_enemy", "后期敌方曲")
	hero.hp = 9
	_expect(Music.track(chapter, "ch05", &"player") == "bgm_battle_player_dis", "一人危急")
	hero.hp = 40
	chapter.playerUnits.append(hero.duplicate())
	for i in 3:
		chapter.playerUnits.append({"hp": 0, "isDead": true})
	_expect(Music.track(chapter, "ch07", &"player") == "bgm_battle_player_adv", "恰好存活四成")
	hero.isDead = true
	_expect(Music.track(chapter, "ch07", &"player") == "bgm_battle_player_dis", "不足四成")
	_expect(not Music.engage(boss, [boss]), "友军治疗不算接战")
	_expect(Music.engage(boss, [chapter.playerUnits[1]]), "首领主动接战")
	_expect(not Music.engage(chapter.playerUnits[1], [boss]), "首领接战只标记一次")
	_expect(Music.track(chapter.duplicate(true), "ch07", &"enemy") == "bgm_battle_boss", "快照保留首领接战")
	var foes := [{"is_boss": true, "faction": &"enemy", "isDead": false},
		{"is_boss": true, "faction": &"enemy", "isDead": false}]
	chapter.enemyUnits = foes
	Music.engage(chapter.playerUnits[1], foes)
	foes[0].isDead = true
	_expect(Music.track(chapter, "ch07", &"player") == "bgm_battle_boss", "范围技同时接战多名首领")
	_expect(Music.track(chapter, "ch07", &"player", &"win") == "bgm_result_victory", "胜利曲")
	_expect(Music.track(chapter, "ch07", &"player", &"lose") == "bgm_result_defeat", "败北曲")
	chapter.bgm = "bgm_map"
	_expect(Music.track(chapter, "ch07", &"enemy") == "bgm_map", "地图指定曲优先")


func _check_player(bgm: Player) -> void:
	var expected_db := -16.0 if CmdArgs.has_flag("story-flow-preview") else Player.VOLUME_DB
	_expect(is_equal_approx(bgm.volume_db, expected_db), "启动音量符合试玩或正式游戏设置")
	var original := bgm.capture()
	var tail := bgm.get_node("FadingOut") as AudioStreamPlayer
	_expect(bgm.switch_track("bgm_battle_player_adv", true, true), "战斗曲可播放")
	await create_timer(Player.FADE_SECONDS + 0.1).timeout
	_expect(is_equal_approx(bgm.volume_db, -16.0), "战棋地图音乐音量")
	bgm.seek(5.0)
	await process_frame
	var battle := bgm.capture()
	bgm.switch_track("bgm_battle_player_adv", true, true)
	_expect(bgm.stream == battle.stream and bgm.get_playback_position() >= 4.9, "同曲不重播")
	bgm.switch_track("bgm_story_choice")
	await create_timer(0.08).timeout
	bgm.restore(battle)
	_expect(bgm.stream == battle.stream and tail.stream != bgm.stream and bgm.volume_linear > 0.0,
		"淡化中跳幕，原曲接续且不重叠播放")
	var act := Overlay.new()
	root.add_child(act)
	act._swap_bgm("bgm_ending_broken_vein")
	_expect(bgm.track_id == "bgm_end_severed_ley" and not bgm.stream.loop, "结局不循环")
	_expect(tail.playing and tail.stream == battle.stream and tail.bus == bgm.bus, "进入幕时原曲淡出")
	await create_timer(Player.FADE_SECONDS + 0.1).timeout
	_expect(not tail.playing and tail.stream == null and is_equal_approx(bgm.volume_db, expected_db), "淡出释放并保持目标音量")
	act.stop()
	await create_timer(Player.FADE_SECONDS + 0.1).timeout
	_expect(is_equal_approx(bgm.volume_db, -16.0), "幕毕恢复地图音乐音量")
	_expect(bgm.stream == battle.stream and bgm.get_playback_position() >= 4.9, "幕毕恢复原曲进度")
	bgm.switch_track("bgm_battle_boss")
	bgm.switch_track("bgm_result_defeat")
	await create_timer(Player.FADE_SECONDS + 0.1).timeout
	_expect(bgm.track_id == "bgm_result_defeat" and not tail.playing and not bgm.stream.loop, "快速切曲仅留最后一首")
	bgm.stream_paused = true
	var paused := bgm.capture()
	bgm.switch_track("bgm_story_bond")
	_expect(bgm.playing and not bgm.stream_paused, "剧情可暂时代替已暂停的菜单曲")
	bgm.restore(paused)
	_expect(bgm.stream_paused and bgm.stream == paused.stream, "保留进入剧情前的暂停状态")
	bgm.stream_paused = false
	_expect(bgm.playing, "剧情结束后可继续播放菜单曲")
	var last_playback: WeakRef = weakref(bgm.get_stream_playback())
	bgm.restore(original)
	_expect(bgm.stream == original.stream and bgm.playing == original.playing, "退出后恢复原状态")
	var deadline := Time.get_ticks_msec() + 1000
	while last_playback.get_ref() != null and Time.get_ticks_msec() < deadline:
		await process_frame
	_expect(last_playback.get_ref() == null, "混音线程已释放停止的曲目")


func _check_test_music(bgm: Player) -> void:
	for path in ["res://scenes/test/PrepPreview.tscn", "tests/live_visual_probe.tscn", "res://ui/layouts/frame.tscn",
			ProjectSettings.globalize_path("res://scenes/test/LayoutPreview.tscn")]:
		_expect(Player._test_launch([path]), "测试场景默认静音 " + path)
	if CmdArgs.has_flag("story-flow-preview"):
		_expect(not bgm._test_muted, "网页试玩允许播放音乐")
	else:
		_expect(not Player._test_launch(["res://scenes/Campaign.tscn"]), "正常启动保留音乐")
	var original := bgm.capture()
	bgm._test_muted = true
	bgm.switch_track("bgm_battle_player_adv", true, true)
	var battle := bgm.capture()
	bgm.switch_track("bgm_story_choice")
	bgm.restore(battle)
	_expect(bgm.track_id == battle.id and not bgm.has_stream_playback() and not bgm._tail.playing, "测试切曲及恢复均不播放")
	bgm._test_muted = false
	bgm.switch_track("bgm_battle_player_adv", true, true)
	_expect(bgm.playing, "允许测试音乐时能播放")
	bgm.restore(original)

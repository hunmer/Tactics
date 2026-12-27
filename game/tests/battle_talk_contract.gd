extends SceneTree

const ArchivePaths := preload("res://scripts/studio/archive_paths.gd")
const Talk := preload("res://scripts/battle/battle_talk.gd")
const Resolver := preload("res://scripts/studio/seed_content_resolver.gd")
var failures := 0
var clips := {}


func _initialize() -> void:
	_run.call_deferred()


func _check(value: bool, message: String) -> void:
	if not value:
		failures += 1
		push_error(message)


func _check_lines(value: Variant) -> void:
	if value is Array:
		for entry in value:
			_check_lines(entry)
	elif value is Dictionary:
		if value.has("clip"):
			var key: String = value.clip
			_check(not clips.has(key) and not value.text.is_empty() and not value.ja.is_empty(), key)
			clips[key] = true
			var stream := Resolver.load_audio(Talk.VOICE_DIR + key + ".ogg")
			_check(stream != null and stream.get_length() > 0.2, "无法解码 " + key)
		else:
			for entry in value.values():
				_check_lines(entry)


func _unit(id: String, side: StringName, pos: Vector2i) -> Dictionary:
	var u := UnitFactory.create_random_unit(StringName(id), id, side, 1, pos, ProfessionData.get_profession(&"swordsman"))
	u.characterId = id
	return u


func _run() -> void:
	var talk := Talk.new()
	_check_lines(talk.data)
	_check(clips.size() == 92, "台词数量")
	var codes := ["ch05", "ch01", "ch03", "ch08", "ch06", "ch07", "ch04", "ch10", "ch15a", "ch15a", "ch15b"]
	for i in codes.size():
		var rule: Dictionary = talk.data.duels[i]
		var a := _unit(rule.pair[0], &"player", Vector2i.ZERO)
		var b := _unit(rule.pair[1], &"enemy", Vector2i.RIGHT)
		talk.setup({}, codes[i])
		var entries := talk.duel(b, a)
		_check(entries.size() == rule.lines.size(), "对决 " + str(rule.pair))
		for j in entries.size():
			_check(talk.role(entries[j].unit) == rule.lines[j].speaker, "说话人 " + entries[j].clip)
	var hero := _unit("hero", &"player", Vector2i.ZERO)
	var friend := _unit("best_friend", &"player", Vector2i.DOWN)
	var officer := _unit("knight_officer", &"player", Vector2i.RIGHT)
	var enemy := _unit("imperial_friend", &"enemy", Vector2i.ONE)
	var chapter := {playerUnits = [hero, officer, friend], enemyUnits = [enemy]}
	talk.setup(chapter, "ch01")
	var duel := talk.duel(enemy, hero)
	_check(duel.size() == 4 and duel[0].unit == enemy and talk.duel(hero, enemy).is_empty(), "先手互换不重复")
	talk.setup(chapter.duplicate(true), "ch01")
	_check(talk.duel(hero, enemy).is_empty(), "读档保留已播放记录")
	talk.setup(chapter, "ch02")
	_check(talk.duel(friend, enemy).is_empty(), "章回限制")
	hero.stats.hp = 100
	hero.hp = 30
	_check(talk.low(hero).is_empty(), "三成不触发")
	hero.hp = 29
	_check(talk.low(hero).size() == 1 and talk.low(hero).is_empty(), "低于三成一次")
	hero.isDead = true
	_check(talk.fallen(hero)[1].unit == friend, "按原稿顺序回应")
	friend.isDead = true
	_check(talk.fallen(hero)[1].unit == officer, "跳过已阵亡者")
	friend.isDead = false
	talk.setup(chapter, "ch10", ["allow_convoy"])
	_check(talk.options(friend, [enemy], 1).is_empty(), "车队章节不提前招降")
	talk.setup(chapter, "ch11", ["intercept_convoy"])
	_check(talk.options(friend, [enemy], 1).is_empty(), "截停车队无法招募")
	talk.setup(chapter, "ch11", ["allow_convoy", "intercept_convoy"])
	_check(talk.options(friend, [enemy], 1).is_empty(), "冲突记录不开放旧友招降")
	talk.setup(chapter, "ch11", ["allow_convoy"])
	_check(talk.options(friend, [enemy], 1).size() == 1, "放行后由挚友招募")
	var scout := _unit("pegasus", &"player", Vector2i.DOWN)
	enemy.characterId = "young_crusader"
	talk.setup(chapter, "ch12a")
	_check(talk.options(scout, [enemy], 1).is_empty(), "路线 A")
	talk.setup(chapter, "ch12b", ["route_a_crush_empire"])
	_check(talk.options(scout, [enemy], 1).is_empty(), "分支选择冲突时不放行")
	talk.setup(chapter, "ch12b", ["route_b_crush_theocracy"])
	_check(talk.options(scout, [enemy], 1).size() == 1, "路线 B")
	_check(talk.options(scout, [], 1).is_empty(), "射程外不招募")
	enemy.name = "帝国降将"
	enemy.erase("characterId")
	hero.isDead = false
	talk.setup(chapter, "ch07")
	var grid := GridSystem.new(2, 1, [[&"plain", &"plain"]])
	grid.place_unit(enemy, 1, 0)
	enemy.gold_drop = 100
	talk.resolve(talk.options(hero, [enemy], 1)[0], grid)
	_check(BattleActionResolver.dropped_gold([enemy]) == 0, "劝降没有击杀奖励")
	_check(enemy.surrendered and enemy.faction == &"enemy" and not grid.units.has(enemy.id), "只劝降")
	_campaign_targets()
	await _menu()
	_check(await preload("res://tests/fixtures/sfx_cleanup.gd").release(self), "退出前释放音效播放实例")
	if failures == 0:
		print("BATTLE_TALK_CONTRACT_OK")
	quit(0 if failures == 0 else 1)


func _menu() -> void:
	var actor := _unit("hero", &"player", Vector2i.ZERO)
	actor.attackRange = [2, 2]
	var thief := _unit("thief", &"enemy", Vector2i(2, 0))
	var chapter := {
		id = "talk_contract", name = "第六章", width = 4, height = 2,
		map = [[&"plain", &"plain", &"plain", &"plain"], [&"plain", &"plain", &"plain", &"plain"]],
		playerUnits = [actor, _unit("priest", &"player", Vector2i.DOWN)],
		enemyUnits = [thief, _unit("oligarch", &"enemy", Vector2i(3, 1))],
	}
	root.get_node("SceneArgs").battle_args = {chapter = chapter, hosting = false}
	var battle = load("res://scenes/Battle.tscn").instantiate()
	root.add_child(battle)
	await battle.battle_ready
	var camera: Camera3D = battle.board.camera
	var original: Vector3 = camera.focus_position
	var flow: Node = battle._story_flow
	var hud_visible: bool = flow.begin_dialogue()
	flow.focus_speaker("alias", {"name": "priest"})
	await create_timer(battle.HandoffFlow.FOCUS_DURATION + 0.08).timeout
	var priest: UnitSprite3D = battle._unit_sprites[&"priest"]
	_check(camera.focus_position.is_equal_approx(priest.global_position), "对白按称谓定位角色")
	flow.focus_speaker("narrator", {"name": "hero"})
	flow.focus_speaker("absent", {})
	_check(flow._speaker == priest, "旁白与缺席角色不切换镜头")
	flow.end_dialogue(hud_visible)
	battle.battle_ui.open_unit_menu(actor, actor.position, actor.position)
	_check(battle.battle_ui.menu_container.find_child("BattleActionTalk", true, false) == null, "第 1 回合内闸未落")
	battle.battle_ui.close_menu()
	battle.turn.turn_number = 2
	battle._refresh_map_markers()
	var mark = battle._unit_sprites[thief.id]._hp_bar.get_node_or_null("RecruitMark")
	_check(mark != null and mark.visible, "第 2 回合出现招降气泡")
	_check(flow.talk_options(actor, battle.battle_ui.attack_targets_for(actor, Vector2i.RIGHT)).is_empty(), "最小射程内没有招降")
	battle.battle_ui.open_unit_menu(actor, actor.position, actor.position)
	var button = battle.battle_ui.menu_container.find_child("BattleActionTalk", true, false)
	_check(button != null and button.text.begins_with("招降"), "非相邻射程招降菜单")
	if button != null:
		var ally: UnitSprite3D = battle._unit_sprites[chapter.playerUnits[1].id]
		ally.set_persistent_bar_visible(false)
		button.pressed.emit()
		for line in battle._story_flow.talk.data.recruit[0].lines:
			await process_frame
			for sprite: UnitSprite3D in battle._unit_sprites.values():
				sprite.update_state()
				_check(not sprite._hp_bar.visible, "交谈期间刷新单位仍隐藏血条 " + line.clip)
			var view = battle._story_flow.retreat_view
			_check(view != null and view._text.text == line.text and battle._sfx._reaction_voice.playing, "同步字幕与音频 " + line.clip)
			if view == null:
				break
			await create_timer(battle.HandoffFlow.FOCUS_DURATION + 0.08).timeout
			var speaker: UnitSprite3D = battle._unit_sprites[StringName(line.speaker)]
			_check(camera.focus_position.is_equal_approx(speaker.global_position), "镜头跟随发言人 " + line.speaker)
			view._advance.pressed.emit()
		await process_frame
		_check(camera.focus_position.is_equal_approx(original), "交谈结束后还原战场镜头")
		for sprite: UnitSprite3D in battle._unit_sprites.values():
			_check(sprite._hp_bar.visible == (sprite != ally), "交谈后保留各单位原有血条设置")
		_check(actor.hasActed and thief.hasActed and thief.faction == &"player" and thief in chapter.playerUnits and thief not in chapter.enemyUnits, "交谈后转为友军")
		_check(mark != null and not mark.visible, "入队后收起标记")
		battle._rewind_player_action(0)
		_check(thief.faction == &"enemy" and chapter.enemyUnits.front() == thief and thief not in chapter.playerUnits, "回溯恢复阵营")
	battle.queue_free()
	await process_frame


func _campaign_targets() -> void:
	const Loader := preload("res://scripts/core/battlefield_loader.gd")
	const Recruitment := preload("res://scripts/campaign/campaign_recruitment.gd")
	const Settlement := preload("res://scripts/campaign/campaign_settlement.gd")
	const Codec := preload("res://scripts/campaign/campaign_profile_codec.gd")
	var folder := ArchivePaths.data_root().path_join("projects/%s" % ArchivePaths.BUILTIN_PROJECT_ID)
	var board: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(folder.path_join("story.json"))).document
	var talk := Talk.new()
	var scenes := {}
	for file in DirAccess.get_files_at(folder.path_join("story/captions")):
		if not file.ends_with(".json"):
			continue
		var parsed := StoryCaptions.parse_text(FileAccess.get_file_as_string(folder.path_join("story/captions").path_join(file)))
		if not parsed.ok:
			continue
		for scene: Dictionary in parsed.captions.scenes:
			scenes[scene.id] = parsed.captions
			if not StoryCaptions.RECRUIT_LINES.has(scene.id):
				continue
			var rule: Array = StoryCaptions.RECRUIT_LINES[scene.id]
			var fallback := StoryCaptions.for_party(scene, [])
			_check(not fallback.lines.any(func(l): return l.speaker == rule[1]), scene.id + " 未入队替代台词")
			_check(fallback.lines.all(func(l): return parsed.captions.speakers.has(l.speaker)), scene.id + " 替代说话人")
			_check(is_same(StoryCaptions.for_party(scene, [rule[0]]), scene), scene.id + " 已入队保留原稿")
	for id: String in StoryCaptions.RECRUIT_LINES:
		_check(scenes.has(id), id + " 原稿已解析")
	for rule: Dictionary in talk.data.recruit:
		var code: String = "ch" + rule.chapters
		var group: Dictionary = board.flows.filter(func(f): return f.id == code).front()
		var map_id: String = group.nodes.filter(func(n): return n.kind == "map").front().refId
		var path := folder.path_join("maps").path_join(map_id)
		var doc: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path.path_join("info.json"))).document
		doc.merge(JSON.parse_string(FileAccess.get_file_as_string(path.path_join("blocks.json"))), true)
		var loaded := Loader.load_battlefield_inline(doc)
		_check(loaded.ok, code + str(loaded.get("error", "")))
		if not loaded.ok:
			continue
		var party := CampaignRoster.build_initial_from_chapter(loaded.chapter)
		for preset in ["", "squire", "regular", "hero", "legend"]:
			var deployed := CampaignRoster.deploy(loaded.chapter, party.roster, [], [], preset)
			_check(deployed.ok, code + preset + str(deployed.get("error", "")))
			if not deployed.ok:
				continue
			var scene: Dictionary = deployed.chapter
			talk.setup(scene, code, ["allow_convoy", "route_b_crush_theocracy"])
			var actors: Array = scene.playerUnits.filter(func(u): return talk.role(u) == rule.actor)
			var targets: Array = scene.enemyUnits.filter(func(u): return talk.role(u) == rule.target)
			_check(actors.size() == 1 and targets.size() == 1, code + preset + " 专属双方都在场")
			if actors.is_empty() or targets.is_empty():
				continue
			for ally: Dictionary in scene.playerUnits:
				_check(talk.options(ally, targets, 2).size() == int(ally == actors[0]), code + preset + " 专属招降")
			if preset != "":
				continue
			var grid := GridSystem.new(scene.width, scene.height, scene.map)
			var missed := {roster = party.roster, recruitment = {}}
			_check(Recruitment.settle_recruits(missed, scene, party.roster, false).receipts.is_empty(), code + " 未招降就不入队")
			grid.place_unit(targets[0], targets[0].position.x, targets[0].position.y)
			talk.resolve(talk.options(actors[0], targets, 2)[0], grid)
			if rule.target == "captive_general":
				var turn := TurnManager.new(scene.playerUnits + scene.enemyUnits, grid)
				turn.victory = scene.victory
				_check(turn.check_victory(scene.enemyUnits) == &"win", "劝降直接完成首领目标")
				var scheduler := preload("res://scripts/battle/story_act_scheduler.gd").new(scenes.ch07_mid_capture)
				var capture := StoryCaptions.for_party(scheduler.boss_state_act(false, targets[0].isDead), [], true)
				_check(capture.lines[0].text.contains("放下武器") and scheduler.post_battle_act().id == "ch07_choice_captive", "投降仍触发战后审判")
				continue
			var restored: Dictionary = BattleSaveCodec.decode(BattleSaveCodec.encode(scene))
			_check(BattleSaveCodec.validate_chapter(restored).is_empty(), code + " 招降后可续战")
			var original := {id = "recruit", name = "招降", gold = 0, completed_levels = [], story_cursor = {},
				roster = party.roster.duplicate(true), inventory = [], carry_templates = party.templates.duplicate(true), recruitment = {}}
			var lost := restored.duplicate(true)
			lost.playerUnits.back().isDead = true
			var permanent := original.duplicate(true)
			_check(Recruitment.settle_recruits(permanent, lost, party.roster, true).receipts.is_empty() and permanent.recruitment.has(targets[0].name), code + " 永久阵亡不发人")
			var retry := CampaignRoster.deploy(loaded.chapter, permanent.roster, [], [], "", [], false, permanent.recruitment.keys())
			_check(retry.ok and not retry.chapter.enemyUnits.any(func(u): return u.name == targets[0].name), code + " 重打不复活阵亡者")
			var settlement := Settlement.new(original, {snapshot = original.duplicate(true)}, {})
			var win := settlement.prepare_win("recruit", code, restored)
			_check(win.ok and win.receipt.recruits.size() == 1 and win.staged.roster.back().name == targets[0].name, code + " 正式入队")
			_check(original.roster.size() == party.roster.size() and original.recruitment.is_empty(), code + " 结算前不改原档")
			if not win.ok:
				continue
			var saved := Codec.capture(win.staged)
			var restored_profile := Codec.restore(saved.get("record", {}))
			_check(saved.ok and restored_profile.ok, code + " 招降名单存档 " + str(saved.get("error", "")) + str(restored_profile.get("error", "")))
			if not restored_profile.ok:
				continue
			var state: Dictionary = restored_profile.state
			_check(Recruitment.settle_recruits(state, restored, party.roster, false).receipts.is_empty(), code + " 不重复入队")
			var replay := CampaignRoster.deploy(loaded.chapter, state.roster, [], [])
			_check(replay.ok and not replay.chapter.enemyUnits.any(func(u): return u.name == targets[0].name), code + " 重打不重复出场")

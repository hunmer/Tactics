extends SceneTree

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
	talk.setup(chapter, "ch10")
	var refused: Dictionary = talk.options(friend, false)[0]
	_check(not refused.success and refused.entries[0].line == talk.data.failure.text, "截停车队无法招募")
	_check(talk.options(friend, true)[0].success, "放行后可以招募")
	var scout := _unit("pegasus", &"player", Vector2i.DOWN)
	enemy.characterId = "young_crusader"
	talk.setup(chapter, "ch12a")
	_check(talk.options(scout, true).is_empty(), "路线 A")
	talk.setup(chapter, "ch12b")
	_check(talk.options(scout, true).size() == 1, "路线 B")
	enemy.position = Vector2i.RIGHT
	_check(talk.options(scout, true).is_empty(), "对角不相邻")
	enemy.name = "帝国降将"
	enemy.erase("characterId")
	hero.isDead = false
	talk.setup(chapter, "ch07")
	var grid := GridSystem.new(2, 1, [[&"plain", &"plain"]])
	grid.place_unit(enemy, 1, 0)
	enemy.gold_drop = 100
	talk.resolve(talk.options(hero, false)[0], grid)
	_check(BattleActionResolver.dropped_gold([enemy]) == 0, "劝降没有击杀奖励")
	_check(enemy.surrendered and enemy.faction == &"enemy" and not grid.units.has(enemy.id), "只劝降")
	await _menu()
	_check(await preload("res://tests/fixtures/sfx_cleanup.gd").release(self), "退出前释放音效播放实例")
	if failures == 0:
		print("BATTLE_TALK_CONTRACT_OK")
	quit(0 if failures == 0 else 1)


func _menu() -> void:
	var actor := _unit("hero", &"player", Vector2i.ZERO)
	var thief := _unit("thief", &"enemy", Vector2i.RIGHT)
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
	battle.battle_ui.open_unit_menu(actor, actor.position, actor.position)
	var button = battle.battle_ui.menu_container.find_child("BattleActionTalk", true, false)
	_check(button != null, "交谈菜单")
	if button != null:
		button.pressed.emit()
		for line in battle._story_flow.talk.data.recruit[0].lines:
			await process_frame
			var view = battle._story_flow.retreat_view
			_check(view != null and view._text.text == line.text and battle._sfx._reaction_voice.playing, "同步字幕与音频 " + line.clip)
			if view == null:
				break
			view._advance.pressed.emit()
		await process_frame
		_check(actor.hasActed and thief.hasActed and thief.faction == &"player" and thief in chapter.playerUnits and thief not in chapter.enemyUnits, "交谈后转为友军")
		battle._rewind_player_action(0)
		_check(thief.faction == &"enemy" and chapter.enemyUnits.front() == thief and thief not in chapter.playerUnits, "回溯恢复阵营")
	battle.queue_free()
	await process_frame

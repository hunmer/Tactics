## 内置战场逐幕接入正式剧情调度和剧场播放器。只加速镜头和对白，不跳过走位指令。
extends SceneTree

const IsoProjection := preload("res://scripts/iso/iso_projection_3d.gd")
const Workspace := preload("res://scripts/studio/workspace_scenes.gd")
const Loader := preload("res://scripts/core/battlefield_loader.gd")
const Player := preload("res://scripts/story/cutscene_player.gd")
const Bindings := preload("res://scripts/story/story_bindings.gd")
const PROJECT := "../game-archive/game_data/projects/" + Bindings.DEFAULT_PROJECT_ID
const STAGES := ["ch01", "ch02", "ch03", "ch04", "ch05", "ch06", "ch07", "ch09", "ch10", "ch12a"]

var failures := 0
var staged := 0
var choices := 0
var walked: Array[String] = []
var tracked: Array[String] = []


## 隔离战役存档。提供工作台原始章回，由 BattleStoryFlow 按正式路径解析。
class Source:
	extends Node
	var document: Dictionary
	var level: Dictionary = {}

	func campaign_opening() -> Dictionary:
		var stages := {}
		for cut: Dictionary in level.get("cutscenes", []):
			stages[cut.captions.scene] = {"level": level.id, "cutscene": cut.id}
		return {"chapters": [document], "stages": stages}

	func load_scene_map(id: String) -> Dictionary:
		return Loader.load_battlefield_inline(level.duplicate(true)) if level.get("id") == id else {}


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, msg: String) -> void:
	if not ok:
		failures += 1
		push_error(msg)


func _project_path(path: String) -> String:
	return ProjectSettings.globalize_path("res://").path_join(PROJECT).path_join(path).simplify_path()


func _read(path: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(_project_path(path)))


func _run() -> void:
	var flows: Array = _read("story.json").document.flows
	for flow: Dictionary in flows:
		if flow.id not in STAGES:
			continue
		for node: Dictionary in flow.nodes:
			if node.kind == "map":
				await _map(flow.id, node.refId)
	_check(staged == 20 and choices == 1, "主线应有 20 幕走战场演出，1 幕选项保留对话框")
	# 编辑器默认编队中，开场挚友与 12A 精灵已在最近可达圈，第七章主角被四邻围住。
	# 其余五幕有可达路线，必须观察到棋子实际位移。第九章的目标四邻已满，需走到外圈。
	for id in ["ch01_mid_old_friend", "ch03_pre_pegasus_join", "ch03_mid_young_paladin",
			"ch03_post_battle", "ch09_pre_battle"]:
		_check(id in walked, id + " 应有演员完成走位")
		_check(id in tracked, id + " 应在走位途中跟拍演员")
	print("战场演出 %d，选项对话 %d，发生位移 %s" % [staged, choices, walked])
	if not failures:
		print("BATTLE_STORY_STAGES_CONTRACT_OK")
	quit(0 if not failures else 1)


func _map(id: String, map_id: String) -> void:
	var path := "maps/" + map_id + "/"
	var doc := Workspace.read_document(_project_path(path))
	var loaded := Loader.load_battlefield_inline(doc)
	if loaded.ok and id == "ch01":
		loaded = Loader.select_formation(loaded.chapter, "regular")
	if loaded.ok:
		var chapter: Dictionary = loaded.chapter
		var party := CampaignRoster.build_initial_from_chapter(chapter)
		loaded = CampaignRoster.deploy(chapter, party.roster, party.inventory, party.templates) if party.ok else party
	_check(loaded.ok, "%s 出场失败 %s" % [id, loaded.get("error", "")])
	if not loaded.ok:
		return
	var battle: Node = load("res://scenes/Battle.tscn").instantiate()
	root.get_node("SceneArgs").battle_args = {"chapter": loaded.chapter, "hosting": false, "return_to": ""}
	root.add_child(battle)
	await battle.battle_ready
	var flow: Node = battle._story_flow
	var source := Source.new()
	battle.add_child(source)
	source.document = _read("story/captions/" + Bindings.load_bindings().bindings[id].captions_file)
	if id == "ch06":
		var folder := "maps/1f6a0c52-7b0e-4d0a-9c1e-5a3d00c0a106/"
		source.level = Workspace.read_document(_project_path(folder))
	flow._session_override = source
	flow.setup_captions(battle.chapter, "contract")
	_check(flow.chapter_code() == id, id + " 章回绑定")
	if id == "ch06":
		await flow.turn_act(2)
		_check(not flow.dialogue_active(), "内闸落下时等待玩家招降")
		var hero: Dictionary = battle.chapter.playerUnits.front()
		var options: Array = flow.talk.options(hero, battle.chapter.enemyUnits, 2)
		_check(options.size() == 1, "第 2 回合能招降窃贼")
		if not options.is_empty():
			flow.talk.resolve(options[0], battle.grid)
			await _vault(battle, 2, options[0].scene)
		await _vault(battle, 5, "ch06_mid_vault_breach")
	for scene: Dictionary in battle.chapter.get("cutscenes", []):
		if scene.get("captions", {}).get("chapter") == id:
			await _play(battle, scene)
	battle.queue_free()
	await process_frame


func _vault(battle: Node, turn: int, id: String) -> void:
	var flow: Node = battle._story_flow
	var occupied: Array = battle.grid.cell_to_unit.duplicate(true)
	var mode: int = battle.mode
	var visible: bool = battle.battle_ui.visible
	var focus: Vector3 = battle.board.camera.focus_position
	if turn == 2:
		flow.event_act(id)
	else:
		flow.turn_act(turn)
	var overlay: Node = flow._active_act
	_check(overlay != null and overlay.staged and overlay._scene.id == id and not battle.battle_ui.visible, id + " 战中切入")
	if overlay == null:
		return
	var world := overlay.get_node_or_null("StoryStage/World") as SubViewport
	_check(world != null and world.own_world_3d and world.get_child(0).is_staging(), id + " 独立舞台演出")
	overlay._on_action("dialogue.skip", {})
	for frame in 60:
		await process_frame
		if not flow.dialogue_active():
			break
	_check(not flow.dialogue_active() and battle.mode == mode and battle.battle_ui.visible == visible, id + " 跳过后恢复操作")
	_check(occupied == battle.grid.cell_to_unit and focus == battle.board.camera.focus_position, id + " 战局与镜头不变")
	flow.turn_act(turn)
	_check(not flow.dialogue_active(), id + " 不重复触发")


func _play(battle: Node, scene: Dictionary) -> void:
	var flow: Node = battle._story_flow
	var id: String = scene.captions.scene
	var surrender := {}
	if id == "ch07_mid_capture":
		var options: Array = flow.talk.options(battle.chapter.playerUnits.front(), battle.chapter.enemyUnits, 1)
		_check(options.size() == 1, "降将在场可劝降")
		if not options.is_empty():
			surrender = options[0]
		# 此次未招降窃贼，核对副官替代与生擒镜头。
		battle.chapter.playerUnits = battle.chapter.playerUnits.filter(func(u): return flow.talk.role(u) != "thief")
	if id == "ch01_mid_old_friend":
		var friend := func(u): return flow.talk.role(u) == "imperial_friend"
		_check(battle.chapter.enemyUnits.filter(friend).size() == 1, "正常难度开局帝国旧友在场")
		_check(not ReinforcementSpawner.pending_units(battle.chapter).any(friend), "旧友不再重复增援")
	if id == "ch01_post_battle":
		_check(ReinforcementSpawner.spawn_due(battle.chapter, battle.grid, battle.turn, 1).is_empty(), "无击杀时我方援军等待")
		_check(flow._scheduler.act_for_boss_or_turn(5).is_empty(), "未到场不按原轮次集结")
		for turn in [1, 2]:
			battle.chapter.enemyUnits[turn - 1].isDead = true
			var arrivals := ReinforcementSpawner.spawn_due(battle.chapter, battle.grid, battle.turn, turn)
			var expected := ["骑士团副官"] if turn == 1 else ["守桥长枪兵", "渡口弓手"]
			_check(arrivals.map(func(u): return u.name) == expected, "银泪河击败 %d 人后我方援军" % turn)
			for unit in arrivals:
				battle._sprites.spawn(unit)
			if turn == 1:
				flow.turn_act(2)
				var rally: Node = flow._active_act
				_check(rally != null and rally._scene.id == "ch01_mid_rally", "副官实际到场后集结")
				if rally != null:
					rally.stop()
					await process_frame
	var occupied: Array = battle.grid.cell_to_unit.duplicate(true)
	var before := {}
	for sprite: UnitSprite3D in battle._unit_sprites.values():
		before[sprite] = [sprite.unit.position, sprite.global_transform, sprite.visible]
	var mode: int = battle.mode
	var visible: bool = battle.battle_ui.visible
	var focus: Vector3 = battle.board.camera.focus_position
	if id == "ch01_mid_old_friend":
		flow.turn_act(1)
	elif not surrender.is_empty():
		flow.surrender_act(surrender.target)
	else:
		flow.event_act(id)
	_check(flow.dialogue_active() and not battle.battle_ui.visible, id + " 未进入剧情")
	if not flow.dialogue_active():
		return
	for sprite: UnitSprite3D in before:
		_check(not sprite._hp_bar.visible, id + " 剧情中隐藏地图血条")
	var overlay: Node = flow._active_act
	if id == "ch01_mid_old_friend":
		_check(overlay._scene.id == id and overlay._scene.lines[1].text == "……怎么会是你？", "首轮旧友重逢对白")
	if id == "ch07_mid_capture":
		_check(overlay._scene.lines[0].text.contains("放下武器") and overlay._scene.lines[3].speaker == "adjutant", "交剑与缺席台词")
	if id == "ch10_pre_choice":
		overlay._on_action("dialogue.skip", {})
		_check(not overlay.staged and overlay._view.model.get("choices", []).size() == 2,
			id + " 跳过对白仍应保留两个选项")
		choices += 1
		overlay.stop()
	else:
		_check(overlay.staged, id + " 未命中战场演出")
		if not overlay.staged:
			overlay.stop()
			return
		var player: Player = flow.get_children().filter(func(c): return c is Player and c.playing).front()
		var lines: Array[int] = []
		var moved := false
		for i in 600:
			if not player.playing:
				break
			for sprite: UnitSprite3D in player._host._actors:
				if sprite in before and sprite.global_position.distance_to(before[sprite][1].origin) > 0.1:
					moved = true
			if player._box_open:
				lines.append(overlay._index)
				var said := Player.CutsceneScript.expand_say(scene, scene.steps[player.steps_done], player._captions)
				var speaker := player._handles.get(said.actor_key) as UnitSprite3D
				if id.begins_with("ch03_") and said.actor_key == "pegasus":
					_check(speaker != null and speaker.visible and not speaker._hp_bar.visible,
						id + " 天马斥候说话时棋子可见且隐藏血条")
					if id in ["ch03_pre_pegasus_join", "ch03_post_battle"]:
						_check(id in tracked, id + " 天马斥候应先走入镜头再开口")
				var dots := overlay.get_node_or_null("SpeakerMarker/Speaking") as Sprite2D
				if speaker == null or said.speaker_key == "narrator":
					_check(dots == null, id + " 无演员时不显示三点")
				else:
					_check(dots != null and dots.get_parent()._speaker == speaker, id + " 三点跟随 " + said.actor_key)
				if speaker != null and speaker.visible:
					_check(battle.board.camera.focus_position.is_equal_approx(speaker.global_position),
						id + " 镜头居中发言人 " + said.actor_key)
				overlay._on_action("dialogue.advance", {})
			elif player._bubble_open:
				lines.append(scene.steps[player.steps_done].line)
				player.advance()
				if player._bubble_open:
					player.advance()
			elif not player._host._tweens.is_empty():
				var index := player.steps_done
				if id not in tracked and index < scene.steps.size() and scene.steps[index].op == "move":
					var actor := player._handles[scene.steps[index].actor] as UnitSprite3D
					var start := actor.global_position
					if scene.steps[index].actor == "pegasus":
						var origin := IsoProjection.grid_to_world(Vector2i(6, 21), 3.0)
						var goal: Vector3 = player._host.cell_world(Vector2i(6, 17))
						_check(start.distance_to(Geometry3D.get_closest_point_to_segment(start, origin, goal)) < 0.01,
							id + " 天马应从地图外直飞队伍旁")
					player._host._tweens.front().custom_step(0.04)
					if player.steps_done == index and not start.is_equal_approx(actor.global_position):
						_check(battle.board.camera.focus_position.is_equal_approx(actor.camera_follow_position()),
							id + " 移动中镜头应跟随 " + scene.steps[index].actor)
						moved = true
						tracked.append(id)
				else:
					player._host.hurry()
			else:
				await process_frame
		_check(not player.playing and player.steps_done == scene.steps.size(), id + " 演出步骤不完整")
		_check(lines == range(overlay._scene.lines.size()), id + " 对白遗漏或错序")
		for step: Dictionary in scene.steps:
			if step.op == "move":
				_check(player._handles.get(step.actor) is UnitSprite3D, id + " 未找到走位演员")
				if step.to is String:
					_check(player._handles.get(step.to) is UnitSprite3D, id + " 未找到走位目标")
		for guest: UnitSprite3D in player._host._guests.values():
			_check(not guest.visible and guest.is_queued_for_deletion(), id + " 候补演员退场")
		if moved:
			walked.append(id)
		staged += 1
	_check(not flow.dialogue_active() and battle.mode == mode and visible == battle.battle_ui.visible, id + " 模式还原")
	_check(occupied == battle.grid.cell_to_unit and focus == battle.board.camera.focus_position, id + " 占格和镜头还原")
	for sprite: UnitSprite3D in before:
		_check(sprite._hp_bar.visible == (sprite.unit.hp > 0), id + " 剧情后恢复地图血条")
		_check(before[sprite] == [sprite.unit.position, sprite.global_transform, sprite.visible], id + " 演员还原")
	flow.event_act(id)
	_check(not flow.dialogue_active(), id + " 不应重复播放")
	await process_frame

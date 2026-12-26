## 内置战场逐幕接入正式剧情调度和剧场播放器。只加速镜头和对白，不跳过走位指令。
extends SceneTree

const Loader := preload("res://scripts/core/battlefield_loader.gd")
const Player := preload("res://scripts/story/cutscene_player.gd")
const Bindings := preload("res://scripts/story/story_bindings.gd")
const PROJECT := "../game-archive/game_data/projects/" + Bindings.DEFAULT_PROJECT_ID
const STAGES := ["ch01", "ch02", "ch03", "ch04", "ch05", "ch07", "ch09", "ch10", "ch12a"]

var failures := 0
var staged := 0
var choices := 0
var walked: Array[String] = []


## 隔离战役存档。提供工作台原始章回，由 BattleStoryFlow 按正式路径解析。
class Source:
	extends Node
	var document: Dictionary

	func campaign_opening() -> Dictionary:
		return {"chapters": [document]}


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, msg: String) -> void:
	if not ok:
		failures += 1
		push_error(msg)


func _read(path: String) -> Dictionary:
	var base := ProjectSettings.globalize_path("res://").path_join(PROJECT).simplify_path()
	return JSON.parse_string(FileAccess.get_file_as_string(base.path_join(path)))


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
	# 其余三幕有可达路线，必须观察到棋子实际位移。第九章的目标四邻已满，需走到外圈。
	for id in ["ch01_mid_old_friend", "ch03_mid_young_paladin", "ch09_pre_battle"]:
		_check(id in walked, id + " 应有演员完成走位")
	print("战场演出 %d，选项对话 %d，发生位移 %s" % [staged, choices, walked])
	if not failures:
		print("BATTLE_STORY_STAGES_CONTRACT_OK")
	quit(0 if not failures else 1)


func _map(id: String, map_id: String) -> void:
	var path := "maps/" + map_id + "/"
	var doc: Dictionary = _read(path + "info.json").document
	doc.merge(_read(path + "blocks.json"), true)
	var loaded := Loader.load_battlefield_inline(doc)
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
	flow._session_override = source
	flow.setup_captions(battle.chapter, "contract")
	_check(flow.chapter_code() == id, id + " 章回绑定")
	for scene: Dictionary in battle.chapter.get("cutscenes", []):
		if scene.get("captions", {}).get("chapter") == id:
			await _play(battle, scene)
	battle.queue_free()
	await process_frame


func _play(battle: Node, scene: Dictionary) -> void:
	var flow: Node = battle._story_flow
	var id: String = scene.captions.scene
	var occupied: Array = battle.grid.cell_to_unit.duplicate(true)
	var before := {}
	for sprite: UnitSprite3D in battle._unit_sprites.values():
		before[sprite] = [sprite.unit.position, sprite.global_transform, sprite.visible]
	var mode: int = battle.mode
	var visible: bool = battle.battle_ui.visible
	var focus: Vector3 = battle.board.camera.focus_position
	flow.event_act(id)
	_check(flow.dialogue_active() and not battle.battle_ui.visible, id + " 未进入剧情")
	if not flow.dialogue_active():
		return
	var overlay: Node = flow._active_act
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
				if sprite.global_position.distance_to(before[sprite][1].origin) > 0.1:
					moved = true
			if player._box_open:
				lines.append(overlay._index)
				overlay._on_action("dialogue.advance", {})
			elif player._bubble_open:
				lines.append(scene.steps[player.steps_done].line)
				player.advance()
				if player._bubble_open:
					player.advance()
			elif not player._host._tweens.is_empty():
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
		if moved:
			walked.append(id)
		staged += 1
	_check(not flow.dialogue_active() and battle.mode == mode and visible == battle.battle_ui.visible, id + " 模式还原")
	_check(occupied == battle.grid.cell_to_unit and focus == battle.board.camera.focus_position, id + " 占格和镜头还原")
	for sprite: UnitSprite3D in before:
		_check(before[sprite] == [sprite.unit.position, sprite.global_transform, sprite.visible], id + " 演员还原")
	flow.event_act(id)
	_check(not flow.dialogue_active(), id + " 不应重复播放")
	await process_frame

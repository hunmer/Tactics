## 第一章以手柄事件打完实际战场，不调用行动 API、不托管。用按键前的战场数据选择下一步。
extends SceneTree

const Workspace := preload("res://scripts/studio/workspace_scenes.gd")
const Loader := preload("res://scripts/core/battlefield_loader.gd")
const Roster := preload("res://scripts/campaign/campaign_roster.gd")
const Difficulty := preload("res://scripts/campaign/campaign_difficulty.gd")
const Bindings := preload("res://scripts/input_bindings.gd")

var battle: Node
var inputs := 0
var attacks := 0
var moves := 0


func _initialize() -> void:
	call_deferred("_run")


func _press(button: int) -> void:
	var event := InputEventJoypadButton.new()
	event.button_index = button
	event.pressed = true
	root.push_input(event, true)
	event.pressed = false
	root.push_input(event, true)
	inputs += 1


func _point(target: Vector2i) -> bool:
	for i in 100:
		var delta: Vector2i = target - battle.cursor_pos
		if delta == Vector2i.ZERO:
			return true
		var step := Vector2i(signi(delta.x), 0) if delta.x else Vector2i(0, signi(delta.y))
		for id: String in Bindings.DIRECTIONS:
			if battle._camera_relative_direction(Bindings.DIRECTIONS[id]) == step:
				_press(Bindings.ACTIONS[id][2])
				break
	return false


func _act(chapter: Dictionary) -> bool:
	if battle._story_flow.dialogue_active() or battle.mode == battle.Mode.ANIMATING:
		_press(JOY_BUTTON_A)
		return true
	if battle.mode == battle.Mode.IDLE:
		_press(JOY_BUTTON_RIGHT_SHOULDER)
		return true
	if battle.mode == battle.Mode.UNIT_SELECTED:
		var unit: Dictionary = battle.selected_unit
		var best := 99999
		var destination: Vector2i = unit.position
		for enemy: Dictionary in chapter.enemyUnits:
			if enemy.isDead:
				continue
			var pos: Vector2i = enemy.position
			if battle.current_attack_tiles.has("%d,%d" % [pos.x, pos.y]):
				destination = pos
				break
			for key: String in battle.current_move_range:
				var xy := key.split(",")
				var cell := Vector2i(int(xy[0]), int(xy[1]))
				if cell != unit.position and not battle.grid.unit_at(cell.x, cell.y).is_empty():
					continue
				var distance := GridSystem.distance(pos, cell)
				if distance < best:
					destination = cell
					best = distance
		if not _point(destination):
			return false
		_press(JOY_BUTTON_A)
		moves += 1
	elif battle.mode == battle.Mode.MENU:
		if battle.battle_ui.has_action_submenu():
			_press(JOY_BUTTON_A)
			return true
		var menu: Node = battle.battle_ui.menu_container
		var attack := menu.find_child("BattleActionSkill", true, false) as Button
		if attack == null:
			attack = menu.find_child("BattleActionAttack", true, false) as Button
		if attack != null and not attack.disabled:
			_press(JOY_BUTTON_X)
			attacks += 1
		elif menu.find_child("BattleActionWait", true, false) != null:
			_press(JOY_BUTTON_RIGHT_SHOULDER)
		else:
			_press(JOY_BUTTON_A)
	return true


func _run() -> void:
	seed(1)
	var loaded := Workspace.load_battle("ch01_silver_tear_ford")
	if not loaded.ok:
		push_error(loaded.error)
		quit(1)
		return
	var formation := Loader.select_formation(loaded.chapter, "squire")
	var initial := Roster.build_initial_from_chapter(formation.chapter)
	var inventory := Difficulty.initial_inventory(initial.inventory, "squire")
	var deployment := Roster.deploy(loaded.chapter, initial.roster, inventory, initial.templates, "squire")
	var chapter: Dictionary = deployment.chapter
	Difficulty.apply_chapter(chapter, "squire", {})
	var settings := root.get_node("Settings")
	settings.battle_anim_speed = 4
	settings.skip_enemy_anim = true
	settings.battle_immersive_presentation = false
	root.get_node("SceneArgs").battle_args = {chapter = chapter, hosting = false, difficulty = "novice", return_to = ""}
	battle = load("res://scenes/Battle.tscn").instantiate()
	root.add_child(battle)
	await battle.battle_ready
	Engine.time_scale = 6
	for i in 1600:
		await process_frame
		await process_frame
		if battle._battle_ended or battle.turn_director.is_hosting() or inputs > 500:
			break
		if not _act(chapter):
			break
	var victory: bool = battle._battle_ended and not battle.turn_director.is_hosting() and moves > 0 and attacks > 0 \
		and battle._settlement._campaign_result == &"win" and Bindings.using_pad
	if victory:
		_press(JOY_BUTTON_A)
		await process_frame
		victory = not battle.battle_ui.is_presentation_active()
	Engine.time_scale = 1
	print("GAMEPAD_CHAPTER victory=%s inputs=%d moves=%d attacks=%d turns=%d mode=%d focus=%s" % [
		victory, inputs, moves, attacks, battle.turn.turn_number, battle.mode, root.gui_get_focus_owner()])
	battle.queue_free()
	await process_frame
	quit(0 if victory else 1)

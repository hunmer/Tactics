## 独立战斗录像。复用战斗集成契约的战场，直接驱动技能结算与沉浸舞台。
extends "res://tools/record_game.gd"

const Loader := preload("res://scripts/core/battlefield_loader.gd")
const ARENA := "res://tests/fixtures/battlefields/building_demo.json"

var _ready_to_cast := false
var _resolved := false
var _finished := false
var _hits := 0
var _effects := 0
var _completed := 0


func _record(args: PackedStringArray) -> void:
	var skill := StringName(args[0]) if not args.is_empty() else &"fireball"
	var loaded := Loader.load_battlefield(ARENA)
	if not loaded.ok:
		push_error(loaded.error)
		quit(1)
		return
	var chapter: Dictionary = loaded.chapter
	var caster: Dictionary = chapter.playerUnits[0]
	var target: Dictionary = chapter.enemyUnits[0]
	# 固定两格距离和命中，预留足够生命值，避免随机死亡分支。
	caster.position = Vector2i(1, 4)
	target.position = Vector2i(3, 4)
	caster.classId = &"mage"
	caster.weapon = WeaponData.WEAPONS[&"fire"].duplicate()
	caster.weaponBag = []
	WeaponData.add_weapon(caster, &"fire")
	caster.skills = [skill]
	caster.mp = 30
	caster.maxMp = 30
	caster.stats.skl = 200
	caster.stats.mag = 35
	target.hp = 150
	target.maxHp = 150
	root.get_node("SceneArgs").battle_args = {
		"chapter": chapter, "return_to": "", "hosting": false, "save_identity": "",
	}
	var battle = load("res://scenes/Battle.tscn").instantiate()
	battle.battle_ready.connect(func(): _ready_to_cast = true, CONNECT_ONE_SHOT)
	root.add_child(battle)
	for i in range(fps * 45):
		if is_instance_valid(battle.battle_ui) and battle.battle_ui.is_showing_objectives():
			battle.battle_ui.result_presentation.confirm_opening()
		if _ready_to_cast:
			break
		await process_frame
	if not _ready_to_cast:
		push_error("战斗初始化超时")
		quit(1)
		return
	var stage = battle._immersive_stage
	stage.set_enabled(true)
	battle.turn_director.set_pref(caster.id, "anim_speed", 1.0)
	if not battle._presentation.skill_atlas(skill).get("ok", false):
		push_error("找不到技能特效 " + str(skill))
		quit(1)
		return
	# 舞台相机在首次出手前才创建，提前初始化播放器会丢失命中锚点。
	stage.strike_scheduled.connect(func(_strike):
		var player = stage._fx_player
		if is_instance_valid(player):
			player.fx_spawned.connect(func(_sprite): _effects += 1)
			player.fx_finished.connect(func(_sprite): _completed += 1)
	, CONNECT_ONE_SHOT)
	stage.impact_presented.connect(func(impact):
		if impact.get("hit", false) and impact.target_id == target.id:
			_hits += 1
			print("命中帧 ", frame)
	)
	stage.presentation_finished.connect(func(_event, skipped):
		_finished = not skipped and _completed > 0 and _completed == _effects
	)
	var hp_before := int(target.hp)
	var mp_before := int(caster.mp)
	# 等首回合横幅退场，保留切入舞台前的战场全景。
	await create_timer(2.0).timeout
	for i in range(roundi(fps * 0.5)):
		if not await capture_frame():
			return
	_cast(battle, caster, target, skill)
	while not _resolved and frame < fps * 45:
		if not await capture_frame():
			return
	if not _resolved or not _finished or _hits == 0 or target.hp >= hp_before or caster.mp >= mp_before:
		push_error("战斗演出未通过检查 %s hits=%d fx=%d/%d" % [skill, _hits, _completed, _effects])
		quit(1)
		return
	print("技能 %s HP %d→%d MP %d→%d FX %d" % [skill, hp_before, target.hp, mp_before, caster.mp, _completed])
	finish_recording()


func _cast(battle: Node, caster: Dictionary, target: Dictionary, skill: StringName) -> void:
	await battle._resolve_skill(caster, [target], skill)
	_resolved = true

## 独立战斗录像。复用战斗集成契约的战场，直接驱动骑战结算与沉浸舞台。
extends "res://tools/record_game.gd"

const Loader := preload("res://scripts/core/battlefield_loader.gd")
const ARENA := "res://tests/fixtures/battlefields/building_demo.json"

var _ready_to_cast := false
var _resolved := false
var _hits := 0


func _record(args: PackedStringArray) -> void:
	var loaded := Loader.load_battlefield(ARENA)
	if not loaded.ok:
		push_error(loaded.error)
		quit(1)
		return
	var chapter: Dictionary = loaded.chapter
	var caster: Dictionary = chapter.playerUnits[0]
	var target: Dictionary = chapter.enemyUnits[0]
	caster.position = Vector2i(1, 4)
	target.position = Vector2i(2, 4)
	caster.characterId = &"hero"
	caster.name = "骑兵"
	caster.classId = &"lancer"
	caster.moveType = &"cavalry"
	caster.mountId = "horse"
	caster.weapon = WeaponData.WEAPONS[&"ironSword"].duplicate()
	caster.weaponBag = []
	WeaponData.add_weapon(caster, &"ironSword")
	WeaponData.add_weapon(caster, &"ironLance")
	caster.stats.skl = 100
	caster.stats.str = 24
	caster.stats.spd = 8
	target.stats.spd = 9
	target.stats.luk = 60
	target.hp = 250
	target.maxHp = 250
	target.weaponBag = []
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
	stage.impact_presented.connect(func(impact):
		if impact.get("hit", false) and impact.target_id == target.id:
			_hits += 1
			print("命中帧 ", frame)
	)
	await create_timer(2.0).timeout
	for i in 3:
		caster.mountId = "wyvern" if i == 2 else "horse"
		caster.name = ["骑兵 · 剑", "骑兵 · 枪", "飞龙兵 · 枪"][i]
		caster.weaponSlot = mini(i, 1)
		caster.hasActed = false
		battle._unit_sprites[caster.id].refresh_outfit()
		var hp_before := int(target.hp)
		var hits := _hits
		for j in range(fps / 2):
			if not await capture_frame():
				return
		_resolved = false
		_strike(battle, caster, target)
		while not _resolved and frame < fps * 60:
			if not await capture_frame():
				return
		if not _resolved or _hits == hits or target.hp >= hp_before:
			push_error("骑战未命中 " + caster.name)
			quit(1)
			return
	finish_recording()


func _strike(battle: Node, caster: Dictionary, target: Dictionary) -> void:
	await battle._resolve_combat_async(caster, target)
	_resolved = true

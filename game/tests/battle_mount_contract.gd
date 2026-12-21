extends SceneTree

var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _expect(ok: bool, message: String) -> void:
	if not ok:
		push_error(message)
		failures += 1


func _button(battle: Node) -> Button:
	return battle.battle_ui.menu_container.find_child("BattleActionMount", true, false) as Button


func _run() -> void:
	var rider := UnitFactory.create_random_unit(&"rider", "主角", &"player", 1, Vector2i.ZERO,
		ProfessionData.get_profession(&"lancer"))
	rider.characterId = &"hero"
	var ally := UnitFactory.create_random_unit(&"ally", "步兵", &"player", 1, Vector2i(0, 1),
		ProfessionData.get_profession(&"swordsman"))
	var enemy := UnitFactory.create_random_unit(&"enemy", "敌人", &"enemy", 1, Vector2i(2, 1),
		ProfessionData.get_profession(&"archer"))
	var chapter := {
		"id": &"mount", "name": "骑兵切换", "width": 3, "height": 2,
		"map": [[&"plain", &"mountain", &"plain"], [&"plain", &"plain", &"plain"]],
		"playerUnits": [rider, ally], "enemyUnits": [enemy],
	}
	root.get_node("SceneArgs").set("battle_args", {"chapter": chapter, "hosting": false})
	var battle = load("res://scenes/Battle.tscn").instantiate()
	root.add_child(battle)
	await battle.battle_ready
	await process_frame
	battle._select_unit(ally)
	battle._open_menu_in_place()
	_expect(_button(battle) == null, "普通步兵不显示坐骑操作")
	battle._cancel_move()
	battle._select_unit(rider)
	var sprite: UnitSprite3D = battle._unit_sprites[rider.id]
	_expect(sprite._mount == "horse" and not battle.current_move_range.has("1,0"), "骑兵不能上山")
	rider.mountId = "horse09"
	rider.jobOutfit = true
	rider.outfitId = "paladin"
	sprite.refresh_outfit()
	_expect(sprite._mount == "horse09" and sprite._character_id == &"hero@paladin", "骑乘指定套装")
	battle._open_menu_in_place()
	_expect(_button(battle).text == "下来", "骑兵菜单")
	_button(battle).pressed.emit()
	_expect(rider.moveType == &"foot" and sprite._mount == "" and battle.current_move_range.has("1,0"), "下马重算范围")
	battle._on_tile_click(1, 0)
	await create_timer(0.4).timeout
	_expect(_button(battle).disabled and _button(battle).text == "骑上去", "山地禁止上马")
	battle._cancel_move()
	battle._on_tile_click(1, 1)
	await create_timer(0.7).timeout
	_button(battle).pressed.emit()
	_expect(rider.hasMoved and rider.moveType == &"cavalry" and battle.battle_ui.has_open_menu(), "移动后切换保留菜单")
	battle._cancel_move()
	_expect(rider.position == Vector2i.ZERO and rider.moveType == &"foot", "撤销恢复出发模式")
	battle._open_menu_in_place()
	_button(battle).pressed.emit()
	_expect(rider.moveType == &"cavalry" and sprite._mount == "horse09" and sprite._character_id == &"hero@paladin" and not rider.hasActed and not rider.hasMoved, "重新乘骑不消耗行动")
	battle._open_menu_in_place()
	_button(battle).pressed.emit()
	battle._history_flow._apply_snapshot(battle._action_history.baseline)
	_expect(rider.moveType == &"cavalry" and sprite._mount == "horse" and sprite._character_id == &"hero", "行动回退同步开场坐骑与原装")
	battle.queue_free()
	await process_frame
	await process_frame
	print("battle_mount failures=", failures)
	quit(int(failures > 0))

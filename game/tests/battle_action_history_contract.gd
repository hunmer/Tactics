## tests/battle_action_history_contract.gd — 玩家行动记录与回退（整场战斗粒度）回归
## 覆盖：原地点击弹菜单（需求①）；行动记录条目；跨回合保留；
## 回退恢复单位状态/回合数；增援单位与波次的回滚。
extends SceneTree


var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _expect(condition: bool, message: String) -> void:
	if condition:
		return
	failures += 1
	push_error(message)


func _run() -> void:
	await _run_b2()
	_expect(await preload("res://tests/fixtures/sfx_cleanup.gd").release(self), "退出前释放音效播放实例")
	if failures == 0:
		print("BATTLE_ACTION_HISTORY_CONTRACT_OK")
	else:
		printerr("BATTLE_ACTION_HISTORY_CONTRACT_FAILED: %d 处失败" % failures)
	quit(0 if failures == 0 else 1)


func _run_b2() -> void:
	var p1 := UnitFactory.create_random_unit(
		&"hist_p1", "剑士甲", &"player", 1, Vector2i(0, 0),
		ProfessionData.get_profession(&"swordsman")
	)
	var p2 := UnitFactory.create_random_unit(
		&"hist_p2", "剑士乙", &"player", 1, Vector2i(0, 1),
		ProfessionData.get_profession(&"swordsman")
	)
	var enemy := UnitFactory.create_random_unit(
		&"hist_e1", "强盗", &"enemy", 1, Vector2i(3, 1),
		ProfessionData.get_profession(&"archer")
	)
	var rein := UnitFactory.create_random_unit(
		&"hist_rein", "增援兵", &"enemy", 1, Vector2i(5, 1),
		ProfessionData.get_profession(&"swordsman")
	)
	var rows: Array = []
	for y in range(3):
		var row: Array = []
		for x in range(6):
			row.append(&"plain")
		rows.append(row)
	var chapter := {
		"id": &"history_contract", "name": "记录契约", "width": 6, "height": 3,
		"time_of_day": 23, "hours_per_turn": 0.5,
		"weather": "snow", "weather_level": 2,
		"battle_events": [{"id": "rain", "trigger": {"type": "turn", "turn": 2},
			"action": {"type": "weather", "weather": "rain"}}],
		"map": rows, "playerUnits": [p1, p2], "enemyUnits": [enemy],
		"victory": { &"type": &"seize", &"cell": Vector2i(2, 1), &"label": "桥头" },
		"reinforcements": [{ &"turn": 2, &"units": [rein] }],
	}
	root.get_node("SceneArgs").set("battle_args", {"chapter": chapter, "hosting": false, "difficulty": "normal"})
	var battle = load("res://scenes/Battle.tscn").instantiate()
	root.add_child(battle)
	await battle.battle_ready
	await process_frame
	await process_frame

	# ---- 1) 地图单击直接弹出行动菜单 ----
	var origin_screen: Vector2 = battle._b2_cell_to_screen(0, 0)
	battle._on_tile_click_at_screen(origin_screen)
	await process_frame
	_expect(battle.mode == battle.Mode.MENU and battle.battle_ui.has_open_menu(),
		"单击角色未弹出行动菜单（mode=%s）" % str(battle.mode))
	battle.battle_ui.close_menu()
	await process_frame

	# ---- 2) 行动记录：两次已结算行动入列 ----
	battle._finish_player_action(p1, "攻击 强盗")
	battle._finish_player_action(p2, "技能 猛击")
	var labels: Array = battle._action_history.labels()
	_expect(labels.size() == 2 and String(labels[0]).contains("T1 · 攻击 强盗")
		and String(labels[1]).contains("T1 · 技能 猛击"),
		"行动记录条目不符合预期：%s" % str(labels))
	# _finish_player_action 不置 hasActed（真实置位在 UI 按钮回调），手动置位模拟完整行动。
	p1[&"hasActed"] = true
	p2[&"hasActed"] = true

	# ---- 3) 回退到第 1 条之前（index 0 → baseline 战斗开始）----
	battle._rewind_player_action(0)
	_expect(not bool(p1[&"hasActed"]) and not bool(p2[&"hasActed"]),
		"回退到战斗开始后 hasActed 应复位")
	_expect(battle._action_history.labels().is_empty(), "回退后历史应截断为空")
	_expect(battle.mode == battle.Mode.IDLE, "回退后应回到 IDLE")
	_expect(battle.turn.phase == &"player" and battle.turn.turn_number == 1,
		"回退后回合状态异常（phase=%s turn=%d）" % [str(battle.turn.phase), battle.turn.turn_number])

	# ---- 4) 跨回合保留：进入第 2 轮后历史不清空 ----
	battle._finish_player_action(p1, "等待 剑士甲")
	battle.turn.restore_state(&"player", 2)
	battle._on_player_phase(2)
	_expect(chapter.weather == "rain" and chapter.triggered_events == ["rain"], "T2 变天事件落地")
	battle._clear_range_highlight()
	battle.range_overlay.clear_danger_tiles()
	var hud: Dictionary = battle._build_hud_model()
	_expect(battle.range_overlay._map_markers.size() == 2 and hud.minimap.objective_cell == Vector2i(2, 1)
		and hud.minimap.reinforcement_cells == [Vector2i(5, 1)] and hud.objective == "占领「桥头」",
		"T2 清除移动和危险范围后，战场与小地图仍保留目标和增援预警")
	battle._process(1.0)
	battle.battle_ui.update_hud()
	var bar: Control = battle.battle_ui.srpg_hud
	_expect(bar.get_node("BattleTurnOrderBar/%RoundNumber").text == "第 2 轮" and bar.get_node("BattleTurnOrderBar/%MapTime").text == "23:30",
		"行动顺序栏同步第 2 轮和地图时间")
	_expect(is_equal_approx(battle._lighting_progress * 24, 23.5), "T2 应推进半小时")
	_expect(battle._action_history.labels().size() == 1,
		"新玩家回合开始不应清空整场历史：%s" % str(battle._action_history.labels()))
	_expect(String(battle._action_history.labels()[0]).contains("T1 · 等待 剑士甲"),
		"历史条目应保留早前回合记录")

	# ---- 5) 增援刷入（T2 波次）----
	battle._spawn_due_reinforcements(2)
	_expect(battle.range_overlay._map_markers.size() == 1 and battle._build_hud_model().minimap.warning.is_empty(),
		"刷入后保留目标并撤掉预警")
	_expect(battle.turn.units.any(func(u): return u[&"id"] == &"hist_rein"),
		"T2 增援未入 turn.units")
	_expect((chapter["enemyUnits"] as Array).size() == 2, "增援未并入 enemyUnits")
	_expect((chapter["reinforcements"] as Array).is_empty(), "增援波次未被消费")
	battle._finish_player_action(p2, "攻击 增援兵")
	_expect(battle._action_history.labels().size() == 2, "T2 行动应追加到整场历史")

	# ---- 6) 跨回合回退到战斗开始：增援单位与波次一并回滚 ----
	battle._rewind_player_action(0)
	_expect(not battle.turn.units.any(func(u): return u[&"id"] == &"hist_rein"),
		"跨回合回退后增援单位应从 turn.units 移除")
	_expect((chapter["enemyUnits"] as Array).size() == 1, "增援单位应从 enemyUnits 移除")
	_expect((chapter["reinforcements"] as Array).size() == 1
		and ((chapter["reinforcements"] as Array)[0] as Dictionary).get(&"turn", 0) == 2,
		"增援波次应恢复为未消费")
	_expect(not battle._unit_sprites.has(&"hist_rein"), "增援 sprite 未清理")
	_expect(battle.range_overlay._map_markers.size() == 1 and battle._build_hud_model().minimap.reinforcement_cells.is_empty(),
		"回退 T1 后不再预告 T2 波次")
	_expect(battle.turn.turn_number == 1 and battle.turn.phase == &"player",
		"跨回合回退后回合数应恢复为 T1（现在是 %d/%s）" % [battle.turn.turn_number, str(battle.turn.phase)])
	_expect(not bool(p1[&"hasActed"]) and not bool(p2[&"hasActed"]),
		"跨回合回退后单位行动标志应复位")
	_expect(battle.grid.unit_at(0, 0).get("id", &"") == &"hist_p1"
		and battle.grid.unit_at(0, 1).get("id", &"") == &"hist_p2",
		"回退后 grid 占位未恢复")
	_expect(battle._action_history.labels().is_empty(), "跨回合回退后历史应截断")
	_expect(is_equal_approx(battle._lighting_progress * 24, 23.0), "跨回合回退后光照立即还原")
	_expect(chapter.weather == "snow" and chapter.weather_level == 2 and chapter.triggered_events.is_empty(),
		"跨回合回退一并恢复事件记录、天气和强度")

	# 清场立即入场一波敌人。友军按原计划入场，出现在战场及小地图。
	var ally := UnitFactory.create_random_unit(&"hist_ally", "援军", &"player", 1,
		Vector2i(0, 2), ProfessionData.get_profession(&"archer"))
	chapter.reinforcements.append({"turn": 4, "faction": &"player", "units": [ally]})
	battle.grid.remove_unit(enemy)
	_expect(not battle._check_battle_end() and battle._unit_sprites.has(&"hist_rein")
		and not battle._unit_sprites.has(ally.id), "提前清场只补敌军，不提前刷入我方")
	await battle._spawn_due_reinforcements(4)
	var sprite: UnitSprite3D = battle._unit_sprites.get(ally.id)
	var cells: Array = battle._build_hud_model().minimap.cells
	_expect(sprite != null and sprite.is_visible_in_tree() and sprite.portrait.is_visible_in_tree()
		and sprite.portrait.texture != null and battle.grid.unit_at(0, 2) == ally
		and cells.any(func(c): return c.get("unit_id") == "hist_ally" and c.team == "ally"),
		"友军入场同步格网、角色贴图和小地图")
	_expect(battle.board.camera.focus_position.is_equal_approx(sprite.global_position), "镜头对准我方入场位置")
	battle._history_flow._apply_snapshot(battle._action_history.baseline)

	# ---- 7) 记录 Tab UI：有条目时生成按钮，条数一致 ----
	battle._finish_player_action(p1, "攻击 强盗")
	var hist_vbox: VBoxContainer = battle.battle_ui._hud.history_list
	var button_count := 0
	for c in hist_vbox.get_children():
		if c is Button:
			button_count += 1
	_expect(button_count == 1, "记录 Tab 应渲染 1 个行动按钮，实际 %d" % button_count)

	battle.turn_director.enemy_difficulty = &"hard"
	battle._apply_resume_state({"phase": &"player", "turn_number": 2})
	_expect(chapter.weather == "rain" and chapter.triggered_events == ["rain"], "回退后再到 T2 重新触发事件")
	hud = battle._build_hud_model()
	_expect(battle.range_overlay._map_markers.size() == 1 and hud.minimap.reinforcement_cells.is_empty()
		and "第 2 轮" in hud.minimap.warning, "困难读档后只预告增援轮数，不泄露位置")
	battle._apply_resume_state({"phase": &"player", "turn_number": 7})
	_expect(is_equal_approx(battle._lighting_progress * 24, 2.0), "读档立即定位到 T7 的次日凌晨两点")
	await process_frame
	await process_frame
	_expect(bar.get_node("BattleTurnOrderBar/%RoundNumber").text == "第 7 轮" and bar.get_node("BattleTurnOrderBar/%MapTime").text == "02:00",
		"读档后行动顺序栏显示次日凌晨时间")
	var time_label: Label = bar.get_node("BattleTurnOrderBar/%MapTime")
	var order_bar: Control = bar.get_node("BattleTurnOrderBar")
	_expect(order_bar.get_global_rect().encloses(time_label.get_global_rect())
		and not time_label.get_global_rect().intersects(bar.get_node("BattleTurnOrderBar/%TurnScroll").get_global_rect()),
		"时间应在行动顺序栏内且不覆盖头像区")


	battle.queue_free()
	await process_frame

## tests/battle_turn_visibility_contract.gd — 行动结束、敌方阶段、第二轮存活可见性与顶部状态回归
extends SceneTree

var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _expect(condition: bool, message: String) -> void:
	if condition:
		return
	failures += 1
	push_error(message)


func _tap_key(key: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = key
	event.pressed = true
	root.push_input(event, true)
	event.pressed = false
	root.push_input(event, true)


func _expect_living_visible(battle: Node, stage: String) -> void:
	for id: StringName in battle._unit_sprites:
		var sprite: UnitSprite3D = battle._unit_sprites[id]
		if bool(sprite.unit[&"isDead"]):
			continue
		_expect(sprite.visible, "%s：存活单位 %s 被隐藏" % [stage, String(id)])
		_expect(is_equal_approx(sprite.portrait.modulate.a, 1.0),
			"%s：存活单位 %s 的立绘alpha不是1" % [stage, String(id)])
		_expect(sprite.portrait.alpha_cut == SpriteBase3D.ALPHA_CUT_DISCARD,
			"%s：测试未覆盖立绘的实际alpha裁剪模式" % stage)


func _run() -> void:
	var player := UnitFactory.create_random_unit(
		&"turn_player", "测试勇者", &"player", 1, Vector2i(0, 0),
		ProfessionData.get_profession(&"swordsman")
	)
	var enemy := UnitFactory.create_random_unit(
		&"turn_enemy", "测试守卫", &"enemy", 1, Vector2i(3, 3),
		ProfessionData.get_profession(&"swordsman")
	)
	var ally := UnitFactory.create_random_unit(
		&"turn_ally", "测试友军", &"player", 1, Vector2i(0, 1),
		ProfessionData.get_profession(&"swordsman")
	)
	# 隔离AI攻击：仍走完整TurnDirector阶段，只让敌人在远处原地完成行动。
	enemy.stats[&"mov"] = 0
	var rows: Array = []
	for y in range(4):
		var row: Array = []
		for x in range(4):
			row.append(&"plain")
		rows.append(row)
	var chapter := {
		"id": &"turn_visibility_contract", "name": "回合可见性契约", "width": 4, "height": 4,
		"map": rows, "playerUnits": [ally, player], "enemyUnits": [enemy],
	}
	root.get_node("SceneArgs").set("battle_args", {"chapter": chapter, "hosting": false})
	var battle = load("res://scenes/Battle.tscn").instantiate()
	root.add_child(battle)
	# 开场链（转场/对峙演出）结束后才进入首个玩家回合，固定等待会读到"遭遇战"临时文案。
	await battle.battle_ready
	await process_frame
	await process_frame
	var enemy_sprite: UnitSprite3D = battle._unit_sprites[enemy.id]
	var camera: Camera3D = battle.board.camera
	var initial_focus: Vector3 = camera.focus_position
	battle.turn_director.move_unit(enemy_sprite, [enemy.position, Vector2i(2, 3), Vector2i(1, 3), Vector2i(2, 3), enemy.position])
	await create_timer(0.40).timeout
	_expect(camera.focus_position.is_equal_approx(enemy_sprite.global_position), "敌军逐格移动时镜头跟随")
	_expect(enemy_sprite.get_pose() == CharacterSheet.POSE_RUN, "敌军移动时应播放跑步动画")
	var first_frame := enemy_sprite.portrait.texture
	await create_timer(0.14).timeout
	_expect(enemy_sprite.get_pose() == CharacterSheet.POSE_RUN and enemy_sprite.portrait.texture != first_frame,
		"敌军同向连续移动时应切换跑步帧")
	await create_timer(0.55).timeout
	_expect(enemy_sprite.get_pose() == CharacterSheet.POSE_IDLE, "敌军到达后应恢复待机")
	_expect(camera.focus_position.is_equal_approx(enemy_sprite.global_position), "敌军到达后镜头停在落点")
	battle.cursor_pos = Vector2i(1, 1)
	_tap_key(KEY_D)
	_tap_key(KEY_S)
	await create_timer(battle.HandoffFlow.CURSOR_DURATION + 0.08).timeout
	_expect(battle.cursor_pos == Vector2i(2, 2) and camera.focus_position.is_equal_approx(
		battle.IsoProjection.grid_to_world(Vector2i(2, 2), battle.renderer.unit_level(2, 2))),
		"连续按 D、S 后镜头应跟随光标到最后一格")
	camera.focus_position = initial_focus
	_expect_living_visible(battle, "初始")
	_expect(battle.battle_ui.phase_label.text == "第 1 轮 · 我方行动", "初始轮数文案错误")
	var player_status: Label = battle.battle_ui._turn_status_labels[&"player"]
	var enemy_status: Label = battle.battle_ui._turn_status_labels[&"enemy"]
	var initial_hp: int = player.hp
	player.hp = maxi(1, initial_hp - 1)
	await process_frame
	await process_frame
	_expect(player_status.text.contains("测试勇者 未行动 HP%d/%d" % [player.hp, initial_hp]),
		"HP变化后顶部状态没有自动刷新：%s" % player_status.text)

	# 友军位于玩家正前一格。正视时遮住躯干，斜视时两人错开。
	camera.snap_to_angle(0)
	battle._select_unit(player)
	_expect(is_equal_approx(absf(angle_difference(0.0, camera.target_yaw_radians)), PI / 2.0),
		"选中被前排友军遮挡的角色时应自动侧转")
	await create_timer(0.5).timeout
	_expect(absf(angle_difference(camera.yaw_radians, camera.target_yaw_radians)) < 0.02
		and camera.focus_position.is_equal_approx(battle._unit_sprites[player.id].global_position),
		"转动后镜头应聚焦选中角色")
	camera.snap_to_angle(0)
	battle._select_unit(player)
	_expect(is_zero_approx(camera.target_yaw_radians), "同一单位刷新范围时保留手动镜头")
	_tap_key(KEY_K)
	camera.reset_rotation(false)
	camera.focus_position = initial_focus
	battle.cursor_pos = player.position
	_tap_key(KEY_J)
	_expect(is_equal_approx(camera.target_yaw_radians, battle.IsoProjection.CAMERA_YAW), "无遮挡时保持当前视角")
	await process_frame
	_expect(battle.mode == battle.Mode.UNIT_SELECTED and battle.selected_unit.get(&"id") == player.id
		and not battle.battle_ui.has_open_menu() and not battle._movement.has_pending(), "J 选人不打开行动菜单")
	for key: Key in [KEY_D, KEY_S, KEY_A, KEY_W]:
		var before: Vector2i = battle.cursor_pos
		_tap_key(key)
		_expect(battle.cursor_pos != before and player.position == Vector2i.ZERO and not player.hasMoved,
			"确认落点前 %s 只移动光标" % OS.get_keycode_string(key))
	_tap_key(KEY_K)
	_expect(battle.mode == battle.Mode.IDLE and battle.selected_unit.is_empty()
		and battle.current_move_range.is_empty() and not battle.battle_ui.has_open_menu(), "选人后一次 K 即取消")

	_tap_key(KEY_E)
	_expect(battle.selected_unit.get(&"id") == ally.id and battle.cursor_pos == ally.position,
		"无选中时 E 应选中第一位可移动友军")
	battle._refresh_pointer_hover(Vector2(-100, -100))
	var selected_sprite: UnitSprite3D = battle._unit_sprites[ally.id]
	_expect(not selected_sprite._pointer_hovered and selected_sprite._hover_outline != null
		and selected_sprite._hover_outline.is_visible_in_tree()
		and selected_sprite._hover_outline.texture.get_image().get_used_rect().has_area(),
		"指针移出地图后，选中人物仍有轮廓且不触发悬停")
	_tap_key(KEY_Q)
	_expect(battle.selected_unit.get(&"id") == player.id, "Q 应跨过敌军回绕到上一位可移动友军")
	battle._refresh_pointer_hover(Vector2(-100, -100))
	_expect(not selected_sprite._outlined and battle._unit_sprites[player.id]._outlined, "切换选中人物时转移描边")
	_tap_key(KEY_E)
	_expect(battle.selected_unit.get(&"id") == ally.id, "E 应回绕到下一位可移动友军")
	var movement: int = player.stats.mov
	player.stats.mov = 0
	_tap_key(KEY_E)
	_expect(battle.selected_unit.get(&"id") == ally.id, "应跳过没有合法移动的友军")
	player.stats.mov = movement
	player.hasMoved = true
	_tap_key(KEY_Q)
	_expect(battle.selected_unit.get(&"id") == ally.id, "应跳过已经移动的友军")
	player.hasMoved = false

	# 先移动并从新版菜单撤销，再从原地打开新版菜单执行等待。
	_tap_key(KEY_W)
	_tap_key(KEY_J)
	_expect(battle.selected_unit.get(&"id") == player.id and not battle.battle_ui.has_open_menu(),
		"用 J 切到另一名友军时也继续选落点")
	_tap_key(KEY_D)
	_tap_key(KEY_J)
	await create_timer(0.35).timeout
	var cancel_button := battle.battle_ui.menu_container.find_child("BattleActionCancel", true, false) as Button
	_expect(player.position == Vector2i(1, 0) and cancel_button != null and cancel_button.text == "撤销移动", "移动后应打开新版行动菜单")
	var first_action := root.gui_get_focus_owner()
	_tap_key(KEY_UP)
	_expect(root.gui_get_focus_owner() == cancel_button, "首条行动按 ↑ 应跳到撤销移动")
	_tap_key(KEY_DOWN)
	_expect(first_action != null and root.gui_get_focus_owner() == first_action, "撤销移动按 ↓ 应回到首条行动")
	_tap_key(KEY_E)
	_expect(battle.selected_unit.get(&"id") == player.id and battle.battle_ui.has_open_menu(),
		"行动菜单打开时 E 应保留当前角色和待确认移动")
	if cancel_button != null:
		cancel_button.pressed.emit()
	_expect(player.position == Vector2i.ZERO and not player.hasMoved and not player.hasActed
		and battle.mode == battle.Mode.UNIT_SELECTED, "取消应送回出发格并保留选中态")
	battle._on_tile_click(player.position.x, player.position.y)
	var wait_button := battle.battle_ui.menu_container.find_child("BattleActionWait", true, false) as Button
	_expect(wait_button != null, "找不到等待按钮")
	for key: Key in [KEY_W, KEY_A, KEY_S, KEY_D, KEY_UP, KEY_LEFT, KEY_DOWN, KEY_RIGHT]:
		_expect(not battle.battle_ui.handle_action_menu_shortcut(key),
			"行动指令不应接管移动键 %s" % OS.get_keycode_string(key))
	_expect(not player.hasActed, "移动键不应让单位待命")
	await process_frame
	var back_button := battle.battle_ui.menu_container.find_child("BattleActionCancel", true, false) as Button
	back_button.grab_focus()
	_tap_key(KEY_W)
	_expect(root.gui_get_focus_owner() == wait_button, "W 应把焦点移到上一条行动")
	_tap_key(KEY_S)
	_expect(root.gui_get_focus_owner() == back_button, "S 应把焦点移到下一条行动")
	_tap_key(KEY_J)
	_expect(not battle.battle_ui.has_open_menu() and not player.hasActed, "J 应确认当前聚焦的返回按钮")
	battle._on_tile_click(player.position.x, player.position.y)
	_expect(battle.battle_ui.handle_action_menu_shortcut(KEY_4), "数字键 4 应触发待命")
	_expect(player.hasActed, "等待后我方未标记已行动")
	await create_timer(0.1).timeout
	_expect(battle.selected_unit.is_empty(), "行动态收尾后应短暂停顿再切换队友")
	await create_timer(battle.HandoffFlow.DELAY + battle.HandoffFlow.FOCUS_DURATION).timeout
	_expect(battle.turn.phase == &"player" and battle.mode == battle.Mode.UNIT_SELECTED
		and battle.selected_unit.get(&"id") == ally.id and battle.cursor_pos == ally.position,
		"队尾角色待命后应回绕选中尚未行动的友军，光标随选择移动")
	var ally_sprite: UnitSprite3D = battle._unit_sprites[ally.id]
	_expect(battle.board.camera.focus_position.is_equal_approx(ally_sprite.global_position),
		"独立战场应把相机焦点移到自动选中的队友")
	# 禁用悬停命中，确认箭头来自当前选中态。
	battle._controls.panning = true
	await process_frame
	await process_frame
	_expect(ally_sprite._hover_marker != null and ally_sprite._hover_marker.visible,
		"当前队友的头顶箭头不依赖鼠标悬停")
	battle._controls.panning = false
	_expect_living_visible(battle, "行动结束")
	await process_frame
	await process_frame
	_expect(player_status.text.contains("测试勇者 已行动 HP"), "行动结束后顶部仍显示未行动")
	battle._hud_wait(ally)
	_expect(ally.hasActed and battle.selected_unit.is_empty(), "最后一位友军待命后应清空选择")
	battle._refresh_pointer_hover(Vector2(-100, -100))
	_expect(not ally_sprite._outlined, "清空选择后移除人物描边")

	var enemy_seen := false
	var second_round_seen := false
	for i in range(140):
		await create_timer(0.05).timeout
		if battle.turn.phase == &"enemy" and not enemy_seen:
			enemy_seen = true
			# 测试守卫原地待命，模拟镜头停在最后行动的敌军身上。
			camera.focus_position = enemy_sprite.global_position
			_expect(battle.battle_ui.phase_label.text == "第 1 轮 · 敌方行动", "敌方阶段顶部轮数/阵营错误")
			_expect_living_visible(battle, "敌方阶段")
		if battle.turn.phase == &"player" and battle.turn.turn_number == 2:
			second_round_seen = true
			break
	_expect(enemy_seen, "未进入敌方阶段")
	_expect(second_round_seen, "未进入第二轮")
	if second_round_seen:
		_expect_living_visible(battle, "第二轮")
		_expect(not player.hasActed and enemy.hasActed, "第二轮行动状态复位错误")
		await process_frame
		await process_frame
		_expect(battle.battle_ui.phase_label.text == "第 2 轮 · 我方行动", "第二轮顶部轮数未刷新")
		_expect(player_status.text.contains("测试勇者 未行动 HP"), "第二轮我方行动状态未刷新")
		_expect(enemy_status.text.contains("测试守卫 已行动 HP"), "第二轮敌方上一阶段行动状态未保留")
		_expect(battle.mode == battle.Mode.UNIT_SELECTED and battle.selected_unit.get(&"id") == ally.id
			and battle.cursor_pos == ally.position and battle.cursor_visible and ally_sprite._outlined,
			"镜头开始移动时同步选中首位可行动友军，显示光标与描边")
		await create_timer(battle.HandoffFlow.FOCUS_DURATION + 0.08).timeout
		_expect(camera.focus_position.is_equal_approx(ally_sprite.global_position)
			and battle.selected_unit.get(&"id") == ally.id, "镜头落点与当前选中人物一致")
		await _test_skill_map_target(battle, player, ally)

	battle.queue_free()
	await process_frame
	await process_frame
	_expect(await preload("res://tests/fixtures/sfx_cleanup.gd").release(self), "退出前释放音效播放实例")
	if failures == 0:
		print("BATTLE_TURN_VISIBILITY_CONTRACT_OK")
	else:
		printerr("BATTLE_TURN_VISIBILITY_CONTRACT_FAILED: %d 处失败" % failures)
	quit(0 if failures == 0 else 1)


func _expect_skill_cursor(battle: Node, unit: Dictionary, message: String) -> void:
	_expect(battle.cursor_visible and battle.cursor_pos == unit.position
		and battle.range_overlay._cursor_marker.visible and battle.range_overlay._cursor_cell == unit.position, message)


func _test_skill_map_target(battle: Node, caster: Dictionary, target: Dictionary) -> void:
	var ui = battle.battle_ui
	caster.skills = [&"haste"]
	caster.classId = &"mage"
	caster.weapon = WeaponData.WEAPONS[&"fire"].duplicate()
	caster.weaponBag = []
	WeaponData.add_weapon(caster, &"fire")
	caster.mp = 20
	battle._select_unit(caster)
	battle._hud_command("attack", String(caster.id))
	var skill := ui.menu_container.find_child("PlanSkill_haste", true, false) as Button
	skill.pressed.emit()
	ui.menu_container.find_child("PlanWeapon_fire", true, false).pressed.emit()
	_expect(ui.is_picking_skill_target() and caster.mp == 20, "唯一合法技能目标也应等待点选")
	var sprite: UnitSprite3D = battle._unit_sprites[target.id]
	var camera := sprite._active_camera()
	var original_zoom: float = camera.zoom
	var target_pos := camera.unproject_position(sprite.global_position + Vector3.UP * sprite.get_head_y() * 0.5)
	var caster_sprite: UnitSprite3D = battle._unit_sprites[caster.id]
	var caster_pos := camera.unproject_position(caster_sprite.global_position + Vector3.UP * caster_sprite.get_head_y() * 0.5)
	battle._on_tile_click_at_screen(Vector2(-100, -100))
	battle._on_tile_click_at_screen(caster_pos)
	_expect(ui.is_picking_skill_target() and caster.mp == 20, "空地和非法角色不能提交技能目标")
	await process_frame
	_expect_skill_cursor(battle, target, "默认技能目标脚下应显示棋盘光标")
	var picker := ui.menu_container.find_child("BattleMenuList", true, false) as VBoxContainer
	_expect(picker.is_ancestor_of(root.gui_get_focus_owner()), "技能目标列表应自动聚焦")
	await create_timer(0.35).timeout
	battle._refresh_pointer_hover(Vector2.ZERO)
	var center := sprite.global_position + Vector3.UP * sprite.get_head_y() * 0.5
	_expect(camera._view_focus().is_equal_approx(center) and camera.zoom > original_zoom, "技能预览应聚焦目标并拉近镜头")
	_expect(sprite._hover_marker != null and sprite._hover_marker.visible and sprite._outlined, "技能目标应显示头顶光标和描边")
	_expect(caster_sprite._hover_marker == null or not caster_sprite._hover_marker.visible, "选目标时施法者不重复显示光标")
	ui._show_skill_preview(caster, caster, &"haste")
	await create_timer(0.3).timeout
	battle._refresh_pointer_hover(camera.unproject_position(center))
	_expect(camera._view_focus().is_equal_approx(caster_sprite.global_position + Vector3.UP * caster_sprite.get_head_y() * 0.5)
		and caster_sprite._outlined and caster_sprite._hover_marker.visible and not sprite._outlined and not sprite._hover_marker.visible,
		"切换技能预览时镜头、描边和光标应一起转移，鼠标停在旧角色上也不重复描边")
	ui._show_skill_preview(caster, target, &"haste")
	_tap_key(KEY_K)
	_expect_skill_cursor(battle, caster, "取消技能目标后光标回到施法者")
	await create_timer(0.65).timeout
	battle._refresh_pointer_hover(Vector2.ZERO)
	_expect(camera.preview_focus == Vector3.INF and absf(camera.zoom - original_zoom) < 0.01 and not sprite._outlined,
		"取消目标后应还原镜头和描边")
	battle._on_tile_click_at_screen(target_pos)
	_expect(not ui.is_picking_skill_target() and caster.mp == 20, "取消后地图点击不能提交旧技能")
	_expect(ui.has_action_submenu() and ui.has_open_menu(), "K 应先从技能目标返回武器列表")
	_tap_key(KEY_K)
	_expect(ui.menu_container.find_child("WeaponPicker", true, false) == null, "武器列表返回战技列表")
	_tap_key(KEY_K)
	var skill_action := ui.menu_container.find_child("BattleActionSkill", true, false) as Button
	_expect(skill_action != null, "再按 K 应从技能列表返回行动菜单")
	if skill_action == null:
		return
	for x in [1, 2]:
		var ally := target.duplicate(true)
		ally.id = StringName("extra_ally_%d" % x)
		battle.grid.place_unit(ally, x, 0)
		battle._sprites.spawn(ally)
	skill_action.pressed.emit()
	skill = ui.menu_container.find_child("PlanSkill_haste", true, false) as Button
	skill.pressed.emit()
	ui.menu_container.find_child("PlanWeapon_fire", true, false).pressed.emit()
	var sfx := root.get_node("Sfx")
	for key: Key in [KEY_A, KEY_RIGHT, KEY_D, KEY_LEFT]:
		var before: int = sfx._pool_cursor
		sfx._last_play_at.erase(&"ui_focus")
		_tap_key(key)
		_expect(sfx._last_play_at.has(&"ui_focus") and sfx._pool_cursor == (before + 1) % sfx._pool.size(),
			"每次切换技能目标只播放一次焦点音效")
		var expected: StringName = {KEY_A: &"extra_ally_2", KEY_RIGHT: target.id, KEY_D: &"extra_ally_1", KEY_LEFT: target.id}[key]
		_expect_skill_cursor(battle, battle._unit_sprites[expected].unit, "键盘切换目标时同步脚下光标")
		_expect(ui.skill_target_sprite == battle._unit_sprites[expected] and root.gui_get_focus_owner().get_meta("hover_target_id") == expected,
			"%s 应同步切换目标列表与角色预览" % OS.get_keycode_string(key))
	var other := ui.menu_container.find_child("AttackTarget_extra_ally_1", true, false) as Button
	var before_hover: int = sfx._pool_cursor
	other.mouse_entered.emit()
	_expect_skill_cursor(battle, battle._unit_sprites[&"extra_ally_1"].unit, "鼠标悬停目标时同步脚下光标")
	other.mouse_entered.emit()
	_expect(sfx._pool_cursor == (before_hover + 1) % sfx._pool.size(), "鼠标切换目标不叠加悬停声，重复进入同一目标静音")
	_tap_key(KEY_LEFT)
	await create_timer(0.35).timeout
	target_pos = camera.unproject_position(center)
	_expect(battle._unit_sprite_at_screen(target_pos) == sprite, "目标点必须命中角色立绘")
	_expect(not ui.is_over_ui(target_pos), "测试目标立绘应位于可点击战场区域")
	battle._refresh_pointer_hover(target_pos)
	_expect(sprite._hp_bar.texture.get_image().get_pixel(0, 0).a == 1.0, "悬停血条应完全不透明")
	var outline := sprite.portrait.get_node_or_null("HoverOutline") as Sprite3D
	for i in 10:
		sprite._process(0.15)
		battle._refresh_pointer_hover(target_pos)
		_expect(outline != null and outline.is_visible_in_tree() and sprite._outline_source == sprite.portrait.texture
			and outline.texture.get_image().get_used_rect().has_area(), "鼠标静止时每帧应保持有效描边")
	var hover_card: Control = ui.srpg_hud.get_node("BattleHoverUnit")
	var hover_name := hover_card.find_child("HoverUnitName", true, false) as Label
	_expect(hover_card.visible and hover_name.text == target.name, "悬停立绘应在左下角显示该角色信息")
	battle._refresh_pointer_hover(Vector2(1, 1))
	_expect(absf(sprite._hp_bar.texture.get_image().get_pixel(0, 0).a - 0.65) < 0.005, "移开血条应恢复 65% 不透明度")
	_expect(outline != null and outline.visible, "鼠标移开后仍应保留当前技能目标描边")
	_expect(not hover_card.visible, "鼠标离开立绘后应收起角色信息")
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.position = target_pos
	click.pressed = true
	root.push_input(click, true)
	click.pressed = false
	root.push_input(click, true)
	_expect(not ui.is_picking_skill_target() and ui.get_srpg_forecast().get("kind") == "skill",
		"点击战场立绘应关闭选目标列表并显示技能预览")
	_expect_skill_cursor(battle, target, "确认施放前光标应保留在技能目标脚下")
	# 技能扣费早于演出收尾，等行动写入历史再销毁场景。
	var count: int = battle._action_history.entries.size()
	ui.menu_container.find_child("PlanConfirm", true, false).pressed.emit()
	var deadline := Time.get_ticks_msec() + 10000
	while battle._action_history.entries.size() == count and Time.get_ticks_msec() < deadline:
		await process_frame
	_expect(battle._action_history.entries.size() == count + 1, "技能确认后应完整结束一次行动")
	_expect(caster.mp == 20 - int(SkillData.get_skill(&"haste")[&"mpCost"]) and not target.buffs.is_empty(),
		"应消耗 MP 并对点中的角色施加加速")

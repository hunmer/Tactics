extends SceneTree

const Riding = preload("res://scripts/characters/riding_frames.gd")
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
		ProfessionData.get_profession(&"lancer"))
	var pegasus := UnitFactory.create_random_unit(&"pegasus", "飞骑", &"enemy", 1, Vector2i(2, 0),
		ProfessionData.get_profession(&"pegasusKnight"))
	var chapter := {
		"id": &"mount", "name": "骑兵切换", "width": 3, "height": 2,
		"map": [[&"plain", &"mountain", &"plain"], [&"plain", &"plain", &"plain"]],
		"playerUnits": [rider, ally], "enemyUnits": [enemy, pegasus],
	}
	root.get_node("SceneArgs").set("battle_args", {"chapter": chapter, "hosting": false})
	var battle = load("res://scenes/Battle.tscn").instantiate()
	root.add_child(battle)
	await battle.battle_ready
	await process_frame
	var flying: UnitSprite3D = battle._unit_sprites[pegasus.id]
	_expect(pegasus.moveType == &"flying" and flying.is_riding() and flying._mount == "pegasus" and flying._ride_gait == 2,
		"天马骑士入场悬停并保留飞行移动")
	var cavalry: UnitSprite3D = battle._unit_sprites[enemy.id]
	_expect(cavalry.is_riding() and cavalry.portrait.texture == Riding.frame(
		FreeCharacterSheet.look_for_unit(enemy), Riding.HORSE_IDLE, cavalry._ride_direction, int(cavalry._pose_elapsed * 6), "horse"),
		"无角色 ID 的普通枪骑兵入场显示战马待机帧")
	_expect(cavalry.portrait.texture.get_size() == Vector2(128, 128), "骑乘帧应为 128px")
	await _check_stage_fall(battle._immersive_stage, enemy)
	cavalry.set_pointer_hovered(true)
	cavalry.set_pose(CharacterSheet.POSE_RUN)
	cavalry.set_pose(CharacterSheet.POSE_IDLE)
	cavalry._process(0.0)
	var initial := cavalry.portrait.texture
	var first_edge := cavalry._hover_outline.texture
	cavalry._process(0.55)
	_expect(cavalry.portrait.texture != initial and cavalry._hover_outline.texture != first_edge
		and cavalry._hover_outline.texture.get_image().get_used_rect().has_area(), "停止移动后战马待机与描边一起换帧")
	cavalry._process(1.46)
	_expect(cavalry.portrait.texture == initial and cavalry._hover_outline.texture == first_edge, "战马待机循环回首帧")
	cavalry.set_pointer_hovered(false)
	var mounted_width := cavalry.portrait.pixel_size * 128
	_expect(is_equal_approx(mounted_width, FreeCharacterSheet.pixel_size() * 64 * 1.2), "地图骑兵放大两成")
	battle._select_unit(ally)
	battle._movement.open_in_place()
	_expect(_button(battle) == null, "普通步兵不显示坐骑操作")
	battle._movement.cancel()
	battle._select_unit(rider)
	var sprite: UnitSprite3D = battle._unit_sprites[rider.id]
	_expect(sprite._mount == "horse" and not battle.current_move_range.has("1,0"), "骑兵不能上山")
	_expect(sprite._ride_gait == Riding.HORSE_IDLE, "主角骑马使用独立待机")
	var hero_idle := sprite.portrait.texture
	sprite._process(0.5)
	_expect(sprite.portrait.texture != hero_idle, "主角骑马待机持续换帧")
	rider.mountId = "horse09"
	rider.jobOutfit = true
	rider.outfitId = "paladin"
	sprite.refresh_outfit()
	_expect(sprite._mount == "horse09" and sprite._character_id == &"hero@paladin", "骑乘指定套装")
	battle._movement.open_in_place()
	_expect(_button(battle).text == "下来", "骑兵菜单")
	_button(battle).pressed.emit()
	_expect(sprite.portrait.texture == Riding.special_frame("hero@paladin", "horse09", Riding.Special.DISMOUNT, 0), "下来使用切换前的坐骑")
	_expect(rider.moveType == &"foot" and sprite._mount == "" and battle.current_move_range.has("1,0"), "下马重算范围")
	battle._on_tile_click(1, 0)
	await create_timer(0.4).timeout
	_expect(is_equal_approx(sprite.portrait.pixel_size, FreeCharacterSheet.pixel_size()), "下马恢复步兵尺寸")
	_expect(_button(battle).disabled and _button(battle).text == "骑上去", "山地禁止上马")
	battle._movement.cancel()
	battle._on_tile_click(1, 1)
	await create_timer(0.7).timeout
	_button(battle).pressed.emit()
	_expect(sprite.portrait.texture == Riding.special_frame("hero@paladin", "horse09", Riding.Special.MOUNT, 0), "上马首帧")
	_expect(rider.hasMoved and rider.moveType == &"cavalry" and battle.battle_ui.has_open_menu(), "移动后切换保留菜单")
	battle._movement.cancel()
	_expect(rider.position == Vector2i.ZERO and rider.moveType == &"foot", "撤销恢复出发模式")
	battle._movement.open_in_place()
	_button(battle).pressed.emit()
	_expect(rider.moveType == &"cavalry" and sprite._mount == "horse09" and sprite._character_id == &"hero@paladin" and not rider.hasActed and not rider.hasMoved, "重新乘骑不消耗行动")
	battle._movement.open_in_place()
	_button(battle).pressed.emit()
	battle._record_player_action("下马")
	battle.grid.place_unit(rider, 1, 1)
	sprite.update_state()
	battle._record_player_action("等待")
	var ui: Node = battle.battle_ui
	var undo: Button = ui.srpg_hud.get_node("BattleTurnControls/%UndoButton")
	undo.pressed.emit()
	var history: VBoxContainer = ui._hud.history_list
	_expect(ui.is_intel_modal_open() and history.is_visible_in_tree() and rider.moveType == &"foot", "行动回溯先弹出记录菜单")
	ui._hud.modal_close_button.pressed.emit()
	_expect(not ui.is_intel_modal_open() and battle._action_history.entries.size() == 2, "取消回溯保留记录")
	undo.pressed.emit()
	history.get_node("RewindPoint0").pressed.emit()
	var modal: Control = ui.get_sidebar()
	var ghost: UnitSprite3D = battle._rewind_preview._sprites[rider.id]
	_expect(ghost._mount == "horse" and ghost.unit.position == Vector2i.ZERO and not sprite.visible, "预览显示开场位置和坐骑")
	_expect(rider.moveType == &"foot" and battle.grid.unit_at(1, 1) == rider and battle._action_history.entries.size() == 2, "预览不修改战场")
	modal.get_node("%RewindBack").pressed.emit()
	_expect(sprite.visible and history.is_visible_in_tree() and rider.position == Vector2i(1, 1), "重新选择恢复当前显示")
	history.get_node("RewindPoint0").pressed.emit()
	modal.get_node("%RewindConfirm").pressed.emit()
	_expect(battle._rewind_preview.playing and rider.moveType == &"foot", "确认后先倒放")
	ghost = battle._rewind_preview._sprites[rider.id]
	await create_timer(0.12).timeout
	_expect(not ghost.global_position.is_equal_approx(sprite.global_position) and rider.position == Vector2i(1, 1), "倒放移动临时角色，真实位置不变")
	await create_timer(0.9).timeout
	_expect(not ui.is_intel_modal_open() and battle._action_history.entries.is_empty(), "选择战斗开始可跨多条记录回溯")
	_expect(rider.moveType == &"cavalry" and sprite._mount == "horse" and sprite._character_id == &"hero", "行动回退同步开场坐骑与原装")
	var anim: ActionAnim = battle.action_anim
	var origin := sprite.global_position
	var event := {attacker_id = rider.id, primary_target_id = enemy.id, impacts = [], anim = &"slash"}
	for mount in ["horse09", "wyvern03", "pegasus"]:
		rider.mountId = mount
		sprite.refresh_outfit()
		var expected := FreeCharacterSheet.pixel_size() * (1.0 if mount == "pegasus" else 1.2)
		_expect(is_equal_approx(sprite.portrait.pixel_size * 2, expected)
			and is_equal_approx(sprite.portrait.position.y, FreeCharacterSheet.foot_offset().y * expected), mount + " 地图骑乘比例与脚点")
		var seen := false
		var weapon_seen := false
		var stable := true
		anim.play(event, 1.0, false)
		while anim.is_playing():
			stable = stable and sprite.global_position.is_equal_approx(origin) and sprite.scale == Vector3.ONE
			if sprite.get_pose() == CharacterSheet.POSE_ATTACK and sprite._attack_frame > 0:
				weapon_seen = weapon_seen or (sprite._held != null and sprite._held.visible)
				var strike := "" if mount == "pegasus" else ("horse_lance" if mount == "horse09" else "wyvern_lance")
				seen = sprite.portrait.texture == Riding.special_frame("hero", mount, Riding.Special.ATTACK, sprite._attack_frame, strike)
			await process_frame
		_expect(weapon_seen and sprite._held != null and sprite._held.visible and sprite._held.texture.get_image().get_used_rect().has_area(), "地图骑乘攻击收招后继续持武器")
		_expect(stable and seen, mount + " 原地攻击使用专属动作")
		_expect(sprite.get_pose() == CharacterSheet.POSE_IDLE, mount + " 收招回到骑乘待机")
		var base_size := sprite.portrait.pixel_size
		rider.isDead = true
		battle._on_unit_death(rider)
		sprite.update_state()
		await create_timer(0.74).timeout
		_expect(sprite.visible and sprite.portrait.texture == Riding.special_frame("hero", mount, Riding.Special.FALL, 11), mount + " 倒地不回弹")
		var layout := Riding.HORSE_ATTACK_LAYOUT if Riding.is_horse(mount) else Riding.WYVERN_ATTACK_LAYOUT
		_expect(is_equal_approx(sprite.portrait.pixel_size, base_size * layout.x) and is_equal_approx(sprite.portrait.offset.y, layout.y), "倒地沿用骑战比例和脚点")
		await create_timer(0.40).timeout
		_expect(not sprite.visible, "倒地后淡出")
		battle._history_flow._apply_snapshot(battle._action_history.baseline)
		_expect(sprite.visible and sprite.get_pose() == CharacterSheet.POSE_IDLE, "死亡回退恢复骑姿")
	battle.queue_free()
	await process_frame
	await process_frame
	print("battle_mount failures=", failures)
	quit(int(failures > 0))


func _check_stage_fall(stage, enemy: Dictionary) -> void:
	var camera := Camera3D.new()
	stage.add_child(camera)
	var target := UnitSprite3D.new()
	stage.add_child(target)
	target.setup_stage(enemy.duplicate(true), camera, Vector3.RIGHT)
	stage._sprites[enemy.id] = target
	target.set_pose(CharacterSheet.POSE_HURT)
	var hit_frame := target.portrait.texture
	var size := target.portrait.pixel_size
	_expect(is_equal_approx(size * 2, FreeCharacterSheet.pixel_size()), "沉浸舞台保持原比例")
	target._process(0.18)
	_expect(target.portrait.texture == hit_frame, "舞台骑兵受击期间不踏步")
	target.unit.isDead = true
	stage._fade_defeated_target(enemy.id)
	_expect(target.get_pose() == CharacterSheet.POSE_DOWNED and is_equal_approx(
		target.portrait.pixel_size, size * 1.25), "致死出手结束立即按骑战比例倒地")
	await create_timer(0.8).timeout
	_expect(target.visible and target._fall_index == 11, "特效停留期间保持倒地末帧")
	while not stage._death_tweens.is_empty():
		await process_frame
	stage._sprites.erase(enemy.id)
	target.queue_free()
	camera.queue_free()

extends SceneTree

const Loader = preload("res://scripts/core/battlefield_loader.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var loaded := Loader.load_battlefield_inline({
		"mapType": "scene", "rows": [".......", ".ffff.w", "......."],
		"block_layout": {"version": 1, "default_z": 0, "cells": [
			{"x": 0, "y": 0, "z": 2}, {"x": 1, "y": 0, "z": 1},
			{"x": 0, "y": 2, "z": 3},
		]},
		"playerUnits": [{"class": "swordsman", "x": 0, "y": 1}],
	})
	for i in 5:
		var member: Dictionary = loaded.chapter.playerUnits[0].duplicate(true)
		member.id = StringName("ally_%d" % i)
		loaded.chapter.playerUnits.append(member)
	var session := root.get_node("CampaignSession")
	session.configure_store_dir("user://town_outfit_contract")
	if not preload("res://tests/fixtures/campaign_fixture.gd").setup().ok or not session.create_profile("行营换装").ok:
		quit(1)
		return
	var profile: Dictionary = session.get_profile()
	loaded.chapter.playerUnits[0].name = "队长"
	var town = load("res://scripts/scenes/campaign_town.gd").new()
	town.party_roster = profile.roster
	town.chapter = loaded.chapter
	for action in ["units", "deploy", "skilltree", "shop", "inventory", "exit", "exit"]:
		town._facilities.append({"action": action, "label": action, "cells": [Vector2i(0, 1)]})
	var main = load("res://scenes/Campaign.tscn").instantiate()
	main.srpg_ui = false
	root.add_child(main)
	main._screens.add_child(town)
	main._town = town
	main._show_town()
	await process_frame
	await process_frame
	main.srpg_ui = true
	if not _check_system_menu(main, town):
		push_error("城镇 Esc 系统菜单存档、读取、设置或退出确认异常")
		quit(1)
		return
	main.srpg_ui = false
	if not await _check_cinematic(town, main):
		push_error("演绎模式应隐藏界面，铺满等高黑边，并由 Esc 无菜单退出")
		quit(1)
		return
	var high := Vector2i(0, 0)
	var stairs := [Vector2i(0, 1), Vector2i(1, 1), Vector2i(1, 0), high]
	if town.step(Vector2i.UP) or town._can_cross(high, town.hero.position) \
			or town._walking_path(high) != stairs or not town._walking_path(Vector2i(0, 2)).is_empty():
		push_error("应禁止跨越两层高差，沿单层台阶绕行，无法到达的高台应无路径")
		quit(1)
		return
	var bgm := root.get_node("Bgm") as AudioStreamPlayer
	var original := bgm.stream
	var shortcuts_ok := _check_shortcuts(town, main, bgm)
	town.facility_requested.connect(main._use_facility)
	town.get_node("LeftShortcuts/journal").pressed.emit()
	if not main.modal_open() or not main._modal_layer.get_child(0).get_node("%Empty").visible:
		push_error("任务入口应打开空日志")
		quit(1)
		return
	var close_journal := InputEventKey.new()
	close_journal.keycode = KEY_ESCAPE
	close_journal.pressed = true
	root.push_input(close_journal, true)
	await process_frame
	shortcuts_ok = shortcuts_ok and not main.modal_open()
	shortcuts_ok = shortcuts_ok and _check_outfit(town, session)
	var outfit := InputEventKey.new()
	outfit.keycode = KEY_C
	outfit.pressed = true
	root.push_input(outfit, true)
	var pan_ok := await _check_pan(town)
	var projection_ok := _check_projection(town)
	var follow := InputEventKey.new()
	follow.keycode = KEY_F
	follow.pressed = true
	root.push_input(follow, true)
	follow.echo = true
	root.push_input(follow, true)
	var sfx := root.get_node("Sfx")
	var frames := {}
	var steps := 0
	var cursor: int = sfx._pool_cursor
	town.set_lighting_cycle_progress(0.5)
	var lamp: OmniLight3D = town._lantern
	var failed := lamp.visible or lamp.light_energy != 0.0
	town.set_lighting_cycle_progress(0.0)
	var offset: Vector3 = lamp.global_position - town.actor.global_position
	if not lamp.visible or lamp.light_energy <= 0.0:
		failed = true
	var deadline := Time.get_ticks_msec() + 5000
	while Time.get_ticks_msec() < deadline:
		if not town.moving:
			if steps == 5:
				break
			if not town.step(Vector2i.RIGHT):
				failed = true
				break
			steps += 1
		await process_frame
		if not lamp.global_position.is_equal_approx(town.actor.global_position + offset):
			failed = true
		if town.actor.get_pose() != &"run":
			failed = true
		frames[hash(town.actor.portrait.texture.get_image().get_data())] = true
	var sounds: int = posmod(sfx._pool_cursor - cursor, sfx._pool.size())
	var blocked: bool = not town.step(Vector2i.RIGHT)
	await process_frame
	await process_frame
	var idle: bool = town.actor.get_pose() == &"idle"
	var silent: bool = posmod(sfx._pool_cursor - cursor, sfx._pool.size()) == sounds
	print("走格=%d 动作帧=%d 脚步=%d 水格阻挡=%s 待机=%s" % [steps, frames.size(), sounds, blocked, idle])
	var ok: bool = not failed and steps == 5 and frames.size() >= 4 and sounds == 5 and blocked and idle and silent \
			and sfx._last_play_at.has(&"step_plain") and sfx._last_play_at.has(&"step_forest")
	if town._followers.size() != 4:
		push_error("F 应开启跟随，含主角最多五人")
		ok = false
	for i in town._followers.size():
		var cell := Vector2i(4 - i, 1)
		var sprite: UnitSprite3D = town._followers[i]
		if sprite.unit.position != cell or not town.grid.unit_at(cell.x, cell.y).is_empty() or sprite.get_pose() != &"idle":
			push_error("队员应间隔一格停下，不占用寻路格")
			ok = false
	follow.echo = false
	root.push_input(follow, true)
	ok = ok and town._followers.is_empty() and town._unit_sprites.size() == 1
	if ok:
		ok = await _check_clicks(town)
	var wardrobe_key := InputEventKey.new()
	wardrobe_key.keycode = KEY_P
	wardrobe_key.pressed = true
	root.push_input(wardrobe_key, true)
	var dialog = main._modal_layer.get_node("Wardrobe")
	dialog.roles.select(1)
	dialog.roles.item_selected.emit(1)
	dialog.leader.button_pressed = true
	dialog.roles.select(0)
	dialog.roles.item_selected.emit(0)
	dialog.follow.button_pressed = false
	dialog.outfits.item_selected.emit(2)
	await process_frame
	var first: Vector2 = dialog._slots[0].get_global_rect().get_center() + Vector2(dialog.position)
	var third: Vector2 = dialog._slots[2].get_global_rect().get_center() + Vector2(dialog.position)
	var hover := InputEventMouseMotion.new()
	hover.position = third
	root.push_input(hover, true)
	var drag := InputEventMouseButton.new()
	drag.position = third
	drag.button_index = MOUSE_BUTTON_LEFT
	drag.pressed = true
	root.push_input(drag, true)
	var motion := InputEventMouseMotion.new()
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	motion.relative = Vector2(0, -14)
	motion.position = third + motion.relative
	root.push_input(motion, true)
	if not dialog.gui_is_dragging():
		push_error("拖动未开始 %s %s %s" % [third, dialog.gui_get_hovered_control(), dialog.size])
		shortcuts_ok = false
	motion.relative = first - motion.position
	motion.position = first
	root.push_input(motion, true)
	if dialog.gui_get_hovered_control() != dialog._slots[0] or dialog.gui_get_drag_data() != dialog._slots[2]:
		push_error("拖放目标异常 %s -> %s at %s, %s, %s" % [dialog.gui_get_drag_data(), dialog.gui_get_hovered_control(), first, third, dialog.get_mouse_position()])
		shortcuts_ok = false
	drag.position = first
	drag.pressed = false
	root.push_input(drag, true)
	if dialog._followers[0].id != dialog.members[4].id:
		push_error("将第三位拖至首位应保留其余跟随者顺序")
		shortcuts_ok = false
	dialog.get_ok_button().pressed.emit()
	var saved: Array = session.get_profile().roster
	shortcuts_ok = shortcuts_ok and town.hero.rosterId == saved[1].id and saved[1].townLeader \
		and not saved[0].townFollow and not town.party_roster.has(saved[0]) \
		and session.load_profile(profile.id).ok and session.get_profile().roster[1].townLeader \
		and String(FreeCharacterSheet.look_for_unit(session.get_profile().roster[0])).ends_with("@knight")
	var expected := [saved[4].id, saved[2].id, saved[3].id]
	if town.party_roster.map(func(u): return u.id) != expected:
		push_error("地图跟随顺序未更新 %s" % [town.party_roster.map(func(u): return u.id)])
		shortcuts_ok = false
	await process_frame
	root.push_input(wardrobe_key, true)
	dialog = main._modal_layer.get_node("Wardrobe")
	if dialog._followers.map(func(u): return u.id) != expected:
		push_error("读档后应还原跟随顺序")
		shortcuts_ok = false
	dialog.get_cancel_button().pressed.emit()
	town.facility_requested.disconnect(main._use_facility)
	session.leave_profile()
	session.delete_profile(profile.id)
	main.queue_free()
	await process_frame
	var passed: bool = ok and shortcuts_ok and pan_ok and projection_ok and bgm.stream == original and _check_water_flight()
	var released := await preload("res://tests/fixtures/sfx_cleanup.gd").release(self)
	if not released:
		push_error("退出前未释放城镇音效播放实例")
	quit(0 if passed and released else 1)


func _check_water_flight() -> bool:
	var loaded := Loader.load_battlefield_inline({
		"mapType": "scene", "rows": [".ww.", ".ww."],
		"block_layout": {"version": 1, "cells": [
			{"x": 1, "y": 0, "z": 2}, {"x": 1, "y": 1, "z": 2},
		]},
		"playerUnits": [{"characterId": "hero", "mountId": "wyvern", "x": 0, "y": 0}],
	})
	if not loaded.ok:
		push_error(loaded.error)
		return false
	var town = load("res://scripts/scenes/campaign_town.gd").new()
	town.chapter = loaded.chapter
	town.studio_preview = true
	root.add_child(town)
	var layers: Dictionary = town.renderer.atmosphere.layers
	var portrait: Sprite3D = town.actor.portrait
	var ok: bool = town.actor.rides_wyvern() and layers.has("Glints") and layers.has("Falls")
	for x in range(1, 4):
		var before := get_processed_tweens()
		if not ok or not town._start_step(Vector2i.RIGHT):
			ok = false
			break
		for tween in get_processed_tweens():
			if tween not in before:
				tween.custom_step(1.0)
		if x < 3:
			ok = portrait.no_depth_test and portrait.alpha_cut == SpriteBase3D.ALPHA_CUT_DISABLED \
				and portrait.render_priority > layers.Glints.material_override.render_priority \
				and portrait.render_priority > layers.Falls.material_override.render_priority
		else:
			ok = not portrait.no_depth_test and portrait.render_priority == 0 \
				and portrait.alpha_cut == SpriteBase3D.ALPHA_CUT_DISCARD
	town.free()
	if not ok:
		push_error("飞龙应绘制在波光和瀑布白沫上方，上岸后恢复地面深度测试")
	return ok


func _check_projection(town: Node) -> bool:
	var camera: Camera3D = town.board.camera
	var original := camera.global_transform
	var focus: Vector3 = camera.focus_position
	var key := InputEventKey.new()
	key.pressed = true
	var yaw: float = camera.target_yaw_radians
	for code in [KEY_Z, KEY_X]:
		key.keycode = code
		key.echo = false
		root.push_input(key, true)
		key.echo = true
		root.push_input(key, true)
		camera.advance(1.0)
		var expected := yaw - PI * 0.5 if code == KEY_Z else yaw
		if absf(angle_difference(camera.yaw_radians, expected)) > 0.001 or camera.focus_position != focus \
				or town._camera_relative_direction(Vector2i.RIGHT) != (Vector2i.DOWN if code == KEY_Z else Vector2i.RIGHT):
			push_error("Z/X 应绕焦点各旋转 90°，忽略重复按键，移动方向跟随视角")
			return false
	key.echo = false
	key.keycode = KEY_V
	var actor: UnitSprite3D = town.actor
	actor.set_pose(CharacterSheet.POSE_RUN, Vector3.RIGHT)
	actor._process(0.0)
	var diagonal := actor.portrait.texture
	root.push_input(key, true)
	key.echo = true
	root.push_input(key, true)
	var ok: bool = camera.projection == Camera3D.PROJECTION_PERSPECTIVE and "透视" in town._hint.text
	actor._process(0.0)
	var animation_ok := _check_run_frame(actor, FreeCharacterSheet.RUN_LEFT_ROW, true)
	var first_frame := actor.portrait.texture
	actor._process(0.15)
	animation_ok = animation_ok and actor.portrait.texture != first_frame
	var column := actor._animator.current_column()
	var change := InputEventKey.new()
	change.keycode = KEY_C
	change.pressed = true
	for dressed in [false, true]:
		root.push_input(change, true)
		if town.hero.jobOutfit != dressed or column == 0 or actor._animator.current_column() != column:
			push_error("移动中换装必须保留步态，实际帧 %d，预期 %d" % [actor._animator.current_column(), column])
			animation_ok = false
		animation_ok = animation_ok and _check_run_frame(actor, FreeCharacterSheet.RUN_LEFT_ROW, true)
	var rows := [FreeCharacterSheet.RUN_LEFT_ROW, FreeCharacterSheet.RUN_DOWN_ROW,
			FreeCharacterSheet.RUN_LEFT_ROW, FreeCharacterSheet.RUN_UP_ROW]
	var idle := [CharacterSheet.FRAME_SIDE, CharacterSheet.FRAME_FRONT,
			CharacterSheet.FRAME_SIDE, CharacterSheet.FRAME_BACK]
	for i in 4:
		camera.snap_to_angle(i * 90.0)
		actor._process(0.0)
		animation_ok = animation_ok and _check_run_frame(actor, rows[i], i == 0)
		actor.set_pose(CharacterSheet.POSE_IDLE)
		var standing := CharacterSheet.character_frame(actor._character_id, idle[i])
		animation_ok = animation_ok and actor.portrait.texture == standing and actor.portrait.flip_h == (i == 0)
		actor._process(0.15)
		animation_ok = animation_ok and actor.portrait.texture != standing
		actor.set_pose(CharacterSheet.POSE_RUN)
	for i in 4:
		camera.snap_to_angle(45.0 + i * 90.0)
		for input_dir: Vector2i in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
			var grid_dir: Vector2i = town._camera_relative_direction(input_dir)
			actor.set_pose(CharacterSheet.POSE_RUN, Vector3(grid_dir.x, 0, grid_dir.y))
			if input_dir.x != 0:
				animation_ok = animation_ok and _check_run_frame(actor, FreeCharacterSheet.RUN_LEFT_ROW, input_dir.x > 0)
				continue
			var screen_dir := Vector2(-input_dir.y, input_dir.y)
			for pose in [CharacterSheet.POSE_RUN, CharacterSheet.POSE_IDLE]:
				actor.set_pose(pose)
				var clip := CharacterSheet.diagonal_clip(pose, screen_dir)
				animation_ok = animation_ok and actor._diagonal_clip == clip and actor.portrait.flip_h == (input_dir.y > 0)
				var first := actor.portrait.texture
				actor._process(0.2)
				animation_ok = animation_ok and first != null and actor.portrait.texture != first
	actor.set_pose(CharacterSheet.POSE_IDLE)
	actor.set_pose(CharacterSheet.POSE_RUN, Vector3.RIGHT)
	camera.snap_to_angle(rad_to_deg(yaw))
	actor._process(0.0)
	ok = ok and camera.focus_position == focus and not town._follow_actor
	var start: Vector2 = town.renderer.top_center_for(5, 1)
	var drag := Vector2(-42, 59)
	town.board.pan(drag.x, drag.y, start)
	ok = ok and town.renderer.top_center_for(5, 1).distance_to(start + drag) < 0.1
	town.board.pan(-drag.x, -drag.y, start + drag)
	for cell in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(3, 1)]:
		var point: Vector2 = town.renderer.top_center_for(cell.x, cell.y)
		ok = ok and town._pick_battle_cell(point) == cell
	town.walk_to_screen(town.renderer.top_center_for(3, 1))
	ok = ok and town._route.size() == 4
	key.echo = false
	root.push_input(key, true)
	actor._process(0.0)
	animation_ok = animation_ok and actor.portrait.texture == diagonal and actor._diagonal_clip.y > 0
	actor.set_pose(CharacterSheet.POSE_IDLE)
	var idle_diagonal := actor.portrait.texture
	camera.toggle_map_projection()
	actor._process(0.0)
	var side := CharacterSheet.character_frame(actor._character_id, CharacterSheet.FRAME_SIDE)
	animation_ok = animation_ok and actor.portrait.texture == side and actor.portrait.flip_h
	camera.snap_to_angle(180.0)
	actor._process(0.0)
	animation_ok = animation_ok and actor.portrait.texture == side and not actor.portrait.flip_h
	camera.snap_to_angle(rad_to_deg(yaw))
	actor._process(0.0)
	camera.toggle_map_projection()
	actor._process(0.0)
	animation_ok = animation_ok and actor.portrait.texture == idle_diagonal
	ok = ok and camera.projection == Camera3D.PROJECTION_ORTHOGONAL and "正交" in town._hint.text
	ok = ok and camera.global_transform.is_equal_approx(original) and town._route.size() == 4
	town.cancel_route()
	if not ok:
		push_error("V 切换应保留拖拽焦点、逐层拾取和寻路，忽略重复按键并还原正交视角")
	if not animation_ok:
		push_error("移动与待机应保持同一朝向，旋转或切换投影时同步更新透视与正交方向动画")
	return ok and animation_ok


func _check_run_frame(actor: UnitSprite3D, row: int, flip: bool) -> bool:
	var frame := actor.portrait.texture as AtlasTexture
	return frame != null and frame == FreeCharacterSheet.atlas_cell(actor._character_id, row, actor._animator.current_column()) \
			and actor.portrait.flip_h == flip


func _check_pan(town: Node) -> bool:
	var key := InputEventKey.new()
	key.keycode = KEY_SPACE
	key.pressed = true
	root.push_input(key, true)
	var click := InputEventMouseButton.new()
	click.position = town.renderer.top_center_for(2, 1)
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	root.push_input(click, true)
	var motion := InputEventMouseMotion.new()
	motion.relative = Vector2(70, -35)
	motion.position = click.position + motion.relative
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(motion, true)
	key.pressed = false
	root.push_input(key, true)
	root.push_input(motion, true)
	click.pressed = false
	root.push_input(click, true)
	await process_frame
	await process_frame
	var after: Vector2 = town.renderer.top_center_for(2, 1)
	if after.distance_to(motion.position) >= 1.0 or not town._route.is_empty() or town.moving:
		return false
	var board: IsoBoard = town.board
	var initial: float = board.camera.zoom
	var pinch := InputEventMagnifyGesture.new()
	pinch.factor = 1.25
	motion.button_mask = 0
	motion.position = town.get_node("EnvironmentControls").get_global_rect().get_center()
	root.push_input(motion, true)
	pinch.position = motion.position
	root.push_input(pinch, true)
	if not is_equal_approx(board._target_zoom, initial):
		push_error("环境面板上的手势不应缩放地图")
		return false
	motion.position = after
	root.push_input(motion, true)
	pinch.position = after
	root.push_input(pinch, true)
	board._process(2.0)
	if not is_equal_approx(board.camera.zoom, initial * 1.25) or town.renderer.top_center_for(2, 1).distance_to(after) > 0.1:
		push_error("平移后缩放应保持光标所在位置")
		return false
	pinch.factor = 0.8
	root.push_input(pinch, true)
	board._process(2.0)
	return is_equal_approx(board.camera.zoom, initial)


func _check_outfit(town: Node, session: Node) -> bool:
	var key := InputEventKey.new()
	key.keycode = KEY_C
	key.pressed = true
	var original: Texture2D = town.actor.portrait.texture
	root.push_input(key, true)
	var dressed: Texture2D = town.actor.portrait.texture
	var profile: Dictionary = session.get_profile()
	if not session.load_profile(profile.id).ok or not session.get_profile().roster[0].get("jobOutfit", false):
		push_error("队长换装应保存到首位队员，读档后仍有效")
		return false
	key.echo = true
	root.push_input(key, true)
	key.echo = false
	town._talking = true
	root.push_input(key, true)
	town._talking = false
	key.ctrl_pressed = true
	root.push_input(key, true)
	key.ctrl_pressed = false
	if original == dressed or town.actor.portrait.texture != dressed or "C 换回原皮" not in town._hint.text:
		push_error("C 应立即换装，长按、对话和组合键不得重复触发")
		return false
	root.push_input(key, true)
	return town.actor.portrait.texture == original and "C 换职业皮" in town._hint.text and not session.get_profile().roster[0].jobOutfit


func _check_system_menu(main: Node, town: Node) -> bool:
	var escape := InputEventKey.new()
	escape.keycode = KEY_ESCAPE
	escape.pressed = true
	for action in ["cancel", "save", "load", "settings", "quit"]:
		root.push_input(escape, true)
		if not main.modal_open():
			return false
		var menu: Node = main._modal_layer.get_child(0)
		var button := menu.find_child("Action_" + action, true, false) as Button
		if button == null or not menu.has_node("ModalLayout"):
			return false
		if action != "cancel":
			button.pressed.emit()
		match action:
			"save":
				if not main.modal_open() or "存档完成" not in main._modal_layer.get_child(0).find_child("ModalTitle", true, false).text:
					return false
			"load":
				if main.srpg_screen_id() != "saves" or main._srpg.get_view("saves")._delete.visible:
					return false
			"settings":
				if main.srpg_screen_id() != "settings":
					return false
			"quit":
				if not main.modal_open() or not main._modal_layer.get_child(0).find_child("Action_quit", true, false):
					return false
		root.push_input(escape, true)
		if main.modal_open() or main._town != town or not town.visible:
			return false
	return true


func _check_cinematic(town: Node, main: Node) -> bool:
	var help := town.get_node("TownHint")
	var controls := town.get_node("EnvironmentControls")
	var toggle := town.get_node("RightShortcuts/environment") as Button
	if help.visible or controls.visible:
		return false
	for expected in [true, false, true]:
		_click_at(toggle.get_global_rect().get_center())
		if controls.visible != expected:
			return false
	var hud := [controls,
		town.get_node("LeftShortcuts"), town.get_node("RightShortcuts"), town._markers, town._bubbles]
	town.get_node("EnvironmentControls/Rows/Row/Cinematic").pressed.emit()
	if not town._cinematic or hud.any(func(item): return item.is_visible_in_tree()):
		return false
	await town._bars_tween.finished
	var viewport := root.get_visible_rect().size
	var top: Rect2 = town.get_node("TownLetterbox/Top").get_global_rect()
	var bottom: Rect2 = town.get_node("TownLetterbox/Bottom").get_global_rect()
	if not top.is_equal_approx(Rect2(Vector2.ZERO, Vector2(viewport.x, viewport.y * 0.16))) \
			or not bottom.size.is_equal_approx(top.size) or not bottom.end.is_equal_approx(viewport):
		printerr([viewport, top, bottom])
		return false
	var original_size := root.size
	root.size = Vector2i(1152, 720)
	await process_frame
	var resized := root.get_visible_rect().size
	var resized_top: Rect2 = town.get_node("TownLetterbox/Top").get_global_rect()
	var resized_bottom: Rect2 = town.get_node("TownLetterbox/Bottom").get_global_rect()
	root.size = original_size
	await process_frame
	if not resized_top.size.is_equal_approx(Vector2(resized.x, resized.y * 0.16)) \
			or not resized_bottom.size.is_equal_approx(resized_top.size) or not resized_bottom.end.is_equal_approx(resized):
		return false
	var key := InputEventKey.new()
	key.pressed = true
	key.keycode = KEY_ESCAPE
	root.push_input(key, true)
	if help.visible or town._cinematic or main.modal_open() or not hud.all(func(item): return item.is_visible_in_tree()):
		return false
	_click_at(town.get_node("RightShortcuts/help").get_global_rect().get_center())
	await process_frame
	if not help.visible or not town._town_input_blocked() or "移动" not in town._hint.text:
		return false
	root.push_input(key, true)
	if help.visible or main.modal_open():
		return false
	key.keycode = KEY_H
	root.push_input(key, true)
	if not town._cinematic:
		return false
	root.push_input(key, true)
	await town._bars_tween.finished
	return not town._letterbox.visible and not town._tracker.visible


func _check_shortcuts(town: Node, main: Node, bgm: AudioStreamPlayer) -> bool:
	var left := town.get_node("LeftShortcuts")
	var right := town.get_node("RightShortcuts")
	var actions := []
	var map_clicks := []
	town.facility_requested.connect(func(action): actions.append(action))
	main._screens.gui_input.connect(func(event):
		if event is InputEventMouseButton and event.pressed:
			map_clicks.append(event.position))
	town.interact()
	town._route.append(Vector2i.ZERO)
	for button: Button in left.get_children() + right.get_children():
		var rect := button.get_global_rect()
		if button.scene_file_path != "res://ui/layouts/camp_shortcut.tscn" \
				or button.icon == null or button.text.is_empty() \
				or rect.size != Vector2(84, 84) or not root.get_visible_rect().encloses(rect):
			return false
		var font := button.get_theme_font("font")
		var text_width := font.get_string_size(button.text, HORIZONTAL_ALIGNMENT_LEFT, -1,
			button.get_theme_font_size("font_size")).x
		if text_width > rect.size.x - button.get_theme_stylebox("normal").get_minimum_size().x:
			return false
		if (rect.get_center().x < root.get_visible_rect().size.x / 2) != (button.get_parent() == left):
			return false
		_click_at(rect.get_center())
		if button.name == "help":
			_click_at(town.get_node("TownHint").get_node("%Close").get_global_rect().get_center())
			if town.get_node("TownHint").visible:
				return false
		elif button.name == "environment":
			_click_at(rect.get_center())
	var music := right.get_node("music") as Button
	var first := bgm.stream
	_click_at(music.get_global_rect().get_center())
	var switched: bool = first != bgm.stream and bgm.playing and bgm.stream.loop \
		and music.text in town.TRACKS.values() and music.size == Vector2(84, 84)
	print("快捷入口=%s 点击穿透=%s 切歌=%s" % [actions, map_clicks, switched])
	return actions == ["units", "deploy", "skilltree", "evolution", "journal", "shop", "exit"] \
			and map_clicks.is_empty() and town._route.is_empty() and switched


func _click(town: Node, cell: Vector2i) -> void:
	_click_at(town.renderer.top_center_for(cell.x, cell.y))


func _click_at(point: Vector2) -> void:
	var event := InputEventMouseButton.new()
	event.position = point
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = true
	root.push_input(event, true)
	event.pressed = false
	root.push_input(event, true)


func _check_clicks(town: Node) -> bool:
	await process_frame
	await process_frame
	# 直穿森林只需 5 步，绕到旁边的平原需 7 步，但战斗移动力消耗更低。
	_click(town, Vector2i(0, 1))
	var straight: bool = town._route.size() == 6 and town._route.all(func(cell): return cell.y == 1)
	if not straight:
		push_error("自由移动不应绕开可通行的森林：%s" % [town._route])
		return false
	var wall := Vector2i(4, 1)
	town.grid.building_cells["4,1"] = "tent"
	_click(town, wall)
	var blocked: bool = town._route.is_empty() and town.get_node("BattleToast").visible and "无法到达" in town.get_node("BattleToast").text
	_click(town, Vector2i(2, 1))
	var detour: bool = town._route.size() == 6 and not town._route.has(wall)
	var deadline := Time.get_ticks_msec() + 4000
	while (town.moving or not town._route.is_empty()) and Time.get_ticks_msec() < deadline:
		await process_frame
	await process_frame
	var arrived: bool = town.hero.position == Vector2i(2, 1) and town.actor.get_pose() == &"idle"
	# 角色已到达，允许跟随镜头完成短暂减速。
	var settle_until := Time.get_ticks_msec() + 300
	while not town.board.camera.focus_position.is_equal_approx(town.actor.global_position) and Time.get_ticks_msec() < settle_until:
		await process_frame
	arrived = arrived and town.board.camera.focus_position.is_equal_approx(town.actor.global_position)
	_click(town, Vector2i(0, 1))
	await process_frame
	await process_frame
	_click(town, Vector2i(3, 1))
	var redirected: bool = town.moving and not town._route.is_empty() and town._route.back() == Vector2i(3, 1)
	town.step(Vector2i.UP)
	var cancelled: bool = town._route.is_empty()
	print("点击阻挡=%s 绕行=%s 到达=%s 改道=%s 键盘接管=%s" % [blocked, detour, arrived, redirected, cancelled])
	return blocked and detour and arrived and redirected and cancelled

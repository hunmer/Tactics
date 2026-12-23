## 回溯预览和倒放只操作临时角色，确认播放结束后再由战斗场景提交快照。
extends RefCounted

const SpriteFlow = preload("res://scripts/battle/battle_sprite_flow.gd")
const MAX_STEPS := 12

var _battle
var _history: BattleActionHistory
var _modal: ColorRect
var _shade: Color
var _index := -1
var _sprites := {}
var _flow := SpriteFlow.new()
var _hidden: Array[Node] = []
var playing := false


func setup(battle) -> void:
	_battle = battle
	_history = battle._action_history
	_modal = battle.battle_ui.get_sidebar()
	_shade = _modal.color
	_modal.get_node("%RewindBack").pressed.connect(cancel)
	_modal.get_node("%RewindConfirm").pressed.connect(confirm)
	_modal.visibility_changed.connect(_on_visibility_changed)
	_flow.setup(battle.board, battle.renderer, battle.grid, battle.chapter, battle._sunlight, _sprites, Callable())


func _on_visibility_changed() -> void:
	if not _modal.visible and _modal.is_inside_tree():
		cancel()


func preview(index: int) -> void:
	if _index >= 0 or not _battle._can_rewind() or index < 0 or index >= _history.entries.size():
		return
	var snap := _history.rewind_target(index)
	if snap.is_empty():
		return
	_index = index
	_battle._handoff.cancel()
	var ui = _battle.battle_ui
	var overlays := [ui.srpg_hud, ui.menu_container, ui.preview_container, _battle.range_overlay]
	# 地面范围是 3D 网格，不继承 Node2D 覆盖层的可见性。
	for child in _battle.range_overlay.get_children():
		if child is Node3D:
			overlays.append(child)
	for node in _battle._unit_sprites.values() + overlays:
		if node.visible:
			_hidden.append(node)
			node.hide()
	_modal.get_node("%BattleIntelPanel").hide()
	_modal.color = Color.TRANSPARENT
	_modal.get_node("%RewindBar").show()
	var point := "战斗开始" if index == 0 else "第 %d 次行动后 · %s" % [index, _history.entries[index - 1].label]
	_modal.get_node("%RewindTarget").text = "预览 · 第 %d 回合\n%s" % [snap.turn, point]
	_modal.get_node("%RewindBack").grab_focus()
	_show_units(snap.units)


func _show_units(units: Dictionary) -> void:
	for id in _sprites:
		if not units.has(id) or units[id].isDead:
			_sprites[id].hide()
	for id in units:
		if units[id].isDead:
			continue
		var copy: Dictionary = units[id].duplicate(true)
		if not _sprites.has(id):
			_flow.spawn(copy, false)
		var sprite: UnitSprite3D = _sprites[id]
		sprite.unit = copy
		sprite.refresh_outfit()
		_flow.sync_facing(copy)
		sprite.update_state()


func cancel() -> void:
	if _index < 0 or playing:
		return
	_restore()
	if _modal.visible:
		_battle.battle_ui.open_action_history()


func _restore() -> void:
	_index = -1
	for sprite in _sprites.values():
		sprite.hide()
		sprite.queue_free()
	_sprites.clear()
	for node in _hidden:
		if is_instance_valid(node):
			node.show()
	_hidden.clear()
	_modal.color = _shade
	_modal.get_node("%RewindBar").hide()
	_modal.get_node("%BattleIntelPanel").show()
	_modal.get_node("%RewindBack").show()
	_modal.get_node("%RewindConfirm").show()


func confirm() -> void:
	if playing or _index < 0 or not _battle._can_rewind():
		return
	playing = true
	_modal.get_node("%RewindBack").hide()
	_modal.get_node("%RewindConfirm").hide()
	var live := {}
	for unit in _battle.turn.units:
		live[unit.id] = unit
	_show_units(live)
	var count := _history.entries.size() - _index
	var steps := mini(count, MAX_STEPS)
	var duration := clampf(1.6 / steps, 0.10, 0.32)
	# 整段共用一次冷色淡出，避免长历史快速闪屏。
	_modal.create_tween().tween_property(_modal, "color", Color(0.2, 0.6, 1.0, 0.03), duration * steps).from(Color(0.2, 0.6, 1.0, 0.22))
	for step in range(1, steps + 1):
		var target := _history.entries.size() - ceili(float(count * step) / steps)
		var snap := _history.rewind_target(target)
		_modal.get_node("%RewindTarget").text = "◀◀  回溯中 · 第 %d 回合    %d / %d" % [snap.turn, step, steps]
		var tween: Tween = _modal.create_tween().set_parallel()
		tween.tween_interval(duration)
		for id in _sprites:
			var sprite: UnitSprite3D = _sprites[id]
			if not sprite.visible or not snap.units.has(id) or snap.units[id].isDead:
				continue
			var dest := sprite._b2_cell_world(snap.units[id].position)
			if not sprite.global_position.is_equal_approx(dest):
				sprite.set_pose(CharacterSheet.POSE_RUN, (sprite.global_position - dest).normalized())
				tween.tween_property(sprite, "global_position", dest, duration).set_trans(Tween.TRANS_SINE)
		await tween.finished
		_show_units(snap.units)
	var target_index := _index
	playing = false
	_restore()
	_battle._rewind_player_action(target_index)

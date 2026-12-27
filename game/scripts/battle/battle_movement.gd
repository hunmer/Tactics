## battle_movement.gd — 玩家移动、菜单返回、上下马和未提交位移的撤销。
extends RefCounted

const FacingRules = preload("res://scripts/systems/facing_rules.gd")

var _battle: Node2D
var _unit: Dictionary = {}
var _origin: Vector2i
var _facing: Vector2i
var _mount_changed := false


func _init(battle: Node2D) -> void:
	_battle = battle


func has_pending() -> bool:
	return not _unit.is_empty()


func clear() -> void:
	_unit = {}
	_mount_changed = false


func remember(unit: Dictionary) -> void:
	_unit = unit
	_origin = unit.position
	_facing = FacingRules.get_facing(unit)
	_mount_changed = false


func open_in_place() -> void:
	remember(_battle.selected_unit)
	_battle.battle_ui.open_unit_menu(_unit, _origin, _origin)


func can_choose_destination() -> bool:
	return _battle.mode == _battle.Mode.MENU and has_pending() and _unit.position == _origin \
		and not _unit.hasMoved and not _battle.battle_ui.has_action_submenu()


func resume_selection() -> void:
	clear()
	_battle.battle_ui.close_menu()
	_battle.mode = _battle.Mode.UNIT_SELECTED


## 子菜单先退回行动菜单，保留原始出发点供下次取消。
func back_to_menu() -> bool:
	var ui = _battle.battle_ui
	if ui.go_back_in_action_menu():
		return true
	var unit: Dictionary = _unit if has_pending() else _battle.selected_unit
	if unit.is_empty():
		return false
	ui.cancel_action_preview()
	ui.close_menu()
	ui.open_unit_menu(unit, unit.position, _origin if has_pending() else unit.position)
	return true


func move(u: Dictionary, target: Vector2i) -> void:
	var from_pos: Vector2i = u.position
	var path: Array = _battle.grid.find_path(from_pos, target, u.moveType, u.stats.mov)
	_battle._clear_range_highlight()
	if path.is_empty():
		_battle._select_unit(u)
		return
	if path.size() == 1:
		open_in_place()
		return
	_battle.mode = _battle.Mode.ANIMATING
	# 取消行动菜单时恢复移动前的位置和朝向。
	remember(u)
	var us: UnitSprite3D = _battle._unit_sprites[u.id]
	await _battle.turn_director.move_unit(us, path, true)
	await _battle._startup.teach_terrain(_battle.grid.tile_at(target.x, target.y))
	if not is_instance_valid(_battle) or not _battle.is_inside_tree():
		return
	_battle.battle_ui.open_unit_menu(u, target, from_pos)
	_battle._update_attack_preview_targets(target)
	_battle._range_preview.update_threat_arrows(_battle.selected_unit, target)


func _switch_mount_mode(u: Dictionary, animate := false) -> void:
	if u.has("mountedMoveType"):
		u.moveType = StringName(u.mountedMoveType)
		u.erase("mountedMoveType")
	else:
		u.mountedMoveType = u.moveType
		u.moveType = &"foot"
	if _battle._unit_sprites.has(u.id):
		var sprite: UnitSprite3D = _battle._unit_sprites[u.id]
		sprite.refresh_outfit(animate)


func toggle_mount(u: Dictionary) -> void:
	var origin: Vector2i = _origin if has_pending() else u.position
	_switch_mount_mode(u, true)
	_battle.battle_ui.close_menu()
	if u.position == origin:
		clear()
		_battle._select_unit(u)
	else:
		# 撤销位移时也要恢复出发时的模式，避免回到坐骑无法站立的格子。
		_mount_changed = not _mount_changed
		_battle.battle_ui.open_unit_menu(u, u.position, origin)


## 原地打开的菜单只需重新选中，实际移动还要还原占位、朝向和立绘。
func cancel() -> void:
	_battle.battle_ui.cancel_action_preview()
	_battle.battle_ui.close_menu()
	if not has_pending():
		return
	var u := _unit
	var from := _origin
	var facing := _facing
	if _mount_changed:
		_switch_mount_mode(u)
	clear()
	if u.position != from:
		_battle.grid.place_unit(u, from.x, from.y)
		u[&"facing"] = facing
		# 视觉朝向一并恢复（update_state 不处理朝向，sprite 仍停在移动末段朝向）。
		_battle._sync_sprite_facing(u)
		u.hasMoved = false
		if _battle._unit_sprites.has(u.id):
			var sprite: UnitSprite3D = _battle._unit_sprites[u.id]
			sprite.global_position = sprite._b2_cell_world(from)
			sprite.update_state()
	assert(_battle.grid.unit_at(from.x, from.y).get(&"id", &"") == u.id, "撤销后网格占位必须回到出发点")
	_battle.cursor_pos = from
	_battle.cursor_visible = true
	# 重新选中：重算移动/攻击范围、高亮、光标归位。
	_battle._select_unit(u)

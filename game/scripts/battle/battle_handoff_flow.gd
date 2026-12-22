## 玩家行动交接、Q/E 选人和镜头聚焦。场景保留输入条件和选择状态。
extends RefCounted

const DELAY := 0.35
const FOCUS_DURATION := 0.38
const CURSOR_DURATION := 0.12

var _handoff: Tween
var _focus: Tween


func schedule(owner: Node, callback: Callable) -> void:
	_handoff = owner.create_tween()
	_handoff.tween_interval(DELAY)
	_handoff.tween_callback(callback)


func cancel() -> void:
	if _handoff != null:
		_handoff.kill()
		_handoff = null
	stop_focus()


func stop_focus() -> void:
	if _focus != null:
		_focus.kill()
		_focus = null


## 自动交接允许原地行动，手动切换只选有合法移动落点的其他单位。
func next_ready(units: Array, grid: GridSystem, previous_id: StringName, step: int, require_move: bool) -> Dictionary:
	var current_index := units.find_custom(func(unit: Dictionary) -> bool: return unit.id == previous_id)
	if current_index == -1 and step < 0:
		current_index = 0
	for offset in range(1, units.size() + 1):
		var next_unit: Dictionary = units[posmod(current_index + offset * step, units.size())]
		if next_unit.faction != &"player" or next_unit.isDead or next_unit.hasActed:
			continue
		if require_move and (next_unit.id == previous_id or not _has_legal_move(grid, next_unit)):
			continue
		return next_unit
	return {}


func _has_legal_move(grid: GridSystem, unit: Dictionary) -> bool:
	var movement: int = unit.stats.mov
	if unit.hasMoved or movement <= 0:
		return false
	var pos: Vector2i = unit.position
	var reachable := grid.compute_move_range(pos.x, pos.y, unit.moveType, movement, unit.faction)
	for cell_key: String in reachable:
		if grid.unit_at(cell_key.get_slice(",", 0).to_int(), cell_key.get_slice(",", 1).to_int()).is_empty():
			return true
	return false


func focus(owner: Node, board: IsoBoard, sprite: UnitSprite3D) -> void:
	if not is_instance_valid(sprite):
		return
	focus_position(owner, board, sprite.global_position, FOCUS_DURATION, Tween.EASE_IN_OUT)


func focus_position(owner: Node, board: IsoBoard, target: Vector3, duration: float, easing: Tween.EaseType) -> void:
	stop_focus()
	_focus = owner.create_tween().set_trans(Tween.TRANS_SINE).set_ease(easing)
	_focus.tween_property(board.camera, "focus_position", target, duration)

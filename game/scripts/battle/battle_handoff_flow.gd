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


## 只在换人时判一次。以躯干下部为视线落点，脚边少量重叠不触发旋转。
func reveal_selected(board: IsoBoard, sprite: UnitSprite3D, sprites: Dictionary, terrain_query: Callable) -> bool:
	if not is_instance_valid(sprite) or not is_instance_valid(board.camera):
		return false
	var camera := board.camera
	var point := sprite.global_position + Vector3.UP * sprite.visible_body_height() * 0.35
	var cell: Vector2i = sprite.unit.position
	var radius := Vector2i(10, 10)
	var candidates: Array = terrain_query.call(cell - radius, cell + radius)
	for other: UnitSprite3D in sprites.values():
		if not is_instance_valid(other) or other == sprite or not other.is_visible_in_tree() or other.unit.isDead:
			continue
		var feet := other.global_position
		candidates.append({"cell": other.unit.position, "center": feet, "top": feet.y + other.visible_body_height()})
	# 正交镜头的视线平行，沿候选方向反推相机位置，无需实际旋转或隐藏场景节点。
	var query := func(_lo: Vector2i, _hi: Vector2i) -> Array: return candidates
	var pitch: float = camera.target_elevation_radians
	for degrees in [0, 90, -90, 180, 45, -45, 135, -135]:
		var yaw: float = camera.target_yaw_radians + deg_to_rad(degrees)
		var eye := point + Vector3(sin(yaw), tan(pitch), cos(yaw)) * 8.0
		var hits := BattleOccluder.compute(eye, [point], query)
		if hits.columns.is_empty() and hits.props.is_empty():
			if degrees == 0:
				return false
			camera.set_view_angle(rad_to_deg(yaw))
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

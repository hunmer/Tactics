## 战斗输入路由。处理 GUI 前后的事件优先级、快捷键、地图缩放与拖拽。
extends RefCounted

## 方向键与 WASD 共用移动方向，允许系统按键重复事件。
const CURSOR_KEY_DIRECTIONS := {
	KEY_UP: Vector2i.UP,
	KEY_W: Vector2i.UP,
	KEY_DOWN: Vector2i.DOWN,
	KEY_S: Vector2i.DOWN,
	KEY_LEFT: Vector2i.LEFT,
	KEY_A: Vector2i.LEFT,
	KEY_RIGHT: Vector2i.RIGHT,
	KEY_D: Vector2i.RIGHT,
}

var _key_handlers: Dictionary = {}
var _battle: Node2D
var _ui: BattleUI:
	get: return _battle.battle_ui
var panning := false
var space_pan_active := false
var _pan_last := Vector2.ZERO
var _dragged := false


func _init(battle: Node2D) -> void:
	_battle = battle


func cancel_pan() -> void:
	panning = false
	_dragged = false
	space_pan_active = false


func _is_presentation_skip_event(event: InputEvent) -> bool:
	if event is InputEventKey:
		var key := event as InputEventKey
		return key.pressed and not key.echo and key.keycode in [
			KEY_SPACE, KEY_ENTER, KEY_KP_ENTER, KEY_ESCAPE
		]
	if event is InputEventMouseButton:
		var mouse := event as InputEventMouseButton
		return mouse.pressed and mouse.button_index == MOUSE_BUTTON_LEFT
	return false


## GUI 分发前处理剧情、回溯、跳过演出和菜单快捷键。
func handle_input(event: InputEvent) -> void:
	if _battle._story_flow != null and _battle._story_flow.dialogue_active():
		return  # 让剧情视图收到点击，不走 ANIMATING 的跳过逻辑。
	if _battle._rewind_preview.playing:
		_battle.get_viewport().set_input_as_handled()
		return
	# B2 遭遇转场期间锁死平移、缩放与旋转。
	if _battle.mode == _battle.Mode.ANIMATING:
		_consume_animation(event)
		return
	if event is InputEventKey:
		var key := event as InputEventKey
		var menu_open: bool = _battle.mode == _battle.Mode.MENU and _ui != null and not _ui.is_intel_modal_open()
		if menu_open and key.pressed and key.keycode in [KEY_UP, KEY_DOWN, KEY_W, KEY_S, KEY_ENTER, KEY_KP_ENTER, KEY_J]:
			var repeated_confirm: bool = key.echo and not CURSOR_KEY_DIRECTIONS.has(key.keycode)
			if repeated_confirm or _ui.handle_action_menu_shortcut(key.keycode):
				_battle.get_viewport().set_input_as_handled()
				return
		if key.is_action_pressed("ui_cancel") or key.is_action_pressed("menu_back"):
			_battle._on_cancel()
			_battle.get_viewport().set_input_as_handled()
			return
	if _ui != null and _ui.is_intel_modal_open():
		return
	if event is InputEventKey and event.keycode == KEY_SPACE and not event.echo:
		space_pan_active = event.pressed
		_battle.get_viewport().set_input_as_handled()
		return
	if event is InputEventGesture:
		handle_map_zoom(event)


## 战场、地图预览和城镇共用倍率与缓动。跟随时保持角色焦点，手动浏览时锚定光标。
func handle_map_zoom(event: InputEvent, follow_focus := false) -> void:
	var factor: float
	if event is InputEventMagnifyGesture:
		if event.factor <= 0.0 or not is_finite(event.factor):
			return
		factor = clampf(1.0 / event.factor, 0.5, 2.0)
	elif event is InputEventPanGesture:
		if absf(event.delta.y) <= absf(event.delta.x):
			return
		factor = clampf(1.0 + event.delta.y * 0.08, 0.75, 1.25)
	elif event is InputEventMouseButton and event.pressed:
		match event.button_index:
			MOUSE_BUTTON_WHEEL_UP:
				factor = 0.9
			MOUSE_BUTTON_WHEEL_DOWN:
				factor = 1.1
			_:
				return
	else:
		return
	if _ui != null and _ui.is_over_ui(event.position):
		return
	_battle.board.zoom_by(factor, Vector2.INF if follow_focus else event.position, _battle.get_viewport_rect().size)
	_battle.get_viewport().set_input_as_handled()


func handle_unhandled(event: InputEvent) -> void:
	if _battle._story_flow != null and _battle._story_flow.dialogue_active():
		_battle.get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.keycode == KEY_V and (event.is_command_or_control_pressed() or event.alt_pressed):
		return
	if event is InputEventKey and event.keycode == KEY_B and event.get_modifiers_mask() != 0:
		return
	if _battle._studio_map_preview:
		handle_studio_preview_input(event)
		return
	# 场景判定当前章节能否重看教学，成功开卡后才消费 F1。
	if event is InputEventKey and event.keycode == KEY_F1 and event.pressed and not event.echo:
		if _battle._startup.try_replay_tutorial():
			_battle.get_viewport().set_input_as_handled()
		return
	if _battle.mode == _battle.Mode.ANIMATING:
		if _ui != null and _ui.is_showing_objectives():
			_battle.get_viewport().set_input_as_handled()
		else:
			_consume_animation(event)
		return
	if _ui != null and _ui.is_intel_modal_open():
		if event is InputEventKey and event.keycode == KEY_I and event.pressed and not event.echo:
			_battle._toggle_battle_panel()
		_battle.get_viewport().set_input_as_handled()
		return
	if event is InputEventKey:
		handle_key_input(event as InputEventKey)
	elif event is InputEventMouseButton:
		_handle_mouse_button_input(event as InputEventMouseButton)
	elif event is InputEventMouseMotion:
		if panning:
			_handle_pan_motion(event)
		else:
			_handle_hover_motion(event)


## 演出期间只保留「跳过」语义，其余输入一律吞掉。
func _consume_animation(event: InputEvent) -> void:
	if _is_presentation_skip_event(event):
		if _ui != null and _ui.is_presentation_active():
			_ui.skip_presentation()
		else:
			_battle._skip_action_presentation()
	_battle.get_viewport().set_input_as_handled()


func handle_studio_preview_input(event: InputEvent) -> void:
	if event is InputEventGesture:
		handle_map_zoom(event)
	elif event is InputEventMouseButton:
		match event.button_index:
			MOUSE_BUTTON_LEFT, MOUSE_BUTTON_MIDDLE:
				_handle_middle_click(event)
			MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
				handle_map_zoom(event)
	elif event is InputEventMouseMotion and panning:
		_battle.board.pan(event.relative.x, event.relative.y, event.position - event.relative)
	elif event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_B:
				_battle._toggle_building_pilot()
			KEY_V:
				_battle._toggle_map_projection()
			KEY_Z, KEY_X:
				_battle._rotate_camera(-1 if event.keycode == KEY_Z else 1)
			KEY_R:
				_battle._reset_camera_rotation()
			KEY_ESCAPE:
				_battle.get_tree().quit()


func handle_key_input(k: InputEventKey) -> void:
	if not k.pressed or (k.echo and not CURSOR_KEY_DIRECTIONS.has(k.keycode)):
		return
	if not k.echo and _ui != null and _ui.handle_action_menu_shortcut(k.keycode):
		_battle.get_viewport().set_input_as_handled()
		return
	var handler: Callable = key_route().get(k.keycode, Callable())
	if handler.is_valid():
		handler.call()
		if k.keycode in [KEY_Q, KEY_E, KEY_Z, KEY_X]:
			_battle.get_viewport().set_input_as_handled()


func key_route() -> Dictionary:
	if _key_handlers.is_empty():
		_key_handlers = {
			KEY_ESCAPE: Callable(_battle, "_on_cancel"),
			KEY_K: Callable(_battle, "_on_cancel"),
			KEY_ENTER: Callable(_battle, "_on_confirm"),
			KEY_Z: Callable(_battle, "_rotate_camera").bind(-1),
			KEY_J: Callable(_battle, "_on_confirm"),
			KEY_Q: Callable(_battle, "_cycle_movable_unit").bind(-1),
			KEY_E: Callable(_battle, "_cycle_movable_unit").bind(1),
			KEY_X: Callable(_battle, "_rotate_camera").bind(1),
			KEY_V: Callable(_battle, "_toggle_map_projection"),
			KEY_R: Callable(_battle, "_reset_camera_rotation"),
			KEY_T: Callable(_battle, "_toggle_enemy_danger"),
			KEY_G: Callable(_battle, "_toggle_all_enemy_danger"),
			KEY_I: Callable(_battle, "_toggle_battle_panel"),
		}
		if not _battle._building_pilot.is_empty():
			_key_handlers[KEY_B] = _battle._toggle_building_pilot
		for key: Key in CURSOR_KEY_DIRECTIONS:
			var direction: Vector2i = CURSOR_KEY_DIRECTIONS[key]
			_key_handlers[key] = Callable(_battle, "_move_cursor").bind(direction.x, direction.y)
	return _key_handlers


func _handle_mouse_button_input(mb: InputEventMouseButton) -> void:
	match mb.button_index:
		MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
			handle_map_zoom(mb)
		MOUSE_BUTTON_LEFT:
			_handle_left_click(mb)
		MOUSE_BUTTON_RIGHT:
			_handle_right_click(mb)
		MOUSE_BUTTON_MIDDLE:
			_handle_middle_click(mb)


## 左键：按下（B2）进入平移；释放时非空格平移/非拖拽视为选格点击。
func _handle_left_click(mb: InputEventMouseButton) -> void:
	if mb.pressed:
		panning = true
		_pan_last = mb.position
	else:
		# 左键释放：非平移、非拖拽时视为选格点击
		if not space_pan_active and not _dragged:
			_battle._on_tile_click_at_screen(mb.position)
		panning = false
		_dragged = false


## 右键：查看单位详情面板（任意阵营，不干扰左键的选中/攻击）。
func _handle_right_click(mb: InputEventMouseButton) -> void:
	if not mb.pressed:
		return
	if _ui.is_over_ui(mb.position):
		return
	if _ui.is_picking_area():
		_battle._on_cancel()
		return
	var detail_cell: Vector2i = _battle._pick_battle_cell(mb.position)
	if _battle.grid.in_bounds(detail_cell.x, detail_cell.y):
		var du: Dictionary = _battle.grid.unit_at(detail_cell.x, detail_cell.y)
		if not du.is_empty():
			_ui.open_unit_detail(du)


## 中键：B2 平移拖拽（按下/释放）。
func _handle_middle_click(mb: InputEventMouseButton) -> void:
	if mb.pressed:
		panning = true
		_pan_last = mb.position
	else:
		panning = false


## 平移拖拽：Ctrl 只水平转视角，否则平移棋盘；位移超阈值记为拖拽（抑制释放点击）。
func _handle_pan_motion(mm: InputEventMouseMotion) -> void:
	_battle._handoff.stop_focus()
	if mm.ctrl_pressed:
		_battle.board.camera.drag_by(Vector2(mm.position.x - _pan_last.x, 0.0))
	else:
		_battle.board.pan(mm.position.x - _pan_last.x, mm.position.y - _pan_last.y, _pan_last)
	_pan_last = mm.position
	if mm.relative.length() > 3:
		_dragged = true


func _handle_hover_motion(mm: InputEventMouseMotion) -> void:
	if _battle.mode == _battle.Mode.MENU and _ui.is_picking_area() and not _ui.is_over_ui(mm.position):
		var center: Vector2i = _battle._pick_battle_cell(mm.position)
		if center != _battle.cursor_pos and _battle.grid.in_bounds(center.x, center.y):
			_ui.aim_area(center)
		return
	if _battle.turn_director.is_hosting() or _battle.mode == _battle.Mode.ENEMY_TURN or _battle.mode == _battle.Mode.ANIMATING \
			or _ui.has_open_menu() or _ui.is_over_ui(mm.position):
		return
	var hover_cell: Vector2i = _battle._pick_battle_cell(mm.position)
	if hover_cell != _battle.cursor_pos:
		_battle.cursor_pos = hover_cell
		_battle.cursor_visible = true
		_battle.range_overlay.update_cursor_particles(hover_cell.x, hover_cell.y, true)
		if _battle.grid.in_bounds(hover_cell.x, hover_cell.y):
			Sfx.play(&"ui_grid", 0.045)
			_ui.show_info_at(hover_cell.x, hover_cell.y)
			_battle._update_hover_path(hover_cell)

## 战斗输入路由。处理 GUI 前后的事件优先级、快捷键、地图缩放与拖拽。
extends RefCounted

const Bindings := preload("res://scripts/input_bindings.gd")
var _axes := {}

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
	if event.is_action_pressed("ui_accept") or Bindings.pressed(event, "pan") or Bindings.pressed(event, "cancel"):
		return true
	if event is InputEventMouseButton:
		var mouse := event as InputEventMouseButton
		return mouse.pressed and mouse.button_index == MOUSE_BUTTON_LEFT
	return false


## GUI 分发前处理剧情、回溯、跳过演出和菜单快捷键。
func handle_input(event: InputEvent) -> void:
	if _battle.is_inside_tree() and event is not InputEventMouseMotion:
		_battle.get_node("/root/Settings").track_device(event)
	if _battle._story_flow != null and _battle._story_flow.dialogue_active():
		return  # 让剧情视图收到点击，不走 ANIMATING 的跳过逻辑。
	if _battle._rewind_preview.playing:
		_battle.get_viewport().set_input_as_handled()
		return
	if _ui != null and _ui.is_waiting_for_confirmation():
		return
	if _battle.mode == _battle.Mode.ANIMATING:
		_consume_animation(event)
		return
	if event is InputEventJoypadMotion:
		# 摇杆推到底只触发一次，回中后才可再次转镜头或移动。
		var direction := signi(roundi(event.axis_value))
		var last: int = _axes.get(event.axis, 0)
		_axes[event.axis] = direction
		if direction == last:
			_battle.get_viewport().set_input_as_handled()
			return
	if Bindings.pressed(event, "cancel"):
		_battle._on_cancel()
		_battle.get_viewport().set_input_as_handled()
		return
	if _ui != null and _ui.is_intel_modal_open():
		return
	if _battle.mode == _battle.Mode.MENU and _ui != null and not _ui.is_picking_area():
		var command := Bindings.first(event, Bindings.MENU.keys())
		if (event.is_echo() and event.is_action("ui_accept")) or (not command.is_empty() and _ui.handle_action_menu_shortcut(Bindings.MENU[command])):
			_battle.get_viewport().set_input_as_handled()
			return
	if event.is_action("tactics_pan", true) and not event.is_echo():
		space_pan_active = event.is_action_pressed("tactics_pan", false, true)
		_battle.get_viewport().set_input_as_handled()
		return
	if (event is InputEventJoypadMotion or event is InputEventJoypadButton) and _ui != null \
			and (_battle.mode in [_battle.Mode.IDLE, _battle.Mode.UNIT_SELECTED] or _ui.is_picking_area()) \
			and not _ui.has_open_menu():
		if handle_key_input(event):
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
	if _battle._studio_map_preview:
		handle_studio_preview_input(event)
		return
	# 场景判定当前章节能否重看教学，成功开卡后才消费 F1。
	if Bindings.pressed(event, "tutorial"):
		if _battle._startup.try_replay_tutorial():
			_battle.get_viewport().set_input_as_handled()
		return
	if _battle.mode == _battle.Mode.ANIMATING:
		if _ui != null and _ui.is_waiting_for_confirmation():
			_battle.get_viewport().set_input_as_handled()
		else:
			_consume_animation(event)
		return
	if _ui != null and _ui.is_intel_modal_open():
		if Bindings.pressed(event, "intel"):
			_battle._toggle_battle_panel()
		_battle.get_viewport().set_input_as_handled()
		return
	if event is InputEventKey or event is InputEventJoypadButton or event is InputEventJoypadMotion:
		handle_key_input(event)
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


func handle_key_input(event: InputEvent) -> bool:
	var route := key_route()
	var id := Bindings.first(event, route.keys())
	if id.is_empty():
		return false
	route[id].call()
	if _battle.is_inside_tree():
		_battle.get_viewport().set_input_as_handled()
	return true


func key_route() -> Dictionary:
	if _key_handlers.is_empty():
		_key_handlers = {
			"cancel": Callable(_battle, "_on_cancel"),
			"accept": Callable(_battle, "_on_confirm"),
			"rotate_left": Callable(_battle, "_rotate_camera").bind(-1),
			"rotate_right": Callable(_battle, "_rotate_camera").bind(1),
			"previous": Callable(_battle, "_cycle_movable_unit").bind(-1),
			"next": Callable(_battle, "_cycle_movable_unit").bind(1),
			"projection": Callable(_battle, "_toggle_map_projection"),
			"reset_camera": Callable(_battle, "_reset_camera_rotation"),
			"danger": Callable(_battle, "_toggle_enemy_danger"),
			"all_danger": Callable(_battle, "_toggle_all_enemy_danger"),
			"intel": Callable(_battle, "_toggle_battle_panel"),
			"end_turn": Callable(_battle, "_on_end_turn"),
		}
		if not _battle._building_pilot.is_empty():
			_key_handlers["building"] = _battle._toggle_building_pilot
		for id: String in Bindings.DIRECTIONS:
			var direction: Vector2i = Bindings.DIRECTIONS[id]
			_key_handlers[id] = Callable(_battle, "_move_cursor").bind(direction.x, direction.y)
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
			or (_ui.has_open_menu() and not _battle._movement.can_choose_destination()) or _ui.is_over_ui(mm.position):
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

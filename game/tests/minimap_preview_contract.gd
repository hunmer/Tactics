extends SceneTree

var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _expect(value: bool, message: String) -> void:
	if not value:
		failures += 1
		push_error(message)


func _settle() -> void:
	for i in range(5):
		await process_frame


func _run() -> void:
	root.size = Vector2i(1280, 800)
	root.content_scale_size = root.size
	var ui: Node = load("res://scripts/battle/battle_ui.gd").new()
	var hud := preload("res://scenes/BattleHud.tscn").instantiate() as SrpgBattleHud
	ui.srpg_hud = hud
	ui.add_child(hud)
	hud.action_requested.connect(ui._on_srpg_hud_action)
	root.add_child(ui)
	hud.set_model({"minimap": {"columns": 21, "rows": 21, "objective_cell": Vector2i(10, 10),
		"reinforcement_cells": [Vector2i(5, 5)]}})
	await _settle()
	var board := IsoBoard.new()
	root.add_child(board)
	ui.board = board
	var map := ui.srpg_hud.get_node("BattleMinimap/Content/Map") as SrpgMinimap
	var original := board.camera.position
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = map.get_global_rect().get_center()
	Input.parse_input_event(press)
	await process_frame
	var release := press.duplicate() as InputEventMouseButton
	release.pressed = false
	Input.parse_input_event(release)
	await _settle()
	_expect(board.camera.position == original, "短按小地图不移动镜头")
	Input.parse_input_event(press)
	await create_timer(0.32).timeout
	_expect(board.camera.preview_focus == IsoBoard.IsoProjection.grid_to_world(Vector2i(10, 10)), "长按小地图预览对应格")
	var travel := IsoBoard.IsoProjection.grid_to_world(Vector2i(10, 10))
	var distance := original.distance_to(board.camera.position)
	_expect(distance > 0.0 and distance < travel.length(), "预览平滑移入")
	var drag := InputEventMouseMotion.new()
	drag.button_mask = MOUSE_BUTTON_MASK_LEFT
	drag.position = map.global_position + map.size * (5.5 / 21.0)
	Input.parse_input_event(drag)
	await _settle()
	await create_timer(0.12).timeout
	var destination := original + IsoBoard.IsoProjection.grid_to_world(Vector2i(5, 5))
	_expect(board.camera.position.is_equal_approx(destination), "拖动更新预览")
	drag.position += map.size * Vector2(0.25, -0.25) / 21.0
	Input.parse_input_event(drag)
	await _settle()
	_expect(board.camera.preview_focus.is_equal_approx(IsoBoard.IsoProjection.visual_to_world(Vector2(5.25, 4.75))), "格内拖动按比例移动")
	release.position = Vector2.ZERO
	Input.parse_input_event(release)
	await create_timer(0.10).timeout
	distance = original.distance_to(board.camera.position)
	_expect(distance > 0.0 and distance < original.distance_to(destination), "松开平滑回位")
	await create_timer(0.20).timeout
	_expect(board.camera.preview_focus == Vector3.INF and board.camera.position == original, "图外松开恢复镜头")
	var before := map.size
	var wheel := press.duplicate() as InputEventMouseButton
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel.ctrl_pressed = true
	Input.parse_input_event(wheel)
	await _settle()
	_expect(map.size.x > before.x and map.size.y > before.y, "Ctrl＋滚轮放大小地图")
	_expect(map._point_at(map.size * 0.25).is_equal_approx(Vector2(4.75, 4.75)), "缩放后保持比例定位")
	wheel.position = map.get_global_rect().get_center()
	wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
	Input.parse_input_event(wheel)
	await _settle()
	_expect(map.size == before, "Ctrl＋滚轮缩回原尺寸")
	hud.set_model({"minimap": {"columns": 56, "rows": 56, "objective_cell": Vector2i(24, 25),
		"reinforcement_cells": [Vector2i(37, 7)]}})
	await _settle()
	var cell_size := map.size / 56.0
	_expect(map._cell_at(Vector2(24.5, 25.5) * cell_size + Vector2.UP * 4) == Vector2i(24, 25)
		and map._cell_at(Vector2(37.5, 7.5) * cell_size + Vector2.UP * 4) == Vector2i(37, 7),
		"56×56 小地图按住超出格子的符号边缘仍可定位")
	map.set_model({"columns": 56, "rows": 56})
	_expect(map.objective_cell == map.NO_CELL and map.reinforcement_cells.is_empty(), "更换模型不遗留标记")
	ui.board = null
	board.queue_free()
	ui.queue_free()
	await process_frame
	print("minimap_preview failures=", failures)
	quit(1 if failures else 0)

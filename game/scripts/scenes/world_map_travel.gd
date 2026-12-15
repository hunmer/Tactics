## 轨迹与人物共用一条弧长采样曲线。以底图尺寸计算，窗口缩放不改变落点。
extends Node2D

signal arrived(marker: Dictionary)

const Sheet = preload("res://scripts/characters/free_character_sheet.gd")
const GOLD := Color("ffdf82")
const INK := Color("452717")
const ATLAS_ID := &"hero"

var map_rect := Rect2()
var actor := Vector2.ZERO
var target := {}
var moving := false
var reduced := false
var _curve := Curve2D.new()
var _routes := {}
var _location := ""
var _route_size := Vector2.ONE
var _distance := 0.0
var _speed := 0.0
var _time := 0.0
var _step := -1
# 主角图集的 run_left 在第 8 行（从 0 起），第 9 行是背面。
var _side_row := int(Sheet.animation_spec(&"run_left").get("row", 8))
var _facing_right := false
var _sprite := Sprite2D.new()


func setup(start: Dictionary, markers: Array, reduce_motion: bool) -> void:
	actor = start.position
	_location = start.get("key", "")
	for marker in markers:
		var point: Dictionary = marker.point
		for route: Dictionary in point.get("routes", []):
			var path := PackedVector2Array()
			for v: Dictionary in route.via:
				path.append(Vector2(v.x, v.y).clamp(Vector2.ZERO, Vector2.ONE))
			_routes[[point.key, route.to]] = path
			var reverse := path.duplicate()
			reverse.reverse()
			_routes[[route.to, point.key]] = reverse
	# 无自定义路线的旧地图仍从附近营地出发。
	if _routes.is_empty():
		actor.x += 0.085 if actor.x < 0.5 else -0.085
		actor.y = clampf(actor.y + 0.065, 0.12, 0.95)
	reduced = reduce_motion
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_sprite.offset = Vector2(0, -31)
	add_child(_sprite)
	_update_pose()


func hover(marker: Dictionary) -> void:
	if moving:
		return
	target = marker
	_curve.clear_points()
	if not target.is_empty() and map_rect.has_area():
		_route_size = map_rect.size
		var start := actor * _route_size
		var end: Vector2 = target.point.position * _route_size
		var via: PackedVector2Array = _routes.get([_location, target.point.get("key", "")], PackedVector2Array())
		if via.is_empty():
			var delta := end - start
			var bend := delta.orthogonal().limit_length(240.0) * 0.23
			_curve.add_point(start, Vector2.ZERO, delta * 0.32 + bend)
			_curve.add_point(end, -delta * 0.32 + bend)
		else:
			_curve.add_point(start)
			for v in via:
				_curve.add_point(v * _route_size)
			_curve.add_point(end)
	queue_redraw()


func travel(marker: Dictionary) -> void:
	if moving:
		return
	hover(marker)
	_distance = 0.0
	_time = 0.0
	_step = -1
	var length := _curve.get_baked_length()
	_speed = length / clampf(length / 135.0, 0.9, 3.3)
	moving = true
	_sprite.z_index = 1
	if reduced or length < 1.0:
		_finish()


func resize_map(rect: Rect2) -> void:
	if map_rect == rect:
		return
	map_rect = rect
	_update_pose()
	# 行走中沿用起步时的曲线，避免缩放窗口后折返到已走过的途经点。
	if not moving and not target.is_empty():
		hover(target)
	queue_redraw()


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_time += delta
	if moving:
		_distance += delta * _speed
		if _distance >= _curve.get_baked_length():
			_finish()
			return
		var next := _curve.sample_baked(_distance) / _route_size
		if not is_equal_approx(next.x, actor.x):
			_facing_right = next.x > actor.x
		actor = next
		var step := int(_time * 3.0)
		if _step != step:
			_step = step
			get_node("/root/Sfx").play_step(&"plain")
	if not reduced:
		_update_pose()
		if not target.is_empty():
			queue_redraw()


func _finish() -> void:
	moving = false
	_sprite.z_index = 0
	var destination := target
	actor = destination.point.position
	_location = destination.point.get("key", "")
	hover({})
	_update_pose()
	arrived.emit(destination)


func _update_pose() -> void:
	var row := _side_row if moving else Sheet.IDLE_FRONT_ROW
	var frame := int(_time * (10 if moving else 5)) % 6
	_sprite.texture = Sheet.atlas_cell(ATLAS_ID, row, frame)
	_sprite.flip_h = moving and _facing_right
	_sprite.position = map_rect.position + actor * map_rect.size
	_sprite.scale = Vector2.ONE * clampf(map_rect.size.x / 1100.0, 0.65, 1.1)


func _draw() -> void:
	if not map_rect.has_area():
		return
	if not target.is_empty():
		var end: Vector2 = map_rect.position + target.point.position * map_rect.size
		var pulse := 0.0 if reduced else sin(_time * 6.0)
		var distance := 0.0
		while distance < _curve.get_baked_length():
			var dot := map_rect.position + _curve.sample_baked(distance) / _route_size * map_rect.size
			draw_circle(dot, 3.0, INK, true, -1, true)
			draw_circle(dot, 1.9, GOLD if distance >= _distance or not moving else Color.WHITE, true, -1, true)
			distance += 10.0
		for i in 4:
			var angle := i * PI / 2.0
			for width in [5.0, 2.0]:
				draw_arc(end, 13.0 + pulse * 2.0, angle - 0.58, angle + 0.58, 12, INK if width > 2 else GOLD, width, true)
	draw_set_transform(_sprite.position, 0, _sprite.scale * Vector2(1, 0.3))
	draw_circle(Vector2.ZERO, 13, Color("43241299"), true, -1, true)

## 战场剧场只移动表现节点。独立记录落点和占格，行动、存档、随机流始终看到原战局。
extends RefCounted

const ScriptData := preload("res://scripts/story/cutscene_script.gd")
const IsoProjection := preload("res://scripts/iso/iso_projection_3d.gd")
const Bubble := preload("res://scripts/scenes/town_bubble.gd")
const Dialogue := preload("res://scripts/battle/story_captions_overlay.gd")

var _battle: Node2D
var _dialogue: Dialogue
var _camera: Camera3D
var _focus: Vector3
var _following: UnitSprite3D
var _auto_follow := true
var _moving: Array[UnitSprite3D] = []
var _actors := {}
var _occupied := {}
var _before := {}
var _entrances := {}
var _guests := {}
var _tweens: Array[Tween] = []
var _weather_changed := false
var _bubble: Bubble


func _init(battle: Node2D, overlay: Dialogue) -> void:
	_battle = battle
	_dialogue = overlay


func begin(scene: Dictionary) -> void:
	for step: Dictionary in scene.steps:
		if step.op == "place" and step.to != null:
			_entrances[ScriptData.unit_ref(scene, step.actor)] = step.to
	_camera = _battle.board.camera
	_focus = _camera.focus_position
	for sprite: UnitSprite3D in _battle._unit_sprites.values():
		if sprite.visible and not sprite.unit.isDead:
			_actors[sprite] = sprite.unit.position
			_occupied[sprite.unit.position] = sprite


func finish() -> void:
	for guest: UnitSprite3D in _guests.values():
		guest.hide()
		guest.queue_free()
	for sprite: UnitSprite3D in _before:
		var state: Dictionary = _before[sprite]
		sprite.global_transform = state.transform
		sprite.set_pose(state.pose, state.facing)
		sprite.visible = state.visible
	_camera.focus_position = _focus
	if _weather_changed:
		set_weather(_battle.chapter.get("weather", "clear"),
			_battle.chapter.get("weather_level", ScriptData.DEFAULT_WEATHER_LEVEL))
	if is_instance_valid(_bubble):
		_bubble.queue_free()


func resolve_actor(ref: String) -> Variant:
	if _guests.has(ref):
		return _guests[ref]
	var units := _actors.keys().map(func(sprite): return sprite.unit)
	var unit := ScriptData.match_unit(units, ref if ref != ScriptData.LEADER_REF else "主角")
	if unit.is_empty() and ref == ScriptData.LEADER_REF:
		for candidate: Dictionary in units:
			if candidate.faction == &"player":
				unit = candidate
				break
	if unit.is_empty():
		return _reserve_actor(ref)
	var sprite: UnitSprite3D = _battle._unit_sprites[unit.id]
	if not _before.has(sprite):
		_before[sprite] = {transform = sprite.global_transform, visible = sprite.visible,
			pose = sprite._pose, facing = sprite.get_facing_world()}
	return sprite


## 仅显式安排落位的候补参与演出，不登记为战斗单位。
func _reserve_actor(ref: String) -> Variant:
	if not _entrances.has(ref):
		return null
	var initial := BattlefieldLoader.initial_units(_battle.chapter)
	if not initial.ok:
		return null
	var unit := ScriptData.match_unit(initial.units, ref)
	if unit.is_empty() or unit in _battle.chapter.playerUnits:
		return null
	unit.position = _entrances[ref]
	var guest: UnitSprite3D = _battle._sprites.create_sprite(unit)
	guest.hide()
	guest.hide_bar_for_dialogue = true
	_guests[ref] = guest
	_actors[guest] = Vector2i(-1, -1)
	return guest


func actor_world(sprite: UnitSprite3D) -> Vector3:
	return sprite.global_position


func cell_world(cell: Vector2i) -> Vector3:
	return IsoProjection.grid_to_world(cell, _battle.renderer.unit_level(cell.x, cell.y))


func on_screen(sprite: UnitSprite3D) -> bool:
	return Bubble.head_anchor_visible(_camera, sprite, _battle.get_viewport_rect().size)


func set_cinematic(_on: bool) -> void:
	pass # 整幕遮挡和输入锁由 BattleStoryFlow 管理。


func follow(sprite: Variant) -> void:
	_auto_follow = false
	_following = sprite
	if sprite != null:
		_camera.focus_position = actor_world(sprite)


func focus_camera(world: Vector3, seconds: float) -> void:
	# 机位或发言人接管镜头后，仍在异步移动的演员不能再拉回镜头。
	_following = null
	_moving.clear()
	_auto_follow = true
	if _camera.focus_position.is_equal_approx(world):
		return
	if seconds <= 0.0:
		_camera.focus_position = world
		return
	var tween := _battle.create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(_camera, "focus_position", world, seconds)
	await _play(tween)


func _play(tween: Tween) -> void:
	_tweens.append(tween)
	await tween.finished
	_tweens.erase(tween)


func hurry() -> void:
	for tween: Tween in _tweens.duplicate():
		if tween.is_valid():
			tween.custom_step(3600.0)


func _open(cell: Vector2i) -> bool:
	return not _occupied.has(cell) and _battle.grid.can_stand(cell.x, cell.y)


func _cross(a: Vector2i, b: Vector2i) -> bool:
	var renderer: Node = _battle.renderer
	return _open(b) and absi(renderer.unit_level(a.x, a.y) - renderer.unit_level(b.x, b.y)) <= 1


func _reserve(sprite: UnitSprite3D, goal: Vector2i) -> void:
	_occupied.erase(_actors[sprite])
	_actors[sprite] = goal
	_occupied[goal] = sprite


## 单位常以密集队形出战。按距目标的远近逐圈选点，同圈优先走最短路。
## 起点被围或已经在最近一圈时就地演出，不跨越角色或建筑。
func _approach(start: Vector2i, target: Vector2i) -> Array:
	var grid: GridSystem = _battle.grid
	if not grid.in_bounds(target.x, target.y):
		return []
	for radius in range(4):
		var best := []
		for dx in range(-radius, radius + 1):
			var dy := radius - absi(dx)
			for y in [0] if dy == 0 else [dy, -dy]:
				var cell := target + Vector2i(dx, y)
				if cell == start:
					return [start]
				if not _open(cell):
					continue
				if not grid.in_bounds(start.x, start.y):
					# 飞行演员从图外直达落点，不让寻路器访问图外格。
					return [start, cell]
				var path := grid.find_path(start, cell, &"foot", grid.width * grid.height, true, _cross)
				if not path.is_empty() and (best.is_empty() or best.size() > path.size()):
					best = path
		if not best.is_empty():
			return best
	return []


func move_actor(sprite: UnitSprite3D, to: Variant, run: bool, instant: bool) -> bool:
	var start: Vector2i = _actors[sprite]
	var target: Vector2i = _actors[to] if to is UnitSprite3D else to
	if start == Vector2i(-1, -1):
		return false
	var entering: bool = not _battle.grid.in_bounds(start.x, start.y)
	var path := _approach(start, target)
	if path.is_empty():
		push_warning("[cutscene] %s 无法靠近 %s，原地演出" % [sprite.unit.name, target])
		return false
	if path.size() == 1:
		return true
	_reserve(sprite, path.back())
	if instant:
		sprite.global_position = cell_world(path.back())
	else:
		var tween := sprite.create_tween()
		if _auto_follow:
			_moving.append(sprite)
			_following = sprite
			var start_focus: Vector3 = _camera.focus_position
			if not start_focus.is_equal_approx(sprite.global_position):
				tween.tween_method(func(t: float):
					if _following == sprite:
						_camera.focus_position = start_focus.lerp(sprite.global_position, t)
				, 0.0, 1.0, 0.32).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		var duration := 0.14 if run else 0.24
		if entering:
			duration = minf(1.2, duration * start.distance_to(path.back()))
		sprite.append_path(tween, path.slice(1), Callable(), false,
			null, minf(duration, 2.8 / path.size()), _track_actor.bind(sprite))
		await _play(tween)
		_moving.erase(sprite)
		if _auto_follow and _following == sprite:
			_following = null if _moving.is_empty() else _moving.back()
	return true


func _track_actor(_progress: float, sprite: UnitSprite3D) -> void:
	if _following == sprite:
		_camera.focus_position = sprite.camera_follow_position()


func place_actor(sprite: UnitSprite3D, to: Variant) -> void:
	if to == null:
		_occupied.erase(_actors[sprite])
		_actors[sprite] = Vector2i(-1, -1)
		sprite.hide()
	elif sprite.unit.get("moveType") == &"flying" and not _battle.grid.in_bounds(to.x, to.y):
		_occupied.erase(_actors[sprite])
		_actors[sprite] = to
		sprite.global_position = IsoProjection.grid_to_world(to, 3.0)
		sprite.show()
	elif _open(to):
		_reserve(sprite, to)
		sprite.global_position = cell_world(to)
		sprite.show()


func face(sprite: UnitSprite3D, world: Vector3) -> void:
	sprite.set_facing_world(world - sprite.global_position)


func set_weather(mode: String, level: int) -> void:
	_weather_changed = true
	_battle.renderer.atmosphere.set_weather(mode, level)


func say_box(said: Dictionary) -> void:
	await _dialogue.say(said)


func cancel_box() -> void:
	_dialogue.cancel_line()


func show_bubble(sprite: UnitSprite3D, text: String) -> void:
	if _bubble == null:
		_bubble = Bubble.new()
		_bubble.town = _battle
		_battle.add_child(_bubble)
	_bubble.show_text(text, sprite, _camera)
	_bubble.displayed = true


func reveal_bubble(progress: float) -> void:
	_bubble.reveal_text(progress)


func hide_bubble() -> void:
	_bubble.displayed = false

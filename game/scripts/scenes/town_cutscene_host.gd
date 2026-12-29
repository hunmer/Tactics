## town_cutscene_host.gd — campaign_town 的剧场舞台（cutscene_player 的 host 实现）。
##
## 把小镇已有能力包成播放器的鸭子接口：寻路走位（grid.find_path + append_path，
## 避开其他角色、逐级台阶限制同 _can_cross）、转向（set_facing_world）、镜头
## 移动/跟随（camera.focus_position，跟随沿用 town 临界阻尼）、头顶气泡（复用
## town_bubble，直接挂 town 下：_set_cinematic 会隐藏 _bubbles 调度器节点）、
## 旁白对话框（story_captions_overlay battle_mode，不盖背景、地图保持可见）。
## 场景地图没有结算：走位直接改单位格位，终点在本次会话内保留（不写存档）。
extends RefCounted

const CutsceneScript := preload("res://scripts/story/cutscene_script.gd")
const BubbleScript := preload("res://scripts/scenes/town_bubble.gd")
const CaptionsOverlay := preload("res://scripts/battle/story_captions_overlay.gd")
const WALK_STEP_SECONDS := 0.34
const RUN_STEP_SECONDS := 0.18
const ADJACENT: Array[Vector2i] = [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]

var town: Node
var _bubble: BubbleScript
var _box: Node
var _cinematic_before := false
var _focus: Tween
var _moved := {}
var _walks: Array[Tween] = []
var _staff_actor: UnitSprite3D


func _init(p_town: Node) -> void:
	town = p_town


func begin(_cutscene: Dictionary) -> void:
	_cinematic_before = town._cinematic
	town.begin_staging()
	_bubble = BubbleScript.new()
	_bubble.name = "CutsceneBubble"
	_bubble.town = town
	town.add_child(_bubble)


func finish() -> void:
	if _focus != null:
		_focus.kill()
	if is_instance_valid(_bubble):
		_bubble.queue_free()
	town._set_cinematic(_cinematic_before)
	town.end_staging(_moved.keys())


func resolve_actor(ref: String) -> Variant:
	if ref == CutsceneScript.LEADER_REF:
		return town.actor
	var units: Array = [town.hero]
	units.append_array(town.chapter.get("npcUnits", []))
	var unit := CutsceneScript.match_unit(units, ref)
	if unit.is_empty():
		return null
	return town._unit_sprites.get(unit.get(&"id", &""), null)


func actor_world(sprite: UnitSprite3D) -> Vector3:
	return sprite.global_position


func cell_world(cell: Vector2i) -> Vector3:
	return town.actor._b2_cell_world(cell)


func on_screen(sprite: UnitSprite3D) -> bool:
	return BubbleScript.head_anchor_visible(town.board.camera, sprite, town.get_viewport_rect().size)


func set_cinematic(on: bool) -> void:
	town._set_cinematic(on)


func follow(sprite: Variant) -> void:
	town.set_follow_target(sprite)


func focus_camera(world: Vector3, seconds: float) -> void:
	town.set_follow_target(null)
	if _focus != null:
		_focus.kill()
	var camera: Camera3D = town.board.camera
	if seconds <= 0.0:
		camera.focus_position = world
		return
	_focus = town.create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_focus.tween_property(camera, "focus_position", world, seconds)
	await _focus.finished


## to：目标格（被占或不可站时改走其最近的可站邻格）或另一演员（走到其身旁）。
## instant=true（跳过）直接落位。返回是否找到路径。
func move_actor(sprite: UnitSprite3D, to: Variant, run: bool, instant: bool) -> bool:
	var unit: Dictionary = sprite.unit
	var start: Vector2i = unit.position
	var anchor: Vector2i = (to as UnitSprite3D).unit.position if to is UnitSprite3D else to
	var path := _route(unit, start, anchor, to is UnitSprite3D)
	if path.is_empty():
		push_warning("[cutscene] %s 无法走到 %s" % [unit.get("name", ""), str(anchor)])
		return false
	var goal: Vector2i = path.back()
	if goal == start:
		return true
	_moved[unit.id] = true
	town.grid.place_unit(unit, goal.x, goal.y)
	var leader: bool = sprite == town.actor
	if instant:
		sprite.set_facing_world(cell_world(goal) - cell_world(path[-2]))
		sprite.update_state()
		return true
	var strolling := sprite.strolling
	sprite.strolling = false
	if leader:
		town.moving = true
	var tween := sprite.create_tween()
	sprite.append_path(tween, path.slice(1), town._play_step, false, null,
		RUN_STEP_SECONDS if run else WALK_STEP_SECONDS)
	_walks.append(tween)
	await tween.finished
	_walks.erase(tween)
	if leader:
		town.moving = false
	if is_instance_valid(sprite):
		sprite.strolling = strolling
		sprite.update_state()
	return true


## 直接落位（出场）或退场（to = null）。退场只收起立绘和占格，单位数据保留，可再次出场。
func place_actor(sprite: UnitSprite3D, to: Variant) -> void:
	var unit: Dictionary = sprite.unit
	var grid: GridSystem = town.grid
	if to == null:
		if grid.unit_at(unit.position.x, unit.position.y).get(&"id") == unit.id:
			grid.cell_to_unit[unit.position.y][unit.position.x] = null
		sprite.hide()
		return
	var goal: Vector2i = to
	if not _standable(goal, unit):
		var open := ADJACENT.map(func(step): return goal + step).filter(func(cell): return _standable(cell, unit))
		if open.is_empty():
			push_warning("[cutscene] %s 无法落位 %s" % [unit.get("name", ""), goal])
			return
		goal = open[0]
	# 退场后原格可能已站了别人，不能沿用 place_unit 清空旧格。
	if grid.unit_at(unit.position.x, unit.position.y).get(&"id") != unit.id:
		unit.position = Vector2i(-1, -1)
	grid.place_unit(unit, goal.x, goal.y)
	_moved[unit.id] = true
	sprite.set_pose(&"idle")
	sprite.update_state()


func set_weather(mode: String, level: int = CutsceneScript.DEFAULT_WEATHER_LEVEL) -> void:
	town.set_weather(mode, level)


## 跳过：进行中的走位与镜头补间直接快进到终点（回调照常触发）。
func hurry() -> void:
	for tween: Tween in _walks.duplicate() + ([_focus] if _focus != null else []):
		if tween.is_valid() and tween.is_running():
			tween.custom_step(3600.0)


func face(sprite: UnitSprite3D, world: Vector3) -> void:
	sprite.set_facing_world(world - sprite.global_position)


func show_bubble(sprite: UnitSprite3D, text: String) -> void:
	_bubble.show_text(text, sprite, town.board.camera)
	_bubble.displayed = true


func reveal_bubble(progress: float) -> void:
	_bubble.reveal_text(progress)


func hide_bubble() -> void:
	if is_instance_valid(_bubble):
		_bubble.displayed = false


## 旁白 / 无演员台词：单行 captions 幕交给 SRPG 对话视图（battle_mode 不盖背景）。
## 章回舞台另有常驻对话框，逐句交给它显示。
func say_box(said: Dictionary) -> void:
	var actor: Variant = said.get("handle")
	if said.get("gesture") == "raise_staff" and actor is UnitSprite3D and actor.raise_staff():
		_staff_actor = actor
	await _show_box(said)
	if is_instance_valid(_staff_actor):
		_staff_actor.lower_staff(false)
	_staff_actor = null


func _show_box(said: Dictionary) -> void:
	if town.story_dialogue != null:
		await town.story_dialogue.say(said)
		return
	var speaker: Dictionary = said.get("speaker", {}).duplicate()
	var handle: Variant = said.get("handle")
	if String(speaker.get("name", "")).is_empty() and handle is UnitSprite3D:
		speaker.name = String((handle as UnitSprite3D).unit.get("name", ""))
	var key := String(said.speaker_key) if not String(said.speaker_key).is_empty() else "_cutscene"
	var captions := {"speakers": {key: speaker}}
	var scene := {"id": "cutscene_line", "title": String(town.chapter.get("name", "")),
		"lines": [{"speaker": key, "emotion": said.emotion, "text": said.text}]}
	_box = CaptionsOverlay.new()
	_box.battle_mode = true
	town.add_child(_box)
	_box.play(captions, scene)
	if handle is UnitSprite3D and key != "narrator":
		_box.show_speaker(handle, said.get("emote", ""))
	await _box.finished
	if is_instance_valid(_box):
		_box.queue_free()
	_box = null


func cancel_box() -> void:
	if is_instance_valid(_staff_actor):
		_staff_actor.lower_staff(true)
	_staff_actor = null
	if town.story_dialogue != null:
		town.story_dialogue.cancel_line()
	if is_instance_valid(_box):
		_box.stop()


## 路径：避开其他角色（自身与终点格除外），台阶每步最多一层。终点被占或
## near=true 时，在 anchor 四邻里挑路径最短的可站格。
func _route(unit: Dictionary, start: Vector2i, anchor: Vector2i, near: bool) -> Array:
	var goals: Array[Vector2i] = []
	if not near and _standable(anchor, unit):
		goals.append(anchor)
	else:
		for direction in ADJACENT:
			if start == anchor + direction or _standable(anchor + direction, unit):
				goals.append(anchor + direction)
	if goals.has(start):
		return [start]
	var grid: GridSystem = town.grid
	var can_cross := func(a: Vector2i, b: Vector2i) -> bool:
		var other: Dictionary = grid.unit_at(b.x, b.y)
		return town._can_cross(a, b) and (other.is_empty() or other.get(&"id") == unit.get(&"id"))
	var best: Array = []
	for goal in goals:
		var path: Array = grid.find_path(start, goal, &"foot", grid.width * grid.height, true, can_cross)
		if not path.is_empty() and (best.is_empty() or path.size() < best.size()):
			best = path
	return best


func _standable(cell: Vector2i, unit: Dictionary) -> bool:
	if not town.grid.in_bounds(cell.x, cell.y):
		return false
	var other: Dictionary = town.grid.unit_at(cell.x, cell.y)
	if not other.is_empty() and other.get(&"id") != unit.get(&"id"):
		return false
	return town.grid.can_stand(cell.x, cell.y) and town.chapter.map[cell.y][cell.x] != &"water"

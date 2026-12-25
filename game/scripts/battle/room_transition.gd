## 仅跟随行动单位。遮罩完全合拢时切换房屋和环境，快速折返以最新落点为准。
extends CanvasLayer

signal map_changed

const Iso = preload("res://scripts/iso/iso_projection_3d.gd")
const Animal = preload("res://scripts/iso/map_animal.gd")
var _hidden: Array[Node3D] = []
var _outside_zoom: float
var _outside_target: float
const HALF_SECONDS := 0.23
var _renderer: BattlefieldRenderer
var _camera: Camera3D
var _sun: DirectionalLight3D
var _outside: Environment
var _inside := Environment.new()
var _mask := ShaderMaterial.new()
var _rng := RandomNumberGenerator.new()
var _style := -1
var _target := ""
var _playing := false


func setup(renderer: BattlefieldRenderer, camera: Camera3D, sun: DirectionalLight3D) -> void:
	_renderer = renderer
	_renderer.separate_rooms = true
	_renderer._interior_dirty = true
	set_process(false)
	_camera = camera
	_sun = sun
	_inside.background_mode = Environment.BG_COLOR
	_inside.background_color = Color("14121b")
	_inside.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_inside.ambient_light_color = Color("fff1dd")
	_inside.ambient_light_energy = 1.0
	layer = 100
	visible = false
	var rect := ColorRect.new()
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mask.shader = preload("res://shaders/room_transition.gdshader")
	rect.material = _mask
	add_child(rect)


func initialize_at(cell: Vector2i) -> void:
	_target = _renderer.room_at(cell)
	if not _target.is_empty():
		_switch_room()


func follow(cell: Vector2i, flying := false) -> void:
	_target = "" if flying else _renderer.room_at(cell)
	if _playing or _target == _renderer.active_room:
		return
	_playing = true
	visible = true
	while _target != _renderer.active_room:
		_style = _rng.randi_range(0, 2) if _style < 0 else (_style + _rng.randi_range(1, 2)) % 3
		_mask.set_shader_parameter("style", _style)
		_mask.set_shader_parameter("opening", false)
		var tween := create_tween().set_trans(Tween.TRANS_SINE)
		tween.tween_method(_cover, 0.0, 1.0, HALF_SECONDS)
		tween.tween_callback(_switch_room)
		tween.tween_method(_cover, 1.0, 0.0, HALF_SECONDS)
		await tween.finished
	visible = false
	_playing = false


func _cover(amount: float) -> void:
	_mask.set_shader_parameter("cover", amount)


func _switch_room() -> void:
	_mask.set_shader_parameter("opening", true)
	var was_inside := _renderer.room_map != null
	_renderer.switch_room(_target)
	_target = _renderer.active_room
	var indoor := _renderer.room_map != null
	if indoor:
		_camera.focus_position = _renderer.room_map.center()
	if indoor != was_inside:
		var board := _camera.get_parent() as IsoBoard
		if indoor:
			_outside = _camera.environment
			_outside_zoom = _camera.zoom
			if board != null:
				_outside_target = board._target_zoom
		_camera.zoom = 3.8 if indoor else _outside_zoom
		if board != null:
			board._target_zoom = _camera.zoom if indoor else _outside_target
			board._zoom_anchor = Vector2.INF
		_camera.environment = _inside if indoor else _outside
		_sun.visible = not indoor
		_renderer.atmosphere.set_indoors(indoor)
	set_process(indoor)
	_sync_actors()
	map_changed.emit()


func _process(_delta: float) -> void:
	_sync_actors()


func _sync_actors() -> void:
	var room := _renderer.room_map
	for i in range(_hidden.size() - 1, -1, -1):
		var actor := _hidden[i]
		if not is_instance_valid(actor):
			_hidden.remove_at(i)
		elif room == null or (actor is UnitSprite3D and room.contains(Iso.world_to_grid(actor.global_position))):
			actor.show()
			_hidden.remove_at(i)
	if room == null:
		return
	for actor in _renderer.get_parent().get_children():
		if actor is Animal or actor is UnitSprite3D:
			if actor.visible and (actor is Animal or not room.contains(Iso.world_to_grid(actor.global_position))):
				actor.hide()
				_hidden.append(actor)

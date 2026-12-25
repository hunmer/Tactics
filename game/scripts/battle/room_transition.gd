## 仅跟随行动单位。遮罩完全合拢时切换房屋和环境，快速折返以最新落点为准。
extends CanvasLayer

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
	var indoor := not _target.is_empty()
	if indoor != (not _renderer.active_room.is_empty()):
		if indoor:
			_outside = _camera.environment
		_camera.environment = _inside if indoor else _outside
		_sun.visible = not indoor
		_renderer.atmosphere.set_indoors(indoor)
	_renderer.active_room = _target
	_renderer._sync_interiors()

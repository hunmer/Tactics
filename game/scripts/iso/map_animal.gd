## 装饰动物只共享自己的占格表，不注册到战斗单位，也不消耗战斗随机数。
extends Sprite3D

const Resolver = preload("res://scripts/studio/seed_content_resolver.gd")
const IsoProjection = preload("res://scripts/iso/iso_projection_3d.gd")
const FISH := ["goldfish", "blue_goldfish", "calico_goldfish", "crucian_carp", "salmon"]
const LAND_STRIPS := ["bird", "calico_cat", "rabbit", "squirrel", "fawn",
		"hedgehog", "raccoon", "boar", "duck", "egret"]
const ALERT_DISTANCE_SQUARED := 4
const FLEE_STEP := 0.28
const LAND := ["dog", "husky", "fox", "wolf", "pig", "frog"] + LAND_STRIPS
const FADE_SECONDS := 1.2

var species: String
var cell: Vector2i
var target: Vector2i
var _renderer: BattlefieldRenderer
var _reserved: Dictionary
var _rng := RandomNumberGenerator.new()
var _fish: bool
var _idle: Texture2D
var _move: Texture2D
var _idle_normal: Texture2D
var _move_normal: Texture2D
var _material := ShaderMaterial.new()
var _wait: float
var _elapsed := 0.0
var _duration: float
var _age := 0.0
var _lifetime := 0.0
var _scan_delay := 0.0


func setup(id: String, start: Vector2i, renderer: BattlefieldRenderer, reserved: Dictionary) -> bool:
	species = id
	_fish = id in FISH
	_renderer = renderer
	_reserved = reserved
	cell = start
	target = cell
	if not (_fish or id in LAND) or not _available(cell):
		return false
	var base := "res://tiles/animals/%s/" % id
	var action := "swim" if _fish else ("jump" if id == "frog" else "walk")
	_move = Resolver.load_texture(base + action + ".png")
	var strip := _fish or id in LAND_STRIPS
	_idle = _move if strip else Resolver.load_texture(base + "idle.png")
	if not _move or not _idle:
		return false
	_move_normal = Resolver.load_texture(base + action + "_normal.png")
	_idle_normal = _move_normal if strip else Resolver.load_texture(base + "idle_normal.png")
	shaded = true
	_material.shader = preload("res://shaders/map_animal.gdshader")
	material_override = _material
	_reserved[cell] = true
	billboard = BaseMaterial3D.BILLBOARD_ENABLED
	texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	hframes = 8 if strip else 3
	vframes = 1 if hframes == 8 else 3
	pixel_size = 0.012 if id == "frog" or _fish or id == "bird" else 0.019
	offset.y = 4 if _fish else 12
	_set_sheet(_idle, _idle_normal)
	position = _point(cell)
	_wait = _rng.randf_range(0.2, 1.8)
	return true


func _set_sheet(sheet: Texture2D, normal: Texture2D) -> void:
	texture = sheet
	# 青蛙待机和跳跃的帧高不同，着地时脚底都在帧底边。
	if species == "frog":
		offset.y = sheet.get_height() * 0.5 / vframes
	_material.set_shader_parameter("albedo", sheet)
	_material.set_shader_parameter("normals", normal)


func _available(at: Vector2i) -> bool:
	var grid := _renderer.grid
	if _renderer.stream != null and not _renderer._columns.has(at):
		return false
	if _reserved.has(at) or not grid.in_bounds(at.x, at.y) or not grid.unit_at(at.x, at.y).is_empty():
		return false
	if not is_finite(_renderer._model_surface(at, _fish)):
		return false
	# 出生、闲逛与逃跑都与建筑留一格空隙，包含斜角和可通行的门洞。
	for y in range(at.y - 1, at.y + 2):
		for x in range(at.x - 1, at.x + 2):
			var cell := Vector2i(x, y)
			if grid.is_building_cell(x, y) or _renderer._building_ground.has(cell) or _renderer._inside_passage(cell):
				return false
	if _fish:
		return grid.tile_at(at.x, at.y).type == &"water"
	return grid.can_stand(at.x, at.y)


func _point(at: Vector2i) -> Vector3:
	return IsoProjection.grid_to_world(at, _renderer._surface_level(at) + 0.06)


func _nearest_unit_squared(at: Vector2i) -> int:
	var nearest := 2147483647
	for unit: Dictionary in _renderer.grid.units.values():
		nearest = mini(nearest, at.distance_squared_to(unit.position))
	return nearest


func _choose_step(distance: int) -> void:
	var choices: Array[Vector2i] = []
	var fleeing := distance <= ALERT_DISTANCE_SQUARED
	var best := distance
	for dir: Vector2i in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
		var next := cell + dir
		if _available(next) and absf(_renderer._surface_level(next) - _renderer._surface_level(cell)) <= 1.0:
			var safety := _nearest_unit_squared(next)
			if fleeing:
				if safety <= distance or safety < best:
					continue
				if safety > best:
					choices.clear()
					best = safety
			elif safety <= ALERT_DISTANCE_SQUARED:
				continue
			choices.append(next)
	if choices.is_empty():
		_wait = 1.0
		return
	target = choices[_rng.randi_range(0, choices.size() - 1)]
	_reserved[target] = true
	match species:
		"frog", "rabbit": _duration = 0.55
		"squirrel": _duration = 0.45
		_: _duration = _rng.randf_range(0.75, 1.25)
	if fleeing:
		_duration = FLEE_STEP
	_elapsed = 0.0
	_set_sheet(_move, _move_normal)


func make_temporary(seconds: float) -> void:
	_lifetime = seconds
	alpha_cut = SpriteBase3D.ALPHA_CUT_DISABLED
	modulate.a = 0.0


func _process(delta: float) -> void:
	if _lifetime > 0.0:
		_age += delta
		modulate.a = smoothstep(0.0, FADE_SECONDS, minf(_age, _lifetime - _age))
		if _age >= _lifetime:
			_reserved.erase(cell)
			_reserved.erase(target)
			queue_free()
			return
	_elapsed += delta
	_scan_delay -= delta
	if target == cell:
		frame = 0 if species in LAND_STRIPS else int(_elapsed * 5.0) % 8
		_wait -= delta
		if _wait <= 0.0 or _scan_delay <= 0.0:
			_scan_delay = 0.15
			var distance := _nearest_unit_squared(cell)
			if _wait <= 0.0 or distance <= ALERT_DISTANCE_SQUARED:
				_choose_step(distance)
		return
	var t := minf(_elapsed / _duration, 1.0)
	if _scan_delay <= 0.0:
		_scan_delay = 0.15
		var here := _nearest_unit_squared(cell)
		var ahead := _nearest_unit_squared(target)
		if mini(here, ahead) <= ALERT_DISTANCE_SQUARED:
			# 途中遇人时调头，交换两端并保留当前世界位置。
			if ahead < here:
				var previous := cell
				cell = target
				target = previous
				t = 1.0 - t
			_duration = FLEE_STEP
			_elapsed = t * _duration
	var from := _point(cell)
	var to := _point(target)
	var camera := get_viewport().get_camera_3d()
	if camera:
		var screen_dx := (to - from).dot(camera.global_basis.x)
		# 鸽子原图朝右，向屏幕左侧移动时才需要翻转。
		flip_h = screen_dx < 0.0 if species == "bird" else screen_dx > 0.0
		_material.set_shader_parameter("flipped", flip_h)
	position = from.lerp(to, t)
	if species in ["frog", "rabbit"]:
		position.y += sin(t * PI) * 0.16
	frame = mini(int(t * 8), 7)
	if t >= 1.0:
		_reserved.erase(cell)
		cell = target
		_set_sheet(_idle, _idle_normal)
		frame = 0
		_elapsed = 0.0
		_scan_delay = 0.0
		_wait = _rng.randf_range(0.3, 1.0) if _fish else _rng.randf_range(1.0, 3.5)

## 装饰动物只共享自己的占格表，不注册到战斗单位，也不消耗战斗随机数。
extends Sprite3D

const Resolver = preload("res://scripts/studio/seed_content_resolver.gd")
const IsoProjection = preload("res://scripts/iso/iso_projection_3d.gd")
const FISH := ["goldfish", "blue_goldfish", "calico_goldfish", "crucian_carp", "salmon"]
const LAND := ["dog", "husky", "fox", "wolf", "pig", "bird", "frog"]

var species: String
var cell: Vector2i
var target: Vector2i
var _renderer: BattlefieldRenderer
var _reserved: Dictionary
var _rng := RandomNumberGenerator.new()
var _fish: bool
var _idle: Texture2D
var _move: Texture2D
var _wait: float
var _elapsed := 0.0
var _duration: float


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
	_idle = _move if _fish or id == "bird" else Resolver.load_texture(base + "idle.png")
	if not _move or not _idle:
		return false
	_reserved[cell] = true
	billboard = BaseMaterial3D.BILLBOARD_ENABLED
	texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	hframes = 8 if _fish or id == "bird" else 3
	vframes = 1 if hframes == 8 else 3
	pixel_size = 0.012 if id == "frog" or _fish or id == "bird" else 0.019
	offset.y = 4 if _fish else (10 if id == "frog" else 12)
	texture = _idle
	position = _point(cell)
	_wait = _rng.randf_range(0.2, 1.8)
	return true


func _available(at: Vector2i) -> bool:
	var grid := _renderer.grid
	if _reserved.has(at) or not grid.in_bounds(at.x, at.y) or not grid.unit_at(at.x, at.y).is_empty():
		return false
	if not is_finite(_renderer._model_surface(at, _fish)):
		return false
	if _fish:
		return grid.tile_at(at.x, at.y).type == &"water" and not grid.is_building_cell(at.x, at.y)
	return grid.can_stand(at.x, at.y)


func _point(at: Vector2i) -> Vector3:
	return IsoProjection.grid_to_world(at, _renderer._surface_level(at) + 0.06)


func _choose_step() -> void:
	var choices: Array[Vector2i] = []
	for dir: Vector2i in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
		var next := cell + dir
		if _available(next) and absf(_renderer._surface_level(next) - _renderer._surface_level(cell)) <= 1.0:
			choices.append(next)
	if choices.is_empty():
		_wait = 1.0
		return
	target = choices[_rng.randi_range(0, choices.size() - 1)]
	_reserved[target] = true
	_duration = 0.55 if species == "frog" else _rng.randf_range(0.75, 1.25)
	_elapsed = 0.0
	texture = _move


func _process(delta: float) -> void:
	_elapsed += delta
	if target == cell:
		frame = 0 if species == "bird" else int(_elapsed * 5.0) % 8
		_wait -= delta
		if _wait <= 0.0:
			_choose_step()
		return
	var t := minf(_elapsed / _duration, 1.0)
	var from := _point(cell)
	var to := _point(target)
	var camera := get_viewport().get_camera_3d()
	if camera:
		flip_h = (to - from).dot(camera.global_basis.x) > 0
	position = from.lerp(to, t)
	if species == "frog":
		position.y += sin(t * PI) * 0.16
	frame = mini(int(t * 8), 7)
	if t >= 1.0:
		_reserved.erase(cell)
		cell = target
		texture = _idle
		frame = 0
		_elapsed = 0.0
		_wait = _rng.randf_range(0.3, 1.0) if _fish else _rng.randf_range(1.0, 3.5)

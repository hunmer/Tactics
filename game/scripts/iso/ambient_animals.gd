## 只在战棋相机附近生成装饰动物，和地图预置动物共用避让表。
extends Node3D

const Animal = preload("res://scripts/iso/map_animal.gd")
const Iso = preload("res://scripts/iso/iso_projection_3d.gd")
const WOODS := ["boar", "raccoon", "hedgehog", "squirrel", "fawn", "fox"]
const MEADOW := ["rabbit", "hedgehog", "bird", "fox"]
const SHORE := ["duck", "egret", "frog", "raccoon"]

var _renderer: BattlefieldRenderer
var _camera: Camera3D
var _reserved: Dictionary
var _rng := RandomNumberGenerator.new()
var _delay := 0.8


func _init(renderer: BattlefieldRenderer, camera: Camera3D, reserved: Dictionary) -> void:
	_renderer = renderer
	_camera = camera
	_reserved = reserved


func _species_at(at: Vector2i) -> Array:
	var grid := _renderer.grid
	var terrain: StringName = grid.tile_at(at.x, at.y).type
	if terrain == &"water":
		return Animal.FISH
	var woods := terrain == &"forest"
	for dir in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
		var neighbor: StringName = grid.tile_at(at.x + dir.x, at.y + dir.y).get("type", &"")
		if neighbor == &"water":
			return SHORE
		woods = woods or neighbor == &"forest"
	if woods:
		return WOODS
	var landscape: String = _renderer.atmosphere.landscape_override if _renderer.atmosphere else ""
	if terrain in [&"village", &"fort"] or landscape == "town":
		return ["calico_cat", "bird"]
	if terrain == &"sand" or landscape == "desert":
		return ["fox", "bird"]
	if terrain == &"snow" or landscape == "alpine":
		return ["fox", "rabbit", "fawn"]
	return WOODS if landscape == "forest" else MEADOW


func _process(delta: float) -> void:
	_delay -= delta
	if _delay > 0.0 or not _camera or not _camera.current:
		return
	_delay = _rng.randf_range(3.0, 5.0)
	if get_child_count() >= 3:
		return
	var center := Iso.world_to_grid(_camera._view_focus())
	var grid := _renderer.grid
	var area := Rect2i(center, Vector2i.ONE).grow(6).intersection(Rect2i(0, 0, grid.width, grid.height))
	if not area.has_area():
		return
	for attempt in range(16):
		var at := Vector2i(_rng.randi_range(area.position.x, area.end.x - 1),
				_rng.randi_range(area.position.y, area.end.y - 1))
		if _reserved.has(at):
			continue
		var point := Iso.grid_to_world(at, _renderer.unit_level(at.x, at.y))
		if not _camera.is_position_in_frustum(point):
			continue
		var pool := _species_at(at)
		var animal := Animal.new()
		if animal.setup(pool[_rng.randi_range(0, pool.size() - 1)], at, _renderer, _reserved):
			animal.make_temporary(_rng.randf_range(120.0, 240.0))
			add_child(animal)
			return
		animal.free()

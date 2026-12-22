extends RefCounted
## 战场只延迟视觉资源。完整网格、建筑占地和高差仍由 GridSystem / BlockLayout 提供。
const Iso = preload("res://scripts/iso/iso_projection_3d.gd")
const SIDE := 8
const MIN_AREA := 128 * 128

var _adapter: RefCounted
var _assets: Dictionary
var _pinned: bool
var _tiles: Dictionary
var _props := {}
var _visuals := {}
var _buildings := {}
var _loaded_buildings := {}
var _loaded := {}
var _pending: Array[Vector2i] = []
var _map: Rect2i
var _window: Rect2i
var _center: Vector2i
var _camera: Camera3D
var _environment_dirty := false


func _init(chapter: Dictionary, adapter: RefCounted, camera: Camera3D) -> void:
	_camera = camera
	_map = Rect2i(0, 0, chapter.width, chapter.height)
	_adapter = adapter
	_assets = chapter.get("user_assets", {})
	_pinned = not String(chapter.get("studio_asset_root", "")).is_empty()
	_tiles = chapter.get("tile_overrides", {})
	for prop: Dictionary in chapter.get("props", []):
		if prop.has("asset_id"):
			_props[Vector2i(prop.x, prop.y)] = prop.asset_id
	# 跨块建筑以最先进入视野的占地格触发，原点在块外也能整栋出现。
	for entry: Dictionary in chapter.get("buildings", []):
		var chunks := {Vector2i(entry.x, entry.y) / SIDE: true}
		for cell in BuildingLayout.occupied_cells(entry, _assets):
			chunks[cell / SIDE] = true
		for chunk in chunks:
			_buildings.get_or_add(chunk, []).append(entry)


func start(renderer: Node) -> void:
	if not _loaded_buildings.is_empty():
		renderer.set_building_visuals([], false)
		_loaded_buildings.clear()
	_environment_dirty = false
	_loaded.clear()
	_pending.clear()
	_window = Rect2i()
	_center = Iso.world_to_grid(_camera.focus_position) / SIDE
	_load(renderer, _center)
	for y in range(-1, 2):
		for x in range(-1, 2):
			var chunk := _center + Vector2i(x, y)
			if chunk != _center and _map.has_point(chunk * SIDE):
				_load(renderer, chunk)


func advance(renderer: Node) -> void:
	var focus: Vector3 = _camera._view_focus()
	var center := Iso.world_to_grid(focus) / SIDE
	var viewport := _camera.get_viewport().get_visible_rect().size
	var area := Rect2i(center, Vector2i.ONE)
	for corner: Vector2 in [Vector2.ZERO, Vector2(viewport.x, 0), Vector2(0, viewport.y), viewport]:
		var point = Iso.screen_to_grid(_camera, corner, focus.y / Iso.LEVEL_HEIGHT)
		if point != null:
			area = area.merge(Rect2i((point as Vector2i) / SIDE, Vector2i.ONE))
	# 预留一圈给建筑高度、相机平移和边缘高差。镜头跳转时直接丢弃旧队列。
	area = area.grow(1).intersection(Rect2i(Vector2i.ZERO, (_map.size + Vector2i.ONE * (SIDE - 1)) / SIDE))
	if area != _window or center != _center:
		_window = area
		_center = center
		_pending.clear()
		var priorities := {}
		var screen := Rect2(Vector2.ZERO, viewport)
		for y in range(area.position.y, area.end.y):
			for x in range(area.position.x, area.end.x):
				var chunk := Vector2i(x, y)
				if _loaded.has(chunk):
					continue
				var middle := Iso.grid_to_world(chunk * SIDE + Vector2i.ONE * (SIDE / 2))
				middle.y = focus.y
				var visible := screen.has_point(_camera.unproject_position(middle))
				priorities[chunk] = chunk.distance_squared_to(center)
				if not visible and chunk != center:
					priorities[chunk] += area.size.length_squared()
				_pending.append(chunk)
		_pending.sort_custom(func(a: Vector2i, b: Vector2i): return priorities[a] > priorities[b])
	if not _pending.is_empty():
		_load(renderer, _pending.pop_back())
		renderer._terrain_3d.flush()
		_environment_dirty = true
	elif _environment_dirty and renderer.atmosphere != null:
		# 镜头停稳后合并刷新天气和水面，避免逐块重建环境。
		_environment_dirty = false
		renderer.atmosphere.populate(renderer)
		renderer.atmosphere.reflect_torches(renderer._torch_blocks)


func _load(renderer: Node, chunk: Vector2i) -> void:
	_loaded[chunk] = true
	var batch := []
	for entry: Dictionary in _buildings.get(chunk, []):
		if not _loaded_buildings.has(entry.instance_id):
			_loaded_buildings[entry.instance_id] = true
			batch.append(entry)
	if not batch.is_empty():
		renderer._append_building_visuals(_adapter.visual_for_buildings(batch, _assets, _pinned))
	var rect := Rect2i(chunk * SIDE, Vector2i.ONE * SIDE).intersection(_map)
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			var cell := Vector2i(x, y)
			if not renderer._columns.has(cell):
				renderer._build_column(cell)
	for entry: Dictionary in batch:
		var origin := Vector2i(entry.x, entry.y)
		if not rect.has_point(origin):
			renderer._build_column(origin)
		renderer.building_loaded.emit(entry)


func _visual(id: String) -> Dictionary:
	if not _visuals.has(id):
		_visuals[id] = _adapter.resolve_snapshot(_assets[id]) if _pinned and _assets.has(id) else _adapter.resolve(id)
	return _visuals[id]


func prepare_cell(cell: Vector2i, overrides: Dictionary) -> void:
	# 石阶的低半格也依赖左/上相邻块的素材。
	for neighbor: Vector2i in [cell, cell + Vector2i.LEFT, cell + Vector2i.UP]:
		if overrides.has(neighbor):
			continue
		var id: String = _tiles.get("%d,%d" % [neighbor.x, neighbor.y], {}).get("asset_id", "")
		if not id.is_empty():
			overrides[neighbor] = {"tile": _visual(id)}
	if _props.has(cell):
		overrides.get_or_add(cell, {})["prop"] = _visual(_props[cell])

extends RefCounted
## 战场只延迟视觉资源。完整网格、建筑占地和高差仍由 GridSystem / BlockLayout 提供。
const Iso = preload("res://scripts/iso/iso_projection_3d.gd")
const SIDE := 8
const MIN_AREA := 128 * 128
const MAX_DECODES := 2
const LOOKAHEAD := 4

var _adapter: RefCounted
var _assets: Dictionary
var _pinned: bool
var _tiles: Dictionary
var _props := {}
var _visuals := {}
var _buildings := {}
var _building_refs := {}
var _waiting := {}
var _wanted := {}
var _sources := {}
var _jobs := {}
var _retire: Array[Vector2i] = []
var _loaded := {}
var _pending: Array[Vector2i] = []
var _map: Rect2i
var _window: Rect2i
var _center: Vector2i
var _camera: Camera3D
var _changed_chunks := {}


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
	if not _building_refs.is_empty():
		renderer.set_building_visuals([], false)
	_building_refs.clear()
	_waiting.clear()
	_wanted.clear()
	_changed_chunks.clear()
	_retire.clear()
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

	_changed_chunks.clear()  # 首批由 populate 统一创建。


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
		_wanted.clear()
		_center = center
		_pending.clear()
		_retire.clear()
		# 加载区外多保留一圈，贴边往返不反复释放、解码。
		var keep := area.grow(1)
		for chunk: Vector2i in _loaded:
			if not keep.has_point(chunk):
				_retire.append(chunk)
		var priorities := {}
		var screen := Rect2(Vector2.ZERO, viewport)
		for y in range(area.position.y, area.end.y):
			for x in range(area.position.x, area.end.x):
				var chunk := Vector2i(x, y)
				for entry: Dictionary in _buildings.get(chunk, []):
					_wanted[entry.instance_id] = true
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
	_finish_one_decode()
	var changed := false
	if not _retire.is_empty():
		_unload(renderer, _retire.pop_back())
		changed = true
	if not _pending.is_empty():
		_load(renderer, _pending.pop_back())
		changed = true
	elif not _waiting.is_empty():
		changed = _attach_ready(renderer) or changed
	# 只预取队首附近的素材，镜头跳转时不会留下长队。
	for i in mini(LOOKAHEAD, _pending.size()):
		if _jobs.size() >= MAX_DECODES:
			break
		for entry: Dictionary in _buildings.get(_pending[-1 - i], []):
			if not _building_refs.has(entry.instance_id):
				_request(entry)
	if changed:
		renderer._terrain_3d.flush()
	if renderer.atmosphere != null:
		renderer.atmosphere.sync_chunks(renderer, _changed_chunks)
	_changed_chunks.clear()


func invalidate_surface(cell: Vector2i) -> void:
	# 河道、地基需要一格邻域，只有紧贴块边的修改才影响邻块。
	var lo := (cell - Vector2i.ONE) / SIDE
	var hi := (cell + Vector2i.ONE) / SIDE
	for y in range(lo.y, hi.y + 1):
		for x in range(lo.x, hi.x + 1):
			var chunk := Vector2i(x, y)
			if _loaded.has(chunk):
				_changed_chunks[chunk] = true


func _request(entry: Dictionary) -> Dictionary:
	var key := String(entry.asset_id) + (":library" if entry.get("use_library", false) and not _pinned else ":snapshot")
	if not _sources.has(key):
		_sources[key] = _adapter.building_source(entry, _assets, _pinned)
	var source: Dictionary = _sources[key]
	if not source.is_empty() and not _adapter.building_cached(source) \
			and _jobs.size() < MAX_DECODES and not _jobs.has(source.key):
		_jobs[source.key] = _adapter.start_building_decode(source)
	return source


func _finish_one_decode() -> void:
	for key in _jobs.keys():
		var pending: Dictionary = _jobs[key]
		if pending.task >= 0:
			if not WorkerThreadPool.is_task_completed(pending.task):
				continue
			WorkerThreadPool.wait_for_task_completion(pending.task)
		_jobs.erase(key)
		_adapter.finish_building_decode(pending.job)
		return


func shutdown() -> void:
	# 任务不访问场景节点。退出时收回线程池任务句柄，丢弃尚未上传的图像。
	for pending: Dictionary in _jobs.values():
		if pending.task >= 0:
			WorkerThreadPool.wait_for_task_completion(pending.task)
	_jobs.clear()


func _load(renderer: Node, chunk: Vector2i) -> void:
	_loaded[chunk] = true
	_changed_chunks[chunk] = true
	for entry: Dictionary in _buildings.get(chunk, []):
		var id: String = entry.instance_id
		if not _building_refs.has(id):
			_waiting[id] = entry
		_building_refs[id] = int(_building_refs.get(id, 0)) + 1
	_attach_ready(renderer)
	var rect := Rect2i(chunk * SIDE, Vector2i.ONE * SIDE).intersection(_map)
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			var cell := Vector2i(x, y)
			if not renderer._columns.has(cell):
				renderer._build_column(cell)


func _attach_ready(renderer: Node) -> bool:
	var visuals := []
	var batch := []
	for id in _waiting.keys():
		if _window.has_area() and not _wanted.has(id):
			continue
		var entry: Dictionary = _waiting[id]
		var source := _request(entry)
		if source.is_empty():
			_waiting.erase(id)
		elif _adapter.building_cached(source):
			_waiting.erase(id)
			batch.append(entry)
			visuals.append(_adapter.cached_building_entry(entry, source))
	if batch.is_empty():
		return false
	renderer._append_building_visuals(visuals)
	for entry: Dictionary in batch:
		var origin := Vector2i(entry.x, entry.y)
		renderer._build_column(origin)
		renderer.building_loaded.emit(entry)
	return true


func _unload(renderer: Node, chunk: Vector2i) -> void:
	_loaded.erase(chunk)
	_changed_chunks[chunk] = false
	var expired := {}
	for entry: Dictionary in _buildings.get(chunk, []):
		var id: String = entry.instance_id
		_building_refs[id] -= 1
		if _building_refs[id] == 0:
			_building_refs.erase(id)
			_waiting.erase(id)
			expired[id] = true
	if not expired.is_empty():
		renderer._remove_stream_buildings(expired)
	var rect := Rect2i(chunk * SIDE, Vector2i.ONE * SIDE).intersection(_map)
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			var cell := Vector2i(x, y)
			if not renderer._buildings_by_origin.has(cell):
				renderer._release_column(cell)
	# 建筑跨块时，原点柱可能在更早回收的区块内。
	for entry: Dictionary in _buildings.get(chunk, []):
		var origin := Vector2i(entry.x, entry.y)
		if expired.has(entry.instance_id) and not rect.has_point(origin) and not _loaded.has(origin / SIDE) \
				and not renderer._buildings_by_origin.has(origin):
			renderer._release_column(origin)


func _visual(id: String) -> Dictionary:
	if not _visuals.has(id):
		_visuals[id] = _adapter.resolve_prop(id, _assets, _pinned)
	return _visuals[id]


func tile_at(cell: Vector2i) -> Dictionary:
	var id: String = _tiles.get("%d,%d" % [cell.x, cell.y], {}).get("asset_id", "")
	if id.is_empty():
		return {}
	if not _visuals.has(id):
		_visuals[id] = _adapter.resolve_tile(id, _assets, _pinned)
	return _visuals[id]


func prepare_cell(cell: Vector2i, overrides: Dictionary) -> void:
	if overrides.has(cell):
		return
	var tile := tile_at(cell)
	if not tile.is_empty():
		overrides[cell] = {"tile": tile}
	if _props.has(cell):
		overrides.get_or_add(cell, {})["prop"] = _visual(_props[cell])

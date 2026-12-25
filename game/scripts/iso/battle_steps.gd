## 战场脚步效果。管理压草回弹、脚印、扬尘与水波触发，按地形区块回收实例。
extends RefCounted

const Iso = preload("res://scripts/iso/iso_projection_3d.gd")

var _parent: Node3D
var layers: Dictionary
var _terrain: Node3D
var _puddle_heights: Dictionary
var _shelter: Dictionary
var _visible_units := 0
var elapsed := 0.0
var wetness := 0.0
var snow_cover := 0.0
var previous := {}
var _ground_grass := {}
var _prop_grass := {}
var _pressed := {}
var _step_surfaces := {}


func _init(parent: Node3D, shared_layers: Dictionary) -> void:
	_parent = parent
	layers = shared_layers


func reset(terrain: Node3D, puddle_heights: Dictionary, shelter: Dictionary) -> void:
	_terrain = terrain
	_puddle_heights = puddle_heights
	_shelter = shelter
	_clippings.clear()
	_tracks.clear()
	_next_foot.clear()
	_step_distance.clear()
	_step_surfaces.clear()
	for patches: Array in _ground_grass.values():
		for patch in patches:
			_pressed.erase(patch)
	_ground_grass.clear()


func set_surface(cell: Vector2i, kind: StringName, height: float) -> void:
	_step_surfaces[cell] = {"kind": kind, "height": height}


func release_cell(cell: Vector2i) -> void:
	for patch in _ground_grass.get(cell, []):
		_pressed.erase(patch)
	_ground_grass.erase(cell)
	_step_surfaces.erase(cell)


func register_ground_grass(mesh: MultiMesh, index: int, anchor: Vector3) -> void:
	var cell := Iso.world_to_grid(anchor)
	if not _ground_grass.has(cell):
		_ground_grass[cell] = []
	_ground_grass[cell].append(GrassPatch.new(mesh, index, anchor))


## 共用 4 KiB 高度格点，着色器双线性采样，脚步只查 CPU 副本，不回读显存。
class PuddleMap:
	const SIZE := 64
	static var _image: Image
	static var _texture: ImageTexture

	static func texture() -> ImageTexture:
		if _texture == null:
			_image = Image.create(SIZE, SIZE, false, Image.FORMAT_R8)
			for y in SIZE:
				for x in SIZE:
					# 延续原着色器 hash_cell 的分布。
					var v := Vector3(x, y, x) * Vector3(0.1031, 0.1030, 0.0973)
					v -= v.floor()
					v += Vector3.ONE * v.dot(Vector3(v.y, v.z, v.x) + Vector3.ONE * 33.33)
					var h := (v.x + v.y) * v.z
					_image.set_pixel(x, y, Color(h - floorf(h), 0, 0))
			_texture = ImageTexture.create_from_image(_image)
		return _texture

	static func _sample(p: Vector2) -> float:
		var cell := Vector2i(p.floor().posmod(SIZE))
		var next := (cell + Vector2i.ONE) % SIZE
		var f := p - p.floor()
		f = f * f * (Vector2.ONE * 3.0 - 2.0 * f)
		var a := lerpf(_image.get_pixel(cell.x, cell.y).r, _image.get_pixel(next.x, cell.y).r, f.x)
		var b := lerpf(_image.get_pixel(cell.x, next.y).r, _image.get_pixel(next.x, next.y).r, f.x)
		return lerpf(a, b, f.y)

	# 与 battle_puddles.gdshader 的岸线及世界像素对齐。
	static func depth(pos: Vector3, wet: float) -> float:
		var p := (Vector2(pos.x, pos.z) * 48.0).floor() / 48.0
		var basin := 0.84 * _sample(p * 1.35 + Vector2.ONE * 7.2) + 0.16 * _sample(p * 5.0)
		var shore := lerpf(0.9, 0.555, wet)
		return wet * smoothstep(shore, shore + 0.075, basin)

	# 与 battle_ground.gdshader 同一雪线，积雪区才会留下脚印。
	static func snow_line(pos: Vector3, sheltered := false) -> float:
		var p := (Vector2(pos.x, pos.z) * 32.0).floor() / 32.0
		var bank := 0.72 * _sample(p * 1.3) + 0.28 * _sample(p * 5.8)
		if not sheltered:
			return 1.0 - bank
		var grid := Iso.world_to_grid_position(pos)
		var lee := 1.0 - smoothstep(0.04, 0.25, (grid - grid.round()).length_squared())
		return (1.0 - bank) * (1.0 - 0.24 * lee)


## 每个实例独立回弹，只有移动路径附近的草会写入 MultiMesh。
class GrassPatch:
	const RECOVERY_SECONDS := 0.4
	var mesh: MultiMesh
	var index: int
	var anchor: Vector3
	var push := Vector3.ZERO
	var age := 0.0

	func _init(batch_mesh: MultiMesh, instance: int, pos: Vector3) -> void:
		mesh = batch_mesh
		index = instance
		anchor = pos

	func response() -> Vector3:
		var t := clampf(age / RECOVERY_SECONDS, 0.0, 1.0)
		return push * cos(t * PI) * (1.0 - smoothstep(0.0, 1.0, t))


func register_grass_prop(cell: Vector2i, mesh: MultiMesh, index: int, anchor: Vector3) -> void:
	_prop_grass[cell] = GrassPatch.new(mesh, index, anchor)


func remove_grass_prop(cell: Vector2i) -> void:
	if _prop_grass.has(cell):
		_pressed.erase(_prop_grass[cell])
	_prop_grass.erase(cell)


func _press(patch: GrassPatch, start: Vector3, end: Vector3) -> float:
	var nearest := end if start == end else Geometry3D.get_closest_point_to_segment(patch.anchor, start, end)
	var offset := patch.anchor - nearest
	var away := Vector2(offset.x, offset.z)
	var distance := away.length()
	var weight := (1.0 - smoothstep(0.08, 0.52, distance)) * (1.0 - smoothstep(0.09, 0.30, absf(offset.y)))
	if weight <= 0.0 or weight < patch.response().z:
		return 0.0
	away /= maxf(distance, 0.20)
	patch.push = Vector3(away.x, away.y, 1.0) * weight
	patch.age = 0.0
	_pressed[patch] = true
	return weight


## 返回单位位置或可见数量是否变化，供前景遮挡缓存失效。
func track_movement(delta: float, units: Dictionary, now: float, wet: float, snow: float) -> bool:
	elapsed = now
	wetness = wet
	snow_cover = snow
	var changed := false
	for patch: GrassPatch in _pressed:
		patch.age += delta
	var visible_count := 0
	for id in units:
		if not is_instance_valid(units[id]) or not units[id].is_visible_in_tree():
			previous.erase(id)
			_step_distance.erase(id)
			_next_foot.erase(id)
			continue
		var unit: Node3D = units[id]
		var pos := unit.global_position
		var start: Vector3 = previous.get(id, pos)
		visible_count += 1
		if pos != start or not previous.has(id):
			changed = true
		previous[id] = pos
		var travel := Vector2(pos.x - start.x, pos.z - start.z).length()
		if travel < 0.001:
			_step_distance.erase(id)
			continue
		# 瞬移只影响落点，不沿整条连线压草。
		if travel > Iso.GRID_STEP * 1.5:
			start = pos
			_step_distance.erase(id)
		var closest: GrassPatch
		var strongest := 0.6
		var first := Iso.world_to_grid(start)
		var last := Iso.world_to_grid(pos)
		for x in range(mini(first.x, last.x) - 1, maxi(first.x, last.x) + 2):
			for z in range(mini(first.y, last.y) - 1, maxi(first.y, last.y) + 2):
				var cell := Vector2i(x, z)
				for patch in _ground_grass.get(cell, []):
					var weight := _press(patch, start, pos)
					if weight > strongest:
						strongest = weight
						closest = patch
				if _prop_grass.has(cell):
					var patch: GrassPatch = _prop_grass[cell]
					var weight := _press(patch, start, pos)
					if weight > strongest:
						strongest = weight
						closest = patch
		# 普通跑步约 3.93 世界单位/秒，慢走约 1.09；演出位移不按跑步处理。
		if start != pos and delta > 0.0:
			if unit is UnitSprite3D and unit.get_pose() != CharacterSheet.POSE_RUN:
				continue
			var running: bool = travel >= 2.0 * delta and not (unit is UnitSprite3D and unit.strolling)
			# 按路径长度限频，转弯或折返时也能踩出下一步。
			var distance := float(_step_distance.get(id, STEP_SPACING)) + travel
			if distance >= STEP_SPACING and _emit_step(unit, id, last, start, pos, closest, running):
				distance = 0.0
			_step_distance[id] = distance
	if _visible_units != visible_count:
		_visible_units = visible_count
		changed = true
	for patch: GrassPatch in _pressed.keys():
		var value := patch.response()
		patch.mesh.set_instance_custom_data(patch.index, Color(value.x, value.y, value.z, 0.0))
		if patch.age >= GrassPatch.RECOVERY_SECONDS:
			patch.push = Vector3.ZERO
			_pressed.erase(patch)
	return changed


func _emit_step(unit: Node3D, id: Variant, cell: Vector2i, start: Vector3, pos: Vector3, closest: GrassPatch, running: bool) -> bool:
	var flying: bool = unit is UnitSprite3D and unit.unit.get("moveType") == &"flying"
	var forward := Vector3(pos.x - start.x, 0, pos.z - start.z).normalized()
	if _step_surfaces.has(cell):
		var surface: Dictionary = _step_surfaces[cell]
		if absf(pos.y - surface.height) > Iso.LEVEL_HEIGHT * 0.55:
			return false
		if surface.kind == &"water":
			if not running:
				return false
			# 水面渲染器负责实际水位与波纹回收。靠岸时限制半径，避免涟漪爬上陆地。
			var offset := Iso.world_to_grid_position(pos) - Vector2(cell)
			var margin := 0.5 - maxf(absf(offset.x), absf(offset.y))
			if margin < 0.16:
				return false
			_terrain.spawn_water_ripple(cell, offset, &"step", 0.48 if flying else 0.92, minf(14.0, margin * Iso.TILE_PIXELS))
			return true
		if not flying:
			var ground := Vector3(pos.x, surface.height, pos.z)
			_leave_track(id, cell, ground, forward, surface.kind)
			if running:
				_scatter(ground, forward, surface.kind)
			return true
	elif not flying and (wetness > 0.0 or snow_cover > 0.0) and _puddle_heights.has(cell):
		var height: float = _puddle_heights[cell]
		if absf(pos.y - height) > Iso.LEVEL_HEIGHT * 0.55:
			return false
		var snow_line := PuddleMap.snow_line(pos, _shelter.has(cell)) if snow_cover > 0.0 else 1.0
		if snow_cover > snow_line + 0.07:
			var ground := Vector3(pos.x, height, pos.z)
			_leave_track(id, cell, ground, forward, &"snow", snow_line)
			if running:
				_scatter(ground, forward, &"snow")
			return true
		var depth := PuddleMap.depth(pos, wetness) if wetness > 0.0 else 0.0
		if depth > 0.18:
			var offset := Iso.world_to_grid_position(pos) - Vector2(cell)
			var margin := 0.5 - maxf(absf(offset.x), absf(offset.y))
			if margin > 0.08:
				_terrain.spawn_water_ripple(cell, offset, &"puddle", depth * (0.95 if running else 0.55),
					minf(10.0 * depth, margin * Iso.TILE_PIXELS))
			if running:
				_scatter(Vector3(pos.x, height, pos.z), forward, &"puddle")
			return true
	if closest != null and not flying and running:
		_scatter(closest.anchor, forward)
		return true
	return false


## 雪地、沙地共用一批鞋印。按角色交替落脚，按各自的寿命淡出。
const MAX_TRACKS := 64
const SOLE_SIZE := Vector2(0.115, 0.215)
var _tracks: Array[Dictionary] = []
var _next_foot := {}


func _leave_track(id: Variant, cell: Vector2i, ground: Vector3, forward: Vector3, kind: StringName, snow_line := -1.0) -> void:
	var foot := float(_next_foot.get(id, 1.0))
	_next_foot[id] = -foot
	var right := forward.cross(Vector3.UP)
	var center := ground + right * foot * 0.072
	# 根据鞋印旋转后的半宽、半长将四角限制在当前格的顶面。
	var extent := (right.abs() * SOLE_SIZE.x + forward.abs() * SOLE_SIZE.y) * 0.5
	var tile := Iso.grid_to_world(cell)
	var limit := Vector3.ONE * (Iso.GRID_STEP * 0.5) - extent
	center.x = clampf(center.x, tile.x - limit.x, tile.x + limit.x)
	center.z = clampf(center.z, tile.z - limit.z, tile.z + limit.z)
	center.y += 0.005
	if _tracks.size() >= MAX_TRACKS:
		_tracks.pop_front()
	_tracks.append({
		"transform": Transform3D(Basis(right, forward, Vector3.UP), center),
		"birth": elapsed, "life": 5.0 if kind == &"snow" else 2.7,
		"snow_line": snow_line,
		"color": Color("466584") if kind == &"snow" else Color("764526"),
	})


func _advance_tracks() -> void:
	if _tracks.is_empty():
		return
	if not layers.has("Tracks"):
		var quad := QuadMesh.new()
		quad.size = SOLE_SIZE
		var material := ShaderMaterial.new()
		material.shader = preload("res://shaders/battle_footprint.gdshader")
		quad.material = material
		_effect_mesh("Tracks", quad, MAX_TRACKS)
	var mesh: MultiMesh = layers.Tracks.multimesh
	var count := 0
	for track in _tracks:
		var progress: float = (elapsed - track.birth) / track.life
		if progress >= 1.0:
			continue
		var tint: Color = track.color
		tint.a = 0.55 * (1.0 - smoothstep(0.20, 1.0, progress))
		if track.snow_line >= 0.0:
			if snow_cover <= track.snow_line:
				continue
			tint.a *= smoothstep(0.0, 0.14, snow_cover - track.snow_line)
		mesh.set_instance_transform(count, track.transform)
		mesh.set_instance_color(count, tint)
		_tracks[count] = track
		count += 1
	_tracks.resize(count)
	mesh.visible_instance_count = count


## 草屑、沙粒、雪粉和水珠共用一个限量批次，沿脚步反方向抛出。
const MAX_CLIPPINGS := 24
const CLIPPING_COLORS := [Color("a3c94e"), Color("d1de6a"), Color("76ad3d")]
const CLIPPING_LIFT := [1.55, 2.05, 1.75]
const SNOW_COLORS := [Color("e4f5ff"), Color("ffffff"), Color("b9daef")]
const SAND_COLORS := [Color("d6a268"), Color("f3d591"), Color("eab978")]
const SPLASH_COLORS := [Color("9edafa"), Color("f4ffff"), Color("c2ecff")]
const STEP_SPACING := Iso.GRID_STEP * 0.55
var _step_distance := {}
var _clippings: Array[Dictionary] = []


func _clipping_mesh() -> MultiMesh:
	if layers.has("Clippings"):
		return layers.Clippings.multimesh
	var blade := BoxMesh.new()
	blade.size = Vector3(0.032, 0.085, 0.018)
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	blade.material = material
	return _effect_mesh("Clippings", blade, MAX_CLIPPINGS)


func _effect_mesh(label: String, shape: Mesh, capacity: int) -> MultiMesh:
	var mesh := MultiMesh.new()
	mesh.transform_format = MultiMesh.TRANSFORM_3D
	mesh.use_colors = true
	mesh.mesh = shape
	mesh.instance_count = capacity
	mesh.visible_instance_count = 0
	var layer := MultiMeshInstance3D.new()
	layer.name = label
	layer.multimesh = mesh
	layer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_parent.add_child(layer)
	layers[label] = layer
	return mesh


func _scatter(anchor: Vector3, forward: Vector3, kind := &"grass") -> void:
	var side := forward.cross(Vector3.UP)
	var grains := kind != &"grass"
	var colors := CLIPPING_COLORS
	match kind:
		&"snow": colors = SNOW_COLORS
		&"sand": colors = SAND_COLORS
		&"puddle": colors = SPLASH_COLORS
	for i in (5 if grains else 3):
		if _clippings.size() >= MAX_CLIPPINGS:
			break
		var velocity: Vector3
		if kind == &"puddle":
			velocity = side * (i - 2) * 0.56 - forward * (0.29 + 0.15 * (i % 3))
			velocity.y = CLIPPING_LIFT[i % 3] * 0.91
		elif grains:
			velocity = side * (i - 2) * 0.46 - forward * (0.40 + 0.23 * (i % 3))
			velocity.y = CLIPPING_LIFT[i % 3] * (0.86 if kind == &"snow" else 0.52)
		else:
			velocity = side * (i - 1) * 0.86 - forward * (0.55 + 0.24 * i)
			velocity.y = CLIPPING_LIFT[i]
		_clippings.append({
			"origin": anchor + Vector3.UP * (0.035 if grains else 0.08),
			"velocity": velocity, "birth": elapsed, "index": i, "kind": kind, "color": colors[i % 3],
		})


func update_layers(wind: Vector2) -> void:
	_advance_clippings(wind)
	_advance_tracks()


func _advance_clippings(wind: Vector2) -> void:
	if _clippings.is_empty():
		return
	var mesh := _clipping_mesh()
	var count := 0
	for blade in _clippings:
		var t: float = elapsed - blade.birth
		var velocity: Vector3 = blade.velocity
		var life := velocity.y / 4.5
		if t >= life:
			continue
		var drift := 0.76 if blade.kind == &"sand" else 0.42
		if blade.kind == &"puddle":
			drift = 0.10
		var pos: Vector3 = blade.origin + (velocity + Vector3(wind.x, 0, wind.y) * drift) * t
		pos.y -= 4.5 * t * t
		var size := 1.0 - smoothstep(0.62, 1.0, t / life)
		var basis := Basis.from_euler(Vector3(t * 8.0, blade.index, t * 13.0 + blade.index))
		if blade.kind != &"grass":
			basis = basis.scaled_local(Vector3(1.25, 0.47, 2.0))
		mesh.set_instance_transform(count, Transform3D(basis.scaled(Vector3.ONE * size), pos))
		mesh.set_instance_color(count, blade.color)
		_clippings[count] = blade
		count += 1
	_clippings.resize(count)
	mesh.visible_instance_count = count

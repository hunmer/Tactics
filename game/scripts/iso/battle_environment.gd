extends Node3D
## 一个战场一个风场，避免编辑器和独立演出视口互相修改参数。

var direction := Vector2(1.0, 0.35).normalized()
var strength := 1.0
var elapsed := 0.0
var wind := direction
var materials: Array[ShaderMaterial] = []
var air := preload("res://scripts/iso/battle_sky.gd").new()
const Water := preload("res://scripts/iso/battle_water.gd")
const Vegetation := preload("res://scripts/iso/battle_vegetation.gd")
const Lighting := preload("res://scripts/iso/battle_lighting.gd")
var vegetation := Vegetation.new(self)
var lighting := Lighting.new(self)

class Region:
	var bounds: Rect2i
	var layers := {}
	var drops: Array[Vector3] = []

# 小地图沿用单批次。大地图按地形块拆分实例，风、光照、天气材质和脚印仍全场共享。
var _main := Region.new()
var layers := _main.layers
const Steps := preload("res://scripts/iso/battle_steps.gd")
const PuddleMap := Steps.PuddleMap
var steps := Steps.new(self, layers)
var drops := _main.drops
var _regions := {}
var _shared := {}
const Weather := preload("res://scripts/iso/battle_weather.gd")
const WEATHER_SHADERS := {
	"Weather": preload("res://shaders/battle_weather.gdshader"),
	"Sandstorm": preload("res://shaders/battle_sandstorm.gdshader"),
}
var climate := Weather.new(self, _shared)
var weather: String:
	get: return climate.weather
var weather_level: int:
	get: return climate.weather_level
var wetness: float:
	get: return climate.wetness
var intensity: float:
	get: return climate.intensity
var snow_cover: float:
	get: return climate.snow_cover
var weather_audio: Weather.WeatherAudio:
	get: return climate.weather_audio
var _shapes := {}
var water := Water.new(self)
var _side := 1
var banks: Water.Reflections.BankIndex:
	get: return water.banks
const TerrainEdgeBlend = preload("res://scripts/iso/terrain_edge_blend.gd")
const ARC_STEPS := preload("res://scripts/iso/isometric_terrain_3d.gd").ARC_STEPS
var edge_blend: TerrainEdgeBlend


func _ready() -> void:
	var settings := get_node("/root/Settings")
	settings.tile_edge_blend_changed.connect(_set_tile_edge_blend)
	_set_tile_edge_blend(settings.tile_edge_blend)


func _set_tile_edge_blend(enabled: bool) -> void:
	if _terrain == null or _grid_size.x <= 0 or _grid_size.y <= 0:
		return
	if enabled:
		if edge_blend != null and edge_blend.cells.get_size() == _grid_size:
			return
		edge_blend = TerrainEdgeBlend.new(_grid_size)
		for cell: Vector2i in _terrain._cells:
			edge_blend.write_cell(_terrain, cell)
		for point: Vector2i in _terrain._rounded_corners:
			edge_blend.write_corner(point, _terrain._rounded_corners[point])
		edge_blend.flush()
	else:
		if edge_blend == null:
			return
		edge_blend = null
	for material: ShaderMaterial in grounds.values():
		_bind_edge_blend(material)
	water.bind_corners()
	for label in ["Cliffs", "Puddles"]:
		if _shared.has(label):
			_bind_corners(_shared[label])


func _bind_corners(material: ShaderMaterial) -> void:
	material.set_shader_parameter("round_corners", edge_blend != null)
	material.set_shader_parameter("corner_map", edge_blend.corner_texture if edge_blend != null else null)


func _bind_edge_blend(material: ShaderMaterial) -> void:
	_bind_corners(material)
	material.set_shader_parameter("blend_cells", edge_blend.cell_texture if edge_blend != null else null)
	material.set_shader_parameter("blend_tiles", edge_blend.tile_texture if edge_blend != null else null)
	material.set_shader_parameter("blend_edges", edge_blend != null)


func set_indoors(indoor: bool) -> void:
	visible = not indoor
	_view.set_indoors(indoor)
	process_mode = PROCESS_MODE_DISABLED if indoor else PROCESS_MODE_INHERIT
	if weather_audio != null:
		for player: AudioStreamPlayer in weather_audio.get_children():
			player.stream_paused = indoor


func advance(delta: float) -> void:
	elapsed += delta
	var previous_haze := climate.haze
	var was_clear := climate.clear_amount > 0.0
	climate.advance(delta)
	if previous_haze != climate.haze:
		_sync_haze()
		if sky != null:
			climate.sync_sky()
		if was_clear != (climate.clear_amount > 0.0):
			for region: Region in _regions.values():
				_set_visibility(region)
	if steps.track_movement(delta, units, elapsed, wetness, snow_cover):
		_view.focus_dirty = true
	if pulse.z > 0.0:
		pulse.z = maxf(0.0, pulse.z - delta * 1.5)
		if _shared.has("Grass"):
			_shared.Grass.set_shader_parameter("pulse", pulse)
	var gust := 0.85 + 0.28 * sin(elapsed * 0.79) + 0.12 * sin(elapsed * 1.93)
	var gale := 1.0
	if climate.precipitating:
		gale = 0.65 + intensity * (1.15 if weather == "snow" else 0.7)
		gale = lerpf(1.0, gale, climate.clear_amount)
	wind = direction.normalized() * maxf(strength, 0.0) * (gust * gale + pulse.z * 0.65)
	if sky != null or not grounds.is_empty() or not vegetation.canopies.is_empty() or not roofs.is_empty():
		_advance_sky(delta)
	steps.update_layers(wind)
	for material in materials:
		material.set_shader_parameter("wind", wind)
	lighting.advance()


func _advance_sky(delta: float) -> void:
	var previous_light := air.light
	air.advance(delta, elapsed, _grid_size, wind, night, climate.overcast())
	if sky != null:
		air.sync(valley)
	# 波纹随风场累计位移平移，入夜时保留相位。
	water.set_parameter(&"flow", Vector3(air.travel.x, air.travel.y, elapsed))
	if _shared.has("Falls"):
		_shared.Falls.set_shader_parameter("fall_time", elapsed)
	# 全阴或夜晚不再重复上传阴影。首次熄灭仍要清掉接收材质的旧影。
	if air.light == 0.0 and previous_light == 0.0:
		return
	for texture in grounds:
		air.sync(grounds[texture])
	for material in vegetation.canopies.values():
		air.sync(material)
	for key in roofs:
		air.sync(roofs[key])
	for label in SKY_LAYERS:
		if _shared.has(label):
			air.sync(_shared[label])
	water.sync_sky()


func _process(delta: float) -> void:
	advance(delta)
	var camera := get_viewport().get_camera_3d()
	if camera != null and sky != null and "presentation_distance" in camera:
		update_haze(camera)


const Iso = preload("res://scripts/iso/iso_projection_3d.gd")
const SKY_LAYERS := ["Grass", "Glints", "Falls", "Rays", "Dust"]
const CLEAR_LAYERS := ["Fireflies", "Rays", "Dust"]
const NIGHT_LAYERS := ["Weather", "Sandstorm", "Puddles", "Cliffs", "Fireflies", "Rays", "Dust", "Glints", "Falls", "Leaves", "MapleLeaves"]
const LANDSCAPES := ["forest", "desert", "alpine", "town"]
var landscape_override := ""
var landscape := "forest"


## 混合地图默认林谷。雪、沙覆盖三分之一，或城镇格占五分之一时切换。
static func choose_landscape(counts: Dictionary, total: int, requested: String) -> String:
	if requested in LANDSCAPES:
		return requested
	if total <= 0:
		return "forest"
	var urban := int(counts.get(&"village", 0)) + int(counts.get(&"fort", 0)) + int(counts.get(&"wall", 0))
	if urban * 5 >= total:
		return "town"
	var snow := int(counts.get(&"snow", 0))
	var sand := int(counts.get(&"sand", 0))
	if maxi(snow, sand) * 3 >= total:
		return "alpine" if snow >= sand else "desert"
	return "forest"


func populate(renderer: Node) -> void:
	climate.reset_ground()
	_grid_size = Vector2i(renderer.grid.width, renderer.grid.height)
	_terrain = renderer._terrain_3d
	if is_inside_tree():
		_set_tile_edge_blend(get_node("/root/Settings").tile_edge_blend)
	steps.reset(_terrain, climate.puddle_heights, climate.shelter)
	for region: Region in _regions.values():
		if region != _main:
			for layer in region.layers.values():
				layer.free()
	for layer in layers.values():
		layer.free()
	for material in _shared.values():
		materials.erase(material)
	_regions.clear()
	_shared.clear()
	layers.clear()
	drops.clear()
	_drop_indices.clear()
	_side = renderer.stream.SIDE if renderer.stream != null else maxi(1, maxi(_grid_size.x, _grid_size.y))
	water.reset(renderer, _side)
	var counts := {}
	var total := 0
	var chunks: Array = renderer.stream._loaded.keys() if renderer.stream != null else [Vector2i.ZERO]
	for chunk: Vector2i in chunks:
		var region := Region.new() if renderer.stream != null else _main
		_build_region(renderer, chunk, region, counts)
		total += region.drops.size()
	landscape = choose_landscape(counts, total, landscape_override)
	valley.set_shader_parameter("landscape", LANDSCAPES.find(landscape))
	if _shared.has("Cliffs"):
		_shared.Cliffs.set_shader_parameter("landscape", LANDSCAPES.find(landscape))
	set_weather(weather, weather_level)
	_advance_sky(0.0)


func sync_chunks(renderer: Node, changed: Dictionary) -> void:
	banks.flush(renderer, _side)
	for chunk: Vector2i in changed:
		if _regions.has(chunk):
			_release_region(chunk)
		if changed[chunk]:
			var region := Region.new()
			_build_region(renderer, chunk, region, {})
			_set_region_weather(region)
			_set_visibility(region)
		banks.dirty.erase(chunk)
	water.refresh_banks(renderer)
	climate.flush_snow()


func _release_region(chunk: Vector2i) -> void:
	var region: Region = _regions[chunk]
	for point in region.drops:
		var cell := Iso.world_to_grid(point)
		steps.release_cell(cell)
		_drop_indices.erase(cell)
		climate.remove_ground(cell)
	water.release(chunk)
	for layer in region.layers.values():
		layer.free()
	_regions.erase(chunk)


func _build_region(renderer: Node, chunk: Vector2i, region: Region, counts: Dictionary) -> void:
	_regions[chunk] = region
	region.bounds = Rect2i(chunk * _side, Vector2i.ONE * _side).intersection(Rect2i(Vector2i.ZERO, _grid_size))
	var cells: Array[Vector2i] = []
	for y in range(region.bounds.position.y, region.bounds.end.y):
		for x in range(region.bounds.position.x, region.bounds.end.x):
			var cell := Vector2i(x, y)
			if renderer._columns.has(cell):
				cells.append(cell)
	var footprint := {}
	var patch := Vegetation.Patch.new(chunk)
	var dust: Array[Vector3] = []
	var clearings := {}
	var water_tiles := Water.WaterTiles.new()
	var puddles: Array[Vector3] = []
	var fireflies: Array[Vector3] = []
	var grains: Array[Vector3] = []
	for cell in cells:
		var blocks: Array = renderer._columns[cell]["_blocks"]
		for block in blocks:
			if block.get("occluder_class") == &"terrain":
				footprint[cell] = int(block.level) - 1
				break
		if blocks.is_empty() or renderer._inside_passage(cell):
			continue
		var kind: StringName = renderer._tile_type(cell.x, cell.y)
		counts[kind] = int(counts.get(kind, 0)) + 1
		var top := Iso.grid_to_world(cell, renderer.visual_top_level(cell.x, cell.y))
		if kind in [&"snow", &"sand", &"water"] and not renderer.grid.bridge_cells.has(cell):
			steps.set_surface(cell, kind, top.y)
		# 雨滴命中时贴合实际水位，水面比同层陆地低半层。
		region.drops.append(top - Vector3.UP * Iso.LEVEL_HEIGHT * 0.5 if kind == &"water" else top)
		if kind in [&"plain", &"grass", &"forest", &"village"]:
			climate.set_ground(cell, top.y)
			puddles.append(top + Vector3.UP * 0.003)
		for block in blocks:
			if kind == &"water" and block.has("shore_edges"):
				water_tiles.collect(top, block)
			patch.collect_leaves(top, block)
		if (cell.x * 7 + cell.y * 11) % 4 == 0:
			dust.append(top)
		if kind in [&"plain", &"grass", &"sand", &"snow"] and not climate.drips.has(cell):
			clearings[cell] = top.y
		if kind in [&"forest", &"grass"] and (cell.x + cell.y) % 2 == 0:
			fireflies.append(top)
		elif kind in [&"sand", &"snow"]:
			grains.append(top + Vector3.UP * (0.12 if kind == &"snow" else 0.0))
		if kind in [&"plain", &"grass", &"forest"] and not renderer._asset_overrides.get(cell, {}).has("tile"):
			patch.collect_grass(top, kind)
	build_cliffs(footprint, region, renderer)
	vegetation.build_leaves(region, patch)
	batch(region, "Dust", dust, Vector2.ONE * 0.028, preload("res://shaders/battle_dust.gdshader"))
	lighting.build_sunbeams(clearings, region)
	water.build(renderer, chunk, region, water_tiles)
	batch(region, "Puddles", puddles, Vector2.ONE * Iso.GRID_STEP, preload("res://shaders/battle_puddles.gdshader"))
	if region.layers.has("Puddles"):
		region.layers.Puddles.visible = wetness > 0.0
		region.layers.Puddles.material_override.render_priority = -2
		region.layers.Puddles.material_override.set_shader_parameter("wetness", wetness)
	batch(region, "Fireflies", fireflies, Vector2.ONE * 0.075, preload("res://shaders/battle_fireflies.gdshader"))
	batch(region, "Spindrift", grains, Vector2(0.08,0.027), preload("res://shaders/battle_spindrift.gdshader"))
	vegetation.build_grass(region, patch)


func refresh_reflections(renderer: Node) -> void:
	water.refresh_reflections(renderer, _side)


func reflect_torches(torches: Array) -> void:
	water.reflect_torches(torches)


## 仅对四邻没有地基的外露边绘制，空格和悬空水面保持原状。
static func cliff_transform(base: Vector3, side: Vector2i) -> Transform3D:
	var normal := Vector3(side.x, 0, side.y)
	var origin := base + normal * Iso.GRID_STEP * 0.5 - Vector3.UP * 2.0
	return Transform3D(Basis(Vector3.UP.cross(normal), Vector3.UP, normal), origin)


func build_cliffs(footprint: Dictionary, region: Region, renderer: Node) -> void:
	var points: Array[Vector3] = []
	var faces: Array[Basis] = []
	for cell: Vector2i in footprint:
		var base := Iso.grid_to_world(cell, footprint[cell])
		for side in [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]:
			var neighbor: Vector2i = cell + side
			if footprint.has(neighbor):
				continue
			if region != _main and not region.bounds.has_point(neighbor) and renderer._has_foundation(neighbor):
				continue
			var edge := cliff_transform(base, side)
			points.append(edge.origin)
			faces.append(edge.basis)
	batch(region, "Cliffs", points, Vector2(Iso.GRID_STEP, 4.0), preload("res://shaders/battle_cliff.gdshader"), faces)
	if region.layers.has("Cliffs"):
		_shared.Cliffs.set_shader_parameter("landscape", LANDSCAPES.find(landscape))


func batch(region: Region, label: String, points: Array[Vector3], size: Vector2, shader: Shader, faces: Array[Basis] = []) -> void:
	if points.is_empty():
		return
	var layer := MultiMeshInstance3D.new()
	layer.name = label
	var mesh := MultiMesh.new()
	mesh.transform_format = MultiMesh.TRANSFORM_3D
	mesh.use_custom_data = label in ["Grass", "Weather", "Rays", "Glints", "Falls"]
	mesh.use_colors = label in ["Glints", "Falls"]
	# 每种效果的基础面片固定，移动时只分配本块的实例数据。
	if not _shapes.has(label):
		if label == "Falls":
			_shapes[label] = Water.RiverFalls.mesh()
		elif label in WEATHER_SHADERS:
			_shapes[label] = _layered_quads([0.0, 0.5, 1.0])
		elif label == "Rays":
			_shapes[label] = _layered_quads([0.0, 1.0])
		else:
			var quad := QuadMesh.new()
			quad.size = size
			if label in ["Glints", "Puddles", "Cliffs"]:
				quad.subdivide_width = ARC_STEPS - 1
				if label != "Cliffs":
					quad.subdivide_depth = ARC_STEPS - 1
			_shapes[label] = quad
	mesh.mesh = _shapes[label]
	mesh.instance_count = points.size()
	for index in points.size():
		mesh.set_instance_transform(index, Transform3D(Basis.IDENTITY if faces.is_empty() else faces[index], points[index]))
		if label == "Grass":
			steps.register_ground_grass(mesh, index, points[index])
		elif label == "Weather":
			var cell := Iso.world_to_grid(points[index])
			_drop_indices[cell] = index
			mesh.set_instance_custom_data(index, climate.drips.get(cell, Color.TRANSPARENT))
	layer.multimesh = mesh
	layer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	layer.extra_cull_margin = 4.5 if label in WEATHER_SHADERS or label == "Rays" else 2.0
	var material: ShaderMaterial = _shared.get(label)
	if material == null:
		material = ShaderMaterial.new()
		material.shader = shader
		if label in ["Glints", "Puddles", "Cliffs"]:
			_bind_corners(material)
		if label in NIGHT_LAYERS:
			material.set_shader_parameter("night", night)
		if label in CLEAR_LAYERS:
			material.set_shader_parameter("clear_amount", climate.clear_amount)
		if label != "Glints":
			_shared[label] = material
		if label in SKY_LAYERS:
			air.bind(material)
		if faces.is_empty():
			material.set_shader_parameter("wind", wind)
			materials.append(material)
	layer.material_override = material
	add_child(layer)
	region.layers[label] = layer


var grounds := {}
var roofs := {}
var _building_relief: Texture2D


## 四向建筑每帧共用一份材质。法线可能是整张图集中的一个方向。
func roof(frame: Texture2D, normal: Texture2D, fading := false, depth := Vector3.ZERO, relief_frame := -1) -> ShaderMaterial:
	var key := [frame, normal, fading, depth, relief_frame]
	if not roofs.has(key):
		var material := ShaderMaterial.new()
		material.shader = preload("res://shaders/battle_roof_fade.gdshader") if fading else preload("res://shaders/battle_roof.gdshader")
		air.bind(material)
		material.set_shader_parameter("depth_offset", depth)
		material.set_shader_parameter("facade", frame)
		material.set_shader_parameter("snow_cover", snow_cover)
		material.set_shader_parameter("night", night)
		if relief_frame >= 0 and _building_relief == null:
			_building_relief = preload("res://scripts/studio/seed_content_resolver.gd").load_texture("buildings/building_relief.png")
		if relief_frame >= 0 and _building_relief != null:
			var row_height := 0.25 * _building_relief.get_width() / _building_relief.get_height()
			var rect := Vector4((relief_frame % 4) * 0.25, floorf(relief_frame * 0.25) * row_height, 0.25, row_height)
			material.set_shader_parameter("relief_map", _building_relief)
			material.set_shader_parameter("relief_rect", rect)
		if normal is AtlasTexture:
			var size: Vector2 = normal.atlas.get_size()
			var rect: Rect2 = normal.region
			material.set_shader_parameter("normal_rect", Vector4(rect.position.x, rect.position.y, rect.size.x, rect.size.y) / Vector4(size.x, size.y, size.x, size.y))
			normal = normal.atlas
		material.set_shader_parameter("lit", normal != null)
		material.set_shader_parameter("normals", normal)
		roofs[key] = material
	return roofs[key]


func ground(texture: Texture2D, transparent := false) -> ShaderMaterial:
	if transparent:
		return water.base_material(texture)
	if not grounds.has(texture):
		var material := ShaderMaterial.new()
		material.shader = preload("res://shaders/battle_ground.gdshader")
		material.set_shader_parameter("tiles", texture)
		_bind_edge_blend(material)
		climate.bind_snow(material)
		air.bind(material)
		grounds[texture] = material
	return grounds[texture]


var _view := preload("res://scripts/iso/battle_landscape.gd").new()
var valley: ShaderMaterial:
	get: return _view.valley
var sky: Environment:
	get: return _view.sky
var weather_material: ShaderMaterial:
	get: return _view.weather_material
var focus_material: ShaderMaterial:
	get: return _view.focus_material
var focus_cursor: Node2D:
	get: return _view.focus_cursor
	set(value): _view.focus_cursor = value


func use_sky(environment: Environment) -> void:
	_view.use_sky(self, environment, air)
	climate.sync_sky()
	_view.set_weather(climate.haze, climate.precipitating, night)


func update_haze(camera: Camera3D) -> void:
	_view.update_haze(camera, units, air.travel, wind)


var night := 0.0


func set_night(value: float) -> void:
	var previous := night
	night = clampf(value, 0.0, 1.0)
	if night == previous:
		return
	for key in roofs:
		roofs[key].set_shader_parameter("night", night)
	lighting.set_night(night)
	_view.set_night(night)
	for label in NIGHT_LAYERS:
		if _shared.has(label):
			_shared[label].set_shader_parameter("night", night)
	water.set_parameter(&"night", night)
	if (previous > 0.05) != (night > 0.05) or (previous < 0.999) != (night < 0.999):
		for region: Region in _regions.values():
			_set_visibility(region)


var _reduced_effects := false


func set_reduced_effects(enabled: bool) -> void:
	if enabled == _reduced_effects:
		return
	_reduced_effects = enabled
	for region: Region in _regions.values():
		_set_visibility(region)


func _set_visibility(region: Region) -> void:
	var clear := not _reduced_effects and not climate.precipitating and climate.clear_amount > 0.0
	if region.layers.has("Sandstorm"):
		region.layers.Sandstorm.visible = not _reduced_effects
	if region.layers.has("Fireflies"):
		region.layers.Fireflies.visible = clear and night > 0.05
	for label in ["Rays", "Dust"]:
		if region.layers.has(label):
			region.layers[label].visible = clear and night < 0.999


var _grid_size := Vector2i.ZERO
var _drop_indices := {}


## 自定义数据 xyz 为滴水源，w 为带符号半宽（正值屋檐，负值树冠）。
## 转向或进入建筑只刷新对应格，沿用原降水批次。
func set_drip(cell: Vector2i, source := Vector3.ZERO, width := 0.0) -> void:
	if not climate.set_drip(cell, source, width):
		return
	if _drop_indices.has(cell):
		var region: Region = _regions[cell / _side]
		region.layers.Weather.multimesh.set_instance_custom_data(_drop_indices[cell], climate.drips.get(cell, Color.TRANSPARENT))


func enable_weather_audio() -> void:
	climate.enable_weather_audio()


## 一个表面合并多张面片。UV2.x 区分雨雪的远中近层，或斜光的空气与地面两层。
static func _layered_quads(layers_uv: Array[float]) -> ArrayMesh:
	var vertices := PackedVector3Array()
	var uvs := PackedVector2Array()
	var bands := PackedVector2Array()
	var indices := PackedInt32Array()
	for band in layers_uv:
		var start := vertices.size()
		for uv: Vector2 in [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.DOWN]:
			vertices.append(Vector3(uv.x - 0.5, 0.5 - uv.y, 0.0))
			uvs.append(uv)
			bands.append(Vector2(band, 0.0))
		for index in [0, 1, 2, 0, 2, 3]:
			indices.append(start + index)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_TEX_UV2] = bands
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func set_weather(mode: String, level: int = Weather.DEFAULT_LEVEL) -> void:
	climate.set_mode(mode, level)
	_sync_haze()
	if not climate.precipitating:
		_drop_indices.clear()
		_release_weather_layer("Weather")
	for region: Region in _regions.values():
		_set_region_weather(region)
		_set_visibility(region)
	climate.sync_materials()


func _sync_haze() -> void:
	strength = climate.wind_strength()
	_view.set_weather(climate.haze, climate.precipitating, night)
	for label in CLEAR_LAYERS:
		if _shared.has(label):
			_shared[label].set_shader_parameter("clear_amount", climate.clear_amount)
	if not climate.has_sand:
		_release_weather_layer("Sandstorm")
	elif _shared.has("Sandstorm"):
		_shared.Sandstorm.set_shader_parameter("sand_amount", climate.haze.y)


func _release_weather_layer(label: String) -> void:
	if not _shared.has(label):
		return
	materials.erase(_shared[label])
	_shared.erase(label)
	for region: Region in _regions.values():
		if region.layers.has(label):
			region.layers[label].free()
			region.layers.erase(label)


func _set_region_weather(region: Region) -> void:
	if region.layers.has("Grass"):
		_shared.Grass.set_shader_parameter("snow_cover", snow_cover)
	if region.layers.has("Puddles"):
		_shared.Puddles.set_shader_parameter("flash", climate.flash.y)
		if weather == "rain" or wetness > 0.0:
			_shared.Puddles.set_shader_parameter("basins", PuddleMap.texture())
		_shared.Puddles.set_shader_parameter("raining", weather == "rain")
		_shared.Puddles.set_shader_parameter("intensity", intensity)
	if region.drops.is_empty():
		return
	if climate.has_sand and not region.layers.has("Sandstorm"):
		batch(region, "Sandstorm", region.drops, Vector2.ONE, WEATHER_SHADERS.Sandstorm)
		_shared.Sandstorm.set_shader_parameter("sand_amount", climate.haze.y)
	if climate.precipitating:
		if not region.layers.has("Weather"):
			batch(region, "Weather", region.drops, Vector2.ONE, WEATHER_SHADERS.Weather)
		_shared.Weather.set_shader_parameter("snow", weather == "snow")
		_shared.Weather.set_shader_parameter("intensity", intensity)
		_shared.Weather.set_shader_parameter("fall_time", climate.fall_time)


var units: Dictionary = {}
var _terrain: Node3D


func register_grass_prop(cell: Vector2i, mesh: MultiMesh, index: int, anchor: Vector3) -> void:
	steps.register_grass_prop(cell, mesh, index, anchor)


func remove_grass_prop(cell: Vector2i) -> void:
	steps.remove_grass_prop(cell)


var pulse := Vector3.ZERO


func impact(event: Dictionary) -> void:
	if not event.get("hit", true) or int(event.get("damage", 0)) <= 0:
		return
	var target: Variant = units.get(event.get("target_id"))
	if is_instance_valid(target):
		var pos: Vector3 = target.global_position
		pulse = Vector3(pos.x, pos.z, 1.0)

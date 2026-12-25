extends Node3D
## 一个战场一个风场，避免编辑器和独立演出视口互相修改参数。

signal lamps_advanced

var direction := Vector2(1.0, 0.35).normalized()
var strength := 1.0
var elapsed := 0.0
var wind := direction
var materials: Array[ShaderMaterial] = []
var air := preload("res://scripts/iso/battle_sky.gd").new()
const Reflections = preload("res://scripts/iso/river_reflections.gd")

class Region:
	var bounds: Rect2i
	var layers := {}
	var drops: Array[Vector3] = []
	var water: Array[Vector3] = []
	var reflections := Reflections.new()

# 小地图沿用单批次。大地图按地形块拆分实例，风、光照、天气材质和脚印仍全场共享。
var _main := Region.new()
var layers := _main.layers
var drops := _main.drops
var _reflections := _main.reflections
var _regions := {}
var _shared := {}
var _shapes := {}
var _glints := {}
var _side := 1
var banks := Reflections.BankIndex.new()
var _snow_image: Image
var _snow_dirty := {}
const RiverCourse = preload("res://scripts/iso/river_course.gd")
const RiverFalls = preload("res://scripts/iso/river_falls.gd")
const TerrainEdgeBlend = preload("res://scripts/iso/terrain_edge_blend.gd")
const ARC_STEPS := preload("res://scripts/iso/isometric_terrain_3d.gd").ARC_STEPS
var edge_blend: TerrainEdgeBlend
var _water_bases := {}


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
	for material: ShaderMaterial in _glints.values() + _water_bases.values():
		_bind_corners(material)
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
	# CanvasLayer 独立于 3D 父节点，单独关闭远景和雨雪叠层。
	for layer in [get_node_or_null("Valley"), get_node_or_null("LandscapeFocus")]:
		if layer != null:
			layer.visible = not indoor
	process_mode = PROCESS_MODE_DISABLED if indoor else PROCESS_MODE_INHERIT
	if weather_audio != null:
		for player: AudioStreamPlayer in weather_audio.get_children():
			player.stream_paused = indoor


func advance(delta: float) -> void:
	elapsed += delta
	if weather != "clear" or snow_cover > 0.0:
		_advance_weather(delta)
	if weather_audio != null and (weather != "clear" or weather_audio.active):
		weather_audio.advance(weather, intensity, delta)
	if weather == "rain":
		_advance_lightning(delta)
	var target := 1.0 - smoothstep(0.0, 0.6, snow_cover) if weather == "rain" else 0.0
	if wetness != target:
		var was_wet := wetness > 0.0
		wetness = move_toward(wetness, target, delta / (2.0 if target > 0.0 else 6.0))
		if _shared.has("Puddles"):
			_shared.Puddles.set_shader_parameter("wetness", wetness)
			if was_wet != (wetness > 0.0):
				for region: Region in _regions.values():
					if region.layers.has("Puddles"):
						region.layers.Puddles.visible = wetness > 0.0
	track_movement(delta)
	if pulse.z > 0.0:
		pulse.z = maxf(0.0, pulse.z - delta * 1.5)
		if _shared.has("Grass"):
			_shared.Grass.set_shader_parameter("pulse", pulse)
	var gust := 0.85 + 0.28 * sin(elapsed * 0.79) + 0.12 * sin(elapsed * 1.93)
	var gale := 1.0 if weather == "clear" else 0.65 + intensity * (1.15 if weather == "snow" else 0.7)
	wind = direction.normalized() * maxf(strength, 0.0) * (gust * gale + pulse.z * 0.65)
	if sky != null or not grounds.is_empty() or not canopies.is_empty() or not roofs.is_empty():
		_advance_sky(delta)
	_advance_clippings()
	_advance_tracks()
	for material in materials:
		material.set_shader_parameter("wind", wind)
	for style in _lamp_materials:
		_sync_lamp_material(_lamp_materials[style], style)
	lamps_advanced.emit()


func _advance_sky(delta: float) -> void:
	var previous_light := air.light
	air.advance(delta, elapsed, _grid_size, wind, night, _overcast())
	if sky != null:
		air.sync(valley)
	for key in _glints:
		# 波纹随风场的累计位移平移，风速变化或入夜时都不重置相位。
		_glints[key].set_shader_parameter("flow", Vector3(air.travel.x, air.travel.y, elapsed))
	if _shared.has("Falls"):
		_shared.Falls.set_shader_parameter("fall_time", elapsed)
	# 全阴或夜晚不再重复上传阴影。首次熄灭仍要清掉接收材质的旧影。
	if air.light == 0.0 and previous_light == 0.0:
		return
	for texture in grounds:
		air.sync(grounds[texture])
	for texture in canopies:
		air.sync(canopies[texture])
	for key in roofs:
		air.sync(roofs[key])
	for label in SKY_LAYERS:
		if _shared.has(label):
			air.sync(_shared[label])
	for key in _glints:
		air.sync(_glints[key])


func _process(delta: float) -> void:
	advance(delta)
	var camera := get_viewport().get_camera_3d()
	if camera != null and sky != null and "presentation_distance" in camera:
		update_haze(camera)


var brazier := ShaderMaterial.new()
var canopies := {}


func _init() -> void:
	brazier.shader = preload("res://shaders/battle_brazier.gdshader")
	materials.append(brazier)


# 编号对应 battle_canopy.gdshader 的 skin 分支。
enum TreeRig {
	NONE, MAPLE, WILLOW, PALM, PINE, SPRUCE, SNOW_PINE,
	CHERRY, BANYAN, BIRCH, APPLE, BROADLEAF, DEAD, AGAVE_SMALL,
	AGAVE, COLUMN, BARREL, PADDLE, BRUSH, GRASS, CLUMP, FLOWER, MUSHROOM, LILY, LOTUS, WEED,
}


static func tree_rig(tree: String) -> TreeRig:
	match tree.get_basename():
		"autumn_maple_tree": return TreeRig.MAPLE
		"willow_tree": return TreeRig.WILLOW
		"palm_tree_tall", "palm_tree_small": return TreeRig.PALM
		"pine_tree", "pine_tree_dense", "pine_tree_tall": return TreeRig.PINE
		"blue_spruce_tree", "blue_spruce_tree_small": return TreeRig.SPRUCE
		"snowy_pine_dense", "snowy_pine_large", "snowy_pine_round", "snowy_pine_small", "snowy_pine_tall":
			return TreeRig.SNOW_PINE
		"cherry_blossom_tree", "cherry_blossom_tree_small": return TreeRig.CHERRY
		"banyan_tree": return TreeRig.BANYAN
		"birch_tree", "birch_tree_slender": return TreeRig.BIRCH
		"apple_tree": return TreeRig.APPLE
		"broadleaf_tree": return TreeRig.BROADLEAF
		"dead_tree", "dead_tree_bent", "dead_tree_tall", "twisted_dead_tree": return TreeRig.DEAD
	return TreeRig.NONE


# 每张贴图独立绑定：骨架、根部 UV、主关节最大摆角（弧度）。
const PLANT_RIGS := {
	"agave": [TreeRig.AGAVE, Vector3(0.47, 0.82, 0.065)],
	"agave_small": [TreeRig.AGAVE_SMALL, Vector3(0.46, 0.76, 0.060)],
	"barrel_cactus": [TreeRig.BARREL, Vector3(0.50, 0.82, 0.029)],
	"cactus": [TreeRig.COLUMN, Vector3(0.47, 0.86, 0.032)],
	"dry_brush_patch": [TreeRig.BRUSH, Vector3(0.48, 0.83, 0.064)],
	"dry_shrub": [TreeRig.BRUSH, Vector3(0.54, 0.82, 0.048)],
	"dry_shrub_small": [TreeRig.BRUSH, Vector3(0.50, 0.86, 0.059)],
	"dwarf_cactus": [TreeRig.COLUMN, Vector3(0.49, 0.87, 0.036)],
	"flowering_barrel_cactus": [TreeRig.BARREL, Vector3(0.52, 0.83, 0.038)],
	"flowering_cactus": [TreeRig.COLUMN, Vector3(0.47, 0.84, 0.042)],
	"flowering_prickly_pear_cactus": [TreeRig.PADDLE, Vector3(0.49, 0.86, 0.049)],
	"grass_clump_round": [TreeRig.CLUMP, Vector3(0.50, 0.84, 0.065)],
	"grass_tuft_dense": [TreeRig.GRASS, Vector3(0.50, 0.84, 0.135)],
	"grass_tuft_lush": [TreeRig.GRASS, Vector3(0.46, 0.81, 0.124)],
	"grass_tuft_narrow": [TreeRig.GRASS, Vector3(0.51, 0.83, 0.160)],
	"grass_tuft_sparse": [TreeRig.GRASS, Vector3(0.46, 0.85, 0.148)],
	"lily_pad_cluster": [TreeRig.LILY, Vector3(0.51, 0.74, 0.045)],
	"lily_pad_stemmed": [TreeRig.LILY, Vector3(0.51, 0.78, 0.057)],
	"matsutake_mushroom": [TreeRig.MUSHROOM, Vector3(0.51, 0.84, 0.048)],
	"mushroom_cluster_brown": [TreeRig.MUSHROOM, Vector3(0.47, 0.86, 0.052)],
	"mushroom_cluster_red": [TreeRig.MUSHROOM, Vector3(0.52, 0.84, 0.046)],
	"mushroom_cluster_red_large": [TreeRig.MUSHROOM, Vector3(0.49, 0.87, 0.040)],
	"pink_lotus": [TreeRig.LOTUS, Vector3(0.49, 0.75, 0.060)],
	"prickly_pear_cactus": [TreeRig.PADDLE, Vector3(0.51, 0.79, 0.055)],
	"purple_shore_flower": [TreeRig.FLOWER, Vector3(0.50, 0.78, 0.094)],
	"saguaro_cactus": [TreeRig.COLUMN, Vector3(0.50, 0.86, 0.026)],
	"snowy_grass_clump_green": [TreeRig.CLUMP, Vector3(0.53, 0.83, 0.055)],
	"snowy_grass_clump_round": [TreeRig.CLUMP, Vector3(0.50, 0.84, 0.038)],
	"snowy_grass_tuft": [TreeRig.GRASS, Vector3(0.49, 0.82, 0.082)],
	"snowy_grass_tuft_green": [TreeRig.GRASS, Vector3(0.51, 0.83, 0.101)],
	"snowy_grass_tuft_silver": [TreeRig.GRASS, Vector3(0.48, 0.81, 0.089)],
	"underwater_weed_bright": [TreeRig.WEED, Vector3(0.50, 0.76, 0.145)],
	"underwater_weed_dark": [TreeRig.WEED, Vector3(0.49, 0.79, 0.158)],
	"wildflower_blue": [TreeRig.FLOWER, Vector3(0.48, 0.85, 0.115)],
	"wildflower_orange": [TreeRig.FLOWER, Vector3(0.47, 0.86, 0.127)],
	"wildflower_pink": [TreeRig.FLOWER, Vector3(0.53, 0.82, 0.108)],
	"wildflower_purple": [TreeRig.FLOWER, Vector3(0.46, 0.84, 0.118)],
	"wildflower_yellow": [TreeRig.FLOWER, Vector3(0.51, 0.83, 0.104)],
	"withered_cactus": [TreeRig.COLUMN, Vector3(0.50, 0.86, 0.021)],
}


func plant_wind(texture: Texture2D, plant: String) -> ShaderMaterial:
	if not PLANT_RIGS.has(plant):
		return null
	var binding: Array = PLANT_RIGS[plant]
	return _wind_material(texture, binding[0], binding[1])


func canopy(texture: Texture2D, tree := "") -> ShaderMaterial:
	return _wind_material(texture, tree_rig(tree))


func _wind_material(texture: Texture2D, rig: TreeRig, binding := Vector3.ZERO) -> ShaderMaterial:
	if not canopies.has(texture):
		var material := ShaderMaterial.new()
		material.shader = preload("res://shaders/battle_canopy.gdshader")
		air.bind(material)
		material.set_shader_parameter("leaves", texture)
		material.set_shader_parameter("wind", wind)
		material.set_shader_parameter("snow_cover", snow_cover)
		material.set_shader_parameter("rig", rig)
		if binding != Vector3.ZERO:
			material.set_shader_parameter("plant_binding", binding)
		if rig != TreeRig.NONE:
			material.set_shader_parameter("rest_size", texture.get_size() / Iso.TILE_PIXELS)
		canopies[texture] = material
		materials.append(material)
	return canopies[texture]


const Iso = preload("res://scripts/iso/iso_projection_3d.gd")
const SKY_LAYERS := ["Grass", "Glints", "Falls", "Rays", "Dust"]
const NIGHT_LAYERS := ["Weather", "Puddles", "Cliffs", "Fireflies", "Rays", "Dust", "Glints", "Falls", "Leaves", "MapleLeaves"]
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
	_clippings.clear()
	_tracks.clear()
	_next_foot.clear()
	_step_distance.clear()
	_step_surfaces.clear()
	_puddle_heights.clear()
	_snow_mask = null
	_grid_size = Vector2i(renderer.grid.width, renderer.grid.height)
	_terrain = renderer._terrain_3d
	if is_inside_tree():
		_set_tile_edge_blend(get_node("/root/Settings").tile_edge_blend)
	for patches: Array in _ground_grass.values():
		for patch in patches:
			_pressed.erase(patch)
	_ground_grass.clear()
	for region: Region in _regions.values():
		if region != _main:
			for layer in region.layers.values():
				layer.free()
	for layer in layers.values():
		layer.free()
	for material in _shared.values():
		materials.erase(material)
	for material in _glints.values():
		materials.erase(material)
	_regions.clear()
	_shared.clear()
	_glints.clear()
	layers.clear()
	drops.clear()
	_main.water.clear()
	_drop_indices.clear()
	_shelter.clear()
	_snow_dirty.clear()
	_snow_image = null
	_side = renderer.stream.SIDE if renderer.stream != null else maxi(1, maxi(_grid_size.x, _grid_size.y))
	banks = Reflections.BankIndex.new()
	for cell in _terrain.get_prop_cells():
		banks.changed[cell] = true
	banks.flush(renderer, _side)
	banks.dirty.clear()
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
	set_weather(weather)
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
	_refresh_banks(renderer)
	_flush_snow()


func _release_region(chunk: Vector2i) -> void:
	var region: Region = _regions[chunk]
	for point in region.drops:
		var cell := Iso.world_to_grid(point)
		for patch in _ground_grass.get(cell, []):
			_pressed.erase(patch)
		_ground_grass.erase(cell)
		_step_surfaces.erase(cell)
		_drop_indices.erase(cell)
		if _puddle_heights.erase(cell):
			_mark_snow(cell)
	if _glints.has(chunk):
		materials.erase(_glints[chunk])
		_glints.erase(chunk)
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
	var leaves: Array[Vector3] = []
	var maple_leaves: Array[Vector3] = []
	var dust: Array[Vector3] = []
	var clearings := {}
	var shore := PackedByteArray()
	var water_tiles := WaterTiles.new()
	var puddles: Array[Vector3] = []
	var fireflies: Array[Vector3] = []
	var grains: Array[Vector3] = []
	var grass: Array[Vector3] = []
	var rng := RandomNumberGenerator.new()
	rng.seed = 773 + chunk.x + chunk.y * 65536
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
			_step_surfaces[cell] = {"kind": kind, "height": top.y}
		# 雨滴命中时贴合实际水位，水面比同层陆地低半层。
		region.drops.append(top - Vector3.UP * Iso.LEVEL_HEIGHT * 0.5 if kind == &"water" else top)
		if kind in [&"plain", &"grass", &"forest", &"village"]:
			_puddle_heights[cell] = top.y
			_mark_snow(cell)
			puddles.append(top + Vector3.UP * 0.003)
		for block in blocks:
			if kind == &"water" and block.has("shore_edges"):
				region.water.append(top - Vector3.UP * (Iso.LEVEL_HEIGHT * 0.5 - 0.008))
				shore.append(block.shore_edges)
				water_tiles.add(block)
			if block.has("canopy") and block.get("shed_leaves", true):
				var height: float = -block.render_offset.y * 1.65 / Iso.TILE_PIXELS
				var crown := top + Vector3.UP * maxf(0.5, height)
				if block.get("maple_leaves", false):
					for i in 3:
						maple_leaves.append(crown)
				else:
					leaves.append(crown)
		if (cell.x * 7 + cell.y * 11) % 4 == 0:
			dust.append(top)
		if kind in [&"plain", &"grass", &"sand", &"snow"] and not _drips.has(cell):
			clearings[cell] = top.y
		if kind in [&"forest", &"grass"] and (cell.x + cell.y) % 2 == 0:
			fireflies.append(top)
		elif kind in [&"sand", &"snow"]:
			grains.append(top + Vector3.UP * (0.12 if kind == &"snow" else 0.0))
		if kind in [&"plain", &"grass", &"forest"] and not renderer._asset_overrides.get(cell, {}).has("tile"):
			for j in (5 if kind == &"grass" else 1):
				grass.append(top + Vector3(rng.randf_range(-0.24, 0.24), 0.0, rng.randf_range(-0.24, 0.24)))
	build_cliffs(footprint, region, renderer)
	batch(region, "Leaves", leaves, Vector2(0.085, 0.06), preload("res://shaders/battle_leaves.gdshader"))
	if not maple_leaves.is_empty():
		batch(region, "MapleLeaves", maple_leaves, Vector2.ONE * 0.16, preload("res://shaders/battle_leaves.gdshader"))
		region.layers.MapleLeaves.material_override.set_shader_parameter("maple", true)
	batch(region, "Dust", dust, Vector2.ONE * 0.028, preload("res://shaders/battle_dust.gdshader"))
	_build_sunbeams(clearings, region)
	batch(region, "Glints", region.water, Vector2.ONE * Iso.GRID_STEP, preload("res://shaders/battle_glints.gdshader"))
	if region.layers.has("Glints"):
		var surface: MultiMesh = region.layers.Glints.multimesh
		for i in shore.size():
			surface.set_instance_color(i, _shore_flags(shore[i]))
			surface.set_instance_custom_data(i, water_tiles.styles[i])
		var glints: ShaderMaterial = region.layers.Glints.material_override
		var falls: Array[Vector2i] = []
		_glints[chunk] = glints
		var bounds := region.bounds.grow(1).intersection(Rect2i(Vector2i.ZERO, _grid_size))
		var water := region.water.duplicate()
		if region != _main:
			_water_border(renderer, region.bounds, bounds, water, shore, water_tiles)
		var course := RiverCourse.bake(bounds.size, water, shore, water_tiles.styles, falls, bounds.position)
		glints.set_shader_parameter("course_origin", bounds.position)
		glints.set_shader_parameter("flow", Vector3(air.travel.x, air.travel.y, elapsed))
		glints.set_shader_parameter("river_course", ImageTexture.create_from_image(course))
		if not water_tiles.frames.is_empty():
			glints.set_shader_parameter("water_tiles", water_tiles.atlas())
			glints.set_shader_parameter("face_size", WaterTiles.SIZE)
			if water_tiles.frames.size() > 1 or water_tiles.has_default:
				glints.set_shader_parameter("mix_tiles", true)
				glints.set_shader_parameter("water_settings", water_tiles.settings_map(bounds.size, water, bounds.position))
		# 透明水面按地形分块绘制，固定叠在它上方，避免转向时各块的波光忽明忽暗。
		glints.render_priority = 1
		glints.set_shader_parameter("wave_map", PuddleMap.texture())
		glints.set_shader_parameter("flash", _flash.y)
		region.reflections.bind(renderer, region.water, glints, region.bounds, banks.buckets.get(chunk, {}))
		if not falls.is_empty():
			_build_falls(falls, water_tiles, region, water)
	batch(region, "Puddles", puddles, Vector2.ONE * Iso.GRID_STEP, preload("res://shaders/battle_puddles.gdshader"))
	if region.layers.has("Puddles"):
		region.layers.Puddles.visible = wetness > 0.0
		region.layers.Puddles.material_override.render_priority = -2
		region.layers.Puddles.material_override.set_shader_parameter("wetness", wetness)
	batch(region, "Fireflies", fireflies, Vector2.ONE * 0.075, preload("res://shaders/battle_fireflies.gdshader"))
	batch(region, "Spindrift", grains, Vector2(0.08,0.027), preload("res://shaders/battle_spindrift.gdshader"))
	batch(region, "Grass", grass, Vector2(0.25, 0.19), preload("res://shaders/battle_grass.gdshader"))


# 一格边界只参与流向、贴图混合和水帘衔接，不额外创建相邻区块的地形或实例。
func _water_border(renderer: Node, inner: Rect2i, bounds: Rect2i, water: Array[Vector3],
		shore: PackedByteArray, tiles: WaterTiles) -> void:
	for y in range(bounds.position.y, bounds.end.y):
		for x in range(bounds.position.x, bounds.end.x):
			var cell := Vector2i(x, y)
			if inner.has_point(cell) or renderer._tile_type(x, y) != &"water" or renderer._inside_passage(cell):
				continue
			var level: float = renderer._model_surface(cell, true)
			if not is_finite(level):
				continue
			var block := {}
			renderer._mark_shore(block, cell)
			var tile: Dictionary = renderer.stream.tile_at(cell)
			if not tile.is_empty():
				var faces = renderer._terrain_override_faces(tile)
				if faces != null and faces.texture != null:
					block.water_top = faces.top_image
					block.water = tile.get("water", {})
			water.append(Iso.grid_to_world(cell, level) - Vector3.UP * (Iso.LEVEL_HEIGHT * 0.5 - 0.008))
			shore.append(block.shore_edges)
			tiles.add(block)


func refresh_reflections(renderer: Node) -> void:
	banks.flush(renderer, _side)
	if renderer.stream == null:
		banks.dirty[Vector2i.ZERO] = true
	_refresh_banks(renderer)


# 异步挂入大建筑时，分帧更新已加载的邻岸。新水块在创建时立即绑定。
func _refresh_banks(renderer: Node) -> void:
	var budget := 2
	if banks.dirty.is_empty():
		return
	for chunk in banks.dirty.keys():
		banks.dirty.erase(chunk)
		if not _glints.has(chunk):
			continue
		var region: Region = _regions[chunk]
		region.reflections.bind(renderer, region.water, _glints[chunk], region.bounds, banks.buckets.get(chunk, {}))
		budget -= 1
		if budget == 0:
			break


func reflect_torches(torches: Array) -> void:
	for chunk in _glints:
		var region: Region = _regions[chunk]
		region.reflections.update_torches(region.water, torches)


func _build_falls(edges: Array[Vector2i], tiles: WaterTiles, region: Region, water: Array[Vector3]) -> void:
	# bake 按源格遍历，补入的边界格排在最后。水帘只归高处所在块。
	var joins := RiverFalls.joins(water, edges)
	while not edges.is_empty() and edges.back().x >= region.water.size():
		edges.pop_back()
	if edges.is_empty():
		return
	var points: Array[Vector3] = []
	var faces: Array[Basis] = []
	for pair in edges:
		var edge := RiverFalls.transform_for(water[pair.x], water[pair.y])
		points.append(edge.origin)
		faces.append(edge.basis)
	batch(region, "Falls", points, Vector2.ONE, preload("res://shaders/battle_falls.gdshader"), faces)
	var surface: MultiMesh = region.layers.Falls.multimesh
	var colors := RiverFalls.palette(tiles.frames)
	for i in edges.size():
		var source := tiles.styles[edges[i].x]
		var target := tiles.styles[edges[i].y]
		surface.set_instance_color(i, colors[int(source.r)].lerp(colors[int(target.r)], 0.25))
		surface.set_instance_custom_data(i, Color(joins[i].x, joins[i].y, source.g, source.b))
	var material: ShaderMaterial = region.layers.Falls.material_override
	material.render_priority = 2
	material.set_shader_parameter("wave_map", PuddleMap.texture())
	material.set_shader_parameter("night", night)
	material.set_shader_parameter("flash", _flash.y)


## 复用水柱的四邻掩码。按世界 -X、-Z、+X、+Z 排列，旋转镜头不换岸。
static func _shore_flags(mask: int) -> Color:
	return Color(mask & 1, (mask >> 1) & 1, (mask >> 2) & 1, (mask >> 3) & 1)


## 一个水面批次共享所有自定义顶面。实例数据依次为图集序号、流速、波幅、动态层不透明度。
class WaterTiles:
	const SIZE := preload("res://scripts/iso/terrain_override_faces.gd").FACE_SIZE
	var frames := {}
	var styles := PackedColorArray()
	var has_default := false

	func add(block: Dictionary) -> void:
		var top: Image = block.get("water_top")
		if top == null:
			has_default = true
			styles.append(Color(0, 1, 1, 0.56))
			return
		if not frames.has(top):
			frames[top] = frames.size() + 1
		var params: Variant = block.get("water")
		var settings: Dictionary = params if params is Dictionary else {}
		styles.append(Color(frames[top], _number(settings.get("speed"), 1.0, 4.0),
			_number(settings.get("amplitude"), 1.0, 2.0), _number(settings.get("opacity"), 0.78, 1.0)))

	static func _number(value: Variant, fallback: float, limit: float) -> float:
		return clampf(value, 0.0, limit) if (value is float or value is int) and is_finite(value) else fallback

	# 只给混合水面分配。A 通道用于在陆地边缘归一化插值权重。
	func settings_map(size: Vector2i, water: Array[Vector3], offset: Vector2i) -> ImageTexture:
		var image := Image.create(size.x, size.y, false, Image.FORMAT_RGBAH)
		for i in water.size():
			var style := styles[i]
			image.set_pixelv(Iso.world_to_grid(water[i]) - offset, Color(style.g, style.b, style.a, 1.0))
		return ImageTexture.create_from_image(image)

	func atlas() -> ImageTexture:
		var columns := ceili(sqrt(frames.size()))
		var image := Image.create(columns * SIZE, columns * SIZE, false, Image.FORMAT_RGB8)
		for top: Image in frames:
			var index: int = frames[top] - 1
			image.blit_rect(top, Rect2i(0, 0, SIZE, SIZE), Vector2i(index % columns, index / columns) * SIZE)
		return ImageTexture.create_from_image(image)


## 相邻八格同高才允许光斑跨格。岸边或台阶收进本格的内切圆。
static func _sun_radius(clearings: Dictionary, cell: Vector2i) -> float:
	var height: float = clearings[cell]
	for y in range(cell.y - 1, cell.y + 2):
		for x in range(cell.x - 1, cell.x + 2):
			if clearings.get(Vector2i(x, y)) != height:
				return 0.34
	return 1.0


## 每 6×6 格保留一处受光空地。优先平地，略偏向区块中心以免多束叠在边界上。
static func _sun_sites(clearings: Dictionary) -> Dictionary:
	var chosen := {}
	for cell: Vector2i in clearings:
		var region := cell / 6
		var center := Vector2(region * 6) + Vector2(2.5, 2.5)
		var score := float(hash(cell) % 997) / 997.0 - 0.15 * center.distance_squared_to(Vector2(cell))
		if chosen.has(region) and score + 3.0 <= chosen[region].score:
			continue
		var radius := _sun_radius(clearings, cell)
		if radius == 1.0:
			score += 3.0
		if not chosen.has(region) or score > chosen[region].score:
			chosen[region] = {cell = cell, radius = radius, score = score}
	return chosen


func _build_sunbeams(clearings: Dictionary, region: Region) -> void:
	var sites := _sun_sites(clearings).values()
	var spots: Array[Vector3] = []
	for site in sites:
		var pos := Iso.grid_to_world(site.cell)
		pos.y = clearings[site.cell]
		spots.append(pos)
	if spots.is_empty():
		return
	batch(region, "Rays", spots, Vector2.ONE, preload("res://shaders/battle_rays.gdshader"))
	var mesh: MultiMesh = region.layers.Rays.multimesh
	for i in spots.size():
		mesh.set_instance_custom_data(i, Color(sites[i].radius, 0.0, 0.0))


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
			_shapes[label] = RiverFalls.mesh()
		elif label == "Weather":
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
			var cell := Iso.world_to_grid(points[index])
			if not _ground_grass.has(cell):
				_ground_grass[cell] = []
			_ground_grass[cell].append(GrassPatch.new(mesh, index, points[index]))
		elif label == "Weather":
			var cell := Iso.world_to_grid(points[index])
			_drop_indices[cell] = index
			mesh.set_instance_custom_data(index, _drips.get(cell, Color.TRANSPARENT))
	layer.multimesh = mesh
	layer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	layer.extra_cull_margin = 4.5 if label in ["Weather", "Rays"] else 2.0
	var material: ShaderMaterial = _shared.get(label)
	if material == null:
		material = ShaderMaterial.new()
		material.shader = shader
		if label in ["Glints", "Puddles", "Cliffs"]:
			_bind_corners(material)
		if label in NIGHT_LAYERS:
			material.set_shader_parameter("night", night)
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
		if not _water_bases.has(texture):
			var water := ShaderMaterial.new()
			water.shader = preload("res://shaders/battle_water_base.gdshader")
			water.set_shader_parameter("tiles", texture)
			_bind_corners(water)
			_water_bases[texture] = water
		return _water_bases[texture]
	if not grounds.has(texture):
		var material := ShaderMaterial.new()
		material.shader = preload("res://shaders/battle_ground.gdshader")
		material.set_shader_parameter("tiles", texture)
		_bind_edge_blend(material)
		_bind_snow(material)
		air.bind(material)
		grounds[texture] = material
	return grounds[texture]


var valley := ShaderMaterial.new()
var sky: Environment


func use_sky(environment: Environment) -> void:
	install_focus()
	sky = environment
	sky.background_mode = Environment.BG_CANVAS
	sky.background_canvas_max_layer = -2
	if valley.shader == null:
		var layer := CanvasLayer.new()
		layer.name = "Valley"
		layer.layer = -2
		add_child(layer)
		var backdrop := ColorRect.new()
		backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
		backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		valley.shader = preload("res://shaders/battle_valley.gdshader")
		air.bind(valley)
		backdrop.material = valley
		layer.add_child(backdrop)
	sky.fog_enabled = true
	sky.fog_mode = Environment.FOG_MODE_DEPTH
	sky.fog_density = 0.22
	valley.set_shader_parameter("night", night)
	sky.fog_light_color = Color("c3d5df").lerp(Color("253452"), night)
	sky.fog_sky_affect = 0.0


func update_haze(camera: Camera3D) -> void:
	var focus := float(camera.get("presentation_distance"))
	var closeup := 1.0 - smoothstep(8.0, 35.0, focus)
	# 同一缩放下大窗口的相机距离更远，按地图倍率保留透视模式的前后景层次。
	if camera.get("map_perspective") == true:
		closeup = maxf(closeup, 0.78 * smoothstep(0.5, 2.0, float(camera.get("zoom"))))
	var axis := camera.global_basis.x
	var target: Vector3 = camera.get("focus_position")
	var pan := axis.dot(target) * 0.007 + axis.z * 0.19 + axis.x * 0.08
	valley.set_shader_parameter("view_offset", Vector2(pan, closeup * 0.09))
	valley.set_shader_parameter("sky_view", Vector4(target.x, target.z, axis.x, axis.z))
	focus_material.set_shader_parameter("max_blur_lod", lerpf(0.85, 2.1, closeup))
	focus_material.set_shader_parameter("focus_half_height", lerpf(0.33, 0.22, closeup))
	_update_foreground(camera, closeup)
	sky.fog_depth_begin = focus + 1.5
	sky.fog_depth_end = focus + 15.0


## 仅上传一排焦界高度。角色脚下及光标所在列向下延伸清晰区，侧边柔和过渡。
const FOCUS_COLUMNS := 64
var focus_cursor: Node2D
var _focus_edge := PackedFloat32Array()
var _last_edge := PackedFloat32Array()
var _focus_view := Transform3D()
var _focus_lens := Vector4.ZERO
var _cursor_screen := Vector2.INF
var _focus_dirty := true
var _visible_units := 0


func _protect_foreground(point: Vector2, radius: float, viewport: Vector2, start: float) -> void:
	var bottom := (point.y + radius * 0.62) / viewport.y
	if bottom <= start or point.y - radius * 2.5 >= viewport.y:
		return
	var scale := (FOCUS_COLUMNS - 1) / viewport.x
	var center := point.x * scale
	var extent := radius * scale + 1.0
	var fringe := maxf(2.5, extent * 0.85)
	var first := maxi(0, floori(center - extent - fringe))
	var last := mini(FOCUS_COLUMNS - 1, ceili(center + extent + fringe))
	for column in range(first, last + 1):
		var fade := smoothstep(extent, extent + fringe, absf(column - center))
		_focus_edge[column] = maxf(_focus_edge[column], lerpf(minf(bottom, 1.0), start, fade))


func _update_foreground(camera: Camera3D, closeup: float) -> void:
	var viewport := camera.get_viewport().get_visible_rect().size
	if viewport.x < 1.0 or viewport.y < 1.0:
		return
	var perspective := camera.projection == Camera3D.PROJECTION_PERSPECTIVE
	var pixels := viewport.y / camera.size
	var zoom := maxf(closeup, smoothstep(0.5, 4.0, pixels / Iso.TILE_PIXELS))
	var cursor := Vector2.INF
	if is_instance_valid(focus_cursor) and focus_cursor.is_visible_in_tree():
		cursor = focus_cursor.get_global_transform_with_canvas().origin
	var lens := Vector4(viewport.x, viewport.y, camera.fov if perspective else -camera.size, zoom)
	var view := camera.get_camera_transform()
	if not _focus_dirty and view == _focus_view and lens == _focus_lens and cursor == _cursor_screen:
		return
	_focus_dirty = false
	_focus_view = view
	_focus_lens = lens
	_cursor_screen = cursor
	var start := lerpf(0.79, 0.65, zoom)
	var street: bool = camera.get("street_view") == true
	if street:
		start = 0.54
	if _focus_edge.is_empty():
		_focus_edge.resize(FOCUS_COLUMNS)
	_focus_edge.fill(start)
	if street:
		# 街道中央保留清晰带，两侧屋檐提前进入近景虚化。
		for column in FOCUS_COLUMNS:
			var side := absf(float(column) / (FOCUS_COLUMNS - 1) - 0.5)
			_focus_edge[column] += 0.14 * (1.0 - smoothstep(0.15, 0.38, side))
	for id in units:
		if not is_instance_valid(units[id]) or not units[id].is_visible_in_tree():
			continue
		var unit: Node3D = units[id]
		var pos := unit.global_position
		if perspective and camera.is_position_behind(pos):
			continue
		var feet := camera.unproject_position(pos)
		var width := pixels
		if perspective:
			width = camera.unproject_position(pos + camera.global_basis.x).x - feet.x
		# 机位拉低后画面下方的单位可能已完全离屏，不应把它上方的屋檐拉回焦内。
		if street and feet.y - width * 1.25 > viewport.y:
			continue
		_protect_foreground(feet, maxf(12.0, width * 0.58), viewport, start)
	if cursor.is_finite():
		_protect_foreground(cursor, pixels * 0.68, viewport, start)
	if _focus_edge != _last_edge:
		_last_edge = _focus_edge.duplicate()
		focus_material.set_shader_parameter("near_edge", _last_edge)
	focus_material.set_shader_parameter("near_lod", 3.45 if street else lerpf(1.7, 3.25, zoom))


var weather_material := ShaderMaterial.new()
var focus_material := ShaderMaterial.new()


func install_focus() -> void:
	if focus_material.shader != null:
		return
	var layer := CanvasLayer.new()
	layer.name = "LandscapeFocus"
	layer.layer = -1
	add_child(layer)
	var rect := ColorRect.new()
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	focus_material.shader = preload("res://shaders/tilt_shift_dof.gdshader")
	focus_material.set_shader_parameter("focus_feather", 0.19)
	rect.material = focus_material
	layer.add_child(rect)
	var veil := ColorRect.new()
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	weather_material.shader = preload("res://shaders/weather_overlay.gdshader")
	veil.material = weather_material
	layer.add_child(veil)


# 64 像素图集中的发光中心，0 为原程序火把。
const LAMP_CENTERS := [Vector2.ZERO, Vector2(32, 21), Vector2(32, 37), Vector2(32, 21),
	Vector2(34, 24), Vector2(32, 22), Vector2(32, 22), Vector2(32, 17), Vector2(32, 21), Vector2(32, 11)]
var _lamp_materials := {}

# 露天火焰受雨最明显，魔焰更耐雨。封闭灯罩和冰晶不压低焰高。
func lamp_damping(style: int) -> float:
	if weather != "rain":
		return 0.0
	match style:
		1: return intensity * 0.66
		7, 9: return intensity * 0.55
		6, 8: return intensity * 0.32
	return 0.0


func _sync_lamp_material(material: ShaderMaterial, style: int) -> void:
	material.set_shader_parameter("lamp_time", elapsed)
	material.set_shader_parameter("damping", lamp_damping(style))


func animate_lamp(light: OmniLight3D, halo: ShaderMaterial, style: int, peak: float) -> void:
	# 从地图亮度上限重算，避免反复乘衰减。与图集着色器共享世界坐标相位。
	var pos := light.global_position
	var phase := pos.x * 3.7 + pos.z * 9.2
	var pulse := sin(elapsed * (1.7 + style * 0.21) + phase)
	var flutter := sin(elapsed * 12.0 + phase) * 0.6 + sin(elapsed * 19.0 - phase) * 0.4
	var exposed := style == 1 or style >= 6
	var brightness := 0.70 + 0.22 * pulse + 0.08 * flutter if exposed else 0.84 + 0.16 * pulse
	var damping := lamp_damping(style)
	light.light_energy = peak * brightness * (1.0 - damping * 0.82)
	halo.set_shader_parameter("energy", light.light_energy)
	halo.set_shader_parameter("lamp_time", elapsed)
	halo.set_shader_parameter("wind", wind)
	halo.set_shader_parameter("damping", damping)


func lamp_material(style: int, atlas: Texture2D) -> ShaderMaterial:
	if not _lamp_materials.has(style):
		var material := ShaderMaterial.new()
		material.shader = preload("res://shaders/map_lamp.gdshader")
		material.set_shader_parameter("sheet", atlas)
		material.set_shader_parameter("style", style)
		material.set_shader_parameter("night", night)
		material.set_shader_parameter("wind", wind)
		_sync_lamp_material(material, style)
		_lamp_materials[style] = material
		materials.append(material)
	return _lamp_materials[style]


func attach_glow(light: OmniLight3D, style := 0) -> void:
	var glow := MeshInstance3D.new()
	glow.name = "Glow"
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * clampf(light.omni_range * 0.4, 0.3, 2.0)
	glow.mesh = quad
	# 火芯距底座 22 个像素，对齐火焰，保留已有点光源的照射范围。
	glow.position.y = 22.0 / Iso.TILE_PIXELS - 0.55
	glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material := ShaderMaterial.new()
	if style > 0:
		var center: Vector2 = LAMP_CENTERS[style]
		quad.size = Vector2.ONE * 2.0
		glow.position.y = 12.0 / (Iso.TILE_PIXELS * cos(Iso.CAMERA_ELEVATION)) - 0.55
		material.shader = preload("res://shaders/lamp_glow.gdshader")
		material.set_shader_parameter("style", style)
		material.set_shader_parameter("center", (center - Vector2(32, 32)) * Vector2(0.8, -0.8) / Iso.TILE_PIXELS)
		material.set_shader_parameter("radius", clampf(light.omni_range * 6.0, 8.0, 32.0))
	else:
		material.shader = preload("res://shaders/torch_halo.gdshader")
	material.set_shader_parameter("tint", light.light_color)
	material.set_shader_parameter("energy", light.light_energy)
	glow.material_override = material
	light.add_child(glow)


var night := 0.0


func set_night(value: float) -> void:
	var previous := night
	night = clampf(value, 0.0, 1.0)
	if night == previous:
		return
	for key in roofs:
		roofs[key].set_shader_parameter("night", night)
	brazier.set_shader_parameter("night", night)
	for material in _lamp_materials.values():
		material.set_shader_parameter("night", night)
	if sky != null:
		valley.set_shader_parameter("night", night)
		sky.fog_light_color = Color("c3d5df").lerp(Color("253452"), night)
	for label in NIGHT_LAYERS:
		if _shared.has(label):
			_shared[label].set_shader_parameter("night", night)
	for key in _glints:
		_glints[key].set_shader_parameter("night", night)
	if (previous > 0.05) != (night > 0.05) or (previous < 0.999) != (night < 0.999):
		for region: Region in _regions.values():
			_set_visibility(region)


func _set_visibility(region: Region) -> void:
	if region.layers.has("Fireflies"):
		region.layers.Fireflies.visible = night > 0.05 and weather == "clear"
	for label in ["Rays", "Dust"]:
		if region.layers.has(label):
			region.layers[label].visible = night < 0.999 and weather == "clear"


var weather := "clear"
var wetness := 0.0
var intensity := 0.0
var snow_cover := 0.0
var _weather_age := 0.0
var _fall_time := 0.0
var _grid_size := Vector2i.ZERO
var _snow_mask: ImageTexture
var _drop_indices := {}
var _drips := {}
var _shelter := {}
var _puddle_heights := {}
const WeatherAudio = preload("res://scripts/iso/battle_weather_audio.gd")
var weather_audio: WeatherAudio
var _flash := Vector2.ZERO


## 自定义数据 xyz 为滴水源，w 为带符号半宽（正值屋檐，负值树冠）。
## 转向或进入建筑只刷新对应格，沿用原降水批次。
func set_drip(cell: Vector2i, source := Vector3.ZERO, width := 0.0) -> void:
	if width == 0.0:
		if not _drips.erase(cell):
			return
	else:
		_drips[cell] = Color(source.x, source.y, source.z, width)
	_mark_snow(cell)
	if _drop_indices.has(cell):
		var region: Region = _regions[cell / _side]
		region.layers.Weather.multimesh.set_instance_custom_data(_drop_indices[cell], _drips.get(cell, Color.TRANSPARENT))


## 只有已接管的战场发声，预建候选与独立演出视口保持静音。
func enable_weather_audio() -> void:
	if weather_audio == null:
		weather_audio = WeatherAudio.new()
		add_child(weather_audio)


func _set_flash(value: Vector2) -> void:
	_flash = value
	weather_material.set_shader_parameter("lightning", value)
	valley.set_shader_parameter("lightning", value)
	for label in ["Puddles", "Falls"]:
		if _shared.has(label):
			_shared[label].set_shader_parameter("flash", value.y)
	for key in _glints:
		_glints[key].set_shader_parameter("flash", value.y)


## 每两波阵雨只在一处强降雨峰值附近闪一次。按时间跨点触发，重建不重播。
func _advance_lightning(delta: float) -> void:
	const PERIOD := 2.0 * TAU / 0.62
	var cycle := floorf(_weather_age / PERIOD)
	var distance := fposmod(0.27 + cycle * 0.618, 1.0)
	var age := _weather_age - cycle * PERIOD - (3.9 + distance * 2.0)
	if age >= 0.0 and age < 0.54:
		var fade := 1.0 - smoothstep(0.02, 0.54, age)
		_set_flash(Vector2(0.14 + 0.72 * fposmod(0.83 + cycle * 0.39, 1.0), fade * fade))
	elif _flash.y > 0.0:
		_set_flash(Vector2.ZERO)
	var delay := 0.8 + 1.25 * distance
	if weather_audio != null and age >= delay and age - delta < delay:
		weather_audio.roll(distance)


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


func _bind_snow(material: ShaderMaterial) -> void:
	material.set_shader_parameter("snow_cover", snow_cover if _snow_mask != null else 0.0)
	if _snow_mask != null:
		material.set_shader_parameter("snow_cells", _snow_mask)
		material.set_shader_parameter("basins", PuddleMap.texture())


func _mark_snow(cell: Vector2i) -> void:
	if _snow_image != null:
		_snow_dirty[cell] = true
		_snow_dirty[cell + Vector2i(direction.normalized().round())] = true


func _write_snow(cell: Vector2i, upwind: Vector2i) -> void:
	_shelter.erase(cell)
	if not _puddle_heights.has(cell):
		_snow_image.set_pixelv(cell, Color.BLACK)
		return
	var neighbor := cell - upwind
	var lee: bool = neighbor != cell and (_drips.has(neighbor) or _puddle_heights.get(neighbor, -INF) > _puddle_heights[cell])
	if lee:
		_shelter[cell] = true
	_snow_image.set_pixelv(cell, Color(1.0, 1.0 if lee else 0.0, 0.0))


func _flush_snow() -> void:
	if _snow_mask == null:
		if snow_cover > 0.0 and not _puddle_heights.is_empty():
			_sync_snow()
		return
	if _snow_dirty.is_empty():
		return
	var upwind := Vector2i(direction.normalized().round())
	for cell: Vector2i in _snow_dirty:
		if Rect2i(Vector2i.ZERO, _grid_size).has_point(cell):
			_write_snow(cell, upwind)
	_snow_dirty.clear()
	_snow_mask.update(_snow_image)


func _sync_snow() -> void:
	# 首次积雪建立共享掩码，此后只改变化格和其下风邻格。
	var bind := _snow_mask == null and snow_cover > 0.0 and not _puddle_heights.is_empty()
	if bind:
		_snow_image = Image.create(_grid_size.x, _grid_size.y, false, Image.FORMAT_RG8)
		var upwind := Vector2i(direction.normalized().round())
		for cell: Vector2i in _puddle_heights:
			_write_snow(cell, upwind)
		_snow_mask = ImageTexture.create_from_image(_snow_image)
	for texture in grounds:
		if bind:
			_bind_snow(grounds[texture])
		else:
			grounds[texture].set_shader_parameter("snow_cover", snow_cover if _snow_mask != null else 0.0)
	for texture in canopies:
		canopies[texture].set_shader_parameter("snow_cover", snow_cover)
	for key in roofs:
		roofs[key].set_shader_parameter("snow_cover", snow_cover)
	valley.set_shader_parameter("snow_cover", snow_cover)
	if _shared.has("Grass"):
		_shared.Grass.set_shader_parameter("snow_cover", snow_cover)


func _overcast() -> float:
	return 0.0 if weather == "clear" else 0.58 + intensity * 0.42


func _sync_storm(update_sky := true) -> void:
	if _shared.has("Weather"):
		var material: ShaderMaterial = _shared.Weather
		material.set_shader_parameter("intensity", intensity)
		material.set_shader_parameter("fall_time", _fall_time)
	if not update_sky:
		return
	if _shared.has("Puddles"):
		_shared.Puddles.set_shader_parameter("intensity", intensity)
	if sky != null:
		valley.set_shader_parameter("overcast", _overcast())
		weather_material.set_shader_parameter("rain_amount", intensity if weather == "rain" else 0.0)
		weather_material.set_shader_parameter("snow_amount", intensity if weather == "snow" else 0.0)
		sky.fog_density = 0.22 if weather == "clear" else 0.33 + intensity * 0.22


func _advance_weather(delta: float) -> void:
	var previous_cover := snow_cover
	if weather != "clear":
		# 对强度曲线积分，变速不跳帧，积雪量不依赖渲染帧率。
		var previous_intensity := intensity
		var start := _weather_age * 0.62
		_weather_age += delta
		var phase := _weather_age * 0.62
		intensity = 0.66 - 0.34 * cos(phase)
		var amount := 0.66 * delta - (0.34 / 0.62) * (sin(phase) - sin(start))
		if weather == "snow":
			_fall_time += 0.42 * delta + 1.45 * amount
			snow_cover = minf(1.0, snow_cover + amount / 8.0)
		else:
			_fall_time += 0.72 * delta + 0.6 * amount
		_sync_storm(roundi(previous_intensity * 100) != roundi(intensity * 100))
	if weather != "snow":
		snow_cover = maxf(0.0, snow_cover - delta / (4.0 if weather == "rain" else 12.0))
	# 慢变材质按 1/255 更新，首帧和消融结束强制同步。
	if snow_cover == previous_cover:
		return
	if previous_cover == 0.0 or snow_cover in [0.0, 1.0] or roundi(snow_cover * 255) != roundi(previous_cover * 255):
		_sync_snow()


func set_weather(mode: String) -> void:
	var next := mode if mode in ["snow", "rain"] else "clear"
	if next != weather:
		if _flash.y > 0.0:
			_set_flash(Vector2.ZERO)
		weather = next
		_weather_age = 0.0
		_fall_time = 0.0
		intensity = 0.0 if weather == "clear" else 0.32
	strength = 1.7 if weather == "rain" else (1.2 if weather == "snow" else 1.0)
	if weather == "clear":
		_drop_indices.clear()
		if _shared.has("Weather"):
			materials.erase(_shared.Weather)
			_shared.erase("Weather")
	for region: Region in _regions.values():
		_set_region_weather(region)
		_set_visibility(region)
	_sync_storm()
	_sync_snow()


func _set_region_weather(region: Region) -> void:
	if region.layers.has("Grass"):
		_shared.Grass.set_shader_parameter("snow_cover", snow_cover)
	if region.layers.has("Puddles"):
		_shared.Puddles.set_shader_parameter("flash", _flash.y)
		if weather == "rain" or wetness > 0.0:
			_shared.Puddles.set_shader_parameter("basins", PuddleMap.texture())
		_shared.Puddles.set_shader_parameter("raining", weather == "rain")
		_shared.Puddles.set_shader_parameter("intensity", intensity)
	if weather == "clear":
		if region.layers.has("Weather"):
			region.layers.Weather.free()
			region.layers.erase("Weather")
	elif not region.drops.is_empty():
		if not region.layers.has("Weather"):
			batch(region, "Weather", region.drops, Vector2.ONE, preload("res://shaders/battle_weather.gdshader"))
		_shared.Weather.set_shader_parameter("snow", weather == "snow")
		_shared.Weather.set_shader_parameter("intensity", intensity)
		_shared.Weather.set_shader_parameter("fall_time", _fall_time)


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


var units: Dictionary = {}
var previous := {}
var _ground_grass := {}
var _prop_grass := {}
var _pressed := {}
var _step_surfaces := {}
var _terrain: Node3D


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


func track_movement(delta: float) -> void:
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
			_focus_dirty = true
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
			if distance >= STEP_SPACING and _emit_step(id, last, start, pos, closest, running):
				distance = 0.0
			_step_distance[id] = distance
	if _visible_units != visible_count:
		_visible_units = visible_count
		_focus_dirty = true
	for patch: GrassPatch in _pressed.keys():
		var value := patch.response()
		patch.mesh.set_instance_custom_data(patch.index, Color(value.x, value.y, value.z, 0.0))
		if patch.age >= GrassPatch.RECOVERY_SECONDS:
			patch.push = Vector3.ZERO
			_pressed.erase(patch)


func _emit_step(id: Variant, cell: Vector2i, start: Vector3, pos: Vector3, closest: GrassPatch, running: bool) -> bool:
	var unit: Node3D = units[id]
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
	add_child(layer)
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


func _advance_clippings() -> void:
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


var pulse := Vector3.ZERO


func impact(event: Dictionary) -> void:
	if not event.get("hit", true) or int(event.get("damage", 0)) <= 0:
		return
	var target: Variant = units.get(event.get("target_id"))
	if is_instance_valid(target):
		var pos: Vector3 = target.global_position
		pulse = Vector3(pos.x, pos.z, 1.0)

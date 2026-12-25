## battle_water.gd — 按区块构建水面、河道和瀑布，管理岸边倒影与水面材质。
extends RefCounted

const Reflections = preload("res://scripts/iso/river_reflections.gd")
const RiverCourse = preload("res://scripts/iso/river_course.gd")
const RiverFalls = preload("res://scripts/iso/river_falls.gd")
const Iso = preload("res://scripts/iso/iso_projection_3d.gd")
const PuddleMap := preload("res://scripts/iso/battle_steps.gd").PuddleMap


## 只保留本块实际绘制的水格，外围采样格不参与倒影和火光索引。
class Surface:
	var points: Array[Vector3]
	var bounds: Rect2i
	var material: ShaderMaterial
	var reflections := Reflections.new()


var _field: Node3D
var surfaces := {}
var banks := Reflections.BankIndex.new()
var _bases := {}


func _init(field: Node3D) -> void:
	_field = field


func reset(renderer: Node, side: int) -> void:
	for surface: Surface in surfaces.values():
		_field.materials.erase(surface.material)
	surfaces.clear()
	banks = Reflections.BankIndex.new()
	for cell in renderer._terrain_3d.get_prop_cells():
		banks.changed[cell] = true
	banks.flush(renderer, side)
	banks.dirty.clear()


func release(chunk: Vector2i) -> void:
	var surface: Surface = surfaces.get(chunk)
	if surface != null:
		_field.materials.erase(surface.material)
		surfaces.erase(chunk)


func base_material(texture: Texture2D) -> ShaderMaterial:
	if not _bases.has(texture):
		var water := ShaderMaterial.new()
		water.shader = preload("res://shaders/battle_water_base.gdshader")
		water.set_shader_parameter("tiles", texture)
		_field._bind_corners(water)
		_bases[texture] = water
	return _bases[texture]


func bind_corners() -> void:
	for surface: Surface in surfaces.values():
		_field._bind_corners(surface.material)
	for material: ShaderMaterial in _bases.values():
		_field._bind_corners(material)


func set_parameter(key: StringName, value: Variant) -> void:
	for chunk in surfaces:
		var surface: Surface = surfaces[chunk]
		surface.material.set_shader_parameter(key, value)


func sync_sky() -> void:
	for chunk in surfaces:
		var surface: Surface = surfaces[chunk]
		_field.air.sync(surface.material)


func build(renderer: Node, chunk: Vector2i, region: RefCounted, tiles: WaterTiles) -> void:
	if tiles.points.is_empty():
		return
	_field.batch(region, "Glints", tiles.points, Vector2.ONE * Iso.GRID_STEP, preload("res://shaders/battle_glints.gdshader"))
	var mesh: MultiMesh = region.layers.Glints.multimesh
	for i in tiles.points.size():
		mesh.set_instance_color(i, shore_flags(tiles.shore[i]))
		mesh.set_instance_custom_data(i, tiles.styles[i])
	var surface := Surface.new()
	surface.points = tiles.points
	surface.bounds = region.bounds
	surface.material = region.layers.Glints.material_override
	surfaces[chunk] = surface
	var glints := surface.material
	var falls: Array[Vector2i] = []
	var bounds := surface.bounds.grow(1).intersection(Rect2i(Vector2i.ZERO, _field._grid_size))
	if renderer.stream != null:
		tiles.points = surface.points.duplicate()
		_water_border(renderer, surface.bounds, bounds, tiles)
	var course := RiverCourse.bake(bounds.size, tiles.points, tiles.shore, tiles.styles, falls, bounds.position)
	glints.set_shader_parameter("course_origin", bounds.position)
	glints.set_shader_parameter("flow", Vector3(_field.air.travel.x, _field.air.travel.y, _field.elapsed))
	glints.set_shader_parameter("river_course", ImageTexture.create_from_image(course))
	if not tiles.frames.is_empty():
		glints.set_shader_parameter("water_tiles", tiles.atlas())
		glints.set_shader_parameter("face_size", WaterTiles.SIZE)
		if tiles.frames.size() > 1 or tiles.has_default:
			glints.set_shader_parameter("mix_tiles", true)
			glints.set_shader_parameter("water_settings", tiles.settings_map(bounds.size, tiles.points, bounds.position))
	# 透明水面按地形分块绘制，固定叠在它上方，避免转向时各块的波光忽明忽暗。
	glints.render_priority = 1
	glints.set_shader_parameter("wave_map", PuddleMap.texture())
	glints.set_shader_parameter("flash", _field.climate.flash.y)
	_bind_reflections(renderer, chunk)
	if not falls.is_empty():
		_build_falls(falls, tiles, region, surface.points.size())


# 一格边界只参与流向、贴图混合和水帘衔接，不额外创建相邻区块的地形或实例。
func _water_border(renderer: Node, inner: Rect2i, bounds: Rect2i, tiles: WaterTiles) -> void:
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
			tiles.collect(Iso.grid_to_world(cell, level), block)


func refresh_reflections(renderer: Node, side: int) -> void:
	banks.flush(renderer, side)
	if renderer.stream == null:
		banks.dirty[Vector2i.ZERO] = true
	refresh_banks(renderer)


func _bind_reflections(renderer: Node, chunk: Vector2i) -> void:
	var surface: Surface = surfaces[chunk]
	surface.reflections.bind(renderer, surface.points, surface.material, surface.bounds, banks.buckets.get(chunk, {}))


# 分帧更新邻岸，每次最多两块。创建时已绑定的新区块无需再刷新。
func refresh_banks(renderer: Node) -> void:
	var budget := 2
	for chunk in banks.dirty.keys():
		banks.dirty.erase(chunk)
		if not surfaces.has(chunk):
			continue
		_bind_reflections(renderer, chunk)
		budget -= 1
		if budget == 0:
			break


func reflect_torches(torches: Array) -> void:
	for surface: Surface in surfaces.values():
		surface.reflections.update_torches(surface.points, torches)


func _build_falls(edges: Array[Vector2i], tiles: WaterTiles, region: RefCounted, local_count: int) -> void:
	var water := tiles.points
	# bake 按源格遍历，补入的边界格排在最后。水帘只归高处所在块。
	var joins := RiverFalls.joins(water, edges)
	while not edges.is_empty() and edges.back().x >= local_count:
		edges.pop_back()
	if edges.is_empty():
		return
	var points: Array[Vector3] = []
	var faces: Array[Basis] = []
	for pair in edges:
		var edge := RiverFalls.transform_for(water[pair.x], water[pair.y])
		points.append(edge.origin)
		faces.append(edge.basis)
	_field.batch(region, "Falls", points, Vector2.ONE, preload("res://shaders/battle_falls.gdshader"), faces)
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
	material.set_shader_parameter("night", _field.night)
	material.set_shader_parameter("flash", _field.climate.flash.y)


## 复用水柱的四邻掩码。按世界 -X、-Z、+X、+Z 排列，旋转镜头不换岸。
static func shore_flags(mask: int) -> Color:
	return Color(mask & 1, (mask >> 1) & 1, (mask >> 2) & 1, (mask >> 3) & 1)


## 一个水面批次共享所有自定义顶面。实例数据依次为图集序号、流速、波幅、动态层不透明度。
class WaterTiles:
	const SIZE := preload("res://scripts/iso/terrain_override_faces.gd").FACE_SIZE
	var points: Array[Vector3] = []
	var shore := PackedByteArray()
	var frames := {}
	var styles := PackedColorArray()
	var has_default := false

	func collect(top: Vector3, block: Dictionary) -> void:
		points.append(top - Vector3.UP * (Iso.LEVEL_HEIGHT * 0.5 - 0.008))
		shore.append(block.shore_edges)
		add(block)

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

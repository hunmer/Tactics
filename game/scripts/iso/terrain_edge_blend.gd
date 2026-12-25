extends RefCounted
## 每格只记录顶面图集坐标、世界高度和着色方式。相邻分块共用同一张查找表。

const Iso = preload("res://scripts/iso/iso_projection_3d.gd")
const SLOT := 32
const COLUMNS := 32
var cells: Image
var cell_texture := ImageTexture.new()
var tile_texture := ImageTexture.new()
var corners: Image
var corner_texture := ImageTexture.new()
var _tiles := Image.create(SLOT * COLUMNS, SLOT, false, Image.FORMAT_RGB8)
var _sources := {}
var _tiles_dirty := true


func _init(size: Vector2i) -> void:
	cells = Image.create(size.x, size.y, false, Image.FORMAT_RGBAF)
	corners = Image.create(size.x + 1, size.y + 1, false, Image.FORMAT_RGF)


func write_corner(point: Vector2i, direction: Vector2i) -> void:
	if Rect2i(Vector2i.ZERO, corners.get_size()).has_point(point):
		corners.set_pixelv(point, Color(direction.x, direction.y, 0))


func write_cell(terrain: Node3D, cell: Vector2i) -> void:
	if not Rect2i(Vector2i.ZERO, cells.get_size()).has_point(cell):
		return
	cells.set_pixelv(cell, Color(0, 0, 0, 0))
	var level: float = terrain._visible_surface_level(cell)
	if level == -INF:
		return
	for block: Dictionary in terrain._cells[cell].blocks:
		if block.get("level", 0) != level or terrain._is_prop(block) or block.get("texture") == null:
			continue
		if block.has("stair") or block.has("water_part") or block.has("water_top") or block.get("modulate", Color.WHITE).a < 0.999:
			return
		var texture: Texture2D = block.texture
		if not _sources.has(texture):
			_sources[texture] = _add_source(texture, block.get("top_image"), terrain.atmosphere.grounds.get(texture))
		var source: Vector3 = _sources[texture]
		# 零表示空格，避免海拔为零的地面与空格混合。
		cells.set_pixelv(cell, Color(source.x, source.y, 1.0 + level * Iso.LEVEL_HEIGHT, source.z))
		return


func _add_source(texture: Texture2D, top: Image, material: ShaderMaterial) -> Vector3:
	var index := _sources.size()
	var origin := Vector2i(index % COLUMNS, floori(float(index) / COLUMNS)) * SLOT
	if origin.y >= _tiles.get_height():
		_tiles.crop(_tiles.get_width(), _tiles.get_height() * 2)
	# 自定义素材已有解出的 16×16 顶面。内置 32×32 菱形沿用原 UV 和草、沙、雪着色。
	var style := -1
	if top == null:
		top = texture.get_image()
		top.convert(Image.FORMAT_RGB8)
		style = 0
		if material != null:
			if material.get_shader_parameter("meadow") == true:
				style = 3
			elif material.get_shader_parameter("drift") != null:
				style = int(material.get_shader_parameter("drift"))
	_tiles.blit_rect(top, Rect2i(Vector2i.ZERO, top.get_size()), origin)
	_tiles_dirty = true
	return Vector3(origin.x, origin.y, style)


func flush() -> void:
	if _tiles_dirty:
		tile_texture.set_image(_tiles)
		_tiles_dirty = false
	if cell_texture.get_size() == Vector2(cells.get_size()):
		cell_texture.update(cells)
		corner_texture.update(corners)
	else:
		cell_texture.set_image(cells)
		corner_texture.set_image(corners)

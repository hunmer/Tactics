extends RefCounted
## 岸边立绘缩成小图集。每个水格只记录邻近的倒影源，视角、波纹和光色由水面材质处理。

const Iso = preload("res://scripts/iso/iso_projection_3d.gd")
const FRAME := 64
const SLOTS := 4
const STRIDE := (SLOTS + 1) * 2
const ROW := 64
var _frames := {}
var _sources: Image
var _lookup: ImageTexture


func _thumbnail(texture: Texture2D) -> Image:
	if _frames.has(texture):
		return _frames[texture]
	var frame := texture.get_image()
	if frame == null or frame.is_empty():
		return null
	# ImageTexture 可能返回与建筑遮挡共用的原图，缩略图不能改变原图尺寸。
	frame = frame.duplicate()
	if frame.is_compressed() and frame.decompress() != OK:
		return null
	frame.convert(Image.FORMAT_RGBA8)
	frame.resize(FRAME, FRAME, Image.INTERPOLATE_NEAREST)
	_frames[texture] = frame
	return frame


## 用实际立绘中心和倒影半径索引，跨块建筑的原点可能远离河岸。
class BankIndex:
	var buckets := {}
	var _by_cell := {}
	var changed := {}
	var dirty := {}

	func flush(renderer: Node, side: int) -> void:
		for cell: Vector2i in changed:
			var next := {}
			for prop: Dictionary in renderer._terrain_3d.get_prop_block_occlusion_data(cell):
				if not prop.building and not renderer.atmosphere.vegetation.canopies.has(prop.texture):
					continue
				var center: Vector3 = prop.center - prop.get("depth_offset", Vector3.ZERO)
				var size: Vector2 = prop.size_px * prop.display_scale / Iso.TILE_PIXELS
				var origin := Iso.world_to_grid(center)
				var reach := clampi(ceili(size.y * 2.0 / Iso.GRID_STEP), 2, 9)
				var item := {center = center, size = size, origin = origin, reach = reach, texture = prop.texture}
				var lo := (origin - Vector2i.ONE * reach) / side
				var hi := (origin + Vector2i.ONE * reach) / side
				for y in range(lo.y, hi.y + 1):
					for x in range(lo.x, hi.x + 1):
						next.get_or_add(Vector2i(x, y), []).append(item)
			# 地形批次重建也会重挂未变化的树木，等整批提交后再比较。
			var old: Dictionary = _by_cell.get(cell, {})
			if next == old:
				continue
			for chunk in old:
				buckets[chunk].erase(cell)
				if buckets[chunk].is_empty():
					buckets.erase(chunk)
				dirty[chunk] = true
			_by_cell.erase(cell)
			if not next.is_empty():
				_by_cell[cell] = next
				for chunk in next:
					buckets.get_or_add(chunk, {})[cell] = next[chunk]
					dirty[chunk] = true
		changed.clear()


## 每格只保留最近的四个候选。
static func _collect(water: Array[Vector3], bounds: Rect2i, sources: Dictionary) -> Dictionary:
	var nearby := {}
	for point in water:
		nearby[Iso.world_to_grid(point)] = []
	for cell in sources:
		for prop: Dictionary in sources[cell]:
			var origin: Vector2i = prop.origin
			var reach: int = prop.reach
			for y in range(maxi(bounds.position.y, origin.y - reach), mini(bounds.end.y, origin.y + reach + 1)):
				for x in range(maxi(bounds.position.x, origin.x - reach), mini(bounds.end.x, origin.x + reach + 1)):
					var tile := Vector2i(x, y)
					if not nearby.has(tile):
						continue
					var distance := tile.distance_squared_to(origin)
					if distance > reach * reach:
						continue
					var list: Array = nearby[tile]
					var index := list.size()
					while index > 0 and list[index - 1].distance > distance:
						index -= 1
					if index < SLOTS:
						list.insert(index, {center = prop.center, size = prop.size, texture = prop.texture, distance = distance})
						if list.size() > SLOTS:
							list.pop_back()
	return nearby


## 按 Glints 的实例顺序紧凑排列。前两个像素是火光，其后每两像素对应一张立绘。
func bind(renderer: Node, water: Array[Vector3], material: ShaderMaterial, bounds: Rect2i, sources: Dictionary) -> void:
	var nearby := _collect(water, bounds, sources)
	_sources = Image.create(mini(ROW, water.size()) * STRIDE, ceili(float(water.size()) / ROW), false, Image.FORMAT_RGBAF)
	var frames := {}
	for i in water.size():
		var cell := Iso.world_to_grid(water[i])
		var pixel := Vector2i((i % ROW) * STRIDE, i / ROW)
		_store_torch(_sources, pixel, water[i], renderer._torch_blocks)
		var props: Array = nearby[cell]
		var column := pixel.x + 2
		for item: Dictionary in props:
			if not frames.has(item.texture):
				if _thumbnail(item.texture) == null:
					continue
				frames[item.texture] = frames.size()
			var pos: Vector3 = item.center
			_sources.set_pixel(column, pixel.y, Color(pos.x, pos.z, pos.y, frames[item.texture] + 1))
			_sources.set_pixel(column + 1, pixel.y, Color(item.size.x, item.size.y, 0.0, 0.0))
			column += 2
	var columns := maxi(1, ceili(sqrt(frames.size())))
	var atlas := Image.create(columns * FRAME, columns * FRAME, false, Image.FORMAT_RGBA8)
	for texture in frames:
		var index: int = frames[texture]
		var corner := Vector2i(index % columns, index / columns) * FRAME
		atlas.blit_rect(_frames[texture], Rect2i(0, 0, FRAME, FRAME), corner)
	material.set_shader_parameter("bank_atlas", ImageTexture.create_from_image(atlas))
	_lookup = ImageTexture.create_from_image(_sources)
	material.set_shader_parameter("bank_sources", _lookup)


func update_torches(water: Array[Vector3], torches: Array) -> void:
	if water.is_empty() or _sources == null:
		return
	for i in water.size():
		var pixel := Vector2i((i % ROW) * STRIDE, i / ROW)
		_sources.set_pixelv(pixel, Color(0, 0, 0, 0))
		_store_torch(_sources, pixel, water[i], torches)
	_lookup.update(_sources)


static func _store_torch(data: Image, pixel: Vector2i, point: Vector3, torches: Array) -> void:
	var best := 0.0
	for torch: Dictionary in torches:
		var flame := Iso.grid_to_world(torch.cell, torch.level) + Vector3.UP * 0.8
		var radius := maxf(0.0, torch.light_range)
		var distance := Vector2(point.x - flame.x, point.z - flame.z).length()
		if distance >= radius + Iso.GRID_STEP or torch.light_energy <= 0.0:
			continue
		var weight: float = torch.light_energy / (0.25 + distance * distance)
		if weight <= best:
			continue
		best = weight
		var tint: Color = torch.light_color
		data.set_pixelv(pixel, Color(flame.x, flame.z, flame.y, radius))
		data.set_pixelv(pixel + Vector2i.RIGHT, Color(tint.r, tint.g, tint.b, torch.light_energy))

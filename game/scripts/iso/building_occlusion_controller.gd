## building_occlusion_controller.gd — 建筑 billboard 遮挡单位时淡化，离开后恢复。
extends RefCounted

const IsoProjection = preload("res://scripts/iso/iso_projection_3d.gd")
const OCCLUDED_ALPHA := 0.20
const DEPTH_MARGIN := 0.01
var _occluded: Dictionary = {}
var _images: Dictionary = {}


func update(delta: float, terrain: Node3D, camera: Camera3D, targets: Array[Sprite3D], nearby := {}) -> void:
	var current := nearby.duplicate()
	if not targets.is_empty() and is_instance_valid(camera):
		var viewport_height: float = camera.get_viewport().get_visible_rect().size.y
		var pixels_per_world: float = viewport_height / maxf(camera.size, 0.0001)
		# 相机和单位都可能移动，每帧各投影一次，避免每栋建筑重复扫描角色帧。
		var positions := PackedVector3Array()
		var rects: Array[Rect2] = []
		for target in targets:
			var rect := _unit_rect(target, camera, pixels_per_world)
			if rect.has_area():
				positions.append(target.global_position)
				rects.append(rect)
		for cell: Vector2i in terrain.get_prop_cells():
			if current.has(cell):
				continue
			for entry: Dictionary in terrain.get_prop_block_occlusion_data(cell):
				if not bool(entry.get("building", false)):
					continue
				if _covers_any_unit(entry, camera, pixels_per_world, positions, rects):
					current[cell] = true
					break
	for cell: Vector2i in _occluded:
		if not current.has(cell):
			terrain.set_prop_fade_target(cell, 1.0)
	# 重放目标，兼容地图重建清掉原淡化代理的情况；特写锁定仍由 terrain 优先处理。
	for cell: Vector2i in current:
		terrain.set_prop_fade_target(cell, OCCLUDED_ALPHA)
	if current != _occluded:
		print_verbose("[building-occlusion] occluded=%d" % current.size())
	_occluded = current
	terrain.advance_prop_fades(delta)


func _unit_rect(target: Sprite3D, camera: Camera3D, pixels_per_world: float) -> Rect2:
	if not is_instance_valid(target) or not target.is_visible_in_tree() or target.texture == null or target.modulate.a <= 0.01:
		return Rect2()
	if camera.projection == Camera3D.PROJECTION_PERSPECTIVE:
		if camera.is_position_behind(target.global_position):
			return Rect2()
		var right := camera.global_basis.x
		pixels_per_world = camera.unproject_position(target.global_position + right).x - camera.unproject_position(target.global_position).x
	var target_image: Image = _image(target.texture)
	if target_image == null:
		return Rect2()
	var used: Rect2i = target_image.get_used_rect()
	if used.size == Vector2i.ZERO:
		return Rect2()
	var target_size: Vector2 = target.texture.get_size()
	var local_rect := Rect2(Vector2(used.position), Vector2(used.size))
	if target.flip_h:
		local_rect.position.x = target_size.x - local_rect.end.x
	if target.flip_v:
		local_rect.position.y = target_size.y - local_rect.end.y
	var source_origin: Vector2 = target_size * 0.5 if target.centered else Vector2.ZERO
	return Rect2(
		camera.unproject_position(target.global_position) + (local_rect.position - source_origin + Vector2(target.offset.x, -target.offset.y)) * target.pixel_size * pixels_per_world,
		local_rect.size * target.pixel_size * pixels_per_world)


func _covers_any_unit(entry: Dictionary, camera: Camera3D, building_pixels: float,
		positions: PackedVector3Array, rects: Array[Rect2]) -> bool:
	# 深度使用前移后的绘制平面，透视投影则与 battle_roof 的原立面对齐。
	var back := camera.global_basis.z
	var center: Vector3 = entry["center"]
	if camera.projection == Camera3D.PROJECTION_PERSPECTIVE:
		center -= entry.get("depth_offset", Vector3.ZERO)
		if camera.is_position_behind(center):
			return false
		building_pixels = camera.unproject_position(center + camera.global_basis.x).x - camera.unproject_position(center).x
	var display_scale: float = float(entry.get("display_scale", 1.0))
	var size: Vector2 = entry["size_px"] * display_scale / IsoProjection.TILE_PIXELS * building_pixels
	var rect := Rect2(camera.unproject_position(center) - size * 0.5, size)
	for i in rects.size():
		if not rect.intersects(rects[i]) or back.dot(entry["center"] - positions[i]) <= DEPTH_MARGIN:
			continue
		if _opaque_overlap(entry, rect, rect.intersection(rects[i])):
			return true
	return false


func _opaque_overlap(entry: Dictionary, rect: Rect2, overlap: Rect2) -> bool:
	var image: Image = _image(entry["texture"])
	if image == null:
		return true
	# 只在实际相交区域采样 alpha；整张方帧的透明角不触发淡化。
	var source_size: Vector2 = entry["size_px"]
	var origin: Vector2 = entry.get("origin_px", Vector2.ZERO)
	var from_px: Vector2i = Vector2i((overlap.position - rect.position) / rect.size * source_size + origin)
	var to_px: Vector2i = Vector2i(((overlap.end - rect.position) / rect.size * source_size + origin).ceil())
	var area := Rect2i(from_px, to_px - from_px).intersection(Rect2i(Vector2i.ZERO, image.get_size()))
	if not area.has_area():
		return false
	# 原生扫描跳过整片透明留白，再按原有阈值判断半透明边缘。
	var used := image.get_region(area).get_used_rect()
	used.position += area.position
	for y in range(used.position.y, used.end.y):
		for x in range(used.position.x, used.end.x):
			if image.get_pixel(x, y).a > 0.01:
				return true
	return false


func _image(texture: Texture2D) -> Image:
	# 使用纹理对象作键，限制缓存规模，避免销毁后的实例 ID 复用。
	var key: Texture2D = texture
	if not _images.has(key):
		if _images.size() >= 64:
			_images.clear()
		_images[key] = texture.get_image()
	return _images[key]

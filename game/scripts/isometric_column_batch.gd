extends Node2D

## isometric_column_batch.gd — 等距地块柱的装配层。
##
## 一个地图格只对应一个 CanvasItem。父节点负责按格子脚点排序，这里按已经
## 排好的顺序一次画完整根地块柱，避免不同格的层互相穿插。
##
## 绘制决策拆至 scripts/iso/ 三个模块（本文件只保留状态与装配）：
##   isometric_column_texture_batch.gd — 网格批绘（ProjectedTerrainBatch）与 UV 常量
##   isometric_column_terrain_draw.gd  — 按朝向构建和回放绘制计划
##   isometric_column_shoreline.gd     — 岸线白浪与水面涟漪的绘制命令
## 装配层维护每根柱子的投影缓存和水波更新频率。

const ColumnTextureBatch = preload("res://scripts/iso/isometric_column_texture_batch.gd")
const ColumnTerrainDraw = preload("res://scripts/iso/isometric_column_terrain_draw.gd")
const ColumnShoreline = preload("res://scripts/iso/isometric_column_shoreline.gd")

const PROJECTED_TERRAIN_SHADER = preload("res://shaders/isometric_terrain_rotate.gdshader")

const WATER_SURFACE_VISUAL_OFFSET := Vector2(0.0, -2.0)
const MAX_WATER_RIPPLES := 4
const RIPPLE_REDRAW_INTERVAL := 1.0 / 30.0
const OCCLUDER_TERRAIN := &"terrain"
const DEFAULT_BASIS_X := Vector2(16.0, 8.0)
const DEFAULT_BASIS_Y := Vector2(-16.0, 8.0)
const TOP_CENTER_OFFSET := Vector2(0.0, -2.0)

const TOP_UV: Array = ColumnTextureBatch.TOP_UV

var _blocks: Array[Dictionary] = []
var _cell := Vector2i.ZERO
var _screen_y_offset := 0.0
var _level_height := 8.0
var _basis_x := Vector2(16.0, 8.0)
var _basis_y := Vector2(-16.0, 8.0)
var _neighbor_stand_level_fn: Callable = Callable()
var _terrain_top_level := -1
var _water_ripples: Array[Dictionary] = []
var _ripple_redraw_elapsed := 0.0
static var _projected_terrain_material: ShaderMaterial
static var _projected_shader_angle := 0.0
var _projected_mesh_cache: Dictionary = {}
var _projected_draw_plan_cache: Dictionary = {}
var _projected_sector := -1
var _draw_cull_rect := Rect2()
var _draw_context_cache := {}


func configure(
	cell: Vector2i,
	blocks: Array[Dictionary],
	screen_position: Vector2,
	sort_y: float,
	level_height: float,
	basis_x := DEFAULT_BASIS_X,
	basis_y := DEFAULT_BASIS_Y,
	neighbor_stand_level_fn: Callable = Callable()
) -> void:
	name = "Column_%d_%d" % [cell.x, cell.y]
	_cell = cell
	_blocks = blocks
	_neighbor_stand_level_fn = neighbor_stand_level_fn
	_terrain_top_level = -1
	for block in _blocks:
		if (
			block.get("occluder_class", &"") == OCCLUDER_TERRAIN
			and block.get("water_part", &"") == &""
		):
			_terrain_top_level = maxi(_terrain_top_level, int(block["level"]))
	_projected_mesh_cache.clear()
	_projected_draw_plan_cache.clear()
	_projected_sector = -1
	_level_height = level_height
	_ripple_redraw_elapsed = 0.0
	var tint := self_modulate
	tint.a = 1.0
	self_modulate = tint
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	# 岸线循环由 RenderingServer 的 animation slice 驱动，不让每个岸线格
	# 都进入 _process()。这里只有短生命周期的雨雪水波需要 CPU 更新。
	set_process(not _water_ripples.is_empty())
	update_sort_position(screen_position, sort_y, basis_x, basis_y)


func update_sort_position(
	screen_position: Vector2,
	sort_y: float,
	basis_x := DEFAULT_BASIS_X,
	basis_y := DEFAULT_BASIS_Y
) -> void:
	# 节点原点承载合成的 Y-sort 深度；局部绘制偏移把像素补偿回真实投影位置。
	position = Vector2(screen_position.x, sort_y)
	_screen_y_offset = screen_position.y - sort_y
	_basis_x = basis_x
	_basis_y = basis_y
	_projected_sector = (1 if _basis_x.y < 0.0 else 0) | (2 if _basis_y.y < 0.0 else 0)
	_draw_context_cache = {}
	_update_draw_cull_rect()
	var terrain_material := _get_projected_terrain_material()
	material = terrain_material
	var view_angle := _basis_x.angle() - DEFAULT_BASIS_X.angle()
	if not is_equal_approx(_projected_shader_angle, view_angle):
		terrain_material.set_shader_parameter("view_angle", view_angle)
		_projected_shader_angle = view_angle
	queue_redraw()


## draw_mesh 的显式偏移不参与自动视口剔除；节点原点又是合成后的 sort_y，
## 因此必须显式提供覆盖真实本地绘制内容的矩形。
func _update_draw_cull_rect() -> void:
	_draw_cull_rect = Rect2()
	for index in _blocks.size():
		var block_rect := _block_visual_rect(_blocks[index])
		block_rect.position -= position
		_draw_cull_rect = block_rect if index == 0 else _draw_cull_rect.merge(block_rect)
	RenderingServer.canvas_item_set_custom_rect(
		get_canvas_item(),
		not _blocks.is_empty(),
		_draw_cull_rect
	)


static func _get_projected_terrain_material() -> ShaderMaterial:
	if _projected_terrain_material == null:
		_projected_terrain_material = ShaderMaterial.new()
		_projected_terrain_material.shader = PROJECTED_TERRAIN_SHADER
	return _projected_terrain_material


## 地块 level L 的侧面若已有同层或更高邻格，就是柱体内部面，不能绘制。
## 只在当前朝向的两个侧面调用；边界与真正的高差仍保留完整侧壁。
func _is_side_exposed(axis: int, positive: bool, level: int) -> bool:
	if not _neighbor_stand_level_fn.is_valid():
		return true
	var direction := Vector2i.ZERO
	if axis == 0:
		direction = Vector2i(1 if positive else -1, 0)
	else:
		direction = Vector2i(0, 1 if positive else -1)
	var neighbor_level := int(_neighbor_stand_level_fn.call(_cell + direction))
	return neighbor_level < level


func _is_default_projection() -> bool:
	return _basis_x.is_equal_approx(DEFAULT_BASIS_X) and _basis_y.is_equal_approx(DEFAULT_BASIS_Y)


## 顶面四角顺序固定为上、右、下、左；旋转只改变地面基向量，高度不旋转。
func _terrain_top_corners(center: Vector2) -> PackedVector2Array:
	var top_center := center + TOP_CENTER_OFFSET
	var half_x := _basis_x * 0.5
	var half_y := _basis_y * 0.5
	return PackedVector2Array([
		top_center - half_x - half_y,
		top_center + half_x - half_y,
		top_center + half_x + half_y,
		top_center - half_x + half_y,
	])


func _block_visual_rect(block: Dictionary) -> Rect2:
	var texture: Texture2D = block["texture"]
	var center := position + Vector2(
		0.0,
		_screen_y_offset - float(block["level"]) * _level_height
	) + Vector2(block["render_offset"])
	if ColumnTerrainDraw.is_projected_terrain(block) and not _is_default_projection():
		var extents := (_basis_x.abs() + _basis_y.abs()) * 0.5
		var top_center := center + TOP_CENTER_OFFSET
		return Rect2(
			top_center - extents,
			extents * 2.0 + Vector2(0.0, _level_height)
		)
	return Rect2(center - texture.get_size() * 0.5, texture.get_size())


## 涟漪属于当前水柱，并在水面贴图之后、同格水面植物之前绘制。
## 这样无需额外节点，也不会破坏外层地块/动物的 Y-sort 遮挡关系。
func spawn_water_ripple(
	local_offset: Vector2,
	kind: StringName,
	strength: float,
	maximum_radius: float
) -> void:
	if _water_ripples.is_empty():
		_ripple_redraw_elapsed = 0.0
	if _water_ripples.size() >= MAX_WATER_RIPPLES:
		_water_ripples.pop_front()
	_water_ripples.append({
		"age": 0.0,
		"lifetime": 0.72 if kind == &"rain" else 1.05,
		"kind": kind,
		"offset": local_offset,
		"strength": clampf(strength, 0.0, 1.0),
		"maximum_radius": maximum_radius,
	})
	set_process(true)
	queue_redraw()


func _process(delta: float) -> void:
	var needs_redraw := false
	if not _water_ripples.is_empty():
		_ripple_redraw_elapsed += delta
		for index in range(_water_ripples.size() - 1, -1, -1):
			var ripple: Dictionary = _water_ripples[index]
			ripple["age"] = float(ripple["age"]) + delta
			if float(ripple["age"]) >= float(ripple["lifetime"]):
				_water_ripples.remove_at(index)
				needs_redraw = true
			else:
				_water_ripples[index] = ripple
		if _ripple_redraw_elapsed >= RIPPLE_REDRAW_INTERVAL:
			_ripple_redraw_elapsed = fmod(
				_ripple_redraw_elapsed,
				RIPPLE_REDRAW_INTERVAL
			)
			needs_redraw = true
	else:
		_ripple_redraw_elapsed = 0.0
	set_process(not _water_ripples.is_empty())
	if needs_redraw:
		queue_redraw()


## 绘制上下文：把绘制模块需要的投影/几何状态打包，configure 与视角更新时失效。
func _draw_context() -> Dictionary:
	if not _draw_context_cache.is_empty():
		return _draw_context_cache
	_draw_context_cache = {
		"level_height": _level_height,
		"screen_y_offset": _screen_y_offset,
		"terrain_top_level": _terrain_top_level,
		"x_positive": _basis_x.y >= 0.0,
		"y_positive": _basis_y.y >= 0.0,
		"default_projection": _is_default_projection(),
		"top_center_offset": TOP_CENTER_OFFSET,
		"default_basis_x": DEFAULT_BASIS_X,
		"default_basis_y": DEFAULT_BASIS_Y,
		"side_exposed": Callable(self, "_is_side_exposed"),
		"water_effects": Callable(self, "_draw_water_effects"),
	}
	return _draw_context_cache


func _build_projected_draw_plan(sector: int) -> Array:
	return ColumnTerrainDraw.build_draw_plan(
		_blocks,
		sector,
		_projected_mesh_cache,
		_draw_context()
	)


## 水面特效回调：岸线白浪（含 animation slice 相位）+ 雨雪涟漪。
func _draw_water_effects(center: Vector2, block: Dictionary) -> void:
	ColumnShoreline.draw_foam(
		self,
		center,
		int(block.get("shore_edges", 0)),
		int(block.get("shore_seed", 0)),
		_terrain_top_corners(center)
	)
	ColumnShoreline.draw_water_ripples(
		self,
		_water_ripples,
		center + WATER_SURFACE_VISUAL_OFFSET
	)


func _draw() -> void:
	var sector := _projected_sector
	if not _projected_draw_plan_cache.has(sector):
		_projected_draw_plan_cache[sector] = _build_projected_draw_plan(sector)
	ColumnTerrainDraw.draw_cached_plan(
		self,
		_projected_draw_plan_cache[sector],
		_blocks,
		_draw_context()
	)

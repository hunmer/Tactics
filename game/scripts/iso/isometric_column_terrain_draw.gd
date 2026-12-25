extends RefCounted

## isometric_column_terrain_draw.gd — 柱体普通块与投影地形的绘制决策层。
##
## 根据投影和邻格高度构建绘制计划，连续投影面交给 ProjectedTerrainBatch。
## 装配层持有块列表和缓存，通过参数与 ctx 字典传入。

const TextureBatch = preload("res://scripts/iso/isometric_column_texture_batch.gd")

const ProjectedTerrainBatch = TextureBatch.ProjectedTerrainBatch


## ctx 约定（由装配层 _draw_context() 构造）：
##   level_height: float          每层像素高度
##   screen_y_offset: float       Y-sort 原点补偿
##   terrain_top_level: int       柱体最高地形层（可见顶面判定）
##   x_positive / y_positive: bool  当前视角基向量 y 分量符号
##   default_projection: bool     是否默认（未旋转）投影
##   top_center_offset: Vector2   顶面中心相对块中心的偏移
##   default_basis_x / default_basis_y: Vector2  默认投影基向量
##   side_exposed: Callable(axis,positive,level)->bool
##   water_effects: Callable(center,block)->void       岸线+水波绘制回调

static func is_projected_terrain(block: Dictionary) -> bool:
	return (
		block.get("occluder_class", &"") == &"terrain"
		or block.get("water_part", &"") != &""
	)


## 柱内较低方块的顶面被同柱上层占据，不属于可见表面。
## 水面是独立透明表层；湖床顶面仍保留以透过水体显示。
static func is_visible_top(
	water_part: StringName,
	level: int,
	terrain_top_level: int
) -> bool:
	if water_part == &"surface":
		return true
	return water_part == &"" and level == terrain_top_level


static func append_batch_terrain(
	batch: ProjectedTerrainBatch,
	corners: PackedVector2Array,
	water_part: StringName,
	center: Vector2,
	level: int,
	ctx: Dictionary
) -> void:
	var side_exposed: Callable = ctx["side_exposed"]
	if water_part != &"surface":
		if water_part == &"":
			var x_positive: bool = ctx["x_positive"]
			var y_positive: bool = ctx["y_positive"]
			if bool(side_exposed.call(0, x_positive, level)):
				batch.append_side(corners, 0, x_positive, ctx["level_height"], center)
			if bool(side_exposed.call(1, y_positive, level)):
				batch.append_side(corners, 1, y_positive, ctx["level_height"], center)
		elif (
			water_part == &"right_side" and bool(ctx["x_positive"])
			and bool(side_exposed.call(0, true, level))
		):
			batch.append_side(corners, 0, true, ctx["level_height"], center)
		elif (
			water_part == &"right_side_opposite" and not bool(ctx["x_positive"])
			and bool(side_exposed.call(0, false, level))
		):
			batch.append_side(corners, 0, false, ctx["level_height"], center)
		elif (
			water_part == &"left_side" and bool(ctx["y_positive"])
			and bool(side_exposed.call(1, true, level))
		):
			batch.append_side(corners, 1, true, ctx["level_height"], center)
		elif (
			water_part == &"left_side_opposite" and not bool(ctx["y_positive"])
			and bool(side_exposed.call(1, false, level))
		):
			batch.append_side(corners, 1, false, ctx["level_height"], center)
	if is_visible_top(water_part, level, int(ctx["terrain_top_level"])):
		batch.append_quad(corners, TextureBatch.TOP_UV, center)


static func _commit_batch(
	batch: ProjectedTerrainBatch,
	plan: Array,
	mesh_cache: Dictionary,
	sector: int,
	end_index: int
) -> void:
	var mesh: ArrayMesh = batch.commit(mesh_cache, sector, end_index)
	if mesh != null:
		plan.append({"kind": &"mesh", "mesh": mesh, "texture": batch.texture})


## top_center 已含 TOP_CENTER_OFFSET（与原内联实现一致；CUSTOM0 中心同样带偏移）。
static func _default_corners(top_center: Vector2, ctx: Dictionary) -> PackedVector2Array:
	var half_x: Vector2 = ctx["default_basis_x"] * 0.5
	var half_y: Vector2 = ctx["default_basis_y"] * 0.5
	return PackedVector2Array([
		top_center - half_x - half_y,
		top_center + half_x - half_y,
		top_center + half_x + half_y,
		top_center - half_x + half_y,
	])


## 每帧遍历已缓存的绘制命令。网格顶点、UV、
## CUSTOM0 与色调只在首次遇到某个朝向扇区时生成，连续旋转不再逐顶点重建。
static func build_draw_plan(
	blocks: Array[Dictionary],
	sector: int,
	mesh_cache: Dictionary,
	ctx: Dictionary
) -> Array:
	var plan: Array = []
	var batch := ProjectedTerrainBatch.new()
	for index in blocks.size():
		var block: Dictionary = blocks[index]
		var level := int(block["level"])
		var texture: Texture2D = block["texture"]
		var water_part: StringName = block.get("water_part", &"")
		var draw_modulate: Color = block["modulate"]
		var projected := is_projected_terrain(block) and (
			not bool(ctx["default_projection"])
			or (water_part != &"" and water_part != &"surface")
		)
		if projected:
			if not batch.matches(texture, water_part, draw_modulate):
				_commit_batch(batch, plan, mesh_cache, sector, index - 1)
				batch.begin(texture, water_part, draw_modulate, index)
			var center: Vector2 = (
				Vector2(0.0, -level * ctx["level_height"])
				+ Vector2(block["render_offset"])
				+ ctx["top_center_offset"]
			)
			append_batch_terrain(
				batch,
				_default_corners(center, ctx),
				water_part,
				center,
				level,
				ctx
			)
		else:
			_commit_batch(batch, plan, mesh_cache, sector, index - 1)
			plan.append({"kind": &"texture", "index": index})
		if water_part == &"surface":
			_commit_batch(batch, plan, mesh_cache, sector, index)
			plan.append({"kind": &"water_effects", "index": index})
	_commit_batch(batch, plan, mesh_cache, sector, blocks.size() - 1)
	return plan


static func draw_cached_plan(
	canvas: CanvasItem,
	plan: Array,
	blocks: Array[Dictionary],
	ctx: Dictionary
) -> void:
	canvas.draw_set_transform(Vector2(0, ctx["screen_y_offset"]))
	for item_value in plan:
		var item: Dictionary = item_value
		var kind: StringName = item["kind"]
		if kind == &"mesh":
			# mesh 记录时保持 identity，避免绕过 custom rect。
			canvas.draw_set_transform(Vector2.ZERO)
			canvas.draw_mesh(
				item["mesh"],
				item["texture"],
				Transform2D(0.0, Vector2(0.0, ctx["screen_y_offset"]))
			)
			canvas.draw_set_transform(Vector2(0, ctx["screen_y_offset"]))
			continue
		var block: Dictionary = blocks[int(item["index"])]
		var center := Vector2(
			0.0,
			-int(block["level"]) * ctx["level_height"]
		) + Vector2(block["render_offset"])
		if kind == &"texture":
			var texture: Texture2D = block["texture"]
			var display_size := texture.get_size() * float(block.get("display_scale", 1.0))
			canvas.draw_texture_rect(texture, Rect2(center - display_size * 0.5, display_size), false, block["modulate"])
		else:
			ctx["water_effects"].call(center, block)
	canvas.draw_set_transform(Vector2.ZERO)

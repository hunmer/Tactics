extends RefCounted
## 每次生成战场水面时计算一次。RG 为世界 XZ 流向，B 为视觉深度，A 为顶面序号加一，陆地为零。

const Iso = preload("res://scripts/iso/iso_projection_3d.gd")
const SIDES := [Vector2i.LEFT, Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN]


static func bake(size: Vector2i, water: Array[Vector3], banks: PackedByteArray, styles: PackedColorArray,
		falls: Array[Vector2i] = [], course_origin := Vector2i.ZERO) -> Image:
	var image := Image.create(size.x, size.y, false, Image.FORMAT_RGBAH)
	var cells: Array[Vector2i] = []
	var indices := {}
	var edges: Array[PackedInt32Array] = []
	var shore: Array[int] = []
	for i in water.size():
		var cell := Iso.world_to_grid(water[i])
		indices[cell] = i
		cells.append(cell)
		if banks[i] != 0:
			shore.append(i)

	# 高差处分段。高段的出口也是低段的入口，岸距不跨越台阶。
	var inlets := {}
	var outlets := {}
	for i in water.size():
		var neighbors := PackedInt32Array()
		for offset: Vector2i in SIDES:
			var j: int = indices.get(cells[i] + offset, -1)
			if j < 0:
				continue
			if water[i].y == water[j].y:
				neighbors.append(j)
			elif water[i].y > water[j].y:
				# 仅从高处登记一次。索引和水面实例一致，不跨陆地、空格或对角线。
				falls.append(Vector2i(i, j))
				outlets[i] = outlets.get(i, Vector2.ZERO) + Vector2(offset)
				inlets[j] = inlets.get(j, Vector2.ZERO) + Vector2(offset)
		edges.append(neighbors)
	var distance := _flood(shore, edges)
	var visited := {}
	for i in cells.size():
		if visited.has(i):
			continue
		var section := _flood([i], edges)
		var origin := i
		var starts: Array[int] = []
		var ends: Array[int] = []
		for j: int in section:
			visited[j] = true
			if cells[j] < cells[origin]:
				origin = j
			if inlets.has(j):
				starts.append(j)
			if outlets.has(j):
				ends.append(j)
		# 平水段取沿河道距离最远的两端，按坐标固定上下游，不随相机或实例顺序翻转。
		var flat := starts.is_empty() and ends.is_empty()
		if flat:
			var first := _farthest(section if origin == i else _flood([origin], edges), cells)
			var last := _farthest(_flood([first], edges), cells)
			var forward := cells[first] < cells[last]
			var span := (cells[last] - cells[first]).abs()
			starts = _mouth(cells[first if forward else last], span, indices, edges)
			ends = _mouth(cells[last if forward else first], span, indices, edges)
		elif starts.is_empty():
			starts.append(_farthest(_flood(ends, edges), cells))
		elif ends.is_empty():
			ends.append(_farthest(_flood(starts, edges), cells))
		var upstream := _flood(starts, edges)
		var downstream := _flood(ends, edges)
		for j: int in section:
			var velocity: Vector2 = inlets.get(j, Vector2.ZERO) + outlets.get(j, Vector2.ZERO)
			for k in edges[j]:
				var gradient: float = upstream[k] - upstream[j] + downstream[j] - downstream[k]
				velocity += Vector2(cells[k] - cells[j]) * gradient * 0.5
			# 限制流向横穿岸边。弯角保留两个分量，小水洼只受风影响。
			var mask := banks[j]
			if edges[j].size() >= 3:
				if mask & 5:
					velocity.x = 0.0
				if mask & 10:
					velocity.y = 0.0
			var depth := minf(1.0, (distance.get(j, 3) + 0.5) / 3.0)
			var speed := 0.0 if flat and section.size() < 3 else 0.58 + 0.42 * depth
			velocity = velocity.normalized() * speed
			image.set_pixelv(cells[j] - course_origin, Color(velocity.x, velocity.y, depth, styles[j].r + 1.0))
	return image


## 直河的最远两点常在对角，沿短轴扩展到整排河口，避免河心偏向对岸。
## 断岸即停，若横截面比半段河道还长，视为回弯，保留原端点。
static func _mouth(cell: Vector2i, span: Vector2i, indices: Dictionary, edges: Array[PackedInt32Array]) -> Array[int]:
	var tip: int = indices[cell]
	var length := maxi(span.x, span.y) + 1
	if length < 4 or length < 2 * (mini(span.x, span.y) + 1):
		return [tip]
	var across := Vector2i.DOWN if span.x > span.y else Vector2i.RIGHT
	var result: Array[int] = [tip]
	for side: Vector2i in [across, -across]:
		var point := cell
		while edges[indices[point]].has(indices.get(point + side, -1)):
			point += side
			result.append(indices[point])
			if result.size() * 2 > length:
				return [tip]
	return result


static func _flood(seeds: Array[int], edges: Array[PackedInt32Array]) -> Dictionary:
	var queue := seeds.duplicate()
	var distance := {}
	for i in queue:
		distance[i] = 0
	var head := 0
	while head < queue.size():
		var i: int = queue[head]
		head += 1
		for j in edges[i]:
			if not distance.has(j):
				distance[j] = distance[i] + 1
				queue.append(j)
	return distance


static func _farthest(distance: Dictionary, cells: Array[Vector2i]) -> int:
	var best := -1
	for i: int in distance:
		if best < 0 or distance[i] > distance[best] or (distance[i] == distance[best] and cells[i] < cells[best]):
			best = i
	return best

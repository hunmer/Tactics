extends RefCounted
## 局部原点是高处水格的出水边中点。横向一格，向下一单位恰好落在低处水面。

const Iso = preload("res://scripts/iso/iso_projection_3d.gd")
const SPRAY := 12


static func transform_for(high: Vector3, low: Vector3) -> Transform3D:
	var forward := Vector3(low.x - high.x, 0.0, low.z - high.z)
	var basis := Basis(Vector3.UP.cross(forward), Vector3.UP * (high.y - low.y), forward)
	return Transform3D(basis, high + forward * 0.5)


## 同向、两端等高的相邻水帘共享弧线，只有外侧收回到柱边。
static func joins(water: Array[Vector3], edges: Array[Vector2i]) -> Array[Vector2]:
	var levels := {}
	var keys: Array[Vector4i] = []
	for pair in edges:
		var a := Iso.world_to_grid(water[pair.x])
		var b := Iso.world_to_grid(water[pair.y])
		var key := Vector4i(a.x, a.y, b.x, b.y)
		keys.append(key)
		levels[key] = Vector2(water[pair.x].y, water[pair.y].y)
	var result: Array[Vector2] = []
	for key in keys:
		var side := Vector4i(key.w - key.y, key.x - key.z, key.w - key.y, key.x - key.z)
		result.append(Vector2(float(levels.get(key - side) == levels[key]), float(levels.get(key + side) == levels[key])))
	return result


## 使用水面已有的 CPU 顶面，不读取显存。0 号为内建河水。
static func palette(frames: Dictionary) -> PackedColorArray:
	var colors := PackedColorArray()
	colors.resize(frames.size() + 1)
	colors[0] = Color(0.08, 0.39, 0.54)
	for top: Image in frames:
		var average := top.duplicate() as Image
		average.resize(1, 1, Image.INTERPOLATE_TRILINEAR)
		colors[frames[top]] = average.get_pixel(0, 0)
	return colors


## UV2.x 标识上游水唇、水帘、下游泡沫和水滴。整个战场共用一个网格。
static func mesh() -> ArrayMesh:
	var vertices := PackedVector3Array()
	var uvs := PackedVector2Array()
	var parts := PackedVector2Array()
	var indices := PackedInt32Array()
	# 剖面为 (下落比例, 向下游探出的格数)，上缘水平，越向下越陡。
	var profile := [Vector2(0, -0.22), Vector2.ZERO, Vector2(0.04, 0.045),
		Vector2(0.18, 0.09), Vector2(0.5, 0.14), Vector2(1, 0.20)]
	var landing := profile.size() - 1
	for band in range(landing + 1 + SPRAY):
		var part := mini(band, 1) if band < landing else 2 + band - landing
		var start := vertices.size()
		var columns := 4 if part == 1 else 2
		for row in 2:
			for col in columns:
				var x := float(col) / (columns - 1)
				var uv := Vector2(x, row)
				var point := Vector3(0, -1, 0)
				if part <= 1:
					var section: Vector2 = profile[band + row]
					point = Vector3(x - 0.5, -section.x, section.y)
					if part == 1:
						uv.y = section.x
				elif part == 2:
					point = Vector3(x - 0.5, -1, row * 0.86)
				vertices.append(point)
				uvs.append(uv)
				parts.append(Vector2(part, 0))
		for col in range(columns - 1):
			var i := start + col
			indices.append_array(PackedInt32Array([i, i + 1, i + columns, i + 1, i + columns + 1, i + columns]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_TEX_UV2] = parts
	arrays[Mesh.ARRAY_INDEX] = indices
	var result := ArrayMesh.new()
	result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return result

extends RefCounted
## 只覆盖当前实例的材质，不改导入资源或独立样板。
const Terrain = preload("res://scripts/iso/isometric_terrain_3d.gd")
const Occlusion = preload("res://scripts/iso/building_occlusion_controller.gd")
const Shader3D = preload("res://shaders/battle_building_model.gdshader")
## 每米约 16 个色块。屋面、墙面各铺一张图，横梁和立柱每两米重复一次。
const PIXEL_GRID := {
	"roof": Vector2(100, 42), "wall": Vector2(96, 30), "stone": Vector2(96, 18),
	"door": Vector2(20, 38), "window": Vector2(16, 16), "trim": Vector2(64, 28),
}

var part: MeshInstance3D
var triangles: TriangleMesh
var materials: Array[ShaderMaterial] = []
var opacity := 1.0
var _samples := {}
var _walkable := false
var _cutaways := PackedVector4Array()


func _init(mesh: MeshInstance3D, atmosphere: Node3D, walkable := false) -> void:
	part = mesh
	_walkable = walkable
	if not walkable:
		triangles = part.mesh.generate_triangle_mesh()
	for index in part.mesh.get_surface_count():
		var source := part.get_active_material(index) as BaseMaterial3D
		if source == null or source.albedo_texture == null:
			continue
		var material := ShaderMaterial.new()
		material.shader = Shader3D
		material.set_shader_parameter("facade", source.albedo_texture)
		material.set_shader_parameter("pixel_grid", PIXEL_GRID.get(source.resource_name, Vector2(32, 32)))
		material.set_shader_parameter("shingles", source.resource_name == "roof")
		material.set_shader_parameter("panel", source.resource_name in ["door", "window", "stone", "wall"])
		material.set_shader_parameter("edge", source.resource_name == "roof_edge")
		material.set_shader_parameter("roof", source.resource_name in ["roof", "roof_edge", "accent"])
		material.set_shader_parameter("window_pane", source.resource_name == "window")
		atmosphere.air.bind(material)
		part.set_surface_override_material(index, material)
		materials.append(material)


func advance(delta: float, camera: Camera3D, targets: Array[Sprite3D], atmosphere: Node3D) -> void:
	# 桥面承托角色，护栏与脚部相交时保留真实深度关系。
	_cutaways.clear()
	var street: bool = camera != null and camera.get("street_view") == true
	var covered := not _walkable and camera != null and _covers_unit(camera, targets, street)
	var alpha := Occlusion.OCCLUDED_ALPHA if covered else 1.0
	var count := _cutaways.size()
	if count:
		_cutaways.resize(8)
	var rate := Terrain.PROP_FADE_OUT_RATE if alpha < opacity else Terrain.PROP_FADE_IN_RATE
	opacity = lerpf(opacity, alpha, 1.0 - exp(-rate * delta))
	if absf(opacity - alpha) <= Terrain.PROP_FADE_SETTLE:
		opacity = alpha
	for material in materials:
		atmosphere.air.sync(material)
		material.set_shader_parameter("night", atmosphere.night)
		material.set_shader_parameter("snow_cover", atmosphere.snow_cover)
		material.set_shader_parameter("opacity", (0.06 if count else 1.0) if street else opacity)
		material.set_shader_parameter("cutaway_count", count)
		if count:
			material.set_shader_parameter("cutaways", _cutaways)


func _covers_unit(camera: Camera3D, targets: Array[Sprite3D], street: bool) -> bool:
	var local := part.global_transform.affine_inverse()
	var axes := camera.global_basis
	var bounds := part.global_transform * part.get_aabb()
	for target in targets:
		if not target.is_visible_in_tree() or target.texture == null or target.modulate.a <= 0.01 \
				or camera.is_position_behind(target.global_position):
			continue
		var size := target.texture.get_size()
		var origin := size * 0.5 if target.centered else Vector2.ZERO
		var center := size * 0.5 - origin + Vector2(target.offset.x, -target.offset.y)
		var base := target.global_position + (axes.x * center.x - axes.y * center.y) * target.pixel_size
		var ortho := camera.projection == Camera3D.PROJECTION_ORTHOGONAL
		var ray := axes.z * axes.z.dot(camera.global_position - base)
		# 先按立绘外接圆扩张模型包围盒，远离建筑的单位无需读取动画帧或逐点求交。
		if bounds.grow(size.length() * 0.5 * target.pixel_size).intersects_segment(
				base, base + ray if ortho else camera.global_position) == null:
			continue
		for pixel: Vector2 in _visible_pixels(target.texture):
			if target.flip_h:
				pixel.x = size.x - pixel.x
			if target.flip_v:
				pixel.y = size.y - pixel.y
			var offset := (pixel - size * 0.5) * target.pixel_size
			var start := base + axes.x * offset.x - axes.y * offset.y
			var eye := start + ray if ortho else camera.global_position
			if not triangles.intersect_segment(local * start, local * eye).is_empty():
				if not street:
					return true
				# 街景仅在确实遮挡的立绘周围开窗，保留其他屋面和墙体。
				var viewport := camera.get_viewport().get_visible_rect().size
				var rect: Rect2 = _samples[target.texture].rect
				var c := (rect.get_center() - size * 0.5) * target.pixel_size
				var world := base + axes.x * (-c.x if target.flip_h else c.x) - axes.y * (-c.y if target.flip_v else c.y)
				var screen := camera.unproject_position(world)
				var pixels := camera.unproject_position(world + axes.x * target.pixel_size).distance_to(screen)
				var radii := rect.size * Vector2(0.78, 0.65) * pixels / viewport
				screen /= viewport
				_cutaways.append(Vector4(screen.x, screen.y, radii.x, radii.y))
				if _cutaways.size() == 8:
					return true
				break
	return not _cutaways.is_empty()


## 立绘中心未被遮挡时，屋脊也可能挡住脚部。取样限制在当前帧的不透明像素上。
func _visible_pixels(texture: Texture2D) -> PackedVector2Array:
	var region := (texture as AtlasTexture).region if texture is AtlasTexture else Rect2()
	if _samples.has(texture) and _samples[texture].region == region:
		return _samples[texture].points
	var points := PackedVector2Array()
	var image := texture.get_image()
	var rect := Rect2i()
	if image != null:
		rect = image.get_used_rect()
		if rect.has_area():
			for y in [0.5, 0.94, 0.06, 0.28, 0.72]:
				for x in [0.5, 0.25, 0.75, 0.08, 0.92]:
					var p := rect.position + Vector2i(Vector2(rect.size) * Vector2(x, y))
					if image.get_pixelv(p).a > 0.1:
						points.append(Vector2(p) + Vector2(0.5, 0.5))
	if _samples.size() >= 64:
		_samples.clear()
	_samples[texture] = {"region": region, "points": points, "rect": Rect2(rect)}
	return points

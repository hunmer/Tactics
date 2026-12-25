## battle_lighting.gd — 生成区块斜光，驱动火盆、灯具材质和点光源光晕。
extends RefCounted

signal lamps_advanced

const Iso = preload("res://scripts/iso/iso_projection_3d.gd")

# 64 像素图集中的发光中心，0 为原程序火把。
const LAMP_CENTERS := [Vector2.ZERO, Vector2(32, 21), Vector2(32, 37), Vector2(32, 21),
	Vector2(34, 24), Vector2(32, 22), Vector2(32, 22), Vector2(32, 17), Vector2(32, 21), Vector2(32, 11)]

var _field: Node3D
var brazier := ShaderMaterial.new()
var _lamp_materials := {}


func _init(field: Node3D) -> void:
	_field = field
	brazier.shader = preload("res://shaders/battle_brazier.gdshader")
	_field.materials.append(brazier)


func advance() -> void:
	for style in _lamp_materials:
		_sync_lamp_material(_lamp_materials[style], style)
	lamps_advanced.emit()


func set_night(night: float) -> void:
	brazier.set_shader_parameter("night", night)
	for material in _lamp_materials.values():
		material.set_shader_parameter("night", night)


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


func build_sunbeams(clearings: Dictionary, region: RefCounted) -> void:
	var sites := _sun_sites(clearings).values()
	var spots: Array[Vector3] = []
	for site in sites:
		var pos := Iso.grid_to_world(site.cell)
		pos.y = clearings[site.cell]
		spots.append(pos)
	if spots.is_empty():
		return
	_field.batch(region, "Rays", spots, Vector2.ONE, preload("res://shaders/battle_rays.gdshader"))
	var mesh: MultiMesh = region.layers.Rays.multimesh
	for i in spots.size():
		mesh.set_instance_custom_data(i, Color(sites[i].radius, 0.0, 0.0))


# 露天火焰受雨最明显，魔焰更耐雨。封闭灯罩和冰晶不压低焰高。
func _lamp_damping(style: int) -> float:
	if _field.weather != "rain":
		return 0.0
	match style:
		1: return _field.intensity * 0.66
		7, 9: return _field.intensity * 0.55
		6, 8: return _field.intensity * 0.32
	return 0.0


func _sync_lamp_material(material: ShaderMaterial, style: int) -> void:
	material.set_shader_parameter("lamp_time", _field.elapsed)
	material.set_shader_parameter("damping", _lamp_damping(style))


func animate_lamp(light: OmniLight3D, halo: ShaderMaterial, style: int, peak: float) -> void:
	# 从地图亮度上限重算，避免反复乘衰减。与图集着色器共享世界坐标相位。
	var elapsed: float = _field.elapsed
	var pos := light.global_position
	var phase := pos.x * 3.7 + pos.z * 9.2
	var pulse := sin(elapsed * (1.7 + style * 0.21) + phase)
	var flutter := sin(elapsed * 12.0 + phase) * 0.6 + sin(elapsed * 19.0 - phase) * 0.4
	var exposed := style == 1 or style >= 6
	var brightness := 0.70 + 0.22 * pulse + 0.08 * flutter if exposed else 0.84 + 0.16 * pulse
	var damping := _lamp_damping(style)
	light.light_energy = peak * brightness * (1.0 - damping * 0.82)
	halo.set_shader_parameter("energy", light.light_energy)
	halo.set_shader_parameter("lamp_time", elapsed)
	halo.set_shader_parameter("wind", _field.wind)
	halo.set_shader_parameter("damping", damping)


func lamp_material(style: int, atlas: Texture2D) -> ShaderMaterial:
	if style == 0:
		return brazier
	if not _lamp_materials.has(style):
		var material := ShaderMaterial.new()
		material.shader = preload("res://shaders/map_lamp.gdshader")
		material.set_shader_parameter("sheet", atlas)
		material.set_shader_parameter("style", style)
		material.set_shader_parameter("night", _field.night)
		material.set_shader_parameter("wind", _field.wind)
		_sync_lamp_material(material, style)
		_lamp_materials[style] = material
		_field.materials.append(material)
	return _lamp_materials[style]


func attach_glow(light: OmniLight3D, style := 0) -> void:
	var glow := MeshInstance3D.new()
	glow.name = "Glow"
	var quad := QuadMesh.new()
	glow.mesh = quad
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
		# 火芯距底座 22 个像素，对齐火焰，保留已有点光源的照射范围。
		quad.size = Vector2.ONE * clampf(light.omni_range * 0.4, 0.3, 2.0)
		glow.position.y = 22.0 / Iso.TILE_PIXELS - 0.55
		material.shader = preload("res://shaders/torch_halo.gdshader")
	material.set_shader_parameter("tint", light.light_color)
	material.set_shader_parameter("energy", light.light_energy)
	glow.material_override = material
	light.add_child(glow)

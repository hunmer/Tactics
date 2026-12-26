## battle_landscape.gd — 管理战场远景、雾、移轴景深和天气叠层，按镜头与前景变化刷新焦界。
extends RefCounted

const Iso := preload("res://scripts/iso/iso_projection_3d.gd")
const BattleSky := preload("res://scripts/iso/battle_sky.gd")

var valley := ShaderMaterial.new()
var sky: Environment
var weather_material := ShaderMaterial.new()
var focus_material := ShaderMaterial.new()

var _backdrop: CanvasLayer
var _focus: CanvasLayer
var _weather_overlay: ColorRect
var _haze := Vector2.ZERO


func _layer(host: Node, label: String, order: int) -> CanvasLayer:
	var layer := CanvasLayer.new()
	layer.name = label
	layer.layer = order
	host.add_child(layer)
	return layer


func _overlay(layer: Node, material: ShaderMaterial, shader: Shader) -> ColorRect:
	var rect := ColorRect.new()
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	material.shader = shader
	rect.material = material
	layer.add_child(rect)
	return rect


## 远景着色器按 320 行取整采样。网页只算一次每个像素，最近邻铺满画面。
func _web_backdrop() -> SubViewport:
	var buffer := SubViewport.new()
	buffer.disable_3d = true
	buffer.gui_disable_input = true
	_backdrop.add_child(buffer)
	var output := TextureRect.new()
	output.texture = buffer.get_texture()
	output.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	output.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	output.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_backdrop.add_child(output)
	output.resized.connect(_size_backdrop.bind(output, buffer))
	output.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_size_backdrop(output, buffer)
	return buffer


func _size_backdrop(output: TextureRect, buffer: SubViewport) -> void:
	if output.size.y > 0:
		buffer.size = Vector2i(maxi(2, roundi(320.0 * output.size.aspect())), 320)


func set_weather(haze: Vector2, precipitating: bool, night: float) -> void:
	_haze = haze
	if _weather_overlay != null:
		_weather_overlay.visible = precipitating or haze != Vector2.ZERO
		weather_material.set_shader_parameter("fog_amount", haze.x)
		weather_material.set_shader_parameter("sand_amount", haze.y)
		set_night(night)


func use_sky(host: Node, environment: Environment, air: BattleSky) -> void:
	if _focus == null:
		_focus = _layer(host, "LandscapeFocus", -1)
		# WebGL 避免为移轴模糊每帧复制屏幕并生成 mipmap。
		if not OS.has_feature("web_sample"):
			_overlay(_focus, focus_material, preload("res://shaders/tilt_shift_dof.gdshader"))
			focus_material.set_shader_parameter("focus_feather", 0.19)
		_weather_overlay = _overlay(_focus, weather_material, preload("res://shaders/weather_overlay.gdshader"))
		weather_material.set_shader_parameter("cloud_map", BattleSky.clouds())
	if _backdrop == null:
		_backdrop = _layer(host, "Valley", -2)
		var target: Node = _web_backdrop() if OS.has_feature("web_sample") else _backdrop
		_overlay(target, valley, preload("res://shaders/battle_valley.gdshader"))
		air.bind(valley)
	sky = environment
	sky.background_mode = Environment.BG_CANVAS
	sky.background_canvas_max_layer = -2
	sky.fog_enabled = true
	sky.fog_mode = Environment.FOG_MODE_DEPTH
	sky.fog_sky_affect = 0.0


func set_night(night: float) -> void:
	if sky != null:
		valley.set_shader_parameter("night", night)
		var cool := Color("c3d5df").lerp(Color("253452"), night)
		var warm := Color("e6aa60").lerp(Color("664739"), night)
		sky.fog_light_color = cool.lerp(warm, minf(_haze.y, 1.0))
		weather_material.set_shader_parameter("fog_color", cool)
		weather_material.set_shader_parameter("sand_color", warm)


## CanvasLayer 独立于 3D 父节点，进入室内时同步隐藏。
func set_indoors(indoor: bool) -> void:
	if _backdrop != null:
		_backdrop.visible = not indoor
	if _focus != null:
		_focus.visible = not indoor


func update_haze(camera: Camera3D, units: Dictionary, travel: Vector2, wind: Vector2) -> void:
	var focus := float(camera.get("presentation_distance"))
	var closeup := 1.0 - smoothstep(8.0, 35.0, focus)
	# 同一缩放下大窗口的相机距离更远，按地图倍率保留透视模式的前后景层次。
	if camera.get("map_perspective") == true:
		closeup = maxf(closeup, 0.78 * smoothstep(0.5, 2.0, float(camera.get("zoom"))))
	var axis := camera.global_basis.x
	var target: Vector3 = camera.get("focus_position")
	var pan := axis.dot(target) * 0.007 + axis.z * 0.19 + axis.x * 0.08
	valley.set_shader_parameter("view_offset", Vector2(pan, closeup * 0.09))
	valley.set_shader_parameter("sky_view", Vector4(target.x, target.z, axis.x, axis.z))
	if focus_material.shader != null:
		focus_material.set_shader_parameter("max_blur_lod", lerpf(0.85, 2.1, closeup))
		focus_material.set_shader_parameter("focus_half_height", lerpf(0.33, 0.22, closeup))
		_update_foreground(camera, closeup, units)
	# 雾和沙尘都从焦点后方开始加深，近处随镜头与风场移动。
	var amount := _haze.x + _haze.y
	sky.fog_depth_begin = focus + 1.5 - amount
	sky.fog_depth_end = focus + 15.0 - 5.0 * amount
	if amount > 0.0:
		var center := Vector2(target.x, target.z)
		var origin := center * 0.022 - travel * 0.04
		if _haze.y > 0.0:
			weather_material.set_shader_parameter("sand_origin", center * 0.045 - travel * 0.19)
			weather_material.set_shader_parameter("sand_wind", wind)
		weather_material.set_shader_parameter("fog_view", Vector4(origin.x, origin.y, axis.x, axis.z))


## 仅上传一排焦界高度。角色脚下及光标所在列向下延伸清晰区，侧边柔和过渡。
const FOCUS_COLUMNS := 64
var focus_cursor: Node2D
var _focus_edge := PackedFloat32Array()
var _last_edge := PackedFloat32Array()
var _focus_view := Transform3D()
var _focus_lens := Vector4.ZERO
var _cursor_screen := Vector2.INF
var focus_dirty := true


func _protect_foreground(point: Vector2, radius: float, viewport: Vector2, start: float) -> void:
	var bottom := (point.y + radius * 0.62) / viewport.y
	if bottom <= start or point.y - radius * 2.5 >= viewport.y:
		return
	var scale := (FOCUS_COLUMNS - 1) / viewport.x
	var center := point.x * scale
	var extent := radius * scale + 1.0
	var fringe := maxf(2.5, extent * 0.85)
	var first := maxi(0, floori(center - extent - fringe))
	var last := mini(FOCUS_COLUMNS - 1, ceili(center + extent + fringe))
	for column in range(first, last + 1):
		var fade := smoothstep(extent, extent + fringe, absf(column - center))
		_focus_edge[column] = maxf(_focus_edge[column], lerpf(minf(bottom, 1.0), start, fade))


func _update_foreground(camera: Camera3D, closeup: float, units: Dictionary) -> void:
	var viewport := camera.get_viewport().get_visible_rect().size
	if viewport.x < 1.0 or viewport.y < 1.0:
		return
	var perspective := camera.projection == Camera3D.PROJECTION_PERSPECTIVE
	var pixels := viewport.y / camera.size
	var zoom := maxf(closeup, smoothstep(0.5, 4.0, pixels / Iso.TILE_PIXELS))
	var cursor := Vector2.INF
	if is_instance_valid(focus_cursor) and focus_cursor.is_visible_in_tree():
		cursor = focus_cursor.get_global_transform_with_canvas().origin
	var lens := Vector4(viewport.x, viewport.y, camera.fov if perspective else -camera.size, zoom)
	var view := camera.get_camera_transform()
	if not focus_dirty and view == _focus_view and lens == _focus_lens and cursor == _cursor_screen:
		return
	focus_dirty = false
	_focus_view = view
	_focus_lens = lens
	_cursor_screen = cursor
	var start := lerpf(0.79, 0.65, zoom)
	var street: bool = camera.get("street_view") == true
	if street:
		start = 0.54
	if _focus_edge.is_empty():
		_focus_edge.resize(FOCUS_COLUMNS)
	_focus_edge.fill(start)
	if street:
		# 街道中央保留清晰带，两侧屋檐提前进入近景虚化。
		for column in FOCUS_COLUMNS:
			var side := absf(float(column) / (FOCUS_COLUMNS - 1) - 0.5)
			_focus_edge[column] += 0.14 * (1.0 - smoothstep(0.15, 0.38, side))
	for id in units:
		if not is_instance_valid(units[id]) or not units[id].is_visible_in_tree():
			continue
		var unit: Node3D = units[id]
		var pos := unit.global_position
		if perspective and camera.is_position_behind(pos):
			continue
		var feet := camera.unproject_position(pos)
		var width := pixels
		if perspective:
			width = camera.unproject_position(pos + camera.global_basis.x).x - feet.x
		# 机位拉低后画面下方的单位可能已完全离屏，不应把它上方的屋檐拉回焦内。
		if street and feet.y - width * 1.25 > viewport.y:
			continue
		_protect_foreground(feet, maxf(12.0, width * 0.58), viewport, start)
	if cursor.is_finite():
		_protect_foreground(cursor, pixels * 0.68, viewport, start)
	if _focus_edge != _last_edge:
		_last_edge = _focus_edge.duplicate()
		focus_material.set_shader_parameter("near_edge", _last_edge)
	focus_material.set_shader_parameter("near_lod", 3.45 if street else lerpf(1.7, 3.25, zoom))

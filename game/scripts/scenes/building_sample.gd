extends Node
## 独立室外样板，不读写地图或存档。
const House = preload("res://scripts/assets/builtin_house_assets.gd")
const Adapter = preload("res://scripts/assets/user_asset_visual_adapter.gd")
const Iso = preload("res://scripts/iso/iso_projection_3d.gd")
const ORIGIN := Vector2i(5, 5)
const Models = preload("res://scripts/iso/building_models.gd")
var sample_models := {}

var camera := preload("res://scripts/iso/isometric_camera_3d.gd").new()
var renderer := BattlefieldRenderer.new()
var label := Label.new()
var orbit := false


func _ready() -> void:
	add_child(camera)
	camera.zoom = 3.0
	camera.focus_position = Iso.visual_to_world(Vector2(7.5, 7.5), 1) + Vector3.UP * 1.2
	add_child(renderer)
	add_child(label)
	label.position = Vector2(18, 16)
	label.add_theme_color_override("font_shadow_color", Color.BLACK)
	label.add_theme_constant_override("shadow_offset_y", 2)
	var descriptor := House.snapshot()
	if descriptor.is_empty():
		label.text = "未找到内置住宅四向图"
		return
	descriptor.render.erase("interior")
	var assets := {descriptor.id: descriptor}
	var buildings := [{"instance_id": "house", "asset_id": descriptor.id, "x": ORIGIN.x, "y": ORIGIN.y, "rotation": 0}]
	var tiles := []
	for y in 16:
		var row := []
		row.resize(16)
		row.fill(&"plain")
		tiles.append(row)
	var grid := GridSystem.new(16, 16, tiles)
	grid.apply_buildings(buildings, assets)
	renderer.set_building_visuals(Adapter.new().visual_for_buildings(buildings, assets), false)
	sample_models = Models.discover({"buildings": buildings, "user_assets": assets})
	if sample_models.has("house"):
		sample_models.house.footprint = Vector2(8.24, 8.24)
	renderer.set_building_models(sample_models)
	renderer.setup(grid)
	_update_view()


func _update_view() -> void:
	renderer.set_camera_quadrant(roundi((camera.yaw_radians - PI / 4) / (PI / 2)))
	var mode := "四向图" if renderer._building_models.instances.is_empty() else "三维模型 · 哥特替代图集"
	label.text = "%s  /  %s  /  %.1f°\nB 对照    V 投影    空格环绕    左键旋转    右键平移    滚轮缩放" % [
		mode, "透视" if camera.map_perspective else "正交", rad_to_deg(camera.yaw_radians)]


func _process(delta: float) -> void:
	if orbit:
		camera.snap_to_angle(rad_to_deg(camera.yaw_radians) + delta * 30)
		_update_view()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_B:
				renderer.toggle_building_models(sample_models)
			KEY_V:
				camera.toggle_map_projection()
			KEY_SPACE:
				orbit = not orbit
	elif event is InputEventMouseMotion:
		if event.button_mask & MOUSE_BUTTON_MASK_LEFT:
			orbit = false
			camera.drag_by(event.relative)
		elif event.button_mask & MOUSE_BUTTON_MASK_RIGHT:
			var basis := camera.global_basis
			camera.focus_position -= (basis.x * event.relative.x + basis.y * event.relative.y) / (32 * camera.zoom)
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			camera.zoom *= 1.1
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			camera.zoom /= 1.1
	else:
		return
	_update_view()

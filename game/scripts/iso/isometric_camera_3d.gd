extends Camera3D
## isometric_camera_3d.gd — 正交 / 透视地图相机，切换投影不重建地形。

const IsoProjection = preload("res://scripts/iso/iso_projection_3d.gd")
const MIN_ZOOM := 0.5
const MAX_ZOOM := 4.0
const MIN_ELEVATION := deg_to_rad(20.0)
const MAX_ELEVATION := deg_to_rad(70.0)
const CAMERA_DISTANCE := 64.0
const MAP_FOV := 32.0
const MAX_MAP_DISTANCE := 160.0 # 远裁剪面 256，给远端地形留出 96 个世界单位。

## 独立于交战演出临时使用的透视投影。保持当前方位、焦点和焦平面上的格子宽度。
var map_perspective := false
var _previous_fov := 75.0
## 暖石阶镇的正街机位。倍率仍由棋盘控制，按视口高度归一取景。
var street_view := false
var street_yaw_radians := 0.0
var _tactical_view := {}

var zoom: float = 2.0:
	set(value):
		zoom = clampf(value, MIN_ZOOM, MAX_ZOOM)
		_update_projection_size()
var focus_position := Vector3.ZERO:
	set(value):
		focus_position = value
		_apply_view()
## 小地图只覆盖取景。切换目标时从当前画面起步，回程跟随实时战场焦点。
const PREVIEW_DURATION := 0.24
const PREVIEW_DRAG_DURATION := 0.10
var _preview_from := Vector3.ZERO
var _preview_time := 0.0
var _preview_duration := 0.0
var preview_focus := Vector3.INF:
	set(value):
		if preview_focus == value:
			return
		_preview_from = _view_focus()
		_preview_duration = PREVIEW_DRAG_DURATION if preview_focus.is_finite() and value.is_finite() else PREVIEW_DURATION
		_preview_time = 0.0
		preview_focus = value
## 战斗演出的附加平移；不写焦点、角度或像素缩放。
var presentation_offset := Vector3.ZERO:
	set(value):
		presentation_offset = value
		_apply_view()
## 到有效焦点的距离。透视地图拉远时留出足够距离，交战演出另行接管并恢复。
var presentation_distance: float = CAMERA_DISTANCE:
	set(value):
		presentation_distance = clampf(value, 2.0, MAX_MAP_DISTANCE if map_perspective else CAMERA_DISTANCE)
		_apply_view()
var yaw_radians: float = IsoProjection.CAMERA_YAW
var target_yaw_radians: float = IsoProjection.CAMERA_YAW
var elevation_radians: float = IsoProjection.CAMERA_ELEVATION
var target_elevation_radians: float = IsoProjection.CAMERA_ELEVATION
var rotation_smoothing: float = 14.0
## 窗口左右两侧为 HUD 侧栏预留的像素宽度；_apply_view 把相机沿屏幕右方向平移
## (右预留-左预留)/2 的世界单位，画面内容对齐到中间舞台的中心，
## 舞台 = 窗口去掉左右侧栏后的区域（侧栏在画布层，不参与 3D 投影）。
var reserved_right_px: float = 0.0:
	set(value):
		reserved_right_px = maxf(value, 0.0)
		_update_projection_size()
var reserved_left_px: float = 0.0:
	set(value):
		reserved_left_px = maxf(value, 0.0)
		_update_projection_size()
var _viewport_size := Vector2(1280.0, 800.0)
var _resize_viewport: Viewport = null


func _enter_tree() -> void:
	_resize_viewport = get_viewport()
	_resize_viewport.size_changed.connect(_on_viewport_size_changed)
	_on_viewport_size_changed()


func _exit_tree() -> void:
	# 场景切换先退树、后释放；根视口在这段间隙仍可能发出 resize。
	if is_instance_valid(_resize_viewport):
		if _resize_viewport.size_changed.is_connected(_on_viewport_size_changed):
			_resize_viewport.size_changed.disconnect(_on_viewport_size_changed)
	_resize_viewport = null


func _ready() -> void:
	projection = PROJECTION_ORTHOGONAL
	near = 0.05
	far = 256.0
	current = true
	_update_projection_size()
	_apply_view()


func _on_viewport_size_changed() -> void:
	if not is_inside_tree() or not is_instance_valid(_resize_viewport):
		return
	set_viewport_size(_resize_viewport.get_visible_rect().size)


func set_view_angle(angle_degrees: float, animate: bool = true) -> void:
	target_yaw_radians = wrapf(deg_to_rad(angle_degrees), 0.0, TAU)
	if not animate:
		yaw_radians = target_yaw_radians
		_apply_view()


func snap_to_angle(angle_degrees: float) -> void:
	set_view_angle(angle_degrees, false)


func rotate_step(direction: int, animate: bool = true) -> void:
	var quarter_turn := PI * 0.5
	var snapped := roundf(target_yaw_radians / quarter_turn) * quarter_turn
	var iso_aligned := IsoProjection.CAMERA_YAW + roundf(
		(target_yaw_radians - IsoProjection.CAMERA_YAW) / quarter_turn) * quarter_turn
	if absf(angle_difference(target_yaw_radians, iso_aligned)) < 0.000001:
		snapped = target_yaw_radians
	set_view_angle(rad_to_deg(snapped + float(signi(direction)) * quarter_turn), animate)


func drag_by(relative: Vector2, animate: bool = false) -> void:
	target_yaw_radians = wrapf(target_yaw_radians - relative.x * 0.008, 0.0, TAU)
	target_elevation_radians = clampf(
		target_elevation_radians + relative.y * 0.004,
		MIN_ELEVATION,
		MAX_ELEVATION
	)
	if not animate:
		yaw_radians = target_yaw_radians
		elevation_radians = target_elevation_radians
		_apply_view()


func reset_rotation(animate: bool = true) -> void:
	target_yaw_radians = street_yaw_radians if street_view else IsoProjection.CAMERA_YAW
	target_elevation_radians = MIN_ELEVATION if street_view else IsoProjection.CAMERA_ELEVATION
	if not animate:
		yaw_radians = target_yaw_radians
		elevation_radians = target_elevation_radians
		_apply_view()


func _view_focus() -> Vector3:
	var target := preview_focus if preview_focus.is_finite() else focus_position
	if _preview_time >= _preview_duration:
		return target
	var t := _preview_time / _preview_duration
	var weight := 1.0 - (1.0 - t) * (1.0 - t) if _preview_duration == PREVIEW_DRAG_DURATION else smoothstep(0.0, 1.0, t)
	return _preview_from.lerp(target, weight)


func advance(delta: float) -> bool:
	var preview_moving := _preview_time < _preview_duration
	if preview_moving:
		_preview_time = minf(_preview_time + delta, _preview_duration)
	var blend := 1.0 - exp(-rotation_smoothing * maxf(delta, 0.0))
	var next_yaw := lerp_angle(yaw_radians, target_yaw_radians, blend)
	var next_elevation := lerpf(elevation_radians, target_elevation_radians, blend)
	var changed := (
		preview_moving
		or absf(angle_difference(yaw_radians, next_yaw)) > 0.000001
		or absf(next_elevation - elevation_radians) > 0.000001
	)
	yaw_radians = wrapf(next_yaw, 0.0, TAU)
	elevation_radians = next_elevation
	if changed:
		_apply_view()
	return changed


func set_viewport_size(value: Vector2) -> void:
	_viewport_size = value
	_update_projection_size()


func world_to_screen(point: Vector3) -> Vector2:
	return unproject_position(point)


func screen_to_world(screen_position: Vector2, level: float = 0.0) -> Variant:
	return IsoProjection.screen_to_world(self, screen_position, level)


func screen_to_grid(screen_position: Vector2, level: float = 0.0) -> Variant:
	return IsoProjection.screen_to_grid(self, screen_position, level)


func _update_projection_size() -> void:
	size = 12.8 / zoom if street_view else _viewport_size.y / (IsoProjection.TILE_PIXELS * zoom)
	if map_perspective:
		presentation_distance = maxf(12.0, size * 0.5 / tan(deg_to_rad(MAP_FOV * 0.5)))
		frame_perspective()
	# 正交下 size 覆盖整个视口高度；预留列换算见 _reserved_lateral_world。
	# 注意：frustum_offset 只在 PROJECTION_FRUSTUM 下生效（渲染端忽略正交投影的该值，
	# 实测 ±符号截图无差异），因此预留列改由 _apply_view 的相机整体平移实现。
	_apply_view()


func toggle_map_projection(street_focus := Vector3.INF) -> void:
	map_perspective = not map_perspective
	if map_perspective:
		_previous_fov = fov
		if street_focus.is_finite():
			_tactical_view = {"focus": focus_position, "yaw": target_yaw_radians, "pitch": target_elevation_radians}
			street_view = true
			reset_rotation(false)
			focus_position = street_focus
	else:
		if street_view:
			street_view = false
			target_elevation_radians = _tactical_view.pitch
			elevation_radians = target_elevation_radians
			snap_to_angle(rad_to_deg(_tactical_view.yaw))
			focus_position = _tactical_view.focus
			_tactical_view.clear()
		projection = PROJECTION_ORTHOGONAL
		fov = _previous_fov
		presentation_distance = CAMERA_DISTANCE
	_update_projection_size()


## 预留列宽度换算成的世界位移：沿屏幕右方向平移正交相机 = 滑动取景窗。
## 净平移 = (右预留 - 左预留)/2 像素 → 舞台中心（而非窗口中心）落到光轴上。
func _reserved_lateral_world() -> Vector3:
	var net_px := (reserved_right_px - reserved_left_px) * 0.5
	if absf(net_px) < 0.001 or _viewport_size.y <= 1.0:
		return Vector3.ZERO
	var horizontal := cos(elevation_radians)
	var view_dir := Vector3(
		-sin(yaw_radians) * horizontal,
		-sin(elevation_radians),
		-cos(yaw_radians) * horizontal
	).normalized()
	var right := view_dir.cross(Vector3.UP).normalized()
	# world_per_px 用名义换算 1/(TILE_PIXELS*zoom)（无演出推近时与 size/viewport.y 数学等价）。
	# ActionAnim 推近直接改写 camera.size：若按实际 size 换算，预留列的世界位移会随推近
	# 漂移，违反「strike 相位相机位置只允许 presentation_offset 写入」的演出契约
	# （tests/battle_presentation_hooks_contract）。名义换算让预留列的屏幕宽度恒定。
	var world_per_px := size / _viewport_size.y if street_view else 1.0 / (IsoProjection.TILE_PIXELS * zoom)
	return right * (net_px * world_per_px)


## 维持焦点所在平面的可见高度，让原有 size 推近同步驱动透视镜头。
func frame_perspective() -> void:
	projection = PROJECTION_PERSPECTIVE
	fov = clampf(rad_to_deg(2.0 * atan(size * 0.5 / presentation_distance)), 1.0, 110.0)


func _apply_view() -> void:
	if not is_inside_tree():
		return
	var horizontal := cos(elevation_radians)
	var offset := Vector3(
		sin(yaw_radians) * horizontal,
		sin(elevation_radians),
		cos(yaw_radians) * horizontal
	) * presentation_distance
	var lateral := _reserved_lateral_world()
	var focus := _view_focus()
	position = focus + offset + lateral + presentation_offset
	# 演出位移同时移动视点，保持四个正交 yaw/elevation；推近缩放由 ActionAnim 的 size 负责。
	var aim := focus + lateral + presentation_offset
	if position.distance_squared_to(aim) > 0.000001:
		look_at(aim, Vector3.UP)

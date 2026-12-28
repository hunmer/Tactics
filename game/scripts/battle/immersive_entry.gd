## 战棋镜头推近交战双方，借用房屋圆幕在全黑帧切换到独立舞台。
extends "res://scripts/battle/room_transition.gd"

const PUSH_SECONDS := 0.38
const MAGNIFICATION := 2.4


func play(event: Dictionary, speed: float, stage: ImmersiveStage, camera: Camera3D, sprites: Dictionary) -> void:
	if stage.is_skip_requested() or event.get("impacts", []).is_empty():
		return
	var impact: Dictionary = event.impacts[0]
	var source: UnitSprite3D = sprites.get(impact.source_id)
	var target: UnitSprite3D = sprites.get(impact.target_id)
	if not is_instance_valid(source) or not is_instance_valid(target):
		return
	var container := stage.get_parent() as SubViewportContainer
	var center := (source.global_position + target.global_position) * 0.5
	center.y += (source.get_head_y() + target.get_head_y()) * 0.25
	var shift := (center - camera.global_position).slide(camera.global_basis.z)
	var offset: Vector3 = camera.presentation_offset
	var size := camera.size
	var fov := camera.fov
	var elapsed := 0.0
	var rate := clampf(speed, 0.5, 3.0)
	container.modulate.a = 0.0
	_mask.set_shader_parameter("style", 0)
	_mask.set_shader_parameter("cover", 0.0)
	_show_cover(&"immersive_push", rate)
	while not stage.is_skip_requested() and elapsed < PUSH_SECONDS + HALF_SECONDS:
		await get_tree().process_frame
		if not is_inside_tree() or not is_instance_valid(camera):
			return
		elapsed += get_process_delta_time() * rate
		var push := smoothstep(0.0, PUSH_SECONDS, elapsed)
		var factor := lerpf(1.0, MAGNIFICATION, push)
		camera.presentation_offset = offset + shift * push
		if camera.projection == Camera3D.PROJECTION_PERSPECTIVE:
			camera.fov = rad_to_deg(2.0 * atan(tan(deg_to_rad(fov * 0.5)) / factor))
		else:
			camera.size = size / factor
		_mask.set_shader_parameter("cover", smoothstep(PUSH_SECONDS, PUSH_SECONDS + HALF_SECONDS, elapsed))
	# 在圆幕闭合时复原地图，不改玩家的焦点、缩放偏好和朝向。
	camera.presentation_offset = offset
	camera.size = size
	camera.fov = fov
	container.modulate.a = 1.0
	elapsed = 0.0
	while not stage.is_skip_requested() and elapsed < HALF_SECONDS:
		await get_tree().process_frame
		if not is_inside_tree():
			return
		elapsed += get_process_delta_time() * rate
		_mask.set_shader_parameter("cover", 1.0 - smoothstep(0.0, HALF_SECONDS, elapsed))
	_cover.hide()

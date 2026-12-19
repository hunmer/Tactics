## 开战对峙：单位在登场格原地淡入，仅相机改变取景。
extends Node

signal standoff_started
signal standoff_finished

const ENTER_DURATION := 0.32
const HOLD_DURATION := 0.38
const RETURN_DURATION := 0.30

## 契约测试可缩短等待；正常战斗始终为 1。
var duration_scale := 1.0
var _playing := false


## 关闭镜头演出时仅执行原地淡入。
func play_standoff(
	unit_sprites: Dictionary,
	camera: Camera3D = null,
	animate_camera: bool = true
) -> void:
	if _playing:
		return
	_playing = true
	standoff_started.emit()
	print("[BattlePresentation] standoff start units=%d" % unit_sprites.size())
	var sprites: Array[Node3D] = []
	var focus_sum := Vector3.ZERO
	for sprite_value in unit_sprites.values():
		var sprite := sprite_value as Node3D
		if sprite == null or not is_instance_valid(sprite):
			continue
		sprites.append(sprite)
		focus_sum += sprite.global_position
		sprite.call("fade_alpha", 0.0)

	if sprites.is_empty():
		_playing = false
		standoff_finished.emit()
		return

	var camera_state := _capture_camera(camera, animate_camera)
	if not camera_state.is_empty():
		var focus := focus_sum / float(sprites.size())
		var tween_camera := create_tween().set_parallel(true)
		tween_camera.tween_property(
			camera, "focus_position", focus, _scaled(ENTER_DURATION)
		).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		tween_camera.tween_method(
			Callable(self, "_set_camera_elevation").bind(camera),
			float(camera_state["elevation"]),
			float(camera_state["elevation"]) + deg_to_rad(4.0),
			_scaled(ENTER_DURATION)
		)
		# zoom 与原像素倍率保持不变，避免非整数缩放造成像素抖动。

	var enter := create_tween().set_parallel(true)
	for sprite in sprites:
		enter.tween_method(
			Callable(sprite, "fade_alpha"), 0.0, 1.0, _scaled(ENTER_DURATION)
		)
	await enter.finished
	await get_tree().create_timer(_scaled(HOLD_DURATION)).timeout

	if not camera_state.is_empty():
		var restore := create_tween().set_parallel(true)
		restore.tween_property(
			camera, "focus_position", camera_state["focus"], _scaled(RETURN_DURATION)
		).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		restore.tween_method(
			Callable(self, "_set_camera_elevation").bind(camera),
			float(camera_state["elevation"]) + deg_to_rad(4.0),
			float(camera_state["elevation"]),
			_scaled(RETURN_DURATION)
		)
		await restore.finished

	_playing = false
	print("[BattlePresentation] standoff finish")
	standoff_finished.emit()


func is_playing() -> bool:
	return _playing


func _scaled(duration: float) -> float:
	return maxf(0.001, duration * duration_scale)


func _capture_camera(camera: Camera3D, animate_camera: bool) -> Dictionary:
	if camera == null or not animate_camera or not camera.is_inside_tree():
		return {}
	return {
		"focus": camera.get("focus_position") as Vector3,
		"elevation": float(camera.get("elevation_radians")),
	}


func _set_camera_elevation(value: float, camera: Camera3D) -> void:
	if not is_instance_valid(camera):
		return
	camera.set("elevation_radians", value)
	camera.set("target_elevation_radians", value)
	# 并行 focus/elevation 两条 tween 的最后一帧顺序不保证；角度写入后必须同步变换，
	# 否则属性虽已还原，advance() 又因无角度差而不再刷新，下一次 size/offset 才暴露残差。
	if camera.has_method(&"_apply_view"):
		camera.call(&"_apply_view")

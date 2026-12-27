## 战棋和沉浸舞台共用的受击表现。时间由实际伤害提示帧驱动，不参与 HP 结算。
extends CanvasLayer

const UI = preload("res://scripts/ui/ui_factory.gd")
const FLASH_TIME := 0.085
const SHAKE_TIME := 0.18
const CRITICAL_GOLD := Color("#ffd43b")
const CRITICAL_PEAK := 1.48
var top_inset := 0.0
var _camera: Camera3D
var _rest := Vector2.ZERO
var _strength := 0.0
var _elapsed := 0.0
var _speed := 1.0
var _flashes := {}


func _ready() -> void:
	layer = 10  # 位于 PixelFxPlayer 的图集层之上。
	set_process(false)


func _exit_tree() -> void:
	clear()


func play(camera: Camera3D, sprite: UnitSprite3D, impact: Dictionary, text: String, speed := 1.0,
		cinematic := false) -> void:
	var height := sprite.visible_body_height()
	var point := sprite.global_position + Vector3.UP * height
	var anchor := camera.unproject_position(point)
	# 伤害数字在世界命中点上方弹跳，近战拉回时继续跟随该点。
	var follow := Callable()
	if cinematic:
		follow = camera.unproject_position.bind(point)
	if impact.damage == 0:
		_number(anchor, "【格挡】", Color("#96e4ff"), follow, 1, 1, false, text.replace("【格挡】", "").strip_edges())
		return
	var pixels := absf(camera.unproject_position(sprite.global_position).y - anchor.y)
	var critical := bool(impact.get("critical", false))
	var index := int(impact.get("damage_index", 1))
	var count := int(impact.get("damage_count", 1))
	var strong := critical or (count > 1 and index == count)
	var value := "-%d" % impact.damage
	var tint := CRITICAL_GOLD if critical else Color("#ff574b")
	_number(anchor, value, tint, follow, index, count, strong, text.replace(value, "").strip_edges(), critical)
	if not get_node("/root/Settings").battle_shake_flash:
		return
	_flash(sprite.portrait)
	if cinematic:
		# 观赏模式由舞台统一触发一次震动，分段伤害只闪白。
		_speed = speed
		set_process(true)
	else:
		shake(camera, height / maxf(pixels, 1.0) * (10.0 if strong else 6.0), speed)


## 观赏模式的治疗、吸血与状态飘字只跟随角色，不触发受击闪白或额外震动。
func show_text(camera: Camera3D, sprite: UnitSprite3D, text: String, color: Color, impact: Dictionary) -> void:
	var height := Vector3.UP * sprite.visible_body_height()
	var follow := func() -> Vector2:
		return camera.unproject_position(sprite.global_position + height)
	_number(follow.call(), text, color, follow, impact.get("heal_index", 1), impact.get("heal_count", 1))


func shake(camera: Camera3D, strength: float, speed: float) -> void:
	if not get_node("/root/Settings").battle_shake_flash:
		return
	if _camera == null:
		_camera = camera
		_rest = Vector2(camera.h_offset, camera.v_offset)
	_strength = clampf(strength, 0.005, 0.16)
	_speed = maxf(0.1, speed)
	_elapsed = 0.0
	set_process(true)


## 仅在网页加载遮罩下绘制一帧，让 WebGL 提前编译命中材质。
func prepare_flash(body: Sprite3D) -> void:
	_flash(body)
	await get_tree().process_frame
	clear()


## 叠加同 UV 的白色自发光剪影，保留透明区域和原有法线材质。
func _flash(body: Sprite3D) -> void:
	if body == null or body.texture == null:
		return
	if not _flashes.has(body):
		var white := StandardMaterial3D.new()
		white.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		white.cull_mode = BaseMaterial3D.CULL_DISABLED
		white.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
		white.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		white.alpha_scissor_threshold = 0.3
		white.emission_enabled = true
		white.emission = Color.WHITE
		white.emission_energy_multiplier = 2.0
		_flashes[body] = {original = body.material_overlay, material = white}
		body.material_overlay = white
	_flashes[body].material.albedo_texture = body.texture
	_flashes[body].remaining = FLASH_TIME


func _process(delta: float) -> void:
	delta *= _speed
	for body in _flashes.keys():
		var flash: Dictionary = _flashes[body]
		flash.remaining -= delta
		if not is_instance_valid(body):
			_flashes.erase(body)
		elif flash.remaining <= 0.0:
			body.material_overlay = flash.original
			_flashes.erase(body)
		else:
			flash.material.albedo_texture = body.texture
	if _camera == null:
		set_process(not _flashes.is_empty())
		return
	_elapsed += delta
	if _elapsed >= SHAKE_TIME:
		_restore_camera()
		return
	var t := _elapsed / SHAKE_TIME
	var kick := _strength * (1.0 - t) * (1.0 - t)
	_camera.h_offset = _rest.x + kick * cos(t * TAU * 3.0)
	_camera.v_offset = _rest.y + kick * 0.55 * sin(t * TAU * 2.0 - 0.7)


func _restore_camera() -> void:
	if is_instance_valid(_camera):
		_camera.h_offset = _rest.x
		_camera.v_offset = _rest.y
	_camera = null
	set_process(not _flashes.is_empty())


func clear() -> void:
	_restore_camera()
	for body in _flashes:
		if is_instance_valid(body):
			body.material_overlay = _flashes[body].original
	_flashes.clear()
	for number in get_children():
		number.hide()
		number.queue_free()


## 命中瞬间快速放大，略微回缩后落到最终字号。
static func _critical_scale(t: float) -> float:
	if t < 0.085:
		return lerpf(0.55, CRITICAL_PEAK, smoothstep(0.0, 0.085, t))
	if t < 0.17:
		return lerpf(CRITICAL_PEAK, 0.92, smoothstep(0.085, 0.17, t))
	return lerpf(0.92, 1.0, smoothstep(0.17, 0.25, t))


## 参考 PixelFX damage-number / multi-damage，直接绘制本次分段的真实数值。
func _number(anchor: Vector2, value: String, tint: Color, follow: Callable, index: int, count: int,
		strong := false, caption := "", critical := false) -> void:
	var viewport := get_viewport().get_visible_rect().size
	var factor := clampf(viewport.y / 720.0, 0.65, 1.6)
	var font_size := 50 if critical else (48 if strong else 38)
	var peak := CRITICAL_PEAK if critical else 1.3
	var label := UI.outline_label(value, roundi(font_size * factor), Color.WHITE, 7)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_color_override("font_outline_color", Color("#072a1a") if value.begins_with("+") else Color("#340811"))
	label.add_theme_constant_override("shadow_offset_y", 4)
	label.add_theme_color_override("font_shadow_color", Color("#160308"))
	add_child(label)
	label.reset_size()
	label.pivot_offset = label.size * 0.5
	var caption_height := 0.0
	if not caption.is_empty():
		var tag := UI.outline_label(caption, roundi(18 * factor), Color("#ffdf9a"), 4)
		tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.add_child(tag)
		tag.reset_size()
		caption_height = tag.size.y
		tag.position = Vector2((label.size.x - tag.size.x) * 0.5, -tag.size.y + 4)
	var multi := count > 1
	var side := -1.0 if index % 2 == 1 else 1.0
	var drift := side * (36.0 + 16.0 * ((index - 1) % 3)) if multi else 24.0
	var life := (0.78 if strong else 0.70) if multi else 1.05
	var animate := func(t: float) -> void:
		var origin: Vector2 = follow.call() if follow.is_valid() else anchor
		origin.y = maxf(origin.y - 38 * factor, (150 if multi else 108) * factor)
		if top_inset > 0.0 or critical:
			var padding := (label.pivot_offset.y + caption_height) * peak + 8.0
			origin.y = maxf(origin.y, top_inset + padding + (88 if multi else 34) * factor)
		var rise := 0.0
		var squash := 0.0
		if multi:
			rise = 88.0 * sin(minf(t / 0.62, 1.0) * PI * 0.5)
		else:
			var phase := minf(t / 0.39, 1.0)
			rise = 136.0 * phase * (1.0 - phase)
			var hop := clampf((t - 0.39) / 0.14, 0.0, 1.0)
			rise += 18.0 * hop * (1.0 - hop) + 16.0 * smoothstep(0.84, life, t)
			squash = maxf(0.0, 1.0 - absf(t - 0.39) / 0.065)
		var center := origin + Vector2(drift * (1.0 - exp(-6.0 * t)), -rise) * factor
		var margin := label.size.x * (peak * 0.5 if critical else 0.7) + 8.0
		center.x = clampf(center.x, margin, viewport.x - margin)
		label.position = (center - label.pivot_offset).round()
		if critical:
			label.scale = Vector2.ONE * _critical_scale(t)
			label.self_modulate = tint
		else:
			label.scale = Vector2(1.0 + 0.18 * squash, 1.0 - 0.25 * squash) * (1.3 - 0.3 * smoothstep(0.03, 0.13, t))
			label.self_modulate = Color.WHITE.lerp(tint, smoothstep(0.04, 0.10, t))
		label.modulate.a = 1.0 - smoothstep(life - 0.21, life, t)
	animate.call(0.0)
	var tween := label.create_tween()
	tween.tween_method(animate, 0.0, life, life)
	tween.tween_callback(label.queue_free)

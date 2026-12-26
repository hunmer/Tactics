## 战棋和沉浸舞台共用的受击表现。时间由实际伤害提示帧驱动，不参与 HP 结算。
extends CanvasLayer

const UI = preload("res://scripts/ui/ui_factory.gd")
const FLASH_TIME := 0.085
const SHAKE_TIME := 0.18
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


func play(camera: Camera3D, sprite: UnitSprite3D, impact: Dictionary, text: String, speed := 1.0) -> void:
	var height := sprite.visible_body_height()
	var point := sprite.global_position + Vector3.UP * height
	var anchor := camera.unproject_position(point)
	if impact.damage == 0:
		_number(anchor, text, 0, 1, 1, false)
		return
	var pixels := absf(camera.unproject_position(sprite.global_position).y - anchor.y)
	var critical := bool(impact.get("critical", false))
	var index := int(impact.get("damage_index", 1))
	var count := int(impact.get("damage_count", 1))
	var strong := critical or (count > 1 and index == count)
	_number(anchor, text, impact.damage, index, count, strong)
	if not get_node("/root/Settings").battle_shake_flash:
		return
	if _camera == null:
		_camera = camera
		_rest = Vector2(camera.h_offset, camera.v_offset)
	_strength = clampf(height / maxf(pixels, 1.0) * (10.0 if strong else 6.0), 0.005, 0.16)
	_speed = maxf(0.1, speed)
	_elapsed = 0.0
	_flash(sprite.portrait)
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
		set_process(false)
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
	set_process(false)


func clear() -> void:
	_restore_camera()
	for body in _flashes:
		if is_instance_valid(body):
			body.material_overlay = _flashes[body].original
	_flashes.clear()
	for number in get_children():
		number.hide()
		number.queue_free()


## 参考 PixelFX damage-number / multi-damage，直接绘制本次分段的真实数值。
func _number(anchor: Vector2, text: String, amount: int, index: int, count: int, strong: bool) -> void:
	var viewport := get_viewport().get_visible_rect().size
	var factor := clampf(viewport.y / 720.0, 0.65, 1.6)
	var value := "【格挡】" if amount == 0 else "-%d" % amount
	var tint := Color("#96e4ff") if amount == 0 else Color("#ff574b")
	var label := UI.outline_label(value, roundi((48 if strong else 38) * factor), Color.WHITE, 7)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_color_override("font_outline_color", Color("#340811"))
	label.add_theme_constant_override("shadow_offset_y", 4)
	label.add_theme_color_override("font_shadow_color", Color("#160308"))
	add_child(label)
	label.reset_size()
	label.pivot_offset = label.size * 0.5
	var caption := text.replace(value, "").strip_edges()
	if not caption.is_empty():
		var tag := UI.outline_label(caption, roundi(18 * factor), Color("#ffdf9a"), 4)
		tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.add_child(tag)
		tag.reset_size()
		tag.position = Vector2((label.size.x - tag.size.x) * 0.5, -tag.size.y + 4)
	var multi := count > 1
	var side := -1.0 if index % 2 == 1 else 1.0
	var drift := side * (36.0 + 16.0 * ((index - 1) % 3)) if multi else 24.0
	var life := (0.78 if strong else 0.70) if multi else 1.05
	var origin := anchor - Vector2(0, 38 * factor)
	origin.y = maxf(origin.y, (150 if multi else 108) * factor)
	var animate := func(t: float) -> void:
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
		var margin := label.size.x * 0.7 + 8.0
		center.x = clampf(center.x, margin, viewport.x - margin)
		label.position = (center - label.pivot_offset).round()
		label.scale = Vector2(1.0 + 0.18 * squash, 1.0 - 0.25 * squash) * (1.3 - 0.3 * smoothstep(0.03, 0.13, t))
		label.self_modulate = Color.WHITE.lerp(tint, smoothstep(0.04, 0.10, t))
		label.modulate.a = 1.0 - smoothstep(life - 0.21, life, t)
	animate.call(0.0)
	var tween := label.create_tween()
	tween.tween_method(animate, 0.0, life, life)
	tween.tween_callback(label.queue_free)

## battle/action_anim.gd — AttackEvent 的只读打击演出回放器。
##
## 集成：add_child 后 setup(unit_sprites, camera, float_text_handler)，再 await play(event, speed, skipped)。
## float_text_handler 签名：(unit_id: StringName, text: String, color: Color, font_size: int)。
## 演出只改 UnitSprite3D 的显示位置/缩放/portrait.modulate，结束时全部恢复；绝不写 unit.position。
class_name ActionAnim
extends Node

signal phase_started(phase: StringName, event: Dictionary)
signal impact_presented(impact: Dictionary)
signal float_text_requested(unit_id: StringName, text: String, color: Color, font_size: int)
signal flash_requested(color: Color, duration: float)
signal finished(event: Dictionary, skipped: bool)

const PixelFxPlayerScript = preload("res://scripts/battle/pixel_fx_player.gd")
const AttackEventScript = preload("res://scripts/systems/attack_event.gd")
const IsoProjection = preload("res://scripts/iso/iso_projection_3d.gd")

const PHASE_WINDUP := &"windup"
const PHASE_STEP := &"step"
const PHASE_STRIKE := &"strike"
const PHASE_HIT := &"hit"
const PHASE_HITSTOP := &"hitstop"
const PHASE_RETURN := &"return"

const WINDUP_NORMAL := 0.15
const WINDUP_SKILL := 0.20
const STEP_NORMAL := 0.14
const STEP_SKILL := 0.18
const REACTION_NORMAL := 0.20
const REACTION_SKILL := 0.28
const RETURN_NORMAL := 0.16
const RETURN_SKILL := 0.20
const FLOAT_FONT_SIZE := 18
const CRIT_FONT_SIZE := 24
const CAMERA_ZOOM_SCALE := 1.12
const CAMERA_EFFECTIVE_ZOOM_SCALE := 1.24
const CAMERA_BOSS_ZOOM_SCALE := 1.32
const BOSS_FOLLOW_THROUGH_SPEED := 2.0 / 3.0
const MAX_ANIM_SPEED := 8.0

const BOW_DRAW_SECONDS := 0.38
const ARROW_FLIGHT_SECONDS := 0.26
const HURT_HOLD_SECONDS := 0.18
const STRIKE_SECONDS := {
	&"slash": 0.20,
	&"projectile": 0.32,
	&"burst": 0.36,
	&"beam": 0.30,
}
const ELEMENT_COLORS := {
	&"physical": Color.WHITE,
	&"fire": Color(1.0, 0.38, 0.16),
	&"ice": Color(0.35, 0.82, 1.0),
	&"holy": Color(1.0, 0.91, 0.46),
	&"dark": Color(0.72, 0.38, 1.0),
	&"wind": Color(0.42, 1.0, 0.68),
	&"arrow": Color(0.94, 0.86, 0.64),
}
const ELEMENT_LABELS := {
	&"physical": "",
	&"fire": "火",
	&"ice": "冰",
	&"holy": "圣",
	&"dark": "暗",
	&"wind": "风",
}

var _unit_sprites: Dictionary = {}
var _camera: Camera3D = null
var pixel_player: PixelFxPlayerScript
const HitFeedback = preload("res://scripts/battle/hit_feedback.gd")
var hit_feedback: HitFeedback
## 沉浸技能由舞台统一取景，保留动作与特效，省去目标框和额外推镜。
var cinematic := false
var _float_text_handler: Callable = Callable()
var _layer: CanvasLayer = null
var _effect_root: Control = null
var _border_root: Control = null

var _playing := false
var _skip_requested := false
var _skipped := false
var _speed := 1.0
var _event: Dictionary = {}
var _active_tween: Tween = null
var _effect_tweens: Array = []
var _visual_states: Dictionary = {}
var _camera_state: Dictionary = {}


func _ready() -> void:
	_build_effect_layer()
	hit_feedback = HitFeedback.new()
	add_child(hit_feedback)


## unit_sprites 是 battle.gd 持有的 { unitId -> UnitSprite3D } 原 Dictionary（引用共享）。
func setup(
	p_unit_sprites: Dictionary,
	p_camera: Camera3D = null,
	p_float_text_handler: Callable = Callable()
) -> void:
	_unit_sprites = p_unit_sprites
	_camera = p_camera
	_float_text_handler = p_float_text_handler


func set_float_text_handler(handler: Callable) -> void:
	_float_text_handler = handler


func is_playing() -> bool:
	return _playing


## 返回不加速、不跳过时的总时间轴长度；用于预算契约与托管排队。
func duration_seconds(event: Dictionary) -> float:
	var skill := StringName(event.get(&"kind", &"normal")) == &"skill"
	return (
		(WINDUP_SKILL if skill else WINDUP_NORMAL)
		+ (STEP_SKILL if skill else STEP_NORMAL)
		+ _strike_seconds(event)
		+ _hurt_hold(event)
		+ (REACTION_SKILL if skill else REACTION_NORMAL)
		+ (RETURN_SKILL if skill else RETURN_NORMAL)
		+ float(event.get(&"hitstop", 0.0))
	)


static func _strike_seconds(event: Dictionary) -> float:
	if event.get(&"anim") == &"projectile:arrow":
		return BOW_DRAW_SECONDS + ARROW_FLIGHT_SECONDS
	return STRIKE_SECONDS[template_for(event)]


static func _hurt_hold(event: Dictionary) -> float:
	for impact in event.get(&"impacts", []):
		if impact.get("hit", false) and impact.get("damage", 0) > 0 and not AttackEventScript.is_blocked(impact):
			return HURT_HOLD_SECONDS
	return 0.0


static func template_for(event: Dictionary) -> StringName:
	var spec := String(event.get(&"anim", &"slash"))
	var parts := spec.split(":", false, 1)
	var template := StringName(parts[0] if not parts.is_empty() else &"slash")
	return template if STRIKE_SECONDS.has(template) else &"slash"


## 结算完成后调用。anim_speed 只压缩显示时间；skipped=true 时同步完成，不等待任何帧。
func play(event: Dictionary, anim_speed: float = 1.0, skipped: bool = false) -> void:
	if not await prepare_event(event, anim_speed, skipped):
		return
	if event.has(&"pixel_fx") and not is_instance_valid(pixel_player):
		pixel_player = PixelFxPlayerScript.new()
		pixel_player.name = "BoardPixelFxPlayer"
		pixel_player.setup(_unit_sprites, _camera, true)
		add_child(pixel_player)
	await run_strike(event)
	# 原战场同一次出手的范围特效并行播放，最后一个目标的尾粒子结束才交还控制。
	if is_instance_valid(pixel_player) and pixel_player.active_count() > 0:
		_restore_visuals()
		while is_inside_tree() and not _skip_requested and pixel_player.active_count() > 0:
			await get_tree().process_frame
	finish_event()


## 事件级准备：等待上一场收尾、快照参与单位视觉与相机。返回 false 表示同步跳过
## （已 emit finished 恰一次）。沉浸舞台逐次出手链路按
## prepare_event → run_strike×N → finish_event 驱动，事件级快照只捕获一次。
func prepare_event(event: Dictionary, anim_speed: float = 1.0, skipped: bool = false) -> bool:
	while _playing:
		await finished
	if not is_inside_tree():
		push_error("ActionAnim.prepare_event: 节点尚未加入 SceneTree")
		return false
	_event = event
	_speed = clampf(anim_speed, 0.1, MAX_ANIM_SPEED)
	_skip_requested = skipped
	_skipped = skipped
	_playing = true
	_visual_states.clear()
	_camera_state.clear()
	if _camera == null:
		_camera = get_viewport().get_camera_3d()
	_capture_visual_states(event)
	if skipped:
		hit_feedback.clear()
		finish_event()
		return false
	return true


## 单次出手循环（windup→step→strike→hit→return），作用于 strike_event 的
## attacker_id / primary_target / impacts；结束不自动收尾，由调用方决定
## 继续下一次出手或 finish_event（快照恢复以 prepare_event 捕获值为准）。
func run_strike(strike_event: Dictionary, approach_target := false, hold_position := false,
		approach_camera := Callable(), charge := Callable()) -> void:
	var attacker_id := StringName(strike_event.get(&"attacker_id", &""))
	var target_id := AttackEventScript.primary_target_id(strike_event)
	var attacker := _sprite(attacker_id)
	var target := _sprite(target_id)
	var skill := StringName(strike_event.get(&"kind", &"normal")) == &"skill"
	var strike_seconds := _strike_seconds(strike_event)

	var mounted := attacker != null and attacker.is_riding()
	# 按实际持握动作站定拉弓或施法，普攻和反击也不向前踏步。
	var bow := attacker != null and attacker.uses_bow()
	if bow or (attacker != null and attacker.uses_staff()):
		approach_target = false
		hold_position = true
	# 蓄力替代短起手，和位移一样由主时间轴处理倍速和跳过。
	var windup := _new_main_tween()
	if charge.is_valid():
		charge.call(windup)
	else:
		windup.tween_interval(WINDUP_SKILL if skill else WINDUP_NORMAL)
	phase_started.emit(PHASE_WINDUP, strike_event)
	if not _skip_requested:
		await windup.finished
	_active_tween = null
	if _skip_requested:
		finish_event()
		return

	phase_started.emit(PHASE_STEP, strike_event)
	if not cinematic and target != null and not strike_event.has(&"area_world"):
		_spawn_highlight(target_id, strike_seconds + STEP_NORMAL)
	var aim := Vector3.INF
	if attacker != null and target != null and attacker != target:
		var start: Vector3 = _visual_states[attacker_id][&"position"]
		var destination: Vector3 = strike_event.get(&"area_world", target.global_position)
		var direction := destination - start
		direction.y = 0.0
		var distance := direction.length()
		direction = direction.normalized()
		if bow:
			aim = direction
		if approach_target:
			var travel := maxf(0.0, distance - IsoProjection.GRID_STEP)
			if travel > 0.0:
				var seconds := clampf(travel / (IsoProjection.GRID_STEP * 16.0), STEP_NORMAL, 0.8)
				attacker.set_pose(CharacterSheet.POSE_RUN, direction)
				await _move_attacker(attacker, start + direction * travel, seconds, approach_camera)
			else:
				attacker.set_pose(CharacterSheet.POSE_IDLE, direction)
		elif mounted or hold_position:
			attacker.set_pose(CharacterSheet.POSE_IDLE, direction)
			await _wait(STEP_SKILL if skill else STEP_NORMAL)
		else:
			var step_position := start + direction * (IsoProjection.GRID_STEP * 0.5)
			attacker.set_pose(CharacterSheet.POSE_RUN, direction)
			await _move_attacker(attacker, step_position, STEP_SKILL if skill else STEP_NORMAL)
	else:
		await _wait(STEP_SKILL if skill else STEP_NORMAL)
	if _skip_requested:
		finish_event()
		return

	if attacker != null:
		# 拉弓与箭矢使用同一个目标，舞台默认朝向仅用于没有目标的演示。
		attacker.set_pose(CharacterSheet.POSE_ATTACK, aim)
	var strike_phase := strike_event
	if attacker != null and attacker.has_weapon_audio():
		strike_phase = strike_event.duplicate()
		strike_phase[&"weapon_audio"] = true
	phase_started.emit(PHASE_STRIKE, strike_phase)
	var show_template := not strike_event.has(&"area_world") or not strike_event.has(&"pixel_fx")
	var arrow: bool = show_template and strike_event.get(&"anim") == &"projectile:arrow"
	if show_template and not arrow:
		_spawn_template(strike_event, attacker_id, target_id)
	# 松弦前完成推镜，飞行期间保持屏幕上的起点和落点稳定。
	var draw_seconds := BOW_DRAW_SECONDS if arrow else strike_seconds
	if not cinematic:
		_camera_push(strike_event, draw_seconds)
	await _attack_segment(attacker, 0, attacker.attack_impact() if attacker != null else 6, draw_seconds)
	if arrow and not _skip_requested:
		_spawn_template(strike_event, attacker_id, target_id)
		await _wait(ARROW_FLIGHT_SECONDS)
	if _skip_requested:
		finish_event()
		return

	var hitstop := float(strike_event.get(&"hitstop", 0.0))
	phase_started.emit(PHASE_HIT, strike_event)
	_present_impacts(strike_event)
	if hitstop > 0.0:
		phase_started.emit(PHASE_HITSTOP, strike_event)
		await _wait(hitstop)
	var reaction := REACTION_SKILL if skill else REACTION_NORMAL
	var hold := _hurt_hold(strike_event)
	if strike_event.get(&"boss_defeated", false):
		# 将部分原地停留换成慢速收招，仍走演出倍速，保持近战普攻总时长不超过 1.2 秒。
		var extra := minf(hold, reaction / BOSS_FOLLOW_THROUGH_SPEED - reaction)
		reaction += extra
		hold -= extra
	await _attack_segment(attacker, attacker.attack_impact() if attacker != null else 6, 15, reaction)
	await _wait(hold)
	if _skip_requested:
		finish_event()
		return

	phase_started.emit(PHASE_RETURN, strike_event)
	_camera_restore(RETURN_SKILL if skill else RETURN_NORMAL)
	if attacker != null and (not mounted or approach_target):
		var start: Vector3 = _visual_states[attacker_id][&"position"]
		await _move_attacker(attacker, start, RETURN_SKILL if skill else RETURN_NORMAL, approach_camera, true)
	else:
		await _wait(RETURN_SKILL if skill else RETURN_NORMAL)
	# 事件级收尾（恢复视觉/相机 + finished）由 finish_event 统一执行。


## 事件级收尾：恢复参与单位视觉与相机并 emit finished 恰一次（重复调用安全）。
## 与 prepare_event 配对；play() 内部亦走同一路径。
func finish_event() -> void:
	if not _playing:
		return
	_finish_play()


func is_skip_requested() -> bool:
	return _skip_requested


## 立即完成当前演出；强制推进活动 Tween，保证 await play() 一定返回。
func skip() -> void:
	hit_feedback.clear()
	if not _playing:
		return
	_skip_requested = true
	_skipped = true
	if is_instance_valid(pixel_player):
		pixel_player.clear()
	if _active_tween != null and _active_tween.is_valid():
		_active_tween.custom_step(10000.0)
		# custom_step 在极端暂停状态下可能不发 finished；下一帧仍由 play 的恢复分支兜底。
		_restore_visuals()
		_restore_camera_immediate()


func _build_effect_layer() -> void:
	_layer = CanvasLayer.new()
	_layer.name = "ActionAnimLayer"
	_layer.layer = 2
	add_child(_layer)
	_effect_root = Control.new()
	_effect_root.name = "Effects"
	_effect_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_effect_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(_effect_root)
	_border_root = Control.new()
	_border_root.name = "EffectiveFlash"
	_border_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_border_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(_border_root)
	var viewport_size := get_viewport().get_visible_rect().size
	var thickness := 10.0
	var rects := [
		[Vector2.ZERO, Vector2(viewport_size.x, thickness)],
		[Vector2(0.0, viewport_size.y - thickness), Vector2(viewport_size.x, thickness)],
		[Vector2.ZERO, Vector2(thickness, viewport_size.y)],
		[Vector2(viewport_size.x - thickness, 0.0), Vector2(thickness, viewport_size.y)],
	]
	for raw_rect in rects:
		var rect := ColorRect.new()
		rect.position = raw_rect[0]
		rect.size = raw_rect[1]
		rect.color = Color.WHITE
		rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_border_root.add_child(rect)
	_border_root.visible = false


func _capture_visual_states(event: Dictionary) -> void:
	var ids: Array = [StringName(event.get(&"attacker_id", &""))]
	for raw_impact in event.get(&"impacts", []):
		var impact: Dictionary = raw_impact
		ids.append(StringName(impact.get(&"source_id", &"")))
		ids.append(StringName(impact.get(&"target_id", &"")))
	for unit_id in ids:
		if _visual_states.has(unit_id):
			continue
		var sprite := _sprite(unit_id)
		if sprite == null:
			continue
		_visual_states[unit_id] = {
			&"sprite": sprite,
			&"position": sprite.global_position,
			&"scale": sprite.scale,
			&"modulate": sprite.portrait.modulate if sprite.portrait != null else Color.WHITE,
			&"pose": sprite.get_pose(),
			&"facing_world": sprite.get_facing_world(),
		}


func _sprite(unit_id: StringName) -> UnitSprite3D:
	var sprite: UnitSprite3D = _unit_sprites.get(unit_id)
	return sprite if is_instance_valid(sprite) else null


func _new_main_tween() -> Tween:
	var tween := create_tween()
	tween.set_speed_scale(_speed)
	_active_tween = tween
	return tween


func _move_attacker(actor: UnitSprite3D, destination: Vector3, seconds: float,
		approach_camera := Callable(), returning := false) -> void:
	if _skip_requested:
		return
	var tween := _new_main_tween()
	tween.tween_property(actor, "global_position", destination, seconds)
	if approach_camera.is_valid():
		# 与位移共用时钟，接敌时保持近景，后退时才拉回。
		tween.parallel().tween_method(approach_camera, 1.0, 0.0 if returning else 1.0, seconds)
	await tween.finished
	if _active_tween == tween:
		_active_tween = null


# Share the strike clock so fast-forward, hitstop and cancellation cannot desync the grip.
func _attack_segment(actor: UnitSprite3D, first: int, last: int, seconds: float) -> void:
	if not is_instance_valid(actor):
		await _wait(seconds)
		return
	if _skip_requested:
		return
	var tween := _new_main_tween()
	tween.tween_method(actor.set_attack_frame, float(first), float(last), seconds)
	await tween.finished
	if _active_tween == tween:
		_active_tween = null


func _wait(seconds: float) -> void:
	if _skip_requested or seconds <= 0.0:
		return
	var tween := _new_main_tween()
	tween.tween_interval(seconds)
	await tween.finished
	if _active_tween == tween:
		_active_tween = null


func _effect_tween() -> Tween:
	var tween := create_tween()
	tween.set_speed_scale(_speed)
	_effect_tweens.append(tween)
	tween.finished.connect(func(): _effect_tweens.erase(tween))
	return tween


func _spawn_template(event: Dictionary, attacker_id: StringName, target_id: StringName) -> void:
	var spec := String(event.get(&"anim", &"slash"))
	var parts := spec.split(":", false, 1)
	var template := StringName(parts[0] if not parts.is_empty() else &"slash")
	var variant := StringName(parts[1] if parts.size() > 1 else event.get(&"element", &"physical"))
	var color: Color = ELEMENT_COLORS.get(variant, ELEMENT_COLORS.get(event.get(&"element", &"physical"), Color.WHITE))
	var arrow := template == &"projectile" and variant == &"arrow"
	var aim_height := 0.62 if arrow else 0.8
	var from := _screen_position(attacker_id, aim_height)
	var to := _camera.unproject_position(event.area_world) if event.has(&"area_world") else _screen_position(target_id, aim_height)
	if arrow:
		var reach := _screen_position(attacker_id, aim_height + 0.42).distance_to(from)
		from.x += signf(to.x - from.x) * minf(reach, absf(to.x - from.x) * 0.25)
	var seconds := float(STRIKE_SECONDS.get(template, STRIKE_SECONDS[&"slash"]))
	match template:
		&"projectile":
			_spawn_projectile(from, to, color, ARROW_FLIGHT_SECONDS if arrow else seconds, arrow)
		&"burst":
			_spawn_burst(to, color, seconds)
		&"beam":
			_spawn_beam(from, to, color, seconds)
		_:
			_spawn_slash(to, color, seconds, CharacterSheet.needs_flip(to.x - from.x, CharacterSheet.FX_FACING))


func _spawn_slash(at: Vector2, color: Color, seconds: float, flip: bool) -> void:
	var line := Line2D.new()
	line.width = 6.0
	line.default_color = color
	line.antialiased = true
	for i in range(9):
		var angle := lerpf(-PI * 0.75, PI * 0.25, float(i) / 8.0)
		line.add_point(at + Vector2(-cos(angle) if flip else cos(angle), sin(angle)) * 34.0)
	_add_effect(line)
	var tween := _effect_tween()
	tween.tween_property(line, "modulate:a", 0.0, seconds)


func _spawn_projectile(from: Vector2, to: Vector2, color: Color, seconds: float, arrow: bool) -> void:
	var projectile := Polygon2D.new()
	projectile.polygon = PackedVector2Array([Vector2(14, 0), Vector2(-8, -5), Vector2(-4, 0), Vector2(-8, 5)])
	if arrow:
		projectile.polygon = PackedVector2Array([
			Vector2(20, 0), Vector2(9, -4), Vector2(11, -1), Vector2(-13, -1),
			Vector2(-19, -4), Vector2(-17, 0), Vector2(-19, 4), Vector2(-13, 1),
			Vector2(11, 1), Vector2(9, 4)])
	projectile.color = color
	projectile.position = from
	projectile.rotation = (to - from).angle()
	if arrow:
		var trail := Line2D.new()
		trail.width = 8.0
		trail.gradient = Gradient.new()
		trail.gradient.colors = PackedColorArray([Color(1, 0.30, 0.02, 0), Color(1, 0.55, 0.03, 1)])
		trail.show_behind_parent = true
		projectile.add_child(trail)
		var outline := Line2D.new()
		outline.points = projectile.polygon
		outline.closed = true
		outline.width = 3.0
		outline.default_color = Color("452716")
		outline.show_behind_parent = true
		projectile.add_child(outline)
		var height := minf(from.distance_to(to) * 0.085, 60.0)
		var point := func(t: float) -> Vector2:
			return from.lerp(to, t) + Vector2.UP * (4.0 * height * t * (1.0 - t))
		_add_effect(projectile)
		var flight := _effect_tween()
		flight.tween_method(func(t: float):
			projectile.position = point.call(t)
			projectile.rotation = (to - from + Vector2.UP * (4.0 * height * (1.0 - 2.0 * t))).angle()
			trail.clear_points()
			for i in range(8, -1, -1):
				trail.add_point(projectile.transform.affine_inverse() * Vector2(point.call(maxf(0, t - i * 0.035))))
		, 0.0, 1.0, seconds)
		flight.tween_callback(projectile.hide)
		return
	_add_effect(projectile)
	var tween := _effect_tween()
	tween.tween_property(projectile, "position", to, seconds * 0.78).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_property(projectile, "modulate:a", 0.0, seconds * 0.22)


func _spawn_burst(at: Vector2, color: Color, seconds: float) -> void:
	var root := Node2D.new()
	root.position = at
	_add_effect(root)
	for ring_index in range(2):
		var ring := Line2D.new()
		ring.width = 5.0 - ring_index * 2.0
		ring.default_color = color
		ring.antialiased = true
		ring.closed = true
		for i in range(16):
			var angle := TAU * float(i) / 16.0
			ring.add_point(Vector2(cos(angle), sin(angle)) * (24.0 + ring_index * 12.0))
		root.add_child(ring)
	root.scale = Vector2.ONE * 0.35
	var tween := _effect_tween()
	tween.tween_property(root, "scale", Vector2.ONE * 1.35, seconds).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(root, "modulate:a", 0.0, seconds)


func _spawn_beam(from: Vector2, to: Vector2, color: Color, seconds: float) -> void:
	var beam := Line2D.new()
	beam.width = 12.0
	beam.default_color = color
	beam.antialiased = true
	beam.add_point(from)
	beam.add_point(to)
	_add_effect(beam)
	var core := Line2D.new()
	core.width = 3.0
	core.default_color = Color.WHITE
	core.add_point(from)
	core.add_point(to)
	_add_effect(core)
	var tween := _effect_tween()
	tween.tween_property(beam, "width", 2.0, seconds)
	tween.parallel().tween_property(beam, "modulate:a", 0.0, seconds)
	tween.parallel().tween_property(core, "modulate:a", 0.0, seconds)


func _spawn_highlight(unit_id: StringName, seconds: float) -> void:
	var ring := Line2D.new()
	ring.width = 2.0
	ring.default_color = Color(1.0, 0.86, 0.30, 0.9)
	ring.antialiased = true
	ring.closed = true
	var at := _screen_position(unit_id)
	for i in range(4):
		var angle := PI * 0.25 + float(i) * PI * 0.5
		ring.add_point(at + Vector2(cos(angle), sin(angle)) * 30.0)
	_add_effect(ring)
	var tween := _effect_tween()
	tween.tween_property(ring, "modulate:a", 0.25, maxf(0.05, seconds * 0.5))
	tween.tween_property(ring, "modulate:a", 0.0, maxf(0.05, seconds * 0.5))


func _present_impacts(event: Dictionary) -> void:
	var hitstop := float(event.get(&"hitstop", 0.0))
	var atlas: Dictionary = _event.get(&"pixel_fx", {})
	var audio_started := false
	var impacts: Array = event.get(&"impacts", [])
	var area := false
	# 同一轮地图演出只在施法者头顶显示一次合计吸血，保留每击的原始结算。
	if impacts.size() > 1 and impacts.any(func(h): return h.has("drain")):
		impacts = impacts.duplicate(true)
		var first := {}
		for part in impacts:
			if part.has("drain"):
				if first.is_empty():
					first = part
				else:
					first.drain += part.drain
					part.erase("drain")
	if event.has(&"area_world") and not atlas.is_empty() and is_instance_valid(pixel_player):
		var copies := impacts.duplicate(true)
		area = pixel_player.play_area(event, copies, _present_float_text)
		if area:
			impacts = copies
	for raw_impact in impacts:
		var impact: Dictionary = raw_impact
		if not cinematic and bool(impact.get(&"pincer", false)):
			# 夹击追击出手：给追击友军一次金色菱形高亮，指明追加攻击者。
			# （skipped/关闭演出路径不进本函数，天然无表现。）
			_spawn_highlight(StringName(impact.get(&"source_id", &"")), 0.35)
		_react_to_impact(impact, hitstop)
		var deferred := bool(impact.get(&"area_text", false))
		if not area and not atlas.is_empty() and is_instance_valid(pixel_player) and impact.get(&"hit", false) and not impact.get(&"pincer", false):
			# 音效标志只属于表现层，不写回原始结算事件。
			impact = impact.duplicate()
			deferred = pixel_player.play_impact(impact, atlas, _present_float_text, not audio_started)
			audio_started = audio_started or impact.get(&"has_pixel_audio", false)
		if not deferred:
			_present_float_text(impact)
		impact_presented.emit(impact)


func _present_float_text(impact: Dictionary) -> void:
	var unit_id := StringName(impact.get(&"target_id", &""))
	var text := ""
	var color := Color.WHITE
	var font_size := FLOAT_FONT_SIZE
	var blocked := AttackEventScript.is_blocked(impact)
	if not bool(impact.get(&"hit", true)):
		text = "MISS"
		color = Color(0.98, 0.74, 0.14)
	elif int(impact.get(&"healing", 0)) > 0:
		text = "+%d" % int(impact[&"healing"])
		color = Color(0.29, 0.87, 0.50)
	elif int(impact.get(&"damage", 0)) > 0:
		text = "-%d" % int(impact[&"damage"])
		var element := StringName(impact.get(&"element", &"physical"))
		var label := String(ELEMENT_LABELS.get(element, ""))
		if not label.is_empty():
			text += " " + label
		color = ELEMENT_COLORS.get(element, Color.WHITE)
		if bool(impact.get(&"pincer", false)):
			# 夹击追击伤害：青色（与战场追击标记同色系）+「追击」前缀；
			# 追击友军自身背击时仍会叠「背击」尾标。
			color = Color(0.30, 0.92, 1.0)
			text = "追击 " + text
		if bool(impact.get(&"critical", false)):
			font_size = CRIT_FONT_SIZE
			text = "暴击 " + text
		if bool(impact.get(&"effective", false)):
			text += " 克制"
		if bool(impact.get(&"backstab", false)):
			text += " 背击"
	elif blocked:
		text = "【格挡】"
		color = Color("#96e4ff")
		if impact.get("resisted", false):
			text += " 抵抗"
	elif impact.get("resisted", false):
		text = "抵抗"
	elif impact.has("pushed"):
		text = "命中"
	elif impact.has("condition_label") and (impact.statuses.is_empty() or BuffSystem.CONDITIONS.has(impact.statuses[0].stat)):
		text = "命中"
	elif not (impact.get(&"statuses", []) as Array).is_empty():
		var status: Dictionary = (impact[&"statuses"] as Array)[0]
		text = "%s%+d" % [String(status.get(&"stat", &"")), int(status.get(&"value", 0))]
		color = Color(0.98, 0.84, 0.30)
	else:
		return
	if impact.get("drain", 0) > 0:
		_present_float_text({target_id = impact.source_id, healing = impact.drain})
	if impact.get("damage", 0) > 0 or impact.has("pushed"):
		var details := {pushed = impact.get("pushed", 0)}
		if impact.has("on_hit_status"):
			details.status = impact.on_hit_status
		text += SkillSystem.describe_effects(details)
	if impact.has("condition_label"):
		text += " · " + impact.condition_label
	float_text_requested.emit(unit_id, text, color, font_size)
	if blocked or (impact.get("hit", true) and impact.get("damage", 0) > 0 and impact.get("healing", 0) <= 0):
		if _skip_requested or play_damage(impact, text, _speed):
			return
	if cinematic:
		var sprite := _sprite(unit_id)
		if not _skip_requested and sprite != null and is_instance_valid(_camera):
			hit_feedback.show_text(_camera, sprite, text, color, impact)
		return
	if _float_text_handler.is_valid():
		_float_text_handler.call(unit_id, text, color, font_size)
	else:
		_spawn_float_text(unit_id, text, color, font_size)


## 伤害道具没有出手时间轴，直接复用普通攻击和技能的命中表现。
func play_damage(impact: Dictionary, text: String, speed := 1.0) -> bool:
	var target := _sprite(impact.target_id)
	if target == null or not is_instance_valid(_camera):
		return false
	hit_feedback.play(_camera, target, impact, text, speed, cinematic)
	return true


## 未接场景飘字 handler 时使用内置弹跳标签；接入 handler 后由场景完全接管。
func _spawn_float_text(unit_id: StringName, text: String, color: Color, font_size: int) -> void:
	if _effect_root == null:
		return
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override(&"font_size", font_size)
	label.add_theme_color_override(&"font_color", color)
	label.add_theme_color_override(&"font_outline_color", Color.BLACK)
	label.add_theme_constant_override(&"outline_size", 4)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.position = _screen_position(unit_id) + Vector2(-24.0, -72.0)
	label.scale = Vector2.ONE * 0.65
	_add_effect(label)
	var tween := _effect_tween()
	tween.tween_property(label, "scale", Vector2.ONE * 1.15, 0.08).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(label, "scale", Vector2.ONE, 0.06)
	tween.parallel().tween_property(label, "position:y", label.position.y - 30.0, 0.22)
	tween.parallel().tween_property(label, "modulate:a", 0.0, 0.22)


func _react_to_impact(impact: Dictionary, hitstop: float) -> void:
	var blocked := AttackEventScript.is_blocked(impact)
	if not blocked and impact.get(&"hit", true) and int(impact.get(&"damage", 0)) <= 0:
		return
	var unit_id := StringName(impact.get(&"target_id", &""))
	var sprite := _sprite(unit_id)
	if sprite == null:
		return
	var start := sprite.global_position
	var direction: Vector3 = _impact_world_direction(impact)
	if not impact.get(&"hit", true):
		# 原战场可能把反击与追击合在同一拍，不能打断正在出手或受击的角色。
		if sprite.get_pose() in [CharacterSheet.POSE_ATTACK, CharacterSheet.POSE_HURT, CharacterSheet.POSE_DOWNED]:
			return
		var dodge := _effect_tween()
		if sprite.has_dodge_frames():
			sprite.set_pose(CharacterSheet.POSE_DODGE, -direction)
			dodge.tween_method(sprite.set_dodge_frame, 0.0, 8.0, 0.30)
		else:
			sprite.set_pose(CharacterSheet.POSE_IDLE, -direction)
		# NPC 和坐骑沿用各自立绘，退让后回到原格。只移动表现节点。
		var step := 0.14 if sprite.is_riding() else 0.26
		var retreat := start + direction * step
		dodge.parallel().tween_property(sprite, "global_position", retreat, 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		dodge.parallel().tween_property(sprite, "global_position", start, 0.16).from(retreat).set_delay(0.14).set_trans(Tween.TRANS_SINE)
		return
	# 面向攻击来源，后仰方向与来袭方向一致。
	sprite.set_pose(CharacterSheet.POSE_HURT, -direction)
	var weakness := bool(impact.get(&"weakness", false))
	var tween := _effect_tween()
	if blocked:
		# 迎击时短促后倾再回稳，骑乘时减小位移，避免坐骑滑步。
		var recoil := 0.035 if sprite.is_riding() else 0.075
		tween.tween_property(sprite, "global_position", start + direction * recoil, 0.05)
		tween.tween_interval(0.04)
		tween.tween_property(sprite, "global_position", start, 0.10).set_trans(Tween.TRANS_SINE)
		return
	sprite.hold_hurt_frame((HURT_HOLD_SECONDS + hitstop) / _speed)
	if hitstop > 0.0:
		tween.tween_interval(hitstop)
	if weakness:
		_spawn_shield_crack(unit_id, hitstop)
		if get_node("/root/Settings").battle_shake_flash:
			_flash_border(hitstop)
	if sprite.is_riding():
		tween.tween_interval(0.18)
	else:
		tween.tween_property(sprite, "global_position", start + direction * 0.16, 0.07)
		tween.tween_property(sprite, "global_position", start, 0.11)


func _impact_world_direction(impact: Dictionary) -> Vector3:
	var source := _sprite(StringName(impact.get(&"source_id", &"")))
	var target := _sprite(StringName(impact.get(&"target_id", &"")))
	if source != null and target != null:
		var direction := target.global_position - source.global_position
		direction.y = 0.0
		if direction.length_squared() > 0.0001:
			return direction.normalized()
	var cell: Vector2i = impact.get(&"knockback", Vector2i.ZERO)
	return Vector3(cell.x, 0.0, cell.y).normalized()


func _spawn_shield_crack(unit_id: StringName, hitstop: float) -> void:
	var crack := Line2D.new()
	crack.width = 3.0
	crack.default_color = Color(1.0, 0.94, 0.62)
	crack.antialiased = true
	var at := _screen_position(unit_id)
	var points := PackedVector2Array([
		at + Vector2(-18, -28), at + Vector2(-5, -9), at + Vector2(-13, 4),
		at + Vector2(4, 12), at + Vector2(-2, 30), at + Vector2(18, 8),
	])
	crack.points = points
	_add_effect(crack)
	var tween := _effect_tween()
	tween.tween_interval(hitstop)
	tween.tween_property(crack, "modulate:a", 0.0, 0.20)


func _flash_border(hitstop: float) -> void:
	flash_requested.emit(Color.WHITE, (hitstop + 0.16) / _speed)
	if _border_root == null:
		return
	_border_root.visible = true
	_border_root.modulate.a = 0.85
	var tween := _effect_tween()
	tween.tween_interval(hitstop)
	tween.tween_property(_border_root, "modulate:a", 0.0, 0.16)


## 只负责正交 size 推近；位置由 battle.gd 通过 main/IsoCamera 的 additive 通道统一驱动。
## 普通 Camera3D 与 null 相机同样安全：没有位置写入，也没有伪 camera_kick 信号。
func _camera_push(event: Dictionary, seconds: float) -> void:
	if _camera == null or not is_instance_valid(_camera):
		return
	var zoom_scale := CAMERA_EFFECTIVE_ZOOM_SCALE if event.get(&"weakness", false) else CAMERA_ZOOM_SCALE
	if event.get(&"boss_defeated", false):
		zoom_scale = CAMERA_BOSS_ZOOM_SCALE
	if _camera_state.is_empty():
		_camera_state = {
			&"camera": _camera,
			&"size": _camera.size,
		}
	var tween := _effect_tween()
	tween.tween_property(_camera, "size", _camera.size / zoom_scale, seconds)


func _camera_restore(seconds: float) -> void:
	if _camera_state.is_empty():
		return
	var camera: Camera3D = _camera_state[&"camera"]
	if not is_instance_valid(camera):
		return
	var tween := _effect_tween()
	tween.tween_property(camera, "size", float(_camera_state[&"size"]), seconds)


func _screen_position(unit_id: StringName, height := 0.8) -> Vector2:
	var sprite := _sprite(unit_id)
	if sprite == null:
		return get_viewport().get_visible_rect().size * 0.5
	var point := sprite.global_position + Vector3.UP * height
	if _camera != null and is_instance_valid(_camera) and not _camera.is_position_behind(point):
		return _camera.unproject_position(point)
	return get_viewport().get_visible_rect().size * 0.5


func _add_effect(node: Node) -> void:
	if _effect_root != null:
		_effect_root.add_child(node)


func _finish_play() -> void:
	if not _playing:
		return
	if _active_tween != null and _active_tween.is_valid():
		_active_tween.kill()
	_active_tween = null
	_clear_effects()
	_restore_visuals()
	_restore_camera_immediate()
	_playing = false
	finished.emit(_event, _skipped)


func _clear_effects() -> void:
	for raw_tween in _effect_tweens:
		var tween: Tween = raw_tween
		if tween != null and tween.is_valid():
			tween.kill()
	_effect_tweens.clear()
	if _effect_root != null:
		for child in _effect_root.get_children():
			child.queue_free()
	if _border_root != null:
		_border_root.visible = false
		_border_root.modulate.a = 1.0


func _restore_visuals() -> void:
	for raw_state in _visual_states.values():
		var state: Dictionary = raw_state
		var sprite: UnitSprite3D = state.get(&"sprite")
		# 树外节点（宿主正在销毁）不做姿态恢复——set_pose 会触发相机 unproject 报错。
		if not is_instance_valid(sprite) or not sprite.is_inside_tree():
			continue
		sprite.global_position = state[&"position"]
		sprite.scale = state[&"scale"]
		sprite.set_pose(state.get(&"pose", CharacterSheet.POSE_IDLE), state.get(&"facing_world", Vector3(0.0, 0.0, 1.0)))
		if sprite.portrait != null:
			sprite.portrait.modulate = state[&"modulate"]


func _restore_camera_immediate() -> void:
	if _camera_state.is_empty():
		return
	var camera: Camera3D = _camera_state.get(&"camera")
	if is_instance_valid(camera):
		camera.size = float(_camera_state[&"size"])
	_camera_state.clear()

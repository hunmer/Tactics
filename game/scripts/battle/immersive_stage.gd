## battle/immersive_stage.gd — 独立沉浸战斗舞台（SubViewport 内的演出场景）。
##
## 职责：把一次结算事件(AttackEvent)搬进隔离 World3D 的独立舞台演出——
##   - 参战者 = 出手者 + 主目标 + 每个 impact 的 source/target 去重（含真实夹击友军与反击方）；
##   - 我方和敌方站位读取背景场景的配置（按 faction 固定，不因先手换侧）；
##   - 代理单位 = 真实单位深拷贝；HP 用各自首个作为目标的 impact.hp_before 重建，
##     逐 impact 推进（含死亡），绝不写回真实战斗数据；
##   - 严格按原 impacts 顺序逐次出手：每次 run_strike 一个 impact，
##     反击/连击/追击分别以出手模板（按实际 source 武器）、飘字标签与金色高亮可辨识；
##   - 特效/飘字经舞台内自建的 BattleFx + ActionAnim 实例渲染在舞台视口内，
##     声音经信号回交宿主（BattleSfx），真实战场相机与演出链路完全不被驱动。
##
## 用法：battle.gd 在 battle_ui 内挂 SubViewportContainer，把本场景实例加入容器，
## set_enabled 跟随沉浸开关；should_present 通过后 await present(...)。
##
## 复用说明：出手循环内核直接复用 scripts/battle/action_anim.gd 的
## prepare_event / run_strike / finish_event 事件级 API（同一份视觉时序与模板特效）。
class_name ImmersiveStage
extends SubViewport

const PixelFxPlayerScript = preload("res://scripts/battle/pixel_fx_player.gd")
const SeedResolver = preload("res://scripts/studio/seed_content_resolver.gd")
const CHARGE_SECONDS := 100.0 / 30.0

var _fx_player: Node
var _fx_waiting := false
var enter_transition: Callable
var strike_voice: Callable
var _voice: AudioStreamPlayer

signal presentation_started(event: Dictionary)
signal presentation_finished(event: Dictionary, skipped: bool)
## 每次出手循环开始前发出（pseudo_event.anim 已按实际 source 武器解析）。
signal strike_scheduled(pseudo_event: Dictionary)
## 近战到位后才播放挥击音效。
signal strike_audio(pseudo_event: Dictionary)
signal impact_presented(impact: Dictionary)

## 预览专属收场前等待（可选回调）：设为非空时，present_units 在退出转场
## （_play_exit）之前、单位/站位/地板仍搭在台上（_presenting 为真）期间挂起，
## 供宿主等未播完的命中特效等长尾表现自然播完；回调内自行响应 request_skip、
## cancel、宿主销毁与超时。真实战斗不设置（默认空 Callable），行为零变化。
var before_exit_hook: Callable = Callable()

const ImmersiveStageLayoutScript = preload("res://scripts/battle/immersive_stage_layout.gd")
const BattleBackdropScript = preload("res://scripts/battle/battle_backdrop.gd")
const BattleStageSceneScript = preload("res://scripts/battle/battle_stage_scene.gd")
const ActionAnimScript = preload("res://scripts/battle/action_anim.gd")
const BattleFxScript = preload("res://scripts/battle/battle_fx.gd")
const UnitSpriteScript = preload("res://scripts/iso/unit_sprite.gd")
const IsoCameraScript = preload("res://scripts/iso/isometric_camera_3d.gd")
const IsoProjection = preload("res://scripts/iso/iso_projection_3d.gd")

const CharacterSheet = preload("res://scripts/iso/character_sheet.gd")

## 缺省舞台取景沿用原版对角视角。
## 取景自适应：以参战者脚/头采样点的实际投影为准，内容溢出视口时按比例缩小
## zoom，并复核透视后近侧参战者的边界。
const STAGE_YAW := IsoProjection.CAMERA_YAW
const STAGE_ELEVATION := deg_to_rad(24.0)
const STAGE_ZOOM := 3.6
const STAGE_ZOOM_FIT_FLOOR := 0.75
## 采样余量：横向/纵向视口安全边（像素）与代理身位（世界单位）。
const FRAME_MARGIN_X_PX := 48.0
const FRAME_MARGIN_Y_PX := 56.0
const SPRITE_HALF_WIDTH := 0.35
const HEAD_SAMPLE_HEIGHT := 1.45
## 转场时长（秒，基准速度）；按演出倍速缩短。
const ENTER_FADE := 0.16
const EXIT_FADE := 0.16
const POST_STRIKE_HOLD_MS := 2000
## 转场基准帧率（帧数换算用，与引擎实际帧率无关）。
const TRANSITION_FPS := 60.0
const DEATH_FADE := 0.32

var _camera: Camera3D = null
var _unit_root: Node3D = null
var _floor_root: Node3D = null
var _backdrop: BattleBackdropScript
var _backdrop_scene := 0
var _backdrop_config: Dictionary = {}
var _ui_layer: CanvasLayer = null
var _float_container: Control = null
var _hud: Control
var _critical_portrait: Control
var _critical_aura: Sprite3D
var _charge_sound: AudioStreamPlayer
var _charge_backdrop: Transform2D
var _charge_rest: Vector2
var _letterbox: Control
var _shot_tween: Tween
var _rest_backdrop: Transform2D
var _rest_offset: Vector3
var _fade_rect: ColorRect = null
var _anim: ActionAnim = null
var _fx: Node = null

## 演出状态（真实单位引用仅只读：武器/职业查询）。
var weapon_chapter: Dictionary = {}
var _enabled := false
var _presenting := false
var _skip_requested := false
var _cancelled := false
var _speed := 1.0
var _skipped := false
var _real_units := {}      ## id -> 真实单位 dict（只读）
var _stage_units := {}     ## id -> 代理单位 dict（HP 推进）
var _source_sprites := {}
var _sprites := {}         ## id -> 代理 UnitSprite3D
var _slots := {}           ## id -> {cell, side, facing}
var _death_tweens: Array = []
## 命中帧推进：impact_presented（出手循环的 HIT 帧）时同步推进代理 HP/死亡，
## 出手循环结束后的兜底推进只在信号未发生（被 skip 截断）时补一次，绝不双推。
var _current_impact_index := -1
var _impact_applied := false


func _init() -> void:
	own_world_3d = true
	world_3d = World3D.new()
	## 音频监听不跟随舞台：声音仍由宿主 BattleSfx 在主视口播放。
	audio_listener_enable_3d = false
	render_target_update_mode = SubViewport.UPDATE_ALWAYS


func set_enabled(value: bool) -> void:
	_enabled = value
	if not value and _presenting:
		request_skip()


func is_enabled() -> bool:
	return _enabled


func is_presenting() -> bool:
	return _presenting


## 等待中的宿主侧跳过检测（配合 before_exit_hook 轮询用）。
func is_skip_requested() -> bool:
	return _skip_requested


func set_backdrop_scene(index: int, config: Dictionary = {}) -> void:
	_backdrop_scene = index
	_backdrop_config = config


## 提前装配已选舞台，保留节点供首次演出复用，不创建代理单位或发出演出信号。
func prepare_backdrop() -> void:
	if not _enabled or _presenting:
		return
	_ensure_nodes()
	_backdrop.apply_scene(_backdrop_scene, _backdrop_config, weapon_chapter)
	render_target_update_mode = SubViewport.UPDATE_ONCE


## 仅搭建预览站位。传入的单位数据与正式演出共用代理表现。
func preview_units(ally: Dictionary, enemy: Dictionary) -> void:
	var preview_ally := ally.duplicate()
	var preview_enemy := enemy.duplicate()
	preview_ally[&"id"] = &"preview_ally"
	preview_ally[&"faction"] = &"player"
	preview_enemy[&"id"] = &"preview_enemy"
	preview_enemy[&"faction"] = &"enemy"
	preview_formation({&"preview_ally": preview_ally, &"preview_enemy": preview_enemy})


func preview_formation(units: Dictionary) -> void:
	if _presenting:
		return
	_real_units = units
	_build_stage({}, units.values())
	_fade_rect.color.a = 0.0


## 是否走舞台路径：开关开启、非整体 skip、事件有 impact 且存在可站上舞台的参战者。
func should_present(event: Dictionary, unit_sprites: Dictionary, skipped: bool) -> bool:
	if not _enabled or skipped:
		return false
	if event.get(&"impacts", []).is_empty():
		return false
	var source := {}
	for unit_id in unit_sprites.keys():
		var sprite: Node = unit_sprites[unit_id]
		if sprite != null and is_instance_valid(sprite):
			source[unit_id] = sprite.unit
	return not ImmersiveStageLayoutScript.participants_for(event, source).is_empty()


## 主入口：await 至整场演出结束（含退出淡出）。
func present(event: Dictionary, unit_sprites: Dictionary, anim_speed: float = 1.0, skipped: bool = false) -> void:
	var units := {}
	for unit_id in unit_sprites.keys():
		var sprite: Node = unit_sprites[unit_id]
		if sprite != null and is_instance_valid(sprite):
			units[unit_id] = sprite.unit
	_source_sprites = unit_sprites
	await present_units(event, units, anim_speed, skipped)
	_source_sprites = {}


func present_units(event: Dictionary, units: Dictionary, anim_speed: float = 1.0, skipped: bool = false) -> void:
	if _presenting:
		push_error("ImmersiveStage.present: 上一场演出尚未结束")
		return
	_presenting = true
	if OS.has_feature("web_sample"):
		render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_skip_requested = false
	_skipped = skipped
	_speed = clampf(anim_speed, 0.1, 8.0)
	_real_units = units
	presentation_started.emit(event)
	_build_stage(event)
	if not event.get("impacts", []).is_empty():
		_hud.show_pair(_stage_units, event.impacts[0])
		var skill: bool = event.get(&"kind") == &"skill" or (
			event.get(&"kind") == &"preview" and not event.get("pixel_fx", {}).is_empty())
		if skill and not skipped and not _skip_requested:
			_set_skill_view(true)
		else:
			_hud.show()
	if not skipped and event.has(&"pixel_fx") and not event[&"pixel_fx"].is_empty():
		_anim.pixel_player = _ensure_fx_player()
	if enter_transition.is_valid() and not skipped:
		_fade_rect.color.a = 0.0
		await enter_transition.call(event, _speed)
	else:
		await get_tree().process_frame
		if not is_inside_tree():
			_teardown()
			return
		await _play_enter()
	if _cancelled:
		return
	# 出手序列：严格原 impacts 顺序；每个 impact 一次完整出手循环。
	var impacts: Array = event.get(&"impacts", [])
	if await _anim.prepare_event(event, _speed, skipped):
		for i in range(impacts.size()):
			var impact: Dictionary = impacts[i]
			if _skip_requested:
				_apply_impact_state(impact)
				continue
			_current_impact_index = i
			_impact_applied = false
			var pseudo := _build_strike_event(event, impact, i)
			var striker: UnitSprite3D = _sprites.get(pseudo[&"attacker_id"])
			if is_instance_valid(striker):
				striker.set_hovered(not _anim.cinematic)
				if striker.has_weapon_audio():
					pseudo[&"weapon_audio"] = true
			_hud.show_pair(_stage_units, impact)
			_hud.announce(pseudo, not _anim.cinematic)
			strike_scheduled.emit(pseudo)
			# 物理技能可共用斩击特效，远程施放者仍留在自己的站位。
			var slash := ActionAnimScript.template_for(pseudo) == &"slash"
			var hold_position: bool = pseudo.kind == &"skill" and is_instance_valid(striker) \
				and WeaponData.unit_weapon(striker.unit).get(&"type") in [&"bow", &"anima", &"dark", &"staff"]
			var approach: bool = slash and not hold_position and is_instance_valid(striker) \
				and not striker.uses_bow() and not striker.uses_staff()
			var follow := Callable()
			# 远程群攻只拍一次特写，近战每次接敌后都随角色退回原位。
			if _anim.cinematic and is_instance_valid(striker) and (approach or i == 0 or impacts[i - 1].source_id != impact.source_id):
				follow = await _focus_caster(striker, approach)
			# 等行动卡滑入后再起手。跳过时 reset 会终止动画，不等待被杀掉的 Tween 信号。
			while not _skip_requested and not _cancelled and _hud.is_announcing():
				await get_tree().process_frame
			if _cancelled:
				return
			if _skip_requested:
				_apply_impact_state(impact)
				continue
			var charge := Callable()
			if _is_critical_strike(pseudo):
				charge = _play_critical_aura.bind(striker)
				_critical_portrait.play(_stage_units[pseudo.attacker_id], _anim.cinematic, _speed)
			elif not slash:
				strike_audio.emit(pseudo)
			await _anim.run_strike(pseudo, approach, hold_position, follow, charge)
			_current_impact_index = -1
			if not is_inside_tree():
				_teardown()
				return
			# 兜底：HIT 帧信号被 skip 截断（未发生）时才补推，绝不双推。
			if not _impact_applied:
				_apply_impact_state(impact)
			if _anim.is_playing():
				for participant_key in [&"source_id", &"target_id"]:
					var unit_id := StringName(impact.get(participant_key, &""))
					var sprite: UnitSprite3D = _sprites.get(unit_id)
					if is_instance_valid(sprite) and not bool(sprite.unit.get(&"isDead", false)):
						sprite.set_pose(CharacterSheet.POSE_IDLE, _slots[unit_id][&"facing"])
				var end_skill := _anim.cinematic and i == impacts.size() - 1
				if impact.get("died", false) and not _cancelled and not _skip_requested:
					await _fade_defeated_target(impact.target_id, end_skill)
				else:
					await _hold_after_strike(null, end_skill)
			if is_instance_valid(striker):
				striker.set_hovered(false)
			if _cancelled:
				return
			if not _anim.is_playing():
				break
		_anim.finish_event()
		# finish_event 会恢复参战者演出前视觉（含倒地姿态），死亡终态在此重放。
		_reassert_deaths()
	if _cancelled:
		return
	if not before_exit_hook.is_null():
		await before_exit_hook.call()
		if _cancelled:
			return
	await _play_exit()
	if _cancelled:
		return
	var was_skipped := _skip_requested or skipped
	presentation_finished.emit(event, was_skipped)
	_teardown()


## 整体跳过请求（宿主 skip 输入）：当前出手立即收尾，剩余 impact 只推进状态不再演出。
func request_skip() -> void:
	_clear_critical_aura()
	_set_skill_view(false)
	if is_instance_valid(_voice):
		_voice.stop()
	if is_instance_valid(_critical_portrait):
		_critical_portrait.reset()
	if is_instance_valid(_hud):
		_hud.reset()
	_skip_requested = true
	if is_instance_valid(_fx_player):
		_fx_player.clear()
	if is_instance_valid(_anim):
		_anim.skip()


## 强制中止（宿主 _exit_tree）：立即清理，present 协程的后续 await 检查
## _cancelled 后直接返回——不补发 presentation_finished（宿主本身正在退出树）。
func cancel() -> void:
	_cancelled = true
	_skip_requested = true
	if _anim != null and is_instance_valid(_anim) and _anim.is_playing():
		_anim.skip()
		_anim.finish_event()
	_teardown()


func _exit_tree() -> void:
	_cancelled = true
	_teardown()


## ————— 舞台搭建 —————


## 搭建代理单位/站位/地板。代理 = 真实单位深拷贝，不写回。
func _build_stage(event: Dictionary, participants: Array = []) -> void:
	_ensure_nodes()
	_teardown_dynamic()
	var scene := _backdrop.apply_scene(_backdrop_scene, _backdrop_config, weapon_chapter)
	var show_floor := scene == null or scene.use_stage_floor
	var align_side_facing := scene != null and scene.align_side_facing
	if participants.is_empty():
		participants = ImmersiveStageLayoutScript.participants_for(event, _real_units)
	if scene == null:
		_slots = ImmersiveStageLayoutScript.build_slots(event, participants)
	else:
		_slots = ImmersiveStageLayoutScript.build_slots(
			event, participants, scene.ally_cells, scene.enemy_cells, align_side_facing
		)
	_center_camera(scene)
	var participants_units := {}
	for unit in participants:
		participants_units[unit[&"id"]] = unit
	var hp_map: Dictionary = ImmersiveStageLayoutScript.initial_hp_map(event, participants_units)
	for unit_id in _slots.keys():
		var real_unit: Dictionary = participants_units[unit_id]
		var slot: Dictionary = _slots[unit_id]
		var proxy: Dictionary = real_unit.duplicate(true)
		proxy[&"hp"] = int(hp_map[unit_id][&"hp"])
		proxy[&"isDead"] = false
		proxy[&"hasActed"] = false
		proxy[&"position"] = slot[&"cell"]
		_stage_units[unit_id] = proxy
		var sprite: UnitSprite3D = UnitSpriteScript.new()
		_unit_root.add_child(sprite)
		var visual_facing: Vector3 = slot[&"facing"] if align_side_facing else Vector3.ZERO
		var original: UnitSprite3D = _source_sprites.get(unit_id)
		if is_instance_valid(original):
			sprite.copy_battle_visual(original)
		sprite.setup_stage(proxy, _camera, visual_facing, weapon_chapter)
		sprite.set_facing_world(slot[&"facing"])
		_sprites[unit_id] = sprite
		if show_floor:
			_spawn_floor_slot(slot)
	if show_floor:
		_spawn_floor_backdrop()
	_fx.setup(
		{&"units": _stage_units},
		_sprites,
		Callable(self, "_cell_to_screen"),
		Callable(self, "_get_float_container")
	)


func _ensure_nodes() -> void:
	if _camera != null and is_instance_valid(_camera):
		return
	var camera_node := Node3D.new()
	camera_node.name = "StageCameraRig"
	add_child(camera_node)
	_camera = Camera3D.new()
	_camera.set_script(IsoCameraScript)
	camera_node.add_child(_camera)
	_unit_root = Node3D.new()
	_unit_root.name = "StageUnits"
	add_child(_unit_root)
	_floor_root = Node3D.new()
	_floor_root.name = "StageFloor"
	add_child(_floor_root)
	var stage_environment := WorldEnvironment.new()
	stage_environment.environment = Environment.new()
	add_child(stage_environment)
	_backdrop = BattleBackdropScript.new()
	_backdrop.name = "StageBackdrop"
	add_child(_backdrop)
	_backdrop.setup(stage_environment.environment)
	_ui_layer = CanvasLayer.new()
	_ui_layer.name = "StageUI"
	_ui_layer.layer = 11  # 舞台转场覆盖受击数字。
	add_child(_ui_layer)
	_critical_portrait = preload("res://ui/layouts/critical_portrait.tscn").instantiate()
	_ui_layer.add_child(_critical_portrait)
	_charge_sound = AudioStreamPlayer.new()
	_charge_sound.bus = &"Effects"
	_charge_sound.stream = SeedResolver.load_audio("res://assets/audio/sfx/combat/sfx_critical_charge.ogg")
	add_child(_charge_sound)
	_hud = preload("res://ui/layouts/immersive_hud.tscn").instantiate()
	_ui_layer.add_child(_hud)
	_float_container = Control.new()
	_float_container.name = "StageFloats"
	_float_container.set_anchors_preset(Control.PRESET_FULL_RECT)
	_float_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui_layer.add_child(_float_container)
	_letterbox = preload("res://ui/layouts/town_letterbox.tscn").instantiate()
	_ui_layer.add_child(_letterbox)
	_letterbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_letterbox.hide()
	_fade_rect = ColorRect.new()
	_fade_rect.name = "StageFade"
	_fade_rect.color = Color(0.02, 0.02, 0.04, 1.0)
	_fade_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui_layer.add_child(_fade_rect)
	_anim = ActionAnimScript.new()
	_anim.name = "StageActionAnim"
	add_child(_anim)
	_anim.setup(_sprites, _camera, Callable(self, "_on_float_text"))
	_anim.phase_started.connect(func(phase, strike):
		if phase == ActionAnimScript.PHASE_WINDUP and not _skip_requested and strike_voice.is_valid():
			_voice = strike_voice.call(strike)
		if phase == ActionAnimScript.PHASE_STRIKE:
			_hud.finish_announcement()
			if ActionAnimScript.template_for(strike) == &"slash" or _is_critical_strike(strike):
				strike_audio.emit(strike))
	_anim.impact_presented.connect(_on_impact_presented)
	_fx = BattleFxScript.new()
	_fx.name = "StageBattleFx"
	add_child(_fx)


func _is_critical_strike(strike: Dictionary) -> bool:
	var hit: Dictionary = strike.impacts[0]
	return hit.get("critical", false) and hit.get("hit", true) and hit.get("damage", 0) > 0


func _play_critical_aura(tween: Tween, actor: UnitSprite3D) -> void:
	_clear_critical_aura()
	var aura := Sprite3D.new()
	_critical_aura = aura
	aura.texture = preload("res://assets/fx/critical_aura/przemiana-w-blekitna-aure.png")
	aura.hframes = 9
	aura.vframes = 14
	# PixelFX 单帧 320×180，脚底在 (60, 150)，气焰中心的人形约高 50 像素。
	aura.offset = Vector2(100, 60)
	aura.pixel_size = actor.visible_body_height() / (50.0 * actor.scale.y)
	aura.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	aura.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	aura.shaded = false
	aura.render_priority = -1
	actor.add_child(aura)
	# 原速播放第 10–109 帧，抵达透明帧后才进入接敌阶段。
	aura.frame = 10
	tween.tween_property(aura, "frame", 110, CHARGE_SECONDS)
	if _charge_sound.stream != null:
		# 起手给暴击语音留出空间，随后抬高气流声。
		_charge_sound.volume_db = -9.0
		_charge_sound.pitch_scale = _speed
		_charge_sound.play()
		tween.parallel().tween_property(_charge_sound, "volume_db", -3.0, 0.6).set_delay(1.0)
	_charge_rest = Vector2(_camera.h_offset, _camera.v_offset)
	_charge_backdrop = _backdrop.transform
	if get_node("/root/Settings").battle_shake_flash:
		tween.parallel().tween_method(_shake_charge, 0.0, 1.0, CHARGE_SECONDS)
	tween.tween_callback(_clear_critical_aura)


func _shake_charge(t: float) -> void:
	if not is_instance_valid(_critical_aura):
		return
	# 气流增强时加重震动，冲锋前收稳。倍速时限制频率，避免快速闪跳。
	var strength := smoothstep(0.0, 0.06, t) * (1.0 - smoothstep(0.90, 1.0, t))
	var phase := TAU * (23.0 * t + 6.0 * t * t) / maxf(_speed, 1.0)
	var wave := Vector2(sin(phase) + 0.32 * sin(phase * 1.71), 0.85 * cos(phase * 1.23))
	var shift := wave * strength * lerpf(0.002, 0.007, t)
	var span := _camera.size / _charge_backdrop.get_scale().x
	_camera.h_offset = _charge_rest.x - shift.x * span
	_camera.v_offset = _charge_rest.y + shift.y * span
	# 底图在独立画布上，同向移动并略放大遮住边缘，立绘和黑条保持稳定。
	var view := get_visible_rect().size
	var margin := strength * 0.016
	var offset := shift * view.y - view * margin * 0.5
	_backdrop.transform = Transform2D(0.0, Vector2.ONE * (1.0 + margin), 0.0, offset) * _charge_backdrop


func _clear_critical_aura() -> void:
	if is_instance_valid(_critical_aura):
		_charge_sound.stop()
		_camera.h_offset = _charge_rest.x
		_camera.v_offset = _charge_rest.y
		_backdrop.transform = _charge_backdrop
		_critical_aura.hide()
		_critical_aura.queue_free()
		_critical_aura = null


func _teardown_dynamic() -> void:
	_clear_critical_aura()
	_set_skill_view(false)
	if is_instance_valid(_critical_portrait):
		_critical_portrait.reset()
	if is_instance_valid(_hud):
		_hud.reset()
	if is_instance_valid(_anim):
		_anim.hit_feedback.clear()
	for tween in _death_tweens:
		if tween != null and tween.is_valid():
			tween.kill()
	_death_tweens.clear()
	for sprite in _sprites.values():
		if sprite != null and is_instance_valid(sprite):
			sprite.queue_free()
	_sprites.clear()
	_stage_units.clear()
	_slots.clear()
	# 舞台从未搭建（沉浸演出关闭、从未 present）时 _floor_root 仍为 null：
	# 宿主 cancel()/退出树仍会走到这里，只保护地板遍历，其余清理保持幂等。
	if _floor_root != null and is_instance_valid(_floor_root):
		for child in _floor_root.get_children():
			child.queue_free()


func _teardown() -> void:
	if OS.has_feature("web_sample"):
		render_target_update_mode = SubViewport.UPDATE_DISABLED
	if is_instance_valid(_voice):
		_voice.stop()
		_voice = null
	if is_instance_valid(_fx_player):
		_fx_player.clear()
	_teardown_dynamic()
	_presenting = false
	_current_impact_index = -1
	_impact_applied = false


## ————— 演出流程 —————


func _set_skill_view(active: bool) -> void:
	if not is_instance_valid(_anim) or _anim.cinematic == active:
		return
	_anim.cinematic = active
	if active:
		_rest_backdrop = _backdrop.transform
		_rest_offset = _camera.presentation_offset
		_set_bars(0.0)
	else:
		if _shot_tween != null and _shot_tween.is_valid():
			_shot_tween.kill()
		_backdrop.transform = _rest_backdrop
		_camera.presentation_offset = _rest_offset
		_camera.call("frame_perspective")
		_set_bars(0.0)
	_letterbox.visible = active
	_hud.visible = not active
	for sprite: UnitSprite3D in _sprites.values():
		sprite.set_persistent_bar_visible(not active)
		sprite.get_node("StatusBadges").visible = not active


func _set_bars(height: float) -> void:
	_anim.hit_feedback.top_inset = height * get_visible_rect().size.y
	_letterbox.get_node("Top").anchor_bottom = height
	_letterbox.get_node("Bottom").anchor_top = 1.0 - height


func _focus_caster(caster: UnitSprite3D, approach: bool) -> Callable:
	# 保持视角和焦距，沿纵深移近施法者。立绘面向镜头，按它的实际像高取景。
	var view := get_visible_rect().size
	var body := _camera.global_basis.y * caster.visible_body_height()
	var origin := caster.global_position
	var center := origin + body * 0.5
	var start := _camera.unproject_position(center)
	var pixels := 2.0 * absf(_camera.unproject_position(caster.global_position).y - start.y)
	# 近战构图同时容纳目标和头顶伤害数字。
	var fill := 0.38 if approach else 0.56
	var magnification := clampf(view.y * fill / maxf(pixels, 1.0), 1.0, 4.25)
	var framing := view * Vector2(0.36 if start.x < view.x * 0.5 else 0.64, 0.57 if approach else 0.5)
	var depth := -_camera.to_local(center).z
	var travel := center - _camera.project_position(framing, depth / magnification)
	var frame := func(weight: float):
		if not _anim.cinematic or _cancelled or _skip_requested:
			return
		if is_zero_approx(weight):
			_camera.presentation_offset = _rest_offset
			_backdrop.transform = _rest_backdrop
			return
		var factor := lerpf(1.0, magnification, weight)
		var movement := caster.global_position - origin
		_camera.presentation_offset = _rest_offset + travel * (weight * magnification / factor) + movement
		# 舞台底图和环境特效在独立 CanvasLayer，按同一透视平面跟随镜头，边缘不露底。
		var offset := (_camera.unproject_position(center) - start * factor).clamp(view * (1.0 - factor), Vector2.ZERO)
		_backdrop.transform = Transform2D(0.0, Vector2.ONE * factor, 0.0, offset) * _rest_backdrop
	_shot_tween = create_tween().set_speed_scale(_speed)
	_shot_tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_shot_tween.tween_method(frame, 0.0, 1.0, 0.52)
	_shot_tween.parallel().tween_method(_set_bars, _letterbox.get_node("Top").anchor_bottom, 0.16, 0.28)
	_shot_tween.tween_interval(0.36)
	if not approach:
		_shot_tween.tween_method(frame, 1.0, 0.0, 0.42)
	while _shot_tween.is_valid() and not _skip_requested and not _cancelled:
		await get_tree().process_frame
	return frame if approach else Callable()


## 每次出手至少停留原有时长，再等本次图集和粒子自然结束。播放器按素材时长兜底。
func _hold_after_strike(fall: Tween = null, end_skill := false) -> void:
	var until := Time.get_ticks_msec() + POST_STRIKE_HOLD_MS
	while not _skip_requested and not _cancelled:
		_fx_waiting = is_instance_valid(_fx_player) and _fx_player.active_count() > 0
		# 利用最后一击的停留时间收起黑条，留出查看结算后血量的时间。
		if end_skill and not _fx_waiting and _anim.cinematic:
			_shot_tween = create_tween().set_speed_scale(_speed)
			_shot_tween.tween_method(_set_bars, 0.16, 0.0, 0.28).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
			while _shot_tween.is_valid() and not _cancelled and not _skip_requested:
				await get_tree().process_frame
			_set_skill_view(false)
			until = maxi(until, Time.get_ticks_msec() + int(450 / _speed))
		if not _fx_waiting and Time.get_ticks_msec() >= until and (fall == null or not fall.is_valid()):
			break
		await get_tree().process_frame
	_fx_waiting = false


## 进入/退出转场：逐帧步进，时长随演出倍速缩短（speed=8 时约 1 帧），
## skip/取消（_cancelled）立即跳出，不挂任何 await 补等待。
func _play_enter() -> void:
	if _fade_rect == null or not is_instance_valid(_fade_rect):
		return
	_fade_rect.color.a = 1.0
	var frames := maxi(1, int(round(ENTER_FADE * TRANSITION_FPS / _speed)))
	for i in range(frames):
		if _cancelled or not is_inside_tree():
			_fade_rect.color.a = 0.0
			return
		await get_tree().process_frame
		_fade_rect.color.a = 1.0 - float(i + 1) / float(frames)
	_fade_rect.color.a = 0.0


func _play_exit() -> void:
	if _fade_rect == null or not is_instance_valid(_fade_rect):
		return
	_fade_rect.color.a = 0.0
	var frames := maxi(1, int(round(EXIT_FADE * TRANSITION_FPS / _speed)))
	for i in range(frames):
		if _cancelled or not is_inside_tree():
			_fade_rect.color.a = 1.0
			return
		await get_tree().process_frame
		_fade_rect.color.a = float(i + 1) / float(frames)
	_fade_rect.color.a = 1.0


## 逐 impact 出手事件：anim 按实际 source 武器解析（反击/追击不再冒用主出手者模板）。
func _build_strike_event(event: Dictionary, impact: Dictionary, index: int) -> Dictionary:
	var source_id := StringName(impact.get(&"source_id", &""))
	var source: Dictionary = _stage_units.get(source_id, {})
	var pseudo := {
		&"version": 1,
		&"kind": StringName(event.get(&"kind", &"normal")),
		&"skill_id": event.get(&"skill_id", &""),
		&"skill_name": event.get(&"skill_name", ""),
		&"attacker_id": source_id,
		&"primary_target_id": StringName(impact.get(&"target_id", &"")),
		&"anim": ImmersiveStageLayoutScript.strike_anim_for(event, source),
		&"element": StringName(impact.get(&"element", &"physical")),
		&"impacts": [impact.duplicate(true)],
		&"hitstop": float(impact.get(&"hitstop", 0.0)),
		&"boss_defeated": bool(impact.get(&"boss_defeated", false)),
		&"weakness": bool(impact.get(&"weakness", false)),
		&"double_attack": false,
		&"statuses": impact.get(&"statuses", []).duplicate(true),
	}
	var label: String = ImmersiveStageLayoutScript.strike_label(event, index, impact)
	if label != "":
		pseudo[&"_stage_label"] = label
	return pseudo


## 逐 impact 状态推进：HP/死亡以 impact 权威值回写代理（命中帧或 skip 兜底各一次）。
func _apply_impact_state(impact: Dictionary) -> void:
	var target_id := StringName(impact.get(&"target_id", &""))
	if not _stage_units.has(target_id):
		return
	if impact.has("source_hp_after") and _stage_units.has(impact.source_id):
		_stage_units[impact.source_id].hp = impact.source_hp_after
		var source_sprite: UnitSprite3D = _sprites.get(impact.source_id)
		if is_instance_valid(source_sprite):
			source_sprite._refresh_hp_bar()
	var proxy: Dictionary = _stage_units[target_id]
	proxy[&"hp"] = int(impact.get(&"hp_after", proxy.get(&"hp", 0)))
	var died := bool(impact.get(&"died", false))
	if died:
		# 数据态立即落地（演出读的是权威值）；视觉隐藏等渐隐结束。
		proxy[&"isDead"] = true
	var sprite: UnitSprite3D = _sprites.get(target_id)
	if sprite == null or not is_instance_valid(sprite):
		return
	if died and not _skip_requested:
		# 命中时只刷新血条。特效和尾粒子仍需要可见的目标作为锚点。
		sprite._refresh_hp_bar()
	else:
		sprite.update_state()


func _fade_defeated_target(target_id: StringName, end_skill := false) -> void:
	var sprite: UnitSprite3D = _sprites.get(target_id)
	# 骑兵在命中后的特效停留期间倒地，保留末帧直到特效结束。
	var fall: Tween
	if is_instance_valid(sprite) and sprite.is_riding():
		sprite.set_pose(CharacterSheet.POSE_DOWNED)
		fall = sprite.create_tween()
		_death_tweens.append(fall)
		sprite.tween_mount_fall(fall, _speed)
	await _hold_after_strike(fall, end_skill)
	if fall != null:
		if fall.is_valid():
			fall.kill()
		_death_tweens.erase(fall)
	if _cancelled or _skip_requested or not is_instance_valid(sprite):
		return
	if fall == null:
		sprite.set_pose(CharacterSheet.POSE_DOWNED)
	var tween := sprite.create_tween()
	_death_tweens.append(tween)
	tween.tween_method(sprite.fade_alpha, 1.0, 0.0, DEATH_FADE / _speed)
	while tween.is_valid() and not _skip_requested and not _cancelled and is_inside_tree():
		await get_tree().process_frame
	if tween.is_valid():
		tween.kill()
	_death_tweens.erase(tween)
	if is_instance_valid(sprite):
		sprite.update_state()


## 出手循环收尾后重放死亡终态：finish_event/_restore_visuals 会把参战者
## 恢复到演出前视觉（含倒地姿态被还原、alpha 被复原），死亡单位须重新落地。
func _reassert_deaths() -> void:
	for unit_id in _stage_units.keys():
		var proxy: Dictionary = _stage_units[unit_id]
		if not bool(proxy.get(&"isDead", false)):
			continue
		var sprite: UnitSprite3D = _sprites.get(unit_id)
		if sprite == null or not is_instance_valid(sprite):
			continue
		sprite.set_pose(CharacterSheet.POSE_DOWNED)
		sprite.update_state()


## ————— 回交/坐标 —————


func _on_float_text(unit_id: StringName, text: String, color: Color, font_size: int) -> void:
	if _fx != null:
		_fx.spawn_action_float_text(unit_id, text, color, font_size)


## HIT 帧回调：先推进代理 HP/死亡（飘字读到的是受击后血条），
## 再回交宿主（音效/外部断言）。同一 impact 只推进一次。
func _on_impact_presented(impact: Dictionary) -> void:
	if _current_impact_index >= 0 and not _impact_applied:
		_apply_impact_state(impact)
		_hud.show_pair(_stage_units, impact)
		_impact_applied = true
		_critical_portrait.finish(_speed)
		if _anim.cinematic:
			var strength := 0.008 if impact.get("critical", false) else 0.005
			_anim.hit_feedback.shake(_camera, _camera.size * strength, _speed)
	impact_presented.emit(impact)


func _get_float_container() -> Control:
	return _float_container


func _cell_to_screen(x: int, y: int) -> Vector2:
	if _camera == null:
		return Vector2.ZERO
	return _camera.unproject_position(IsoProjection.grid_to_world(Vector2i(x, y), 0.0) + Vector3(0.0, 0.5, 0.0))


## 参战单位在舞台视口的脚底锚点（像素）：代理精灵真实 global_position（脚底原点），
## 代理缺失时回退到站位格地面（grid_to_world(cell, 0.0)），不再上抬半身。
## 只读查询，供预览技能特效等外部表现层把图集 pivot 对齐角色脚底；不影响演出状态与结算。
## 飘字走 BattleFx.spawn_action_float_text 独立链路，不受本函数影响。
## 无槽位 / 相机无效 / 点在相机后方返回 Vector2(-1,-1)。
func unit_anchor_screen(unit_id: StringName) -> Vector2:
	var point := Vector3.ZERO
	var sprite: UnitSprite3D = _sprites.get(unit_id)
	if sprite != null and is_instance_valid(sprite):
		point = sprite.global_position
	else:
		var slot: Dictionary = _slots.get(unit_id, {})
		if slot.is_empty():
			return Vector2(-1.0, -1.0)
		point = IsoProjection.grid_to_world(slot[&"cell"], 0.0)
	if _camera == null or not is_instance_valid(_camera):
		return Vector2(-1.0, -1.0)
	if _camera.is_position_behind(point):
		return Vector2(-1.0, -1.0)
	return _camera.unproject_position(point)


## 参战单位可见身高在舞台视口的像素高度：脚底到可见头顶（排除头顶血条间隙），
## 经舞台相机实际投影（含远近/zoom/视口尺寸），随体型与镜头实时变化。
## 只读查询，供表现层按 64px 参考人物身高等比缩放特效（scale = 本值 / 64）。
## 单位缺失 / 相机无效 / 点在相机后方返回 -1.0，调用方自行回退（如 scale=1）。
func unit_visual_height_screen(unit_id: StringName) -> float:
	return PixelFxPlayerScript.projected_height(_sprites.get(unit_id), _camera)


## ————— 视觉装配 —————


## 焦点水平位置取全部站位的包围盒中心，高度和观察角度由舞台配置。
## 先按基准 zoom 放好相机，再把每个参战者脚/头采样点经实际投影比对视口安全框，
## 透视下按实际溢出量调整距离，避免近侧单位出框。
func _center_camera(scene: BattleStageSceneScript) -> void:
	var script: Object = _camera
	var yaw := STAGE_YAW if scene == null else deg_to_rad(scene.camera_yaw_degrees)
	var elevation := STAGE_ELEVATION if scene == null else deg_to_rad(scene.camera_elevation_degrees)
	script.yaw_radians = yaw
	script.target_yaw_radians = yaw
	script.elevation_radians = elevation
	script.target_elevation_radians = elevation
	script.presentation_distance = IsoCameraScript.CAMERA_DISTANCE
	var min_v := Vector3.INF
	var max_v := -Vector3.INF
	for slot in _slots.values():
		var world := IsoProjection.grid_to_world(slot[&"cell"], 0.0)
		min_v = min_v.min(world - Vector3(SPRITE_HALF_WIDTH, 0.0, SPRITE_HALF_WIDTH))
		max_v = max_v.max(world + Vector3(SPRITE_HALF_WIDTH, 0.0, SPRITE_HALF_WIDTH))
	var focus := Vector3.ZERO
	if min_v.x <= max_v.x:
		focus = Vector3((min_v.x + max_v.x) * 0.5, 0.0, (min_v.z + max_v.z) * 0.5)
	if scene != null:
		focus.y = scene.camera_focus_height
	script.focus_position = focus
	script.zoom = STAGE_ZOOM
	for attempt in 4:
		script.presentation_distance = maxf(_camera.size / (2.0 * tan(deg_to_rad(14.0))), focus.distance_to(max_v) + 1.0)
		script.frame_perspective()
		var overflow := _projected_overflow()
		if overflow <= 1.0 or attempt == 3:
			break
		script.zoom = maxf(STAGE_ZOOM_FIT_FLOOR, script.zoom / overflow)


func _process(_delta: float) -> void:
	if is_instance_valid(_camera) and _camera.projection == Camera3D.PROJECTION_PERSPECTIVE:
		_camera.call("frame_perspective")


## 采样点实际投影相对视口安全框的溢出倍率（1.0 = 恰好贴合）。
## 采样：每个站位的四向脚点（含身位半宽）+ 头顶点（立绘+血条高度）。
func _projected_overflow() -> float:
	var rect: Rect2 = get_visible_rect()
	var half_w := rect.size.x * 0.5 - FRAME_MARGIN_X_PX
	var half_h := rect.size.y * 0.5 - FRAME_MARGIN_Y_PX
	if half_w <= 1.0 or half_h <= 1.0:
		return 1.0
	var worst := 1.0
	for slot in _slots.values():
		var ground := IsoProjection.grid_to_world(slot[&"cell"], 0.0)
		for offset in _framing_samples():
			var screen: Vector2 = _camera.unproject_position(ground + offset)
			worst = maxf(worst, absf(screen.x - rect.size.x * 0.5) / half_w)
			worst = maxf(worst, absf(screen.y - rect.size.y * 0.5) / half_h)
	return worst


func _framing_samples() -> Array:
	return [
		Vector3(SPRITE_HALF_WIDTH, 0.05, 0.0),
		Vector3(-SPRITE_HALF_WIDTH, 0.05, 0.0),
		Vector3(0.0, 0.05, SPRITE_HALF_WIDTH),
		Vector3(0.0, 0.05, -SPRITE_HALF_WIDTH),
		Vector3(0.0, HEAD_SAMPLE_HEIGHT, 0.0),
	]


func _spawn_floor_backdrop() -> void:
	var mesh := PlaneMesh.new()
	mesh.size = Vector2(30.0, 30.0)
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.position = Vector3(0.0, -0.02, 0.0)
	instance.material_override = _flat_material(Color(0.07, 0.08, 0.11))
	_floor_root.add_child(instance)


func _spawn_floor_slot(slot: Dictionary) -> void:
	var mesh := PlaneMesh.new()
	mesh.size = Vector2(0.62, 0.62)
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	var world := IsoProjection.grid_to_world(slot[&"cell"], 0.0)
	instance.position = Vector3(world.x, 0.001, world.z)
	var tint := Color(0.16, 0.22, 0.30) if slot[&"side"] == ImmersiveStageLayoutScript.SIDE_ALLY else Color(0.30, 0.16, 0.16)
	instance.material_override = _flat_material(tint)
	_floor_root.add_child(instance)


func _flat_material(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = color
	return material

## 独立预览也可在静态站位上单独播放。
func play_pixel_fx(impact: Dictionary, atlas: Dictionary, show_text := Callable()) -> bool:
	return _ensure_fx_player().play_impact(impact, atlas, show_text)


## 播放器挂在舞台 SubViewport 内、_teardown 动态清场范围之外：跨场存活可重复播放。
func _ensure_fx_player() -> Node:
	if _fx_player != null and is_instance_valid(_fx_player):
		return _fx_player
	_fx_player = PixelFxPlayerScript.new()
	_fx_player.name = "StagePixelFxPlayer"
	_fx_player.setup(_sprites, _camera)
	add_child(_fx_player)
	return _fx_player

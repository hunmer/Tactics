## 行动演出：消费 BattleActionResolver 的结果，不重新计算命中、伤害和奖励。
## 场景负责输入状态、剧情和胜负。演出期间先播事件，再刷新单位、移除死者并展示奖励。
extends Node

signal player_defeated(unit: Dictionary)
signal item_used(unit: Dictionary, throwable: bool)
signal item_damage_presented(hp_deltas: Array)

const GrenadeFx := preload("res://scripts/battle/grenade_fx.gd")
const StarFx := preload("res://scripts/battle/star_skill_fx.gd")
const IsoProjection = preload("res://scripts/iso/iso_projection_3d.gd")

var _unit_sprites: Dictionary
var _anim: ActionAnim
var _stage: ImmersiveStage
var _fx: BattleFx
var _result_stage: BattleResultStage
var _level_up: BattleLevelUpPresentation
var _renderer: Node2D
var _grid: GridSystem
var _cell_to_screen: Callable
var _pixel_library: Dictionary = {}
var _skill_atlases: Dictionary = {}
var _star_sounds: Dictionary = {}
var _death_atlas: Dictionary = {}


func setup(sprites: Dictionary, anim: ActionAnim, stage: ImmersiveStage, fx: BattleFx,
		result_stage: BattleResultStage, level_up: BattleLevelUpPresentation,
		renderer: Node2D, grid: GridSystem, cell_to_screen: Callable) -> void:
	_unit_sprites = sprites
	_anim = anim
	_stage = stage
	_fx = fx
	_result_stage = result_stage
	_level_up = level_up
	_renderer = renderer
	_grid = grid
	_cell_to_screen = cell_to_screen
	# 仅源码工程可读内置特效库。只为在场单位准备对应图集，随战场释放。
	if not PixelEffectLibrary.builtin_library_path().is_empty():
		for unit: Dictionary in grid.units.values():
			for id: StringName in unit.get("skills", []):
				skill_atlas(id)


func present_attack(attacker: Dictionary, defender: Dictionary, outcome: Dictionary, options: Dictionary) -> void:
	var event: Dictionary = outcome.combat.get(&"attack_event", {})
	var staged := await _play_event(event, options)
	if not is_inside_tree():
		return
	_refresh(attacker)
	_refresh(defender)
	await _finish_attack_deaths(outcome.deaths, staged, options)
	if not is_inside_tree():
		return
	if not attacker.get("isDead", false):
		_refresh(attacker)
	await present_rewards(outcome.exp_unit, outcome, options)


func present_skill(caster: Dictionary, targets: Array, skill_id: StringName, center: Vector2i,
		outcome: Dictionary, options: Dictionary) -> void:
	for victim in outcome.deaths:
		var sprite: UnitSprite3D = _unit_sprites.get(victim.id)
		if is_instance_valid(sprite):
			sprite.hold_death_visual = true
	var event: Dictionary = outcome.skill.get(&"attack_event", {})
	var staged := false
	if not event.is_empty():
		var impacts: Array = event.get(&"impacts", [])
		var self_only := impacts.all(func(impact: Dictionary) -> bool:
			return impact[&"target_id"] == caster.id)
		if not options.skip:
			var atlas := skill_atlas(skill_id)
			if atlas.get("ok", false):
				event = event.duplicate()
				event[&"pixel_fx"] = atlas
				if atlas.has("script_fx") and impacts.size() > 1:
					event.impacts = _script_impacts(impacts)
		# 选格技能共享一次地图演出，自身技能也留在地图上。
		if center.x >= 0:
			event = event.duplicate()
			event[&"area_world"] = _world_position(center)
			event[&"area_cell"] = center
		staged = await _play_event(event, options, center.x < 0 and not self_only, impacts)
		if not is_inside_tree():
			return
		if not options.skip:
			await _slide_targets(impacts, options.anim_speed)
			if not is_inside_tree():
				return
	_refresh(caster)
	for target in targets:
		_refresh(target)
	await _finish_attack_deaths(outcome.deaths, staged, options)
	if is_inside_tree():
		await present_rewards(caster, outcome, options)


## 只在演出副本标记同一目标的第几次命中，范围技各目标独立计数。
static func _script_impacts(impacts: Array) -> Array:
	var strikes := {}
	var parts := []
	for hit: Dictionary in impacts:
		var index := int(strikes.get(hit.target_id, 0))
		parts.append(hit.merged({strike_index = index}, true))
		strikes[hit.target_id] = index + 1
	return parts


func _refresh(unit: Dictionary) -> void:
	var sprite: UnitSprite3D = _unit_sprites.get(unit.id)
	if is_instance_valid(sprite):
		sprite.update_state()


## 仅完整播完独立舞台时，在战场上追加死亡消散。
func _play_event(event: Dictionary, options: Dictionary, allow_stage := true, impacts: Array = []) -> bool:
	if event.is_empty():
		return false
	var speed := float(options.get(&"anim_speed", 1.0))
	var skipped := bool(options.get(&"skip", false))
	if allow_stage and _stage.should_present(event, _unit_sprites, skipped):
		await _stage.present(event, _unit_sprites, speed, skipped)
		return is_inside_tree() and not _stage.is_skip_requested()
	for impact in impacts:
		if impact.has("destination"):
			_fx.impact_cells[impact.target_id] = impact.target_cell
	await _anim.play(event, speed, skipped)
	if is_inside_tree():
		_fx.impact_cells.clear()
	return false


func _world_position(cell: Vector2i) -> Vector3:
	return IsoProjection.grid_to_world(cell, _renderer.unit_level(cell.x, cell.y))


func _slide_targets(impacts: Array, animation_speed: float) -> void:
	var slide: Tween
	for impact in impacts:
		if not impact.has("destination"):
			continue
		var pushed: UnitSprite3D = _unit_sprites.get(impact.target_id)
		if not is_instance_valid(pushed) or pushed.unit.get("isDead", false):
			continue
		if slide == null:
			slide = create_tween().set_parallel().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		var cell: Vector2i = impact.destination
		var end := _world_position(cell)
		slide.tween_property(pushed, "global_position", end, 0.16 / maxf(animation_speed, 0.1))
	if slide != null:
		await slide.finished


func _effects() -> Dictionary:
	if _pixel_library.is_empty():
		_pixel_library = PixelEffectLibrary.load_skills()
	return _pixel_library.get("effects", {})


func skill_atlas(skill_id: StringName) -> Dictionary:
	if _skill_atlases.has(skill_id):
		return _skill_atlases[skill_id]
	var skill := SkillData.get_skill(skill_id)
	if String(skill.get("effectId", "")).is_empty():
		return {}
	var scripted := StarFx.describe(skill)
	if not scripted.is_empty():
		var sound_id: String = scripted.sound_id
		if not sound_id.is_empty():
			if not _star_sounds.has(sound_id):
				var audio = _effects().get(sound_id, {}).get("audio", {})
				_star_sounds[sound_id] = PixelEffectLibrary.decode_audio(audio) if audio is Dictionary else null
			scripted.audio = _star_sounds[sound_id]
			scripted.audio_frame = scripted.events[0].frame
		_skill_atlases[skill_id] = scripted
		return scripted
	var effect := PixelEffectLibrary.resolve_effect(skill, _effects())
	if effect.is_empty():
		return {}
	_skill_atlases[skill_id] = PixelEffectLibrary.build_atlas(effect)
	return _skill_atlases[skill_id]


func _throw_item(actor: UnitSprite3D, landing: Vector3, grenade: GrenadeFx, speed: float) -> void:
	var animated := actor.has_throw_frames()
	var grip := actor.global_position.lerp(landing, 0.16) + Vector3.UP * 0.95
	if animated:
		actor.set_pose(CharacterSheet.POSE_THROW, landing - actor.global_position)
		grip = actor.throw_grip(0)
	if grenade != null:
		grenade.ignite(grip, speed)
	var release := UnitSprite3D.THROW_RELEASE
	var step := UnitSprite3D.THROW_STEP
	var windup := create_tween().set_speed_scale(speed)
	windup.tween_method(func(f: float):
		if animated:
			actor.set_throw_frame(f)
		if grenade != null:
			grenade.hold(f / release, actor.throw_grip(int(f)) if animated else grip)
	, 0.0, float(release), release * step)
	await windup.finished
	item_used.emit(actor.unit, true)
	if animated:
		var recovery := actor.create_tween().set_speed_scale(speed)
		var count := UnitSprite3D.THROW_COUNT
		recovery.tween_method(actor.set_throw_frame, float(release), float(count), (count - release) * step)
		recovery.tween_callback(func():
			if actor.get_pose() == CharacterSheet.POSE_THROW:
				actor.set_pose(CharacterSheet.POSE_IDLE))
	if grenade != null:
		await grenade.launch(landing, speed)
	else:
		# 轻型投掷物先命中，收势与伤害飘字并行。
		await get_tree().create_timer(0.4 / speed).timeout


## options：{anim_speed: float, skip: bool}（turn_director.get_action_anim_options 采样）。
## 倍速压缩抬升 tween 与收尾停顿；skip 跳过抬升/飘字/震动/等待等纯表现。
## sprite 刷新、on_unit_death 移除死者与结算收尾照常（与演出节奏无关）。
func present_item(user: Dictionary, outcome: Dictionary, options: Dictionary = {}) -> void:
	var speed := float(options.get("anim_speed", 1.0))
	var skipped := bool(options.get("skip", false))
	var us: UnitSprite3D = _unit_sprites.get(user.id)
	var result: Dictionary = outcome[&"item"]
	var grenade: GrenadeFx
	var throwable: bool = not result.is_empty() and ItemData.get_item(result.id).type == &"throwable"
	var victim_sprite: UnitSprite3D
	if throwable and not result.hp_deltas.is_empty():
		victim_sprite = _unit_sprites.get(result.hp_deltas[0].unit.id)
	var can_throw := us != null and victim_sprite != null
	if not skipped and not can_throw and not result.is_empty():
		item_used.emit(user, throwable)
	if not skipped and can_throw:
		if result.id == &"bomb":
			grenade = GrenadeFx.new()
			us.get_parent().add_child(grenade)
		await _throw_item(us, victim_sprite.global_position, grenade, speed)
		if not is_inside_tree():
			return
	elif us != null and not skipped:
		var start: Vector3 = us.global_position
		var tween := create_tween()
		tween.tween_property(us, "global_position", start + Vector3(0, 6.0 / 32.0, 0), 0.12 / speed)
		tween.tween_property(us, "global_position", start, 0.12 / speed)
		await tween.finished
		if not is_inside_tree():
			return
	if not skipped:
		if not result.get("hp_deltas", []).is_empty():
			item_damage_presented.emit(result.hp_deltas)
		# HP 变化飘字（治疗绿 / 伤害红）
		for h in result.get(&"hp_deltas", []):
			var t: Dictionary = h[&"unit"]
			var delta: int = int(h[&"delta"])
			if delta > 0:
				_fx.spawn_float_text(t, "+%d" % delta, Color(0.29, 0.87, 0.50))
			elif delta < 0:
				_anim.play_damage({target_id = t.id, damage = -delta}, "-%d" % -delta, speed)
		# MP 恢复飘字（蓝）
		for h in result.get(&"mp_deltas", []):
			var t: Dictionary = h[&"unit"]
			_fx.spawn_float_text(t, "+%d MP" % int(h[&"delta"]), Color(0.35, 0.6, 1.0))
		# buff 飘字
		for b in result.get(&"buffed", []):
			var t: Dictionary = b[&"unit"]
			_fx.spawn_float_text(t, String(b[&"desc"]), Color(0.98, 0.84, 0.30))
	# 刷新 sprite（结算态刷新与演出节奏无关）
	for h in result.get(&"hp_deltas", []):
		_refresh(h[&"unit"])
	if not skipped:
		if grenade != null:
			await grenade.dissipate(speed)
		else:
			await get_tree().create_timer(0.4 / speed).timeout
		if not is_inside_tree():
			return
	# 结算（execute+死亡标志+hasActed）走共享 resolver；投掷致死在演出后收尾。
	for victim in outcome[&"deaths"]:
		on_unit_death(victim)


func _finish_attack_deaths(deaths: Array, returned_from_stage: bool, options: Dictionary) -> void:
	if deaths.is_empty():
		return
	if returned_from_stage and _death_atlas.is_empty():
		_death_atlas = PixelEffectLibrary.build_atlas(_effects().get("fx_disintegrate", {}))
	if not returned_from_stage or not _death_atlas.get("ok", false):
		for victim in deaths:
			on_unit_death(victim)
		return
	for victim in deaths:
		_remove_defeated(victim)
		var sprite: UnitSprite3D = _unit_sprites.get(victim.id)
		if is_instance_valid(sprite):
			_result_stage.disintegrate(sprite, _death_atlas, float(options.get("anim_speed", 1.0)))
	while is_inside_tree() and not _result_stage.death_effects.is_empty():
		await get_tree().process_frame


## 舞台关闭后才移除地图单位，消散和普通淡出共用此处。
func _remove_defeated(unit: Dictionary) -> void:
	_grid.remove_unit(unit)
	if unit.faction == &"player":
		player_defeated.emit(unit)


func on_unit_death(u: Dictionary) -> void:
	var us: UnitSprite3D = _unit_sprites.get(u.id)
	_remove_defeated(u)
	if us != null:
		us.hold_death_visual = false
		_result_stage.play_death_fade(StringName(u[&"id"]), us)


func present_rewards(unit: Dictionary, outcome: Dictionary, options: Dictionary) -> void:
	var info: Dictionary = outcome.get(&"exp", {})
	var gold := BattleActionResolver.dropped_gold(outcome.deaths)
	if not options.skip:
		var showed_heart := false
		for id in outcome.get("support_ids", []):
			var sprite: UnitSprite3D = _unit_sprites.get(id)
			if is_instance_valid(sprite):
				sprite.play_support_heart(options.get("anim_speed", 1.0))
				showed_heart = true
		if showed_heart:
			get_node("/root/Sfx").play(&"ui_bond")
		var items := {}
		for victim: Dictionary in outcome.deaths:
			if victim.faction == &"enemy" and victim.get(&"gold_drop", 0) > 0:
				_level_up.play_coin_drop(_cell_to_screen.bind(victim.position.x, victim.position.y), victim.gold_drop)
			var drop: Dictionary = victim.get(&"item_drop", {})
			if not drop.is_empty():
				items[drop.id] = int(items.get(drop.id, 0)) + int(drop.count)
		await _level_up.show_rewards(unit, info, gold, items)
	await _present_level_up(unit, info, options)


## 升级薄演出入口（普攻/技能结算后统一走这里）：exp_info 为 resolver 返回的
## 顶层 exp 字典 {amount,gained,levels}；空 levels 不展示，options.skip（敌方/
## 托管跳过演出）只发音效不弹窗。await 到弹窗收尾，保证回合状态机不被卡死。
func _present_level_up(u: Dictionary, exp_info: Dictionary, options: Dictionary) -> void:
	if exp_info.is_empty():
		return
	var levels: Array = exp_info.get(&"levels", [])
	if levels.is_empty() or _level_up == null or not is_inside_tree():
		return
	print("[levelup] unit=%s levels=%d skip=%s" % [
		String(u.get(&"name", u.id)), levels.size(), str(bool(options.get(&"skip", false)))])
	await _level_up.play(u, levels, options)

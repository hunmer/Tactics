## battle_action_execution.gd — 串联战斗剧情、规则结算、演出和玩家行动收尾。
extends RefCounted

const CharacterNames := preload("res://scripts/story/character_names.gd")

const BattleActionResolver = preload("res://scripts/battle/battle_action_resolver.gd")

var _battle: Node2D


func _init(battle: Node2D) -> void:
	_battle = battle


func _active() -> bool:
	return is_instance_valid(_battle) and _battle.is_inside_tree()


## 确认行动后不再允许撤销移动。空目标消耗行动，但不进入演出。
func _begin(actor: Dictionary, targets: Array) -> bool:
	_battle._movement.clear()
	_battle._clear_range_highlight()
	if targets.is_empty():
		actor.hasActed = true
		return false
	_battle.mode = _battle.Mode.ANIMATING
	await _battle._engage_boss_music(actor, targets)
	if not _active():
		return false
	await _battle._story_flow.play_duels(actor, targets)
	return _active()


func attack(attacker: Dictionary, defender: Dictionary) -> void:
	if not await _begin(attacker, [defender]):
		return
	print("[combat] %s → %s atk_hp=%d def_hp=%d" % [
		attacker.name, defender.name, attacker.hp, defender.hp])
	# 结算（execute+死亡标志+hasActed+经验）走共享 resolver；演出在结算后播放。
	var outcome := BattleActionResolver.resolve_attack(attacker, defender, _battle.grid, _battle._drop_ctx)
	var result: Dictionary = outcome[&"combat"]
	_sync_attack_facings(attacker, result)
	var event: Dictionary = result.get(&"attack_event", {})
	var options: Dictionary = _battle.turn_director.get_action_anim_options(attacker.id)
	print("[combat-event] impacts=%d anim_speed=%.2f skip=%s" % [
		(event.get(&"impacts", []) as Array).size(),
		float(options.get(&"anim_speed", 1.0)),
		str(options.get(&"skip", false)),
	])
	_log_pincer_result("combat", result)
	for participant in [attacker, defender]:
		_battle._story_flow.queue_low(participant)
	await _battle._presentation.present_attack(attacker, defender, outcome, options)
	if not _active():
		return
	await _battle._story_flow.play_retreats()
	if _active():
		await _battle._fire_battle_events()
	if _active():
		await _battle._story_flow.boss_engage_act(attacker, defender)


func skill(caster: Dictionary, targets: Array, skill_id: StringName, center: Vector2i) -> void:
	if not await _begin(caster, targets):
		return
	var outcome := BattleActionResolver.resolve_skill(caster, targets, skill_id, _battle._drop_ctx, _battle.grid)
	var result: Dictionary = outcome[&"skill"]
	if result.has("expanded_targets"):
		targets = result.expanded_targets
		center = targets[0].position
	_sync_attack_facings(caster, result)
	var event: Dictionary = result.get(&"attack_event", {})
	var options: Dictionary = _battle.turn_director.get_action_anim_options(caster.id)
	print("[skill-event] skill=%s impacts=%d skip=%s" % [
		String(skill_id),
		(event.get(&"impacts", []) as Array).size(),
		str(options.get(&"skip", false)),
	])
	_log_pincer_result("skill", result)
	for participant in [caster] + targets:
		_battle._story_flow.queue_low(participant)
	await _battle._presentation.present_skill(caster, targets, skill_id, center, outcome, options)
	await _finish_effect()


func item(user: Dictionary, targets: Array, item_entry: Dictionary) -> void:
	if not await _begin(user, [] if item_entry.is_empty() else targets):
		return
	# 结算先行（execute+死亡标志+hasActed）走共享 resolver；投掷致死在演出后收尾。
	var outcome := BattleActionResolver.resolve_item(user, targets, item_entry, _battle._drop_ctx, _battle.grid)
	_battle._sync_sprite_facing(user)
	# 演出与奖励共用同一次采样（普攻/技能同款：只影响表现，不动结算）。
	var options: Dictionary = _battle.turn_director.get_action_anim_options(user.id)
	for participant in outcome.get("targets", targets):
		_battle._story_flow.queue_low(participant)
	await _battle._presentation.present_item(user, outcome, options)
	await _finish_effect(user, outcome, options)


## 技能奖励包含在演出内。物品在退场剧情之后发奖，沿用演出开始时采样的速度。
func _finish_effect(item_user: Dictionary = {}, outcome: Dictionary = {}, options: Dictionary = {}) -> void:
	if not _active():
		return
	await _battle._story_flow.play_retreats()
	if not _active():
		return
	if not item_user.is_empty():
		await _battle._presentation.present_rewards(item_user, outcome, options)
		if not _active():
			return
	_battle.mode = _battle.Mode.IDLE
	await _battle._fire_battle_events()
	if not _active():
		return
	await _battle._story_flow.boss_state_act()
	if _active():
		_battle._check_battle_end()


## 夹击追击结果日志（读 resolver result.pincer，纯表现：结算/死亡已由 resolver
## 落地，这里只补一条引擎日志，玩家在【日志】Tab 可见追击攻击者与伤害）。
func _log_pincer_result(tag: String, result: Dictionary) -> void:
	var pincer: Dictionary = result.get(&"pincer", {})
	if not bool(pincer.get(&"active", false)):
		return
	var partner_id := StringName(pincer.get(&"partner_id", &""))
	var partner_name := String(partner_id)
	if _battle.grid != null and _battle.grid.units.has(partner_id):
		partner_name = String((_battle.grid.units[partner_id] as Dictionary).get(&"name", partner_name))
	print("[%s-pincer] %s 追击 +%d%s" % [
		tag, partner_name, int(pincer.get(&"damage", 0)),
		" 击倒" if bool(pincer.get(&"died", false)) else ""])


## 演出会恢复开演时的姿态；先应用结算后的朝向，使收尾时仍面向目标。
func _sync_attack_facings(attacker: Dictionary, result: Dictionary) -> void:
	_battle._sync_sprite_facing(attacker)
	var pincer: Dictionary = result.get(&"pincer", {})
	if bool(pincer.get(&"active", false)):
		_battle._sync_sprite_facing(_battle.grid.units.get(pincer[&"partner_id"], {}))


func talk(actor: Dictionary, option: Dictionary) -> void:
	var targets: Array = _battle.battle_ui.attack_targets_for(actor, actor.position)
	var current: Array = _battle._story_flow.talk_options(actor, targets)
	var index := current.find_custom(func(entry): return is_same(entry.target, option.target))
	if index < 0 or _battle.mode != _battle.Mode.MENU or _battle.turn.phase != &"player":
		return
	option = current[index]
	_battle.battle_ui.close_menu()
	_battle._movement.clear()
	_battle.mode = _battle.Mode.ANIMATING
	await _battle._story_flow.play_entries(option.entries)
	if not _active():
		return
	var target: Dictionary = option.target
	var sprite: UnitSprite3D = _battle._unit_sprites.get(target.id)
	if sprite != null:
		sprite.set_recruit_mark(false)
	if option.surrender:
		await _battle._story_flow.surrender_act(target)
		if not _active():
			return
	_battle._story_flow.talk.resolve(option, _battle.grid)
	if option.surrender:
		if is_instance_valid(sprite):
			sprite.hide()
	else:
		_battle.battle_ui.update_unit_sprite(target)
	actor.hasActed = true
	_battle.battle_ui.update_unit_sprite(actor)
	if not option.scene.is_empty():
		await _battle._story_flow.event_act(option.scene)
	if _active():
		finish_player_action(actor, "招降 · " + String(target.name))


## 待机：与行动菜单「等待」同语义（移动生效、不可撤销、记一条行动、可能自动结束回合）。
func wait_unit(unit: Dictionary) -> void:
	_battle.battle_ui.close_menu()
	_battle.battle_ui.close_unit_detail()
	_battle._movement.clear()
	unit.hasActed = true
	_battle.battle_ui.update_unit_sprite(unit)
	finish_player_action(unit, "等待 " + CharacterNames.display(String(unit.get(&"name", unit.id))))


## 玩家手动行动（攻击/技能/物品/等待）结束后的统一收尾。
## label：行动记录文案（battle_ui 传入；空则记「行动 · 单位名」）。
func finish_player_action(u: Dictionary, label: String = "") -> void:
	_battle._handoff.cancel()
	await _battle._fire_battle_events()
	if not _active():
		return
	if label.is_empty():
		label = "行动 · " + CharacterNames.display(String(u.get(&"name", u.id)))
	# 先补入清场触发的敌援，保证回退到本次行动后仍能看见新单位。
	_battle._reinforce_on_clear()
	_battle._record_player_action(label)
	_battle._clear_range_highlight()
	_battle.selected_unit = {}
	if _battle._battle_ended:
		return
	_battle.mode = _battle.Mode.IDLE
	_battle._commit_snapshot()
	_battle._check_battle_end()
	if _battle._battle_ended or _battle.turn.phase != &"player" or _battle.turn_director.is_hosting():
		return
	if _battle.turn.all_player_acted():
		# 回合切换停顿与行动演出同节奏（倍速/Shift 采样；手动玩家无 skip）。
		await _battle.turn_director._action_delay(u.id, 0.3)
		if _active() and not _battle._battle_ended and _battle.turn.phase == &"player" and _battle.turn.all_player_acted() and _battle.mode == _battle.Mode.IDLE:
			_battle.turn.end_turn()
		return
	_battle._handoff.schedule(_battle, _battle._select_next_ready_unit.bind(u.id))

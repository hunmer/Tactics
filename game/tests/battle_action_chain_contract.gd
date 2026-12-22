## tests/battle_action_chain_contract.gd — 固定战场 普攻、技能、物品、敌方与托管统一 ActionAnim 集成契约
extends SceneTree

const Loader = preload("res://scripts/core/battlefield_loader.gd")
const IsoProjection = preload("res://scripts/iso/iso_projection_3d.gd")

var failures := 0
var _immersive_saved := false


## 本契约测传统演出链（关闭沉浸走真实 ActionAnim）；沉浸舞台路径由
## immersive_stage 契约另行覆盖。密闭性：固定关闭 immersive_presentation，
## 本地 user://settings.cfg 开关不再泄入（与 battle_presentation_hooks 同做法）。
func _pin_immersive_presentation() -> void:
	var settings: Node = root.get_node("Settings")
	_immersive_saved = bool(settings.get("battle_immersive_presentation"))
	settings.set("battle_immersive_presentation", false)


func _restore_immersive_presentation() -> void:
	root.get_node("Settings").set("battle_immersive_presentation", _immersive_saved)


func _initialize() -> void:
	call_deferred("_run")


func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)
		assert(condition, message)


## 物理攻击通常只飘一次。技能图集按同类事件拆分数值，每个非零分段只飘一次。
func _expected_float_node_count(event: Dictionary) -> int:
	var cues: Array = event.get("pixel_fx", {}).get("events", [])
	var count := 0
	for impact: Dictionary in event.get(&"impacts", []):
		if not impact.get("hit", true):
			count += 1
			continue
		var healing := int(impact.get("healing", 0))
		var amount := healing if healing > 0 else int(impact.get("damage", 0))
		if amount > 0:
			var kind := "heal" if healing > 0 else "damage"
			var pulses := 0
			if not impact.get("pincer", false):
				for cue in cues:
					if cue.type == kind:
						pulses += 1
			count += mini(amount, maxi(1, pulses))
		elif not impact.get("statuses", []).is_empty():
			count += 1
	return count


func _first_unit(battle: Node, faction: StringName) -> Dictionary:
	for unit_value in battle.grid.units.values():
		var unit: Dictionary = unit_value
		if unit.get(&"faction", &"") == faction and not bool(unit.get(&"isDead", false)):
			return unit
	return {}


func _exercise_actions(battle: Node, label: String) -> void:
	_expect(battle.action_anim != null, "%s 未创建 ActionAnim" % label)
	_expect(
		battle.turn_director.on_resolve_combat_async.is_valid(),
		"%s 未注入敌方/托管 async 普攻入口" % label
	)
	_expect(
		not battle.turn_director.on_resolve_combat_sync.is_valid(),
		"%s 仍注入旧同步普攻，可能绕过事件演出" % label
	)
	var attacker := _first_unit(battle, &"player")
	var defender := _first_unit(battle, &"enemy")
	_expect(not attacker.is_empty() and not defender.is_empty(), "%s 缺少普攻测试单位" % label)
	if attacker.is_empty() or defender.is_empty():
		return
	# 防止反击/技能偶发致死影响后续链路；只改契约夹具，不改生产结算。
	for unit in [attacker, defender]:
		unit[&"hp"] = 999
		unit[&"maxHp"] = 999
		unit[&"hasActed"] = false
		unit[&"hasMoved"] = false
	battle.turn_director.set_pref(attacker.id, &"anim_speed", 4.0)
	battle.turn_director.set_pref(attacker.id, &"skip_anim", false)
	battle.turn_director.set_enemy_animation(4.0, false)

	var events: Array[Dictionary] = []
	var on_finished := func(event: Dictionary, skipped: bool) -> void:
		events.append({"event": event, "skipped": skipped})
	battle.action_anim.finished.connect(on_finished)
	var float_count := [0]
	var on_float := func(node: Node) -> void:
		float_count[0] += 1
		_expect(node is Label, "%s 飘字容器子节点应为 outline Label（实际 %s）" % [label, node.get_class()])
	var container: Node = battle.battle_ui.get_float_text_container()
	container.child_entered_tree.connect(on_float)

	var sprite: UnitSprite3D = battle._unit_sprites[attacker.id]
	var delta: Vector2i = defender.position - attacker.position
	var aim := Vector2i(signi(delta.x), signi(delta.y))
	var world_aim := IsoProjection.grid_to_world(aim, 0.0).normalized()
	attacker[&"facing"] = -aim
	sprite.set_facing_world(-world_aim)
	var on_windup := func(phase: StringName, _event: Dictionary) -> void:
		if phase == &"windup":
			_expect(sprite._hp_bar.visible, "%s 攻击期间常驻血条应继续显示" % label)
	battle.action_anim.phase_started.connect(on_windup)
	var manual_done := [false]
	await battle._resolve_combat(attacker, defender, func() -> void:
		manual_done[0] = true
	)
	battle.action_anim.phase_started.disconnect(on_windup)
	_expect(manual_done[0], "%s 手动普攻 callback 未在 ActionAnim 后返回" % label)
	_expect(events.size() == 1, "%s 普攻未恰好发出一次 ActionAnim.finished" % label)
	if events.size() == 1:
		var event: Dictionary = events[0]["event"]
		_expect(not (event.get(&"impacts", []) as Array).is_empty(), "%s 普攻 attack_event 无 impact" % label)
		_expect(
			float_count[0] == _expected_float_node_count(event),
			"%s 普攻飘字节点数与 impact 呈现不一致，可能重复或漏播: floats=%d expect=%d" % [
				label, float_count[0], _expected_float_node_count(event)]
		)
	_expect(bool(attacker.get(&"hasActed", false)), "%s 普攻演出后未恢复 hasActed 结算" % label)
	_expect(sprite.get_facing_world().is_equal_approx(world_aim) and sprite.get_pose() == CharacterSheet.POSE_IDLE,
		"%s 普攻收尾后应保持面向目标并恢复站姿" % label)

	# 技能也复用同一个事件播放器，不再由 battle.gd 手工补一份冲撞/飘字。
	if not (attacker.get(&"skills", []) as Array).has(&"fireball"):
		(attacker[&"skills"] as Array).append(&"fireball")
	attacker.stats.skl = 200  # 固定命中，覆盖图集分段飘字。
	attacker[&"mp"] = 99
	attacker[&"skillCooldowns"][&"fireball"] = 0
	attacker[&"hasActed"] = false
	sprite.set_facing_world(-world_aim)
	float_count[0] = 0
	var handled: bool = await battle._resolve_skill(attacker, [defender], &"fireball")
	_expect(handled, "%s 技能未告知 TurnDirector 已自行 await" % label)
	_expect(sprite.get_facing_world().is_equal_approx(world_aim), "%s 技能收尾后应保持面向目标" % label)
	_expect(events.size() == 2, "%s 技能未恰好发出一次 ActionAnim.finished" % label)
	if events.size() == 2:
		var event: Dictionary = events[1]["event"]
		_expect(StringName(event.get(&"skill_id", &"")) == &"fireball", "%s 技能事件 id 错误" % label)
		_expect(
			float_count[0] == _expected_float_node_count(event),
			"%s 技能飘字节点数与 impact 呈现不一致，可能重复或漏播: floats=%d expect=%d" % [
				label, float_count[0], _expected_float_node_count(event)]
		)

	# 敌方通过 TurnDirector 注入的同一 async 入口，仍走 execute→event→play。
	float_count[0] = 0
	await battle.turn_director.on_resolve_combat_async.call(defender, attacker)
	_expect(events.size() == 3, "%s 敌方未进入统一 ActionAnim 链" % label)
	_expect(battle.mode == battle.Mode.ANIMATING, "%s 敌方演出尚未交回回合状态机" % label)

	# 托管跳过只压缩表现，不绕过 CombatSystem 或 finished 信号。
	battle.turn_director.set_hosting(true)
	battle.turn_director.set_hosting_animation(8.0, true)
	sprite.set_facing_world(-world_aim)
	await battle.turn_director.on_resolve_combat_async.call(attacker, defender)
	_expect(events.size() == 4, "%s 托管普攻未发出 finished" % label)
	_expect(sprite.get_facing_world().is_equal_approx(world_aim), "%s 跳过托管演出后应保持面向目标" % label)
	if events.size() == 4:
		_expect(bool(events[3]["skipped"]), "%s 托管 skip 选项未传入 ActionAnim" % label)
	battle.turn_director.set_hosting(false)

	# 物品使用自身短动画。药水只结算一次，返还控制时角色应已回到原位。
	var potion := {id = &"hpPotion", uses = 2}
	var origin := sprite.global_position
	attacker.hp = 1
	attacker.hasActed = false
	float_count[0] = 0
	var used: bool = await battle._resolve_item(attacker, [attacker], potion)
	_expect(used and attacker.hasActed and potion.uses == 1, "药水恰好消耗一次并完成行动")
	_expect(attacker.hp == mini(21, EquipmentData.capacity_hp(attacker)) and float_count[0] == 1, "药水治疗与飘字一致")
	_expect(sprite.global_position.is_equal_approx(origin) and battle.mode == battle.Mode.IDLE, "物品演出归位后交回控制")
	_expect(events.size() == 4, "物品不额外触发攻击事件")
	container.child_entered_tree.disconnect(on_float)
	battle.action_anim.finished.disconnect(on_finished)


func _run() -> void:
	_pin_immersive_presentation()
	var loaded := Loader.load_battlefield("res://tests/fixtures/battlefields/building_demo.json")
	if not loaded.get("ok", false):
		push_error("固定战场加载失败")
		quit(1)
		return
	var chapter: Dictionary = loaded.chapter
	root.get_node("SceneArgs").set("battle_args", {"chapter": chapter, "hosting": false})
	var b2 = load("res://scenes/Battle.tscn").instantiate()
	if b2.get_script() == null:
		_expect(false, "battle.gd 编译失败，测试不能作为通过依据")
		quit(1)
		return
	root.add_child(b2)
	await b2.battle_ready
	await _exercise_actions(b2, "B2")
	b2.queue_free()
	await process_frame
	_restore_immersive_presentation()
	if failures == 0:
		print("BATTLE_ACTION_CHAIN_CONTRACT_OK")
	quit(0 if failures == 0 else 1)

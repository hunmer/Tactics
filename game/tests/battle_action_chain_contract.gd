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
		battle.turn_director.on_resolve_combat_async == battle._resolve_combat_async
			and battle.turn_director.on_resolve_skill == battle.battle_ui.on_resolve_skill
			and battle.turn_director.on_resolve_item == battle.battle_ui.on_resolve_item,
		"%s 敌方、托管和手动行动应共用结算与演出" % label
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
	# 伤害数字由 HitFeedback 直接挂载，治疗、闪避等仍走通用飘字层。
	var hit_feedback: Node = battle.action_anim.hit_feedback
	hit_feedback.child_entered_tree.connect(on_float)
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
	await battle.turn_director._execute_decision(attacker, {"moveTarget": null, "attackTarget": defender}, true)
	_expect(battle.mode == battle.Mode.IDLE, "%s 托管普攻结束后应恢复空闲模式" % label)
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
	hit_feedback.child_entered_tree.disconnect(on_float)
	container.child_entered_tree.disconnect(on_float)
	battle.action_anim.finished.disconnect(on_finished)


# ============================================================
# 演出节奏对照：1x 基线 vs Settings 4x+跳过敌方 —— 结算必须完全一致
# ============================================================
var _anim_speed_saved := 0
var _skip_enemy_saved := false


func _pin_anim_settings() -> void:
	var settings: Node = root.get_node("Settings")
	_anim_speed_saved = int(settings.get("battle_anim_speed"))
	_skip_enemy_saved = bool(settings.get("skip_enemy_anim"))


func _set_anim_settings(speed: int, skip_enemy: bool) -> void:
	# 只改内存属性（不触发 Settings.save()，契约不写磁盘）。
	var settings: Node = root.get_node("Settings")
	settings.set("battle_anim_speed", speed)
	settings.set("skip_enemy_anim", skip_enemy)


func _restore_anim_settings() -> void:
	_set_anim_settings(_anim_speed_saved, _skip_enemy_saved)


## 固定种子下的可复现行动序列：手动普攻 → 技能 → 敌方行动（含移动 tween）→
## 敌方物品（1x 全演出 vs 4x+skip 全跳过）→ 手动物品（手动永不 skip，4x 只缩固定等待）。
## 两个实例之间只允许演出节奏不同；结算快照必须一致。
## 返回 {snapshot, metrics}；metrics 含 {enemy_item_ms, enemy_item_frames, player_item_ms}。
func _exercise_deterministic(battle: Node, label: String) -> Dictionary:
	var attacker := _first_unit(battle, &"player")
	var defender := _first_unit(battle, &"enemy")
	_expect(not attacker.is_empty() and not defender.is_empty(), "%s 缺少对照测试单位" % label)
	if attacker.is_empty() or defender.is_empty():
		return {}
	for unit in [attacker, defender]:
		unit[&"hp"] = 999
		unit[&"maxHp"] = 999
		unit[&"hasActed"] = false
		unit[&"hasMoved"] = false
	if not (attacker.get(&"skills", []) as Array).has(&"fireball"):
		(attacker[&"skills"] as Array).append(&"fireball")
	attacker.stats.skl = 200
	attacker[&"mp"] = 99
	attacker[&"skillCooldowns"][&"fireball"] = 0

	var noop := func() -> void:
		pass
	await battle._resolve_combat(attacker, defender, noop)
	attacker[&"hasActed"] = false
	var handled: bool = await battle._resolve_skill(attacker, [defender], &"fireball")
	_expect(handled, "%s 对照技能未走事件演出链" % label)
	await battle.turn_director._enemy_act(defender)

	# 敌方物品：HP/uses/hasActed/位置与演出节奏无关；skip 下应无跨帧等待。
	var metrics := {
		"enemy_item_ms": 0,
		"enemy_item_frames": -1,
		"player_item_ms": 0,
	}
	defender[&"hp"] = 1
	var enemy_potion := {id = &"hpPotion", uses = 2}
	var enemy_sprite: UnitSprite3D = battle._unit_sprites[defender.id]
	var enemy_origin: Vector3 = enemy_sprite.global_position
	var frames0 := Engine.get_process_frames()
	var enemy_t0 := Time.get_ticks_msec()
	await battle._resolve_item(defender, [defender], enemy_potion)
	metrics["enemy_item_ms"] = Time.get_ticks_msec() - enemy_t0
	metrics["enemy_item_frames"] = Engine.get_process_frames() - frames0
	_expect(
		defender.hp == mini(21, EquipmentData.capacity_hp(defender)) and int(enemy_potion.uses) == 1,
		"%s 敌方物品结算一致（HP 恢复 + uses 消耗）" % label
	)
	_expect(bool(defender.hasActed) and bool(defender.hasMoved), "%s 敌方物品完成行动标志" % label)
	_expect(enemy_sprite.global_position.is_equal_approx(enemy_origin), "%s 敌方物品演出不移动单位" % label)

	attacker[&"hasActed"] = false
	attacker[&"hp"] = 1
	var potion := {id = &"hpPotion", uses = 2}
	var player_t0 := Time.get_ticks_msec()
	await battle._resolve_item(attacker, [attacker], potion)
	metrics["player_item_ms"] = Time.get_ticks_msec() - player_t0
	return {"snapshot": _settlement_snapshot(battle), "metrics": metrics}


func _settlement_snapshot(battle: Node) -> Dictionary:
	var units := {}
	for unit_value in battle.grid.units.values():
		var unit: Dictionary = unit_value
		units[String(unit.get(&"id", &""))] = {
			"cell": Vector2i(unit.get(&"position", Vector2i(-9, -9))),
			"hp": int(unit.get(&"hp", -1)),
			"hasActed": bool(unit.get(&"hasActed", false)),
			"hasMoved": bool(unit.get(&"hasMoved", false)),
			"isDead": bool(unit.get(&"isDead", false)),
			"facing": unit.get(&"facing", &""),
		}
	return {"units": units, "mode": int(battle.mode), "phase": String(battle.turn.phase)}


## 1x 基线 vs 4x+跳过敌方：同种子、同战场 JSON、同行动序列；
## 快照不同 = 演出节奏泄漏进结算；时长对照验证 4x+skip 确实更快。
func _run_tempo_comparison() -> void:
	_pin_anim_settings()
	_set_anim_settings(1, false)
	var snap_slow := {}
	var snap_fast := {}
	var metrics_slow := {}
	var metrics_fast := {}
	var slow_ms := 0
	var fast_ms := 0
	for i in 2:
		var fast := i == 1
		var label := "FAST" if fast else "SLOW"
		if fast:
			_set_anim_settings(4, true)
		seed(20261222)
		# 每个实例独立重载战场：杜绝上一实例的内存态（位置/hp/朝向）串场。
		var loaded := Loader.load_battlefield("res://tests/fixtures/battlefields/building_demo.json")
		if not loaded.get("ok", false):
			_expect(false, "%s 对照实例战场加载失败" % label)
			break
		root.get_node("SceneArgs").set("battle_args", {"chapter": loaded.chapter, "hosting": false})
		var battle = load("res://scenes/Battle.tscn").instantiate()
		if battle.get_script() == null:
			_expect(false, "%s 对照实例 battle.gd 编译失败" % label)
			quit(1)
			return
		root.add_child(battle)
		await battle.battle_ready
		if fast:
			_expect(
				battle.turn_director.player_anim_speed == 4.0
					and battle.turn_director.hosting_anim_speed == 4.0
					and battle.turn_director.enemy_anim_speed == 4.0
					and battle.turn_director.skip_enemy_anim,
				"%s Settings battle_anim_speed/skip_enemy_anim 注入三档默认" % label
			)
			var enemy_fast := _first_unit(battle, &"enemy")
			if not enemy_fast.is_empty():
				_expect(
					battle.turn_director.get_action_anim_options(enemy_fast.id) == {&"anim_speed": 4.0, &"skip": true},
					"%s 注入后敌方选项为 4x+skip" % label
				)
		else:
			_expect(
				battle.turn_director.player_anim_speed == 1.0 and not battle.turn_director.skip_enemy_anim,
				"%s 默认注入 1x 不跳敌方" % label
			)
		var t0 := Time.get_ticks_msec()
		var result: Dictionary = await _exercise_deterministic(battle, label)
		var ms := Time.get_ticks_msec() - t0
		if fast:
			snap_fast = result.get("snapshot", {})
			metrics_fast = result.get("metrics", {})
			fast_ms = ms
		else:
			snap_slow = result.get("snapshot", {})
			metrics_slow = result.get("metrics", {})
			slow_ms = ms
		battle.queue_free()
		await process_frame
	_restore_anim_settings()
	if snap_slow.is_empty() or snap_fast.is_empty():
		return
	_expect(snap_slow == snap_fast, "1x 与 4x+skip 结算快照完全一致（演出节奏不改结算）")
	if snap_slow != snap_fast:
		var units_slow: Dictionary = snap_slow["units"]
		var units_fast: Dictionary = snap_fast["units"]
		for key in units_slow.keys():
			if units_slow.get(key) != units_fast.get(key):
				printerr("  snapshot diff unit=%s slow=%s fast=%s" % [
					str(key), str(units_slow[key]), str(units_fast.get(key))])
		printerr("  snapshot diff mode/phase slow=%s/%s fast=%s/%s" % [
			str(snap_slow["mode"]), str(snap_slow["phase"]),
			str(snap_fast["mode"]), str(snap_fast["phase"])])
	_expect(fast_ms < slow_ms, "4x+skip 行动链显著更快（slow=%dms fast=%dms）" % [slow_ms, fast_ms])
	# 敌方物品：skip 下演出无跨帧等待（帧数 0 = 无 tween/timer/信号等待）。
	if not metrics_fast.is_empty():
		_expect(
			int(metrics_fast["enemy_item_frames"]) == 0,
			"skip 下敌方物品演出无跨帧等待（frames=%d）" % int(metrics_fast["enemy_item_frames"])
		)
		if not metrics_slow.is_empty():
			_expect(
				int(metrics_fast["enemy_item_ms"]) < int(metrics_slow["enemy_item_ms"]),
				"敌方物品 1x 全演出长于 4x+skip（slow=%dms fast=%dms）" % [
					int(metrics_slow["enemy_item_ms"]), int(metrics_fast["enemy_item_ms"])]
			)
			# 手动物品永不 skip：4x 只缩短固定等待（相对阈值，避免绝对毫秒脆弱性）。
			_expect(
				int(metrics_fast["player_item_ms"]) < int(metrics_slow["player_item_ms"]),
				"手动 4x 物品固定等待确实缩短（slow=%dms fast=%dms）" % [
					int(metrics_slow["player_item_ms"]), int(metrics_fast["player_item_ms"])]
			)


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
	await _exercise_f1_tutorial_replay(b2)
	await _exercise_actions(b2, "B2")
	b2.queue_free()
	await process_frame
	await _run_tempo_comparison()
	_restore_immersive_presentation()
	if failures == 0:
		print("BATTLE_ACTION_CHAIN_CONTRACT_OK")
	quit(0 if failures == 0 else 1)


## 向 root 推一对按下/释放按键事件（真实输入分发路径，非直接调处理器）。
func _push_key_pair(keycode: Key) -> void:
	for pressed_flag: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = keycode
		event.physical_keycode = keycode
		event.pressed = pressed_flag
		event.echo = false
		root.push_input(event)


## F1 教学重看实测（真实输入路径）：夹具非样章 F1 无行为；注入章节判定
## 输出（真实局由绑定表反查）后 F1 开真实卡（HUD 收起、mode ANIMATING、
## 本场景输入处理停摆）；二次 F1 不叠加；PageDown 翻页；Esc 关闭后
## HUD/mode/输入处理原样恢复且无弹窗残留；重开新实例页码归零；最后
## 还原夹具继续原行动链断言。不直接调 _replay_tutorial —— F1 走
## root.push_input 真实分发，暴露被其他输入层抢走的问题。
func _exercise_f1_tutorial_replay(battle: Node) -> void:
	# 开局定态：battle_ready 时首个玩家回合已同步置 IDLE，再等数帧让
	# turn_act 空转收尾（本夹具无章回幕）。
	for _settle: int in 6:
		await process_frame
	_expect(int(battle.mode) == 0, "F1 实测前提：开局我方 IDLE（实际 %d）" % int(battle.mode))
	_expect(not battle.battle_ui.is_intel_modal_open() \
		and not battle.battle_ui.is_showing_objectives(), "F1 实测前提：无弹窗")
	var startup = battle._startup
	# 非样章（夹具无 campaign_level_id → 教学章节为空）：F1 无行为。
	_expect(String(startup._tutorial_chapter) == "", "F1 实测前提：夹具非样章无教学章节")
	var input_processing_before := battle.is_processing_input()
	var unhandled_processing_before := battle.is_processing_unhandled_input()
	_push_key_pair(KEY_F1)
	_expect(startup._tutorial_overlay == null and int(battle.mode) == 0, "非样章 F1 不开卡且不影响路由")
	# 模拟章节判定输出：ch01（首战）。
	startup._tutorial_chapter = "ch01"
	_push_key_pair(KEY_F1)
	var overlay = startup._tutorial_overlay
	_expect(overlay != null, "F1 打开真实教学卡（root.push_input 分发）")
	if overlay == null:
		startup._tutorial_chapter = ""
		return
	_expect(int(battle.mode) == 5, "卡打开期间 mode=ANIMATING（实际 %d）" % int(battle.mode))
	_expect(not battle.battle_ui.visible, "卡打开期间 HUD 收起")
	_expect(not battle.is_processing_input() and not battle.is_processing_unhandled_input(), "卡打开期间本场景输入处理停摆")
	_expect(int(overlay.get_page_index()) == 0, "重看实例从头播（页码 0）")
	# 二次 F1：不叠加（卡自身吞 F1 + 门槛防叠开）。
	_push_key_pair(KEY_F1)
	_expect(startup._tutorial_overlay == overlay and is_instance_valid(overlay), "二次 F1 不叠加新卡")
	# PageDown 翻页（ch01 共 5 页）。
	_push_key_pair(KEY_PAGEDOWN)
	_expect(int(overlay.get_page_index()) == 1, "PageDown 翻页（实际 %d）" % int(overlay.get_page_index()))
	# Esc 关闭：HUD/mode/输入处理原样恢复且无弹窗残留。
	_push_key_pair(KEY_ESCAPE)
	for _closing: int in 20:
		await process_frame
		if startup._tutorial_overlay == null:
			break
	_expect(startup._tutorial_overlay == null and not is_instance_valid(overlay), "Esc 关闭教学卡并释放实例")
	_expect(int(battle.mode) == 0, "Esc 关闭后 mode 恢复 IDLE（实际 %d）" % int(battle.mode))
	_expect(battle.battle_ui.visible, "Esc 关闭后 HUD 恢复显示")
	_expect(battle.is_processing_input() == input_processing_before \
		and battle.is_processing_unhandled_input() == unhandled_processing_before, "Esc 关闭后输入处理恢复原值")
	_expect(not battle.battle_ui.is_intel_modal_open() \
		and not battle.battle_ui.is_showing_objectives() \
		and not battle.battle_ui.has_open_menu(), "关闭后无情报/目标/菜单弹窗残留")
	# 重开：新实例页码归零再关闭，验证可重入。
	_push_key_pair(KEY_F1)
	var reopened = startup._tutorial_overlay
	_expect(reopened != null and reopened != overlay, "F1 重开新教学卡实例")
	if reopened != null:
		_expect(int(reopened.get_page_index()) == 0, "重开页码归零")
		_push_key_pair(KEY_ESCAPE)
		for _reclosing: int in 20:
			await process_frame
			if startup._tutorial_overlay == null:
				break
		_expect(startup._tutorial_overlay == null, "重开卡可再关闭")
	_expect(int(battle.mode) == 0 and battle.battle_ui.visible, "重开关闭后战斗状态恢复")
	await _exercise_lessons(battle)
	# 还原夹具（章节注入清空），继续原行动链断言。
	startup._tutorial_chapter = ""
	_expect(startup._tutorial_overlay == null, "夹具还原：无卡残留")


func _exercise_lessons(battle: Node) -> void:
	var startup = battle._startup
	await startup._show_tutorial_opening()
	_expect(startup._guide_enabled and startup._tutorial_overlay == null, "第一章按机制触发，不连播全部教学")
	var unit := _first_unit(battle, &"player")
	var played: Dictionary = root.get_node("Sfx")._last_play_at
	played.erase(&"ui_page")
	battle._select_unit(unit)
	var slide_time: float = played.get(&"ui_page", -1.0)
	_expect(slide_time >= 0.0, "教学卡片滑入时播放翻页音效")
	_expect(startup._tip != null and startup._tip.position.x < 0 and battle.mode == battle.Mode.UNIT_SELECTED, "教学从左侧滑入且不改变选中状态")
	await create_timer(0.38).timeout
	_expect(startup._tip != null and is_zero_approx(startup._tip.position.x), "提示停靠左上角")
	_close_lesson(battle, "选择落脚点")
	_expect(battle.mode == battle.Mode.UNIT_SELECTED and battle.selected_unit == unit, "教学后保留选中角色")
	battle._select_unit(unit)
	_expect(startup._tutorial_overlay == null and not startup._tip.visible, "再次选人不重复教学")
	_expect(played.get(&"ui_page") == slide_time, "卡片停留、查看详情和再次选人不重复播放滑入音效")
	battle._movement.open_in_place()
	await process_frame
	_close_lesson(battle, "决定这一步做什么")
	_expect(battle.mode == battle.Mode.MENU and battle.battle_ui.has_open_menu(), "教学后恢复行动菜单")
	battle.battle_ui._menu._open_skill_picker(unit)
	await process_frame
	_close_lesson(battle, "普通攻击与战技")
	battle.battle_ui._menu._open_weapons(unit, &"")
	await process_frame
	_close_lesson(battle, "装备与耐久")
	var enemy := _first_unit(battle, &"enemy")
	battle.battle_ui.preview_attack(unit, enemy)
	await process_frame
	_close_lesson(battle, "职业与武器克制")
	battle.battle_ui.cancel_action_preview()
	battle.battle_ui.close_menu()
	battle._movement.clear()
	battle._clear_selection()
	battle._clear_range_highlight()
	battle.mode = battle.Mode.ENEMY_TURN
	startup.teach_reinforcements([{"faction": &"enemy", "is_boss": true}])
	_expect(battle.mode == battle.Mode.ENEMY_TURN and not startup._tip.visible and startup._tutorial_overlay == null,
		"敌方行动继续，教学等到可以操作时再展示")
	battle.mode = battle.Mode.IDLE
	startup.update_tip(0.0)
	_close_lesson(battle, "拦住帝国旧友")
	startup._guide_enabled = false
	startup._tutorial_chapter = ""
	startup._campaign_level_id = "later"
	startup.teach_terrain(TerrainData.get_tile(&"plain"))
	_expect(startup._tutorial_overlay == null, "普通平地不触发地形教学")
	startup.teach_terrain(TerrainData.get_tile(&"forest"))
	_close_lesson(battle, "地形与站位")
	var original_weather = battle.chapter.get("weather")
	battle.chapter.weather = "clear"
	startup.teach_weather()
	_expect(startup._tutorial_overlay == null, "晴天不弹天气教学")
	battle.chapter.weather = "rain"
	startup.teach_weather()
	_expect(startup._tip.visible and startup._tip.get_node("%TipTitle").text == "天气与战场视野", "降雨展示提示")
	startup.update_tip(7.0)
	_expect(not startup._tip.visible and startup._tutorial_overlay == null and battle.mode == battle.Mode.IDLE, "忽略卡片后自动收起，战斗保持空闲")
	battle.chapter.weather = "fog"
	startup.teach_weather()
	_expect(startup._tutorial_overlay == null and not startup._tip.visible, "天气变化不重复教学")
	if original_weather == null:
		battle.chapter.erase("weather")
	else:
		battle.chapter.weather = original_weather
	startup.try_replay_tutorial()
	var guide = startup._tutorial_overlay
	_expect(guide != null and guide.get_page_count() == 4, "后续战役可回看四项通用机制")
	if guide != null:
		guide._close()
	startup._common_enabled = false
	startup._campaign_level_id = ""
	await process_frame


func _close_lesson(battle: Node, title: String) -> void:
	var tip = battle._startup._tip
	var previous_mode = battle.mode
	_expect(tip != null and tip.visible and battle.battle_ui.visible and battle._startup._tutorial_overlay == null
		and tip.focus_mode == Control.FOCUS_NONE and tip.get_node("%TipTitle").text == title
		and not tip.get_node("%TipText").text.is_empty() and tip.get_node("Alert").text == "!", title + " 首次仅展示左侧提示")
	if tip == null:
		return
	if title == "选择落脚点":
		for down in [true, false]:
			var click := InputEventMouseButton.new()
			click.button_index = MOUSE_BUTTON_LEFT
			click.position = tip.get_global_rect().get_center()
			click.pressed = down
			root.push_input(click, true)
	else:
		tip.pressed.emit()
	var card = battle._startup._tutorial_overlay
	_expect(card != null and battle.mode == battle.Mode.ANIMATING and not battle.battle_ui.visible, title + " 弹出时锁定战场")
	if card == null:
		return
	_expect(card.get_page_count() == 1 and card.find_child("TutorialPageTitle", true, false).text == title, title + " 只讲当前机制")
	card.find_child("TutorialFinishButton", true, false).pressed.emit()
	_expect(battle._startup._tutorial_overlay == null and battle.battle_ui.visible and battle.mode == previous_mode and not tip.visible, title + " 关闭后恢复 HUD")

## systems/attack_event.gd — 战斗结算后的只读演出事件快照。
##
## AttackEvent 只保存单位 ID、格位、HP 与效果快照，不持有 Unit Dictionary 引用。
## CombatSystem/SkillSystem 先完成结算，再把结果交给本类构建事件；ActionAnim 只读事件。
class_name AttackEvent
extends RefCounted

const FacingRules = preload("res://scripts/systems/facing_rules.gd")

const SCHEMA_VERSION := 1
const NORMAL_BUDGET_SECONDS := 1.2
const SKILL_BUDGET_SECONDS := 2.0
const WEAKNESS_HITSTOP_SECONDS := 0.08
const CRITICAL_HITSTOP_SECONDS := 0.10
const KILL_HITSTOP_SECONDS := 0.12
const BOSS_KILL_HITSTOP_SECONDS := 0.15


## 一次实际命中/未命中/治疗/状态的效果快照。knockback 仅供显示，不写回逻辑格位。
static func make_impact(
	source: Dictionary,
	target: Dictionary,
	hit: bool,
	damage: int,
	hp_before: int,
	hp_after: int,
	critical: bool = false,
	effective: bool = false,
	element: StringName = &"physical",
	statuses: Array = []
) -> Dictionary:
	var source_cell: Vector2i = source.get(&"position", Vector2i.ZERO)
	var target_cell: Vector2i = target.get(&"position", Vector2i.ZERO)
	var delta := target_cell - source_cell
	var weakness := effective or _has_element_weakness(target, element)
	var backstab := hit and damage > 0 and FacingRules.is_backstab(source_cell, target)
	var knockback := Vector2i.ZERO
	var hitstop := 0.0
	var boss_defeated := false
	if hit and damage > 0:
		knockback = Vector2i(signi(delta.x), signi(delta.y))
		# 每击仅取最强结果。目标仍存活时，即使是首领也按普通命中处理。
		if hp_before > 0 and hp_after <= 0:
			boss_defeated = bool(target.get(&"is_boss", false))
			hitstop = BOSS_KILL_HITSTOP_SECONDS if boss_defeated else KILL_HITSTOP_SECONDS
		elif critical:
			hitstop = CRITICAL_HITSTOP_SECONDS
		elif weakness:
			hitstop = WEAKNESS_HITSTOP_SECONDS
	return {
		&"source_id": StringName(source.get(&"id", &"")),
		&"target_id": StringName(target.get(&"id", &"")),
		&"source_cell": source_cell,
		&"target_cell": target_cell,
		&"hit": hit,
		&"damage": maxi(0, damage),
		&"healing": maxi(0, hp_after - hp_before),
		&"hp_before": hp_before,
		&"hp_after": hp_after,
		&"hp_delta": hp_after - hp_before,
		&"died": hp_after <= 0,
		&"boss_defeated": boss_defeated,
		&"hitstop": hitstop,
		&"critical": critical,
		&"effective": effective,
		&"weakness": weakness,
		&"backstab": backstab,
		&"knockback": knockback,
		&"element": element,
		&"statuses": statuses.duplicate(true),
	}


## 由 CombatSystem.execute 的逐次 impacts 构建普攻事件。
static func from_combat(
	attacker: Dictionary,
	defender: Dictionary,
	result: Dictionary,
	impacts: Array
) -> Dictionary:
	var weapon_type: StringName = WeaponData.unit_weapon(attacker).get(&"type", &"sword")
	var element := &"physical"
	if weapon_type in [&"anima", &"dark", &"staff"]:
		element = weapon_type
	var anim := &"slash"
	match weapon_type:
		&"bow":
			anim = &"projectile:arrow"
		&"anima":
			anim = &"projectile:fire"
		&"dark":
			anim = &"projectile:dark"
		&"staff":
			anim = &"burst:holy"
	var event := _base_event(&"normal", attacker, anim, element, impacts)
	event[&"primary_target_id"] = StringName(defender.get(&"id", &""))
	event[&"damage"] = int(result.get(&"attackerDamage", 0))
	event[&"counter_damage"] = int(result.get(&"defenderDamage", 0))
	event[&"critical"] = bool(result.get(&"isCrit", false))
	event[&"double_attack"] = bool(result.get(&"isDoubleAttack", false))
	event[&"countered"] = bool(result.get(&"defenderHits", false))
	return event


## 由 SkillSystem.execute 的 hits/healed/buffed/missed 构建技能事件。
static func from_skill(caster: Dictionary, skill_data: Dictionary, result: Dictionary) -> Dictionary:
	var element: StringName = skill_data.get(&"element", &"physical")
	var impacts: Array = []
	var primary_target_id := &""
	for raw_hit in result.get(&"hits", []):
		var hit: Dictionary = raw_hit
		var target: Dictionary = hit[&"unit"]
		var hp_after := int(target.get(&"hp", 0))
		var hp_before := hp_after - int(hit.get(&"hp_delta", 0))
		if primary_target_id == &"":
			primary_target_id = StringName(target.get(&"id", &""))
		# 同一目标只结算一次死亡和经验，事件按实际剩余生命分段回放。
		var strikes := int(skill_data.get("strikes", 1))
		var damage := int(hit.get("dmg", 0)) / strikes
		for i in strikes:
			var remaining := maxi(hp_after, hp_before - damage)
			impacts.append(make_impact(caster, target, true, damage, hp_before, remaining,
				hit.get("critical", false), _has_element_weakness(target, element), element))
			hp_before = remaining
			if remaining <= 0:
				break
		if hit.get("resisted", false):
			impacts.back().resisted = true
	for raw_heal in result.get(&"healed", []):
		var heal: Dictionary = raw_heal
		var target: Dictionary = heal[&"unit"]
		var hp_after := int(target.get(&"hp", 0))
		var hp_before := hp_after - int(heal.get(&"hp_delta", 0))
		if primary_target_id == &"":
			primary_target_id = StringName(target.get(&"id", &""))
		impacts.append(make_impact(caster, target, true, 0, hp_before, hp_after, false, false, element))
		impacts.back()[&"support_action"] = true
	for raw_buff in result.get(&"buffed", []):
		var buff: Dictionary = raw_buff
		var target: Dictionary = buff[&"unit"]
		var statuses: Array = []
		if not buff.get(&"status", {}).is_empty():
			statuses.append((buff[&"status"] as Dictionary).duplicate(true))
		if primary_target_id == &"":
			primary_target_id = StringName(target.get(&"id", &""))
		impacts.append(make_impact(
			caster, target, true, 0, int(target.get(&"hp", 0)), int(target.get(&"hp", 0)),
			false, false, element, statuses))
		impacts.back()[&"support_action"] = true
	for raw_miss in result.get(&"missed", []):
		var miss: Dictionary = raw_miss
		var target: Dictionary = miss[&"unit"]
		if primary_target_id == &"":
			primary_target_id = StringName(target.get(&"id", &""))
		impacts.append(make_impact(
			caster, target, false, 0, int(target.get(&"hp", 0)), int(target.get(&"hp", 0)),
			false, false, element))
	var event := _base_event(&"skill", caster, resolve_skill_anim(skill_data), element, impacts)
	event[&"skill_id"] = StringName(skill_data.get(&"id", result.get(&"skill_id", &"")))
	event[&"primary_target_id"] = primary_target_id
	event[&"damage"] = _total_damage(impacts)
	event[&"mp_cost"] = int(result.get(&"mp_cost", 0))
	return event


## data/skills.json 的 anim 是可选项；旧技能按类型与元素回退到四种模板。
static func resolve_skill_anim(skill_data: Dictionary) -> StringName:
	var configured := StringName(skill_data.get(&"anim", &""))
	if configured != &"":
		return configured
	var element: StringName = skill_data.get(&"element", &"physical")
	match StringName(skill_data.get(&"type", &"damage")):
		&"damage":
			return &"slash" if element == &"physical" else StringName("projectile:" + String(element))
		&"aoe":
			return StringName("burst:" + String(element))
		&"debuff":
			return StringName("beam:" + String(element))
		&"heal", &"buff":
			return StringName("burst:" + String(element))
	return &"slash"


static func is_blocked(impact: Dictionary) -> bool:
	return (impact.get("hit", false) and impact.get("damage", -1) == 0
		and impact.get("healing", 0) == 0 and not impact.get("support_action", false)
		and impact.get("statuses", []).is_empty())


static func primary_target_id(event: Dictionary) -> StringName:
	var explicit_id := StringName(event.get(&"primary_target_id", &""))
	if explicit_id != &"":
		return explicit_id
	var impacts: Array = event.get(&"impacts", [])
	if not impacts.is_empty():
		return StringName((impacts[0] as Dictionary).get(&"target_id", &""))
	return &""


static func _base_event(
	kind: StringName,
	attacker: Dictionary,
	anim: StringName,
	element: StringName,
	impacts: Array
) -> Dictionary:
	var event := {
		&"version": SCHEMA_VERSION,
		&"kind": kind,
		&"attacker_id": StringName(attacker.get(&"id", &"")),
		&"attacker_cell": attacker.get(&"position", Vector2i.ZERO),
		&"primary_target_id": &"",
		&"skill_id": &"",
		&"anim": anim,
		&"element": element,
		&"impacts": [],
		&"effective": false,
		&"weakness": false,
		&"backstab": false,
		&"boss_defeated": false,
		&"hitstop": 0.0,
		&"statuses": [],
	}
	for impact: Dictionary in impacts:
		append_impact(event, impact)
	return event


## 棋盘上所有命中共用一次出手，夹击追加的伤害也要计入，沉浸舞台则读取逐击快照。
static func append_impact(event: Dictionary, impact: Dictionary) -> void:
	var snapshot := impact.duplicate(true)
	event.impacts.append(snapshot)
	event.effective = event.effective or bool(snapshot.get(&"effective", false))
	event.weakness = event.weakness or bool(snapshot.get(&"weakness", false))
	event.backstab = event.backstab or bool(snapshot.get(&"backstab", false))
	event.boss_defeated = event.boss_defeated or bool(snapshot.get(&"boss_defeated", false))
	event.hitstop = maxf(event.hitstop, float(snapshot.get(&"hitstop", 0.0)))
	event.statuses.append_array(snapshot.get(&"statuses", []))


static func _total_damage(impacts: Array) -> int:
	var total := 0
	for raw_impact in impacts:
		total += int((raw_impact as Dictionary).get(&"damage", 0))
	return total


static func _has_element_weakness(target: Dictionary, element: StringName) -> bool:
	if element == &"" or element == &"physical":
		return false
	var weaknesses: Array = target.get(&"weaknesses", [])
	return weaknesses.has(element) or weaknesses.has(String(element))

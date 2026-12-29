## systems/turn_manager.gd — 回合调度（对应 src/systems/TurnManager.ts）
## TS 版继承 Phaser.Events.EventEmitter；这里用 Godot signal 替代。
## 用法：作为子节点 add_child；发 phase_player / phase_enemy 信号。

class_name TurnManager
extends Node

signal condition_tick(unit: Dictionary, delta: int)
signal forced_strike(unit: Dictionary, target: Dictionary, kind: String, hit: bool)
signal phase_player(turn_number: int)
signal phase_enemy(turn_number: int)

var phase: StringName = &"player"
var turn_number: int = 1
var units: Array = [] # [UnitData dict, ...]
var grid: GridSystem

## 胜利条件（由 chapter 注入；缺省 = 歼灭制 rout，兼容旧存档/旧战场）：
##   {&"type": &"rout"}                                敌全灭=胜（=旧行为）
##   {&"type": &"defend_turns", &"turns": N}           完整存活 N 回合=胜
##   {&"type": &"seize", &"cell": Vector2i(x, y)}      回合结束占领目标格=胜
var victory: Dictionary = { &"type": &"rout" }
var defeat: Dictionary = {}
var defeat_reason := ""
const Objectives = preload("res://scripts/systems/battle_objectives.gd")


func _init(p_units: Array = [], p_grid: GridSystem = null) -> void:
	units = p_units
	grid = p_grid


func start_player_phase() -> void:
	_start_phase(&"player")
	phase_player.emit(turn_number)


func start_enemy_phase() -> void:
	_start_phase(&"enemy")
	phase_enemy.emit(turn_number)


func _start_phase(side: StringName) -> void:
	phase = side
	SkillSystem.tick_buffs(units)
	for u in units:
		if u.faction != phase or u.get("isDead", false):
			continue
		# 先统一记录已闯入的敌人，避免前一名守卫击倒入侵者后后一名守卫仍待命。
		if u.get("ai") == "guard" and not EnemyAI.dormant(u, units):
			EnemyAI.alert_guard(u)
		if u.has("starBuilds"):
			var stars := preload("res://scripts/systems/star_rules.gd").state(u)
			stars.origin = u.position
			stars.countered = false
		u.hasMoved = false
		# 玩家阶段清场时已登场的敌援，本轮敌方阶段仍须跳过。
		u.hasActed = u.get("reinforcementArrivalTurn", 0) == turn_number
		_tick_cooldowns(u)
		var delta := BuffSystem.start_conditions(u)
		if delta != 0:
			condition_tick.emit(u, delta)
	# 全员先结算持续伤害与硬控，避免后复位的单位额外行动。
	for u in units:
		if u.faction != phase or u.get("isDead", false) or u.hasActed:
			continue
		if BuffSystem.has_condition(u, "charm"):
			_force_strike(u, "charm")
		elif BuffSystem.has_condition(u, "confuse"):
			_force_strike(u, "confuse")


## 不改阵营，原地出手一次，沿用普攻命中、地形和伤害，不触发连击、反击或夹击。
func _force_strike(unit: Dictionary, kind: String) -> void:
	unit.hasActed = true
	unit.hasMoved = true
	if WeaponData.remaining(unit) <= 0 or WeaponData.unit_weapon(unit).type == &"staff":
		return
	var candidates: Array[Dictionary] = []
	var reach := ProfessionData.unit_attack_range(unit)
	var nearest := 2147483647
	for other in units:
		if other.id == unit.id or other.get("isDead", false) or other.hp <= 0:
			continue
		var offset: Vector2i = other.position - unit.position
		var distance := absi(offset.x) + absi(offset.y)
		if distance < reach[0] or distance > reach[1]:
			continue
		if kind == "charm":
			if other.faction != unit.faction or distance >= nearest:
				continue
			nearest = distance
			candidates.clear()
		candidates.append(other)
	if candidates.is_empty():
		return
	var target: Dictionary = candidates[0] if candidates.size() == 1 else candidates.pick_random()
	EnemyAI.alert_guard(target)
	var preview := CombatSystem.preview_at(unit, target, grid)
	var hit := randf() * 100.0 < int(preview.atkHit)
	WeaponData.spend(unit)
	forced_strike.emit(unit, target, kind, hit)
	if hit and preview.atkDmg > 0:
		var before := int(target.hp)
		BuffSystem.deal_direct_damage(target, preview.atkDmg)
		target.isDead = target.hp == 0
		condition_tick.emit(target, int(target.hp) - before)


## 技能冷却 -1（≥0），在该单位所属阵营回合开始时调用。
func _tick_cooldowns(u: Dictionary) -> void:
	var cd: Dictionary = u.get(&"skillCooldowns", {})
	if cd.is_empty():
		return
	for sid in cd.keys():
		cd[sid] = maxi(0, int(cd[sid]) - 1)
	u[&"skillCooldowns"] = cd


func end_turn() -> void:
	for u in units:
		if u.faction == phase:
			BuffSystem.end_conditions(u)
	if phase == &"player":
		start_enemy_phase()
	elif phase == &"enemy":
		turn_number += 1
		start_player_phase()


## 恢复进度用：只赋值阶段与轮数。不复位列标志、不 tick 冷却/buff ——
## 那些状态由存档的单位数据承载，重跑会破坏「读档不二次结算」。
func restore_state(p_phase: StringName, p_turn_number: int) -> void:
	phase = &"enemy" if p_phase == &"enemy" else &"player"
	turn_number = maxi(1, p_turn_number)


## 玩家方是否所有单位都行动完毕
func all_player_acted() -> bool:
	for u in units:
		if u[&"faction"] == &"player" and not u[&"isDead"] and not u[&"hasActed"]:
			return false
	return true


## 敌方方是否所有单位都行动完毕
func all_enemy_acted() -> bool:
	for u in units:
		if u[&"faction"] == &"enemy" and not u[&"isDead"] and not u[&"hasActed"]:
			return false
	return true


## 胜负判定：win / lose / 空(null)。
## 敌全灭可直接获胜，击败指定首领可提前获胜。
## p_ctx 可选注入（保持确定性、可单测，不引全局）：
##   "end_of_round": bool     是否在完整回合结束时调用（defend_turns/seize 仅在此判定）
##   "turns_survived": int    已完整度过的回合数（defend_turns 用；缺省用 turn_number）
func check_victory(enemies: Array, p_ctx: Dictionary = {}) -> StringName:
	defeat_reason = Objectives.special_loss(units, defeat)
	if not defeat_reason.is_empty():
		return &"lose"
	var alive_players := false
	for u in units:
		if u[&"faction"] == &"player" and not u[&"isDead"]:
			if defeat.get("require_roster_survivor", false) and u.get("storyGuest", false):
				continue
			alive_players = true
			break
	if not alive_players:
		defeat_reason = "正式队员全部阵亡" if defeat.get("require_roster_survivor", false) else "我方全军阵亡"
		return &"lose"
	var vtype := String(victory.get(&"type", &"rout"))
	var ready := not victory.has("require_defeated") or Objectives.defeated(enemies, victory.require_defeated)
	if vtype == "reach_zone":
		if victory.has("or_defeat") and Objectives.defeated(enemies, victory.or_defeat):
			return &"win"
		if ready and Objectives.zone_won(units, victory, p_ctx, turn_number):
			return &"win"
		if victory.has("unit") and not units.any(func(u): return u.faction == &"player" and not u.isDead and Objectives.matches(u, victory.unit)):
			defeat_reason = "%s无法抵达目标区域" % victory.unit
			return &"lose"
		if not victory.has("or_defeat") and victory.has("min_units") and units.filter(
				func(u): return u.faction == &"player" and not u.isDead).size() < victory.min_units:
			defeat_reason = "可突围人数不足"
			return &"lose"
	if vtype == "boss_hp" and Objectives.boss_at_threshold(units, victory.fraction):
		return &"win"
	var alive_enemies := false
	for e in enemies:
		if not e[&"isDead"]:
			alive_enemies = true
			break
	if not alive_enemies and vtype != "reach_zone" and not victory.get("full_duration", false):
		return &"win"
	if vtype == "defeat_boss" and ready:
		if victory.has("rout_fraction") and enemies.filter(func(e): return e.isDead).size() >= ceili(enemies.size() * victory.rout_fraction):
			return &"win"
		var boss_id := StringName(victory.get(&"boss_id", &""))
		for enemy: Dictionary in enemies:
			if boss_id != &"" and enemy.get(&"id", &"") == boss_id and enemy[&"isDead"]:
				return &"win"
	if not bool(p_ctx.get("end_of_round", false)):
		return &""
	if vtype == "defend_turns":
		var survived := int(p_ctx.get("turns_survived", turn_number))
		if survived >= int(victory.get(&"turns", 1)):
			return &"win"
	elif vtype == "seize":
		for unit: Dictionary in units:
			if unit.faction == &"player" and not unit.isDead and unit.get("position") == victory.cell:
				return &"win"
	var turn_limit := int(defeat.get(&"turn_limit", victory.get(&"turn_limit", 0)))
	if turn_limit > 0 and int(p_ctx.get("turns_survived", turn_number)) >= turn_limit:
		defeat_reason = "第 %d 轮结束时未达成目标" % turn_limit
		return &"lose"
	return &"" # null 语义

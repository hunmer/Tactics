## 任务指定单位沿可通行路径前往目的地。无任务或路线被堵时交回常规 AI。
extends RefCounted

const Rules = preload("res://scripts/systems/battle_objectives.gd")


static func decide(unit: Dictionary, grid: GridSystem, chapter: Dictionary, turn: int = 1, pref: Dictionary = {}) -> Dictionary:
	var goals := {}
	var zone: Array
	var escape: Dictionary = chapter.get("defeat", {}).get("escape", {})
	if unit.faction == &"enemy":
		# 仅指定车队改走撤离路线。营寨失守规则沿用各兵种本身的战术。
		if not escape.has("units") or not Rules.listed(unit, escape.units):
			return {}
		if turn < int(escape.get("start_turn", 1)):
			return {"moveTarget": unit.position, "attackTarget": {}}
		zone = escape.zone
	else:
		var victory: Dictionary = chapter.get("victory", {})
		# 车队出发前一轮开始截击。护送、占领等主动目标仍按原路线推进。
		var intercept: bool = escape.has("units") and victory.get("type", &"rout") == &"rout" \
			and turn + 1 >= int(escape.get("start_turn", 1))
		if victory.has("require_defeated") or intercept:
			# 保留托管设置的明确目标和治疗杖的常规支援行为。
			if str(pref.get("priorityTargetId", "")) != "" or WeaponData.unit_weapon(unit).type == &"staff":
				return {}
			var key: String = victory.get("require_defeated", "")
			if key.is_empty():
				key = _closest_to_exit(chapter.enemyUnits, escape)
			if Rules.defeated(chapter.enemyUnits, key):
				key = str(victory.get("boss_id", ""))
			if not key.is_empty():
				return _prioritize(unit, grid, chapter.enemyUnits, key, pref)
		match victory.get("type"):
			&"reach_zone":
				if victory.has("or_defeat") and grid.units.values().filter(
						func(u): return u.faction == &"player" and not u.isDead).size() < int(victory.get("min_units", 1)):
					return {}
				if victory.has("unit") and not Rules.matches(unit, victory.unit):
					return {}
				zone = victory.zone
			&"seize":
				var cell: Vector2i = victory.cell
				if not grid.unit_at(cell.x, cell.y).is_empty() and cell != unit.position:
					return {}
				goals[cell] = true
			_:
				return {}
	if not zone.is_empty():
		for y in range(zone[1], zone[3] + 1):
			for x in range(zone[0], zone[2] + 1):
				goals[Vector2i(x, y)] = true
	var stop := grid.move_toward_cells(unit, goals)
	if stop == unit.position and not goals.has(stop):
		return {}
	return {"moveTarget": stop, "attackTarget": {}}


## 只截击两次移动内可能到达出口的单位。其余敌人照常处理，避免过早脱离战线。
static func _closest_to_exit(enemies: Array, escape: Dictionary) -> String:
	var zone: Array = escape.zone
	var closest := ""
	var distance := INF
	for enemy: Dictionary in enemies:
		if enemy.isDead or not Rules.listed(enemy, escape.units):
			continue
		var cell: Vector2i = enemy.position
		var exit := Vector2i(clampi(cell.x, zone[0], zone[2]), clampi(cell.y, zone[1], zone[3]))
		var remaining := GridSystem.distance(cell, exit)
		if remaining <= 2 * enemy.stats.mov and remaining < distance:
			closest = str(enemy.id)
			distance = remaining
	return closest


## 复用托管的移动、技能和道具过滤。友方治疗强化仍可入选。
static func _prioritize(unit: Dictionary, grid: GridSystem, enemies: Array, key: String, pref: Dictionary) -> Dictionary:
	for enemy: Dictionary in enemies:
		if enemy.isDead or not Rules.matches(enemy, key):
			continue
		var objective_pref := pref.duplicate()
		objective_pref.priorityTargetId = enemy.id
		var action := PlayerAI.decide(unit, grid, [enemy], objective_pref)
		if not action.attackTarget.is_empty():
			return action
		if action.moveTarget in [unit.position, null]:
			return {}
		# 暂时打不到守将时优先清理挡路的敌人，再向指定目标推进。
		var nearby := PlayerAI.decide(unit, grid, enemies, pref)
		return nearby if not nearby.attackTarget.is_empty() else action
	return {}

## 地图任务与事件共用的判定。区域用 [左, 上, 右, 下]，四边均包含。
extends RefCounted


static func matches(unit: Dictionary, key: String) -> bool:
	return not key.is_empty() and (str(unit.get("characterId", "")) == key \
		or str(unit.get("name", "")) == key or str(unit.get("id", "")) == key)


static func listed(unit: Dictionary, keys: Array) -> bool:
	for key: String in keys:
		if matches(unit, key):
			return true
	return false


static func inside(cell: Vector2i, zone: Array) -> bool:
	return cell.x >= zone[0] and cell.x <= zone[2] and cell.y >= zone[1] and cell.y <= zone[3]


static func reached(units: Array, rule: Dictionary) -> bool:
	var remaining := int(rule.get("min_units", 1))
	for unit: Dictionary in units:
		if unit.faction != &"player" or unit.isDead:
			continue
		if rule.has("unit") and not matches(unit, rule.unit):
			continue
		if inside(unit.position, rule.zone):
			remaining -= 1
			if remaining == 0:
				return true
	return false


static func defeated(enemies: Array, name: String) -> bool:
	return enemies.any(func(unit): return unit.isDead and matches(unit, name))


## 按完整轮号记首次站稳的时间，同一轮的重复检查不能累计进度。
static func zone_won(units: Array, rule: Dictionary, context: Dictionary, number: int) -> bool:
	var occupied := reached(units, rule)
	if not rule.has("hold_turns"):
		return occupied
	if not occupied:
		rule.erase("held_since")
		return false
	if not context.get("end_of_round", false):
		return false
	if not rule.has("held_since"):
		rule.held_since = number
	return number - int(rule.held_since) + 1 >= int(rule.hold_turns)


static func boss_at_threshold(units: Array, fraction: float) -> bool:
	for unit: Dictionary in units:
		if unit.get("is_boss", false) and unit.faction == &"enemy":
			return unit.isDead or unit.hp <= EquipmentData.capacity_hp(unit) * fraction
	return false


static func special_loss(units: Array, defeat: Dictionary) -> String:
	var protect: Array = defeat.get("protect", [])
	var escape: Dictionary = defeat.get("escape", {})
	var remaining := int(escape.get("min_units", 1))
	for unit: Dictionary in units:
		if unit.faction == &"player" and unit.isDead and (unit.get("critical", false) or listed(unit, protect)):
			return "%s阵亡" % unit.get("name", unit.get("id", "关键角色"))
		if not escape.is_empty() and unit.faction == &"enemy" and not unit.isDead:
			if escape.has("units") and not listed(unit, escape.units):
				continue
			if inside(unit.position, escape.zone):
				remaining -= 1
				if remaining <= 0:
					var subject: String = "%d名敌军" % escape.min_units if escape.has("min_units") else unit.get("name", "敌军")
					return "%s抵达%s" % [subject, escape.get("label", "撤离区")]
	return ""


static func _triggered(trigger: Dictionary, units: Array, number: int) -> bool:
	match trigger.type:
		"turn":
			return number >= int(trigger.turn)
		"enter_zone":
			return reached(units, trigger)
		"boss_hp":
			return boss_at_threshold(units, trigger.fraction)
		"unit_dead":
			for unit: Dictionary in units:
				if unit.isDead and matches(unit, trigger.unit):
					return true
	return false


## 行动结算与回合边界调用。纯数据先落地，表现层消费返回值；增援仍由敌方开场统一刷入。
static func fire_events(chapter: Dictionary, units: Array, number: int, phase: StringName) -> Array:
	var fired: Array = []
	for event: Dictionary in chapter.get("battle_events", []):
		var seen: Array = chapter.get("triggered_events", [])
		if event.id in seen or not _triggered(event.trigger, units, number):
			continue
		seen.append(event.id)
		chapter["triggered_events"] = seen
		fired.append(event)
		var action: Dictionary = event.action
		match action.type:
			"weather":
				chapter["weather"] = action.weather
				chapter.erase("weather_level")
			"reinforcement":
				var wave: Dictionary = action.wave.duplicate(true)
				wave["turn"] = number if phase == &"player" else number + 1
				var waves: Array = chapter.get("reinforcements", [])
				waves.append(wave)
				chapter["reinforcements"] = waves
	return fired

## 按角色姓名记录一次性的入队资格。序号在发放时预留，阵亡、转职和按需下载不会重复发人。
extends RefCounted

const Config := preload("res://scripts/campaign/campaign_config.gd")
const Roster := preload("res://scripts/campaign/campaign_roster.gd")
const Route := preload("res://scripts/campaign/campaign_route.gd")


static func valid(records: Variant, legacy: Variant) -> bool:
	if not records is Dictionary or not legacy is Array:
		return false
	for key: Variant in records:
		var entry: Variant = records[key]
		if not key is String or key.is_empty() or not entry is Dictionary \
				or not entry.get("index") is int or entry.index < 0 \
				or (entry.has("pending") and (not entry.pending is String or entry.pending.is_empty())):
			return false
	return legacy.all(func(id): return id is String and not id.is_empty())


## 老档唯一可能已发过的角色是司祭。只有保存了待发序号时才允许补领。
static func migrate(records: Dictionary, pending_healer: int) -> void:
	var source: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/story_bindings.json"))
	var level: String = source.ch02.level_ids[0]
	if pending_healer >= 0:
		records["随军司祭"] = {"index": pending_healer, "pending": level}


static func _reserve(state: Dictionary, member: String, source: String, before: Array) -> void:
	var records: Dictionary = state.recruitment
	if records.has(member):
		return
	var index := 0
	for unit: Dictionary in before + state.roster:
		var id := str(unit.id)
		if str(unit.name) == member:
			records[member] = {"index": int(id.substr(2)) if id.begins_with("r_") else index}
			return
		if id.begins_with("r_") and id.substr(2).is_valid_int():
			index = maxi(index, int(id.substr(2)) + 1)
	for entry: Dictionary in records.values():
		index = maxi(index, entry.index + 1)
	records[member] = {"index": index, "pending": source}


static func _grant(state: Dictionary, member: String, chapter: Dictionary) -> Dictionary:
	var record: Dictionary = state.recruitment[member]
	if state.roster.any(func(unit): return str(unit.name) == member):
		record.erase("pending")
		return {}
	var reserve: Array = chapter.get("initialRoster", [])
	var index := reserve.find_custom(func(entry): return entry is Dictionary and entry.get("name") == member)
	if index < 0:
		return {"error": "候补名册缺少 %s" % member}
	var filtered := chapter.duplicate()
	filtered.playerUnits = []
	filtered.initialRoster = [reserve[index]]
	var built := Roster.build_initial_from_chapter(filtered)
	if not built.ok:
		return {"error": built.error}
	return _append(state, member, built)


static func _append(state: Dictionary, member: String, built: Dictionary) -> Dictionary:
	var record: Dictionary = state.recruitment[member]
	var unit: Dictionary = built.roster[0]
	var old_id := str(unit.id)
	while state.roster.any(func(existing): return str(existing.id) == "r_%d" % record.index):
		record.index += 1
	unit.id = StringName("r_%d" % record.index)
	for weapon: Dictionary in unit.get("weaponBag", []):
		if str(weapon.get("owner", "")) == old_id:
			weapon.owner = str(unit.id)
	state.roster.append(unit)
	state.carry_templates.append(built.templates[0])
	state.inventory.append_array(built.inventory)
	record.erase("pending")
	return {"id": str(unit.id), "class": str(unit.classId), "name": member, "level": unit.level}


## 招降随终局单位一起保存和回溯。只在胜利事务内分配永久编号，继承战中成长。
static func settle_recruits(state: Dictionary, chapter: Dictionary, before: Array, permanent_losses: bool) -> Dictionary:
	var receipts := []
	for unit: Dictionary in chapter.playerUnits:
		if not unit.get("recruited", false) or unit.faction != &"player" or state.recruitment.has(unit.name):
			continue
		_reserve(state, unit.name, "battle", before)
		var record: Dictionary = state.recruitment[unit.name]
		if not record.has("pending"):
			continue
		if permanent_losses and unit.isDead:
			record.erase("pending")
			continue
		var recruit := unit.duplicate(true)
		for key in ["storyGuest", "recruited", "is_boss", "drop_table", "reinforcement", "alerted"]:
			recruit.erase(key)
		var built := Roster.build_initial_from_chapter({"playerUnits": [recruit]})
		if not built.ok:
			return {"error": built.error}
		receipts.append(_append(state, unit.name, built))
	return {"receipts": receipts}


## 当前关卡首胜可从下一关提取角色。断网时保留资格，下次进入来源关卡再兑现。
static func first_clear(state: Dictionary, level_id: String, chapter: Dictionary, before: Array) -> Dictionary:
	var receipts := []
	for rule: Dictionary in chapter.get("recruits", []):
		if rule.when != "first_clear" or state.recruitment.has(rule.name):
			continue
		var source := str(rule.get("source_level", level_id))
		var template := chapter
		if source != level_id:
			var level := Config.get_level(source)
			var route := Config.story_route()
			if level.is_empty() or (route.is_empty() and level.index != Config.level_index(level_id) + 1):
				continue
			if not route.is_empty() and source not in Route.destinations(route, state.story_cursor.flow, true).values():
				continue
			template = Config.load_level_source(level.source).get("chapter", {})
		_reserve(state, rule.name, source, before)
		if not state.recruitment[rule.name].has("pending") or template.is_empty():
			continue
		var receipt := _grant(state, rule.name, template)
		if receipt.has("error"):
			return receipt
		if not receipt.is_empty():
			receipts.append(receipt)
	return {"receipts": receipts}


## 未升级档仅扫描已通关的关卡，未下载的名册以后再补。跳过跨关来源，避免复活老档司祭。
static func prepare(state: Dictionary, level_id: String, chapter: Dictionary) -> Dictionary:
	var legacy: Array = state.get("legacy_recruit_levels", [])
	var records: Dictionary = state.get("recruitment", {})
	var before: Array = chapter.get("recruits", []).filter(func(rule): return rule.when == "before_battle" and not records.has(rule.name))
	if legacy.is_empty() and before.is_empty() and not records.values().any(func(r): return r.get("pending") == level_id):
		return {}
	var staged := state.duplicate(true)
	staged.recruitment = records.duplicate(true)
	for id: String in legacy:
		var level := Config.get_level(id)
		if level.is_empty():
			continue
		var previous: Dictionary = chapter if id == level_id else Config.load_level_source(level.source).get("chapter", {})
		if previous.is_empty():
			continue
		for rule: Dictionary in previous.get("recruits", []):
			if rule.has("source_level") or staged.recruitment.has(rule.name):
				continue
			_reserve(staged, rule.name, id, [])
			if staged.recruitment[rule.name].has("pending"):
				var granted := _grant(staged, rule.name, previous)
				if granted.has("error"):
					return granted
		staged.legacy_recruit_levels.erase(id)
	for rule: Dictionary in before:
		_reserve(staged, rule.name, level_id, [])
	for member: String in staged.recruitment:
		if staged.recruitment[member].get("pending") == level_id:
			var granted := _grant(staged, member, chapter)
			if granted.has("error"):
				return granted
	if records == staged.recruitment and legacy == staged.get("legacy_recruit_levels", []):
		return {}
	staged.saved_at = Time.get_unix_time_from_system()
	return {"staged": staged}

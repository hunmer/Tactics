## 战斗对白只认剧情身份，不用职业推断角色。播放记录随战场存档，不跨战场。
extends RefCounted

const DATA := "res://data/battle_talk.json"
const VOICE_DIR := "res://assets/audio/voice/battle_talk/"
var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DATA))
var _chapter: Dictionary
var _code: String
var _seen: Dictionary
var _roles := {"帝国降将": "captive_general", "神权国圣座": "hierarch"}


func setup(chapter: Dictionary, code: String) -> void:
	_chapter = chapter
	_code = code.trim_prefix("ch").to_lower()
	_seen = chapter.get_or_add("battle_talk_seen", {})
	for id in data.names:
		_roles[data.names[id]] = id


func role(unit: Dictionary) -> String:
	var id := String(unit.get("characterId", ""))
	if id.is_empty():
		id = String(unit.get("assetId", "")).trim_prefix("char_")
	if data.names.has(id):
		return id
	return _roles.get(String(unit.get("name", "")), "")


func _matches(rule: String) -> bool:
	if _code.is_empty():
		return false
	var number := _code.left(2).to_int()
	if rule.ends_with("+"):
		return number >= rule.left(2).to_int()
	if rule.contains("-"):
		var bounds := rule.split("-")
		return number >= bounds[0].to_int() and number <= bounds[1].to_int()
	if rule == "b":
		return _code.ends_with("b")
	return _code in rule.split(" ")


func _entry(unit: Dictionary, line: Dictionary, title: String) -> Dictionary:
	return {unit = unit, line = line.text, clip = line.clip, title = title}


func _exchange(a: Dictionary, b: Dictionary, lines: Array, title: String) -> Array:
	var entries := []
	var first := role(a)
	for line in lines:
		entries.append(_entry(a if first == line.speaker else b, line, title))
	return entries


func duel(a: Dictionary, b: Dictionary) -> Array:
	if a.faction == b.faction:
		return []
	var pair := [role(a), role(b)]
	for duel_data in data.duels:
		if duel_data.pair != pair and duel_data.pair != [pair[1], pair[0]]:
			continue
		var key: String = duel_data.lines[0].clip
		if not _seen.has(key) and _matches(duel_data.chapters):
			_seen[key] = true
			return _exchange(a, b, duel_data.lines, "对决")
	return []


func low(unit: Dictionary) -> Array:
	if unit.faction != &"player" or unit.hp <= 0 or unit.isDead:
		return []
	var id := role(unit)
	var key := "low_" + id
	if not data.downed.has(id) or _seen.has(key) or unit.hp * 10 >= EquipmentData.capacity_hp(unit) * 3:
		return []
	_seen[key] = true
	return [_entry(unit, data.downed[id].low, "濒死")]


func fallen(unit: Dictionary) -> Array:
	var lines: Dictionary = data.downed.get(role(unit), {})
	if lines.is_empty():
		return []
	var entries := [_entry(unit, lines.death, "我方退场")]
	for response in lines.responses:
		for ally in _chapter.playerUnits:
			if not ally.isDead and ally.hp > 0 and role(ally) == response.speaker:
				entries.append(_entry(ally, response, "同伴回应"))
				return entries
	return entries


func options(actor: Dictionary, allowed_convoy: bool) -> Array:
	var result := []
	if actor.faction != &"player" or actor.isDead or actor.hasActed:
		return result
	for rule in data.recruit:
		if role(actor) != rule.actor or not _matches(rule.chapters):
			continue
		for target in _chapter.enemyUnits:
			if target.isDead or role(target) != rule.target:
				continue
			var offset: Vector2i = target.position - actor.position
			if absi(offset.x) + absi(offset.y) != 1:
				continue
			var success: bool = rule.target != "imperial_friend" or allowed_convoy
			var lines: Array = rule.lines if success else [data.failure]
			result.append({target = target, success = success, surrender = rule.target == "captive_general",
				entries = _exchange(actor, target, lines, "交谈")})
	return result


func resolve(option: Dictionary, grid: GridSystem) -> void:
	if not option.success:
		return
	var target: Dictionary = option.target
	if option.surrender:
		# 与战败共用离场标志，避免发放击杀奖励或播放死亡演出。
		target.surrendered = true
		target.gold_drop = 0
		grid.remove_unit(target)
		return
	_chapter.enemyUnits.erase(target)
	_chapter.playerUnits.append(target)
	target.faction = &"player"
	target.is_boss = false
	target.storyGuest = true
	target.hasActed = true
	target.hasMoved = true

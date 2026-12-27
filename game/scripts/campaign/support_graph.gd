extends RefCounted

const Paths := preload("res://scripts/studio/archive_paths.gd")
const ASSIST := 5
const FIGHT := 2


static func read(source: Dictionary) -> Dictionary:
	var packed: Variant = source.get("campaign_document", {}).get("supports")
	if packed is Dictionary:
		return packed
	if not source.is_empty() and source.get("project_id") != Paths.BUILTIN_PROJECT_ID:
		return {}
	var path := Paths.source_path(Paths.BUILTIN_PROJECT_DIR + "/supports.json")
	if path.is_empty() or not FileAccess.file_exists(path):
		return {}
	var envelope: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return envelope.document if envelope is Dictionary and envelope.get("document") is Dictionary else {}


static func _role(unit: Dictionary) -> String:
	var id := str(unit.get("characterId", ""))
	if id.is_empty():
		id = str(unit.get("assetId", "")).trim_prefix("char_")
	return id if not id.is_empty() else str(unit.get("name", ""))


# 战斗内增量跟随行动者进入续战存档。胜利时才按图谱过滤、合并双向关系。
static func _award(actor: Dictionary, ally: Dictionary, amount: int, participants: Dictionary) -> void:
	if actor.get("faction") != &"player" or ally.get("faction") != &"player" or ally.get("isDead", false):
		return
	var id := _role(ally)
	if id.is_empty() or id == _role(actor):
		return
	var gains: Dictionary = actor.get_or_add("supportGains", {})
	gains[id] = int(gains.get(id, 0)) + amount
	# 一次行动可能同时支援多人，表现按战场单位去重。
	participants[actor.id] = true
	participants[ally.id] = true


static func fight(actor: Dictionary, units: Array) -> Dictionary:
	var participants := {}
	if actor.get("faction") != &"player" or actor.get("isDead", false):
		return participants
	for ally: Dictionary in units:
		if GridSystem.distance(actor.position, ally.position) == 1:
			_award(actor, ally, FIGHT, participants)
	return participants


static func skill(actor: Dictionary, result: Dictionary, grid: GridSystem) -> Dictionary:
	var participants := {}
	for heal: Dictionary in result.healed:
		if heal.hp_delta > 0:
			_award(actor, heal.unit, ASSIST, participants)
	for buff: Dictionary in result.buffed:
		_award(actor, buff.unit, ASSIST, participants)
	if grid != null and (not result.hits.is_empty() or not result.missed.is_empty()):
		participants.merge(fight(actor, grid.units.values()))
	return participants


static func key(a: String, b: String) -> String:
	return a + ":" + b if a < b else b + ":" + a


## 只带入已看完对话的最高等级，以本场单位 ID 双向索引，不写入营地名册。
static func apply_ranks(graph: Dictionary, progress: Dictionary, units: Array) -> void:
	var aliases := {}
	for node: Dictionary in graph.get("nodes", []):
		aliases[node.get("battleName", node.name)] = node.id
	var deployed := {}
	for unit: Dictionary in units:
		unit.erase("supportRanks")
		var role := _role(unit)
		deployed[aliases.get(role, role)] = unit
	var seen: Array = progress.get("seen", [])
	for edge: Dictionary in graph.get("edges", []):
		if not deployed.has(edge.source) or not deployed.has(edge.target):
			continue
		var a: Dictionary = deployed[edge.source]
		var b: Dictionary = deployed[edge.target]
		var best := ""
		for scene: Dictionary in edge.scenes:
			var rank: String = scene.support.rank
			if scene.id in seen and rank in ["C", "B", "A"] and (best.is_empty() or rank < best):
				best = rank
		if not best.is_empty():
			a.get_or_add("supportRanks", {})[b.id] = best
			b.get_or_add("supportRanks", {})[a.id] = best


static func settle(graph: Dictionary, progress: Dictionary, units: Array) -> Dictionary:
	var updated := progress.duplicate(true)
	var names := {}
	var allowed := {}
	for node: Dictionary in graph.get("nodes", []):
		names[node.get("battleName", node.name)] = node.id
	for edge: Dictionary in graph.get("edges", []):
		allowed[key(edge.source, edge.target)] = int(edge.initial)
	var points: Dictionary = updated.get_or_add("points", {})
	for actor: Dictionary in units:
		var role := _role(actor)
		var gains: Dictionary = actor.get("supportGains", {})
		for other in gains:
			var pair := key(names.get(role, role), names.get(other, other))
			if allowed.has(pair):
				points[pair] = int(points.get(pair, allowed[pair])) + int(gains[other])
	return updated


static func available(graph: Dictionary, progress: Dictionary, chapter: int, roster: Array, choices: Array = []) -> Array:
	var names := {"narrator": "旁白"}
	var aliases := {}
	for node: Dictionary in graph.get("nodes", []):
		names[node.id] = node.name
		aliases[node.get("battleName", node.name)] = node.id
	var present := {}
	for unit: Dictionary in roster:
		if not unit.get("isDead", false):
			var role := _role(unit)
			present[aliases.get(role, role)] = true
	var seen: Array = progress.get("seen", [])
	var out := []
	for edge: Dictionary in graph.get("edges", []):
		if not present.has(edge.source) or not present.has(edge.target):
			continue
		var pair := key(edge.source, edge.target)
		var points := int(progress.get("points", {}).get(pair, edge.initial))
		for scene: Dictionary in edge.scenes:
			var s: Dictionary = scene.support
			if scene.id in seen or points < int(s.required_points):
				continue
			if chapter < int(s.min_chapter) or chapter > int(s.max_chapter):
				continue
			var requires: Dictionary = s.get("requires", {})
			if requires.get("route") == "B" and "route_b_crush_theocracy" not in choices:
				continue
			if requires.has("choice") and requires.choice not in choices:
				continue
			if s.requires_scene != null and s.requires_scene not in seen:
				continue
			out.append({"id": scene.id, "lines": scene.lines, "names": names,
				"label": "%s × %s · %s · %s（♥ %d）" % [names[edge.source], names[edge.target], s.rank, scene.title, points]})
	return out


static func valid(progress: Variant) -> bool:
	if not progress is Dictionary or not progress.get("points", {}) is Dictionary or not progress.get("seen", []) is Array:
		return false
	for value: Variant in progress.get("points", {}).values():
		if typeof(value) not in [TYPE_INT, TYPE_FLOAT] or value < 0 or value != int(value):
			return false
	return true

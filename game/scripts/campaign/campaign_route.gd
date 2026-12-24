## 章节由 flow.id 标识。同一战场可在不同章节出现，通关地图集合只用于奖励和重打。
extends RefCounted


static func groups_for(opening: Dictionary) -> Dictionary:
	if not opening.get("flow") is Dictionary:
		return {}
	var start := str(opening.flow.get("id", ""))
	if start.is_empty():
		return {}
	var groups := {start: opening.flow}
	for group: Dictionary in opening.get("nextFlows", []):
		groups[group.id] = group
	return groups


static func missing_groups(groups: Dictionary) -> Dictionary:
	var missing := {}
	for group: Dictionary in groups.values():
		for edge: Dictionary in group.get("transitions", []):
			if not groups.has(edge.to):
				missing[edge.to] = true
	return missing


static func build(data: Dictionary, battle_maps: Dictionary) -> Dictionary:
	var opening: Variant = data.get("opening")
	if not opening is Dictionary:
		return {}
	var groups := groups_for(opening)
	if groups.is_empty():
		return {}
	var start: String = opening.flow.id
	# 旧版只打包到首战。仅补全已明确指向的 flowId，不推断世界地图标记之间的连线。
	var missing := missing_groups(groups)
	var world: Variant = data.get("worldMap")
	if not missing.is_empty() and world is Dictionary and world.get("points") is Array:
		for point: Variant in world.points:
			if point is Dictionary and missing.has(point.get("flowId")) and battle_maps.has(point.get("mapId")):
				groups[point.flowId] = {"id": point.flowId, "name": point.get("text", ""), "legacy": true,
					"nodes": [{"kind": "map", "refId": point.mapId}], "edges": []}
	var battles := {}
	for group: Dictionary in groups.values():
		for node: Dictionary in group.get("nodes", []):
			if node.get("kind") == "map":
				if battle_maps.has(node.refId):
					battles[group.id] = battle_maps[node.refId].id
				break
	if battles.is_empty():
		return {}
	var route := {"start": start, "groups": groups, "battles": battles}
	route.first = destinations(route, start)
	return route


## 遍历纯剧情章节，只返回尚未跨过任何战斗就能到达的战场。选择分支前不替玩家选路。
static func destinations(route: Dictionary, flow: String, after := false) -> Dictionary:
	var pending := [flow]
	if after:
		pending.clear()
		for edge: Dictionary in route.groups.get(flow, {}).get("transitions", []):
			pending.append(edge.to)
	var result := {}
	var visited := {}
	while not pending.is_empty():
		var id: String = pending.pop_back()
		if visited.has(id):
			continue
		visited[id] = true
		if route.battles.has(id):
			result[id] = route.battles[id]
			continue
		for edge: Dictionary in route.groups.get(id, {}).get("transitions", []):
			pending.append(edge.to)
	return result


static func target(route: Dictionary, cursor: Dictionary) -> String:
	if route.is_empty():
		return ""
	var flow: String = cursor.get("flow", route.start)
	match cursor.get("stage", "play"):
		"battle":
			return route.battles.get(flow, "")
		"end":
			return ""
	var after: bool = cursor.get("stage") == "after"
	var next: String = cursor.get("next", "")
	var options := destinations(route, next) if after and not next.is_empty() else destinations(route, flow, after)
	return options.values()[0] if options.size() == 1 else ""


## 没有剧情位置的旧档仅沿可确认的已通关路线接续。岔路不明确时重新显示选择。
static func recover(route: Dictionary, completed: Array, seen: Array, last: String) -> Dictionary:
	var cursor := {"flow": route.start, "stage": "play"}
	var options: Dictionary = route.first
	var visited := {}
	while not options.is_empty():
		var cleared := options.keys().filter(func(id): return options[id] in completed)
		if cleared.size() != 1 or visited.has(cleared[0]):
			break
		var flow: String = cleared[0]
		visited[flow] = true
		cursor = {"flow": flow, "stage": "after"}
		options = destinations(route, flow, true)
	if not last.is_empty() and last not in completed and last in options.values():
		return {"flow": options.find_key(last), "stage": "battle"}
	if visited.is_empty() and options.size() == 1 and ("chain_done" in seen or ("done" in seen and options.has(route.start))):
		return {"flow": options.keys()[0], "stage": "battle"}
	return cursor

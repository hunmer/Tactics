## scene_portals_contract.gd — 场景地图出入口：解析、工作区数据可用性、冒险模式切图。
## 1) scene_portals.parse 宽容规则；2) 工作区里每个入口的目标图存在、门口格从主角起点
## 走得到、到达格可站立且能走回该图的入口；3) 冒险主界面：目标未发布时不显示入口，
## 点击门口走过去进门，落在指定格子，再按 E 原路返回；4) 工作台「在 Godot 测试」
## 从工作区读取目标图，灰石关驿站 ↔ 议事厅往返。
extends SceneTree

const AmbientAnimals = preload("res://scripts/iso/ambient_animals.gd")
const MapAnimal = preload("res://scripts/iso/map_animal.gd")
const Loader := preload("res://scripts/core/battlefield_loader.gd")
const Portals := preload("res://scripts/core/scene_portals.gd")
const Layout := preload("res://scripts/core/building_layout.gd")
const Workspace := preload("res://scripts/studio/workspace_scenes.gd")
const Config := preload("res://scripts/campaign/campaign_config.gd")
const Iso := preload("res://scripts/iso/iso_projection_3d.gd")
const Grid := preload("res://scripts/systems/grid_system.gd")

var _fails := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if not ok:
		_fails += 1
		printerr("FAIL: " + label)


func _run() -> void:
	_check_parse()
	_check_workspace()
	await _check_campaign()
	await _check_preview()
	if _fails == 0:
		print("SCENE_PORTALS_CONTRACT_OK")
	quit(1 if _fails > 0 else 0)


func _door(patch := {}) -> Dictionary:
	var door := {"id": "door", "label": "进入酒馆", "x": 1, "y": 0, "to": {"map": "inn", "x": 3.0, "y": 1}}
	door.merge(patch, true)
	return door


func _check_parse() -> void:
	_check(not Portals.parse({}, 4, 4).ok, "非数组整体拒绝")
	var good := Portals.parse([_door()], 4, 4)
	_check(good.warnings.is_empty() and good.portals == [{"id": "door", "label": "进入酒馆",
		"cell": Vector2i(1, 0), "map": "inn", "arrival": Vector2i(3, 1)}], "合法入口规范化")
	var mixed := Portals.parse([null, _door({"x": 4}), _door({"y": 0.5}), _door({"label": " "}), _door({"extra": 1}),
		_door({"to": {"map": "", "x": 0, "y": 0}}), _door({"to": {"map": "a", "x": -1, "y": 0}}),
		_door(), _door({"x": 2}), _door({"id": "same_cell"})], 4, 4)
	_check(mixed.ok and mixed.portals.size() == 1 and mixed.warnings.size() == 9, "坏条目、重复 id 与同格入口逐条丢弃")
	var battle := Loader.load_battlefield_inline({"rows": ["...."], "portals": [_door()],
		"playerUnits": [{"class": "swordsman", "x": 0, "y": 0}], "enemyUnits": [{"class": "soldier", "x": 3, "y": 0}]})
	_check(battle.ok and not battle.chapter.has("portals"), "战斗地图忽略入口")


func _check_workspace() -> void:
	var linked := 0
	for map_id: String in Workspace._maps(""):
		var info := Workspace.read_document(Workspace.map_directory(map_id))
		_check(not info.is_empty(), "%s 工作区文档完整" % map_id)
		if not info.has("portals"):
			continue
		var loaded := Workspace.load_scene(map_id)
		_check(loaded.ok, "%s 加载：%s" % [map_id, loaded.get("error", "")])
		if not loaded.ok:
			continue
		var chapter: Dictionary = loaded.chapter
		_check(chapter.portals.size() == info.portals.size(), "%s 的入口全部有效" % map_id)
		var reachable := _reachable(chapter, chapter.playerUnits[0].position)
		for portal: Dictionary in chapter.portals:
			linked += 1
			var name := "%s/%s" % [map_id, portal.id]
			_check(reachable.has(portal.cell), "%s 门口格走得到" % name)
			_check(Workspace.has(portal.map), "%s 目标地图存在" % name)
			var target := Workspace.load_scene(portal.map)
			if not target.ok:
				continue
			var inside := _reachable(target.chapter, portal.arrival)
			_check(not inside.is_empty(), "%s 到达格可站立" % name)
			var back: Array = target.chapter.get("portals", []).filter(func(p): return p.map == map_id)
			_check(back.any(func(p): return inside.has(p.cell)), "%s 能从目标图走回来" % name)
	print("工作区入口 ", linked)
	_check(linked >= 2, "工作区至少有一对入口")


## 按小镇的逐格规则（可站立、非水、不穿居民、高差 ≤1）求可达格；起点不可站立返回空。
func _reachable(chapter: Dictionary, start: Vector2i) -> Dictionary:
	var grid := Grid.new(chapter.width, chapter.height, chapter.map)
	grid.apply_buildings(chapter.get("buildings", []), chapter.get("user_assets", {}))
	var residents := {}
	for npc in chapter.npcUnits:
		residents[npc.position] = true
	var free := func(cell: Vector2i) -> bool:
		return grid.in_bounds(cell.x, cell.y) and grid.can_stand(cell.x, cell.y) \
			and chapter.map[cell.y][cell.x] != &"water" and not residents.has(cell)
	if not free.call(start):
		return {}
	var level := func(cell: Vector2i) -> int: return Loader.building_ground_level(chapter.map, chapter.get("block_layout", {}), cell)
	var seen := {start: true}
	var queue: Array[Vector2i] = [start]
	while not queue.is_empty():
		var at: Vector2i = queue.pop_back()
		for direction: Vector2i in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
			var next := at + direction
			if not seen.has(next) and free.call(next) and absi(level.call(at) - level.call(next)) <= 1:
				seen[next] = true
				queue.append(next)
	return seen


func _check_campaign() -> void:
	var hero := [{"class": "swordsman", "name": "队长", "x": 0, "y": 1}]
	var maps := {
		"street": {"id": "street", "name": "街道", "mapType": "scene", "rows": ["......", "......"], "playerUnits": hero, "npcUnits": [],
			"portals": [_door({"x": 3, "y": 0}), _door({"id": "sealed", "label": "封死的门", "x": 5, "y": 1, "to": {"map": "nowhere", "x": 0, "y": 0}})]},
		"inn": {"id": "inn", "name": "酒馆内", "indoor": true, "mapType": "scene", "rows": ["....", "...."], "playerUnits": hero, "npcUnits": [],
			"animals": [{"species": "fox", "x": 1, "y": 0}],
			"portals": [_door({"id": "exit", "label": "回到街道", "x": 3, "y": 0, "to": {"map": "street", "x": 3, "y": 1}})]},
		"field": {"id": "field", "name": "战场", "rows": ["...."], "playerUnits": hero.map(func(u): return u.merged({"y": 0}, true)),
			"enemyUnits": [{"class": "soldier", "x": 3, "y": 0}]},
	}
	var loader := func(source: String) -> Dictionary: return Loader.load_battlefield_inline(maps[source].duplicate(true))
	var context := Config.set_context({"version": 1, "rewards": {}, "levels": [
		{"id": "l1", "name": "战场", "source": "field"},
		{"id": "s1", "name": "街道", "source": "street", "mapType": "scene", "isDefault": true},
		{"id": "s2", "name": "酒馆内", "source": "inn", "mapType": "scene"},
	]}, "portals", {"source_loader": loader})
	_check(context.ok, "测试战役注入：%s" % context.get("error", ""))
	var session := root.get_node("CampaignSession")
	_check(session.scene_for_map("inn").get("id") == "s2" and session.scene_for_map("nowhere").is_empty(), "按地图 id 找到已发布场景")
	session._state = {"id": "test", "name": "test", "gold": 0, "inventory": [], "roster": [], "completed_levels": [], "story_cursor": {}, "saved_at": 0.0}
	var main = load("res://scenes/Campaign.tscn").instantiate()
	main.srpg_ui = false
	root.add_child(main)
	main.srpg_ui = true
	_check(await main._enter_home(), "进入默认场景")
	var street = main._town
	_check(street._portals.size() == 1 and street._markers.doors.size() == 1, "目标未发布的入口不显示")
	_check(street.board.get_children().any(func(node): return node is AmbientAnimals), "室外启用随机小动物")
	street.interact()
	await process_frame
	_check(main._town == street, "远离门口按 E 不会进门")
	street.walk_to_screen(street.renderer.top_center_for(3, 0))
	_check(street._target_portal.get("id") == "door", "点击门口格设为进门目标")
	await _until(func() -> bool:
		if main._town.chapter.id == &"street" and not main._loading_town:
			main._town.poll_movement(0.0)
		return main._town.chapter.id == &"inn" and not main._loading_town)
	var inn = main._town
	_check(inn.chapter.id == &"inn", "走到门口后切到目标地图")
	_check(not inn.board.get_children().any(func(node): return node is AmbientAnimals or node is MapAnimal),
		"室内不生成随机或预置小动物")
	inn.set_lighting_cycle_progress(0.0)
	_check(not inn._sunlight.sun.is_visible_in_tree() and not inn._sunlight.moon.is_visible_in_tree()
		and not inn.renderer.atmosphere.visible, "冒险室内不显示日光、月光和天气")
	var spot: Vector2i = Iso.world_to_grid(inn.actor.global_position)
	_check(inn.hero.position == Vector2i(3, 1) and spot == Vector2i(3, 1), "主角与立绘都落在到达格")
	_check(inn.grid.unit_at(0, 1).is_empty(), "地图自带的主角位置已空出")
	_check(inn.nearby.get("portal", {}).get("id") == "exit" and "回到街道" in inn._hint.text, "门旁显示进门提示")
	inn.interact()
	await _until(func() -> bool: return main._town.chapter.id == &"street" and not main._loading_town)
	_check(main._town.chapter.id == &"street" and main._town.hero.position == Vector2i(3, 1), "按 E 原路返回街道")
	Config.clear_context()
	main.queue_free()
	await process_frame


func _check_preview() -> void:
	var battle = load("res://scenes/Battle.tscn").instantiate()
	battle._studio_map_preview = true
	battle.chapter = Workspace.load_scene("fr_greystone_pass_inn").chapter
	root.add_child(battle)
	await process_frame
	for step: Array in [["fr_greystone_pass_inn", "in_greystone_council"], ["in_greystone_council", "fr_greystone_pass_inn"]]:
		var town = battle.get_node("Town")
		_check(String(town.chapter.id) == step[0], "场景测试当前地图 %s" % step[0])
		var doors: Array = town._portals.filter(func(p): return p.map == step[1])
		_check(doors.size() == 1, "%s 有通往 %s 的入口" % step)
		if doors.is_empty():
			break
		town._enter_portal(doors[0])
		await _until(func(): return battle.get_node("Town").chapter.id == StringName(step[1]) and not battle._room_transition.busy)
		town = battle.get_node("Town")
		_check(String(town.chapter.id) == step[1] and town.hero.position == doors[0].arrival, "场景测试切到 %s 的到达格" % step[1])
	battle.queue_free()
	await process_frame


func _until(done: Callable) -> void:
	var deadline := Time.get_ticks_msec() + 5000
	while Time.get_ticks_msec() < deadline:
		if done.call():
			return
		await process_frame
	_check(false, "等待切图超时")

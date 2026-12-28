## systems/grid_system.gd — 网格世界模型（对应 src/systems/GridSystem.ts）
##
## 持有地形矩阵 + 单位占位；提供：
##   - compute_move_range  Dijkstra（考虑地形消耗、单位和建筑阻挡）
##   - compute_attack_range 移动范围与攻击范围【解耦】（攻击范围仅反映"原地能打到哪里"）
##   - find_path           A*（曼哈顿启发，显示移动轨迹）
##
## 地形用 StringName(TerrainType) 矩阵传入；单位用 UnitData dict。

class_name GridSystem
extends RefCounted

# 显式 preload（class_name 全局注册在编辑器缓存未刷新时可能 unknown identifier）
const BuildingLayoutScript = preload("res://scripts/core/building_layout.gd")
const FacingRules = preload("res://scripts/systems/facing_rules.gd")
const BlockLayout = preload("res://scripts/core/block_layout.gd")

var width: int
var height: int
# tiles[y][x] = TileData dict（拷贝自 TerrainData.TERRAIN）
var tiles: Array = []
# units: unitId(StringName) -> UnitData dict
var units: Dictionary = {}
# cell_to_unit[y][x] = unitId or null
var cell_to_unit: Array = []
# 建筑占用格：{"x,y" -> instance_id}（apply_buildings 派生；阻挡移动/寻路，不挡攻击射程）
var building_cells: Dictionary = {}
# 保留 tiles 中的水面供渲染。移动与战斗属性从桥面读取。
var bridge_cells: Dictionary = {}


func _init(w: int, h: int, terrain: Array, layout: Dictionary = {}) -> void:
	width = w
	height = h
	tiles = []
	for y in range(h):
		var row: Array = []
		for x in range(w):
			var tile := TerrainData.get_tile(terrain[y][x])
			if not layout.is_empty():
				tile.z = BlockLayout.z_at(layout, Vector2i(x, y), width)
			row.append(tile)
		tiles.append(row)
	cell_to_unit = []
	for y in range(h):
		cell_to_unit.append([])
		for x in range(w):
			cell_to_unit[y].append(null)


func in_bounds(x: int, y: int) -> bool:
	return x >= 0 and y >= 0 and x < width and y < height


## 注入建筑占用（文档 buildings + 素材快照派生；battle/runner 两条构建链路共用）。
## 替换语义：整体覆盖既有占用（编辑器撤销/重复重建不残留幽灵占用）。
## 越界格忽略（文档校验已拒绝越界）。
func apply_buildings(buildings: Array, assets: Dictionary) -> void:
	building_cells = BuildingLayoutScript.blocking_occupancy(buildings, assets)
	bridge_cells.clear()
	for entry: Dictionary in buildings:
		var render: Dictionary = assets.get(entry.get("asset_id", ""), {}).get("render", {})
		if not render.get("interior", {}).get("bridge_deck", false):
			continue
		for cell: Vector2i in BuildingLayoutScript.occupied_cells(entry, assets):
			if in_bounds(cell.x, cell.y) and not is_building_cell(cell.x, cell.y):
				bridge_cells[cell] = TerrainData.get_tile(&"plain")
				bridge_cells[cell].z = tiles[cell.y][cell.x].get("z", 0)


## 该格是否被建筑占用（阻挡站立/移动/寻路；不支持登楼）。
func is_building_cell(x: int, y: int) -> bool:
	return building_cells.has("%d,%d" % [x, y])


## 该格是否可站立（可通行地形且无建筑占用）；单位放置/传送/增援落点共用。
func can_stand(x: int, y: int) -> bool:
	if not in_bounds(x, y):
		return false
	if is_building_cell(x, y):
		return false
	var tile: Dictionary = tile_at(x, y)
	return bool(tile.get(&"walkable", false))


func tile_at(x: int, y: int) -> Dictionary:
	if not in_bounds(x, y):
		return {}
	return bridge_cells.get(Vector2i(x, y), tiles[y][x])


func unit_at(x: int, y: int) -> Dictionary:
	if not in_bounds(x, y):
		return {}
	var id = cell_to_unit[y][x]
	if id == null:
		return {}
	return units.get(id, {})


## 注册/移动单位到指定位置
## 目标格被建筑占用时拒绝落子（防御：正常链路已被 loader 校验与移动阻挡拦截；
## 传送/推退等直接调用方若违规，单位留在原地并告警）
## 移动落位时同步维护逻辑朝向：单位面向移动方向（FacingRules.face_move，
## from=旧 position → to=新格；原地重放 delta 为零不动朝向）。
func place_unit(unit: Dictionary, x: int, y: int, airborne := false) -> void:
	var pos: Vector2i = unit[&"position"]
	if not airborne and is_building_cell(x, y):
		push_warning("[grid] 单位 %s 试图落位建筑格 (%d,%d)，已拒绝" % [str(unit.get(&"id", "?")), x, y])
		return
	if cell_to_unit[y][x] != null and cell_to_unit[y][x] != unit.id:
		return
	if in_bounds(pos.x, pos.y) and cell_to_unit[pos.y][pos.x] == unit.id:
		cell_to_unit[pos.y][pos.x] = null
	FacingRules.face_move(unit, pos, Vector2i(x, y))
	unit[&"position"] = Vector2i(x, y)
	units[unit[&"id"]] = unit
	cell_to_unit[y][x] = unit[&"id"]


func remove_unit(unit: Dictionary) -> void:
	var pos: Vector2i = unit[&"position"]
	if in_bounds(pos.x, pos.y):
		cell_to_unit[pos.y][pos.x] = null
	unit[&"isDead"] = true
	units.erase(unit[&"id"])


# 单元格 key 用 "x,y" 字符串（与 TS 版 Map<string,number> 一致）
static func _key(x: int, y: int) -> String:
	return "%d,%d" % [x, y]

const DIRS := [[1,0],[-1,0],[0,1],[0,-1]]


## 友军只占落点，经过时按地形计费。未指定阵营时所有单位均阻路。
func _move_cost(origin: Vector2i, x: int, y: int, move_type: StringName, faction: StringName) -> int:
	if move_type == &"town_flight":
		return 1 if in_bounds(x, y) and cell_to_unit[y][x] == null else 99
	if not can_stand(x, y):
		return 99
	if cell_to_unit[y][x] != null and (faction == &"" or unit_at(x, y).get(&"faction") != faction):
		return 99
	var tile := tile_at(x, y)
	if move_type != &"flying" and tile.has("z"):
		var from_z: int = tile_at(origin.x, origin.y).get("z", 0)
		if absi(int(tile.z) - from_z) > 1:
			return 99
	return tile[&"move_cost"].get(move_type, 99)


## Dijkstra：从 (sx,sy) 出发，移动类型 move_type、移动力 mov 的所有可达格子。
## 返回 { "x,y" -> cost }，包括起点。
func compute_move_range(
	sx: int, sy: int, move_type: StringName, mov: int, ally_faction: StringName
) -> Dictionary:
	var result: Dictionary = {}
	if BuffSystem.trapped(unit_at(sx, sy)):
		mov = 0
	var costs := {_key(sx, sy): 0}
	# 优先队列用数组 + 每次 sort（MVP 够用，与 TS 版一致）
	var queue: Array = [{ &"x": sx, &"y": sy, &"cost": 0 }]
	while not queue.is_empty():
		queue.sort_custom(func(a, b): return a[&"cost"] < b[&"cost"])
		var cur: Dictionary = queue.pop_front()
		var k := _key(cur[&"x"], cur[&"y"])
		if cur.cost != costs[k]:
			continue
		if cur.cost == 0 or cell_to_unit[cur.y][cur.x] == null:
			result[k] = cur.cost
		for d in DIRS:
			var nx: int = cur[&"x"] + d[0]
			var ny: int = cur[&"y"] + d[1]
			var cost: int = _move_cost(Vector2i(cur.x, cur.y), nx, ny, move_type, ally_faction)
			if cost >= 99:
				continue
			var new_cost: int = cur[&"cost"] + cost
			if new_cost > mov:
				continue
			var nk := _key(nx, ny)
			if not costs.has(nk) or new_cost < costs[nk]:
				costs[nk] = new_cost
				queue.append({ &"x": nx, &"y": ny, &"cost": new_cost })
	return result


## 多目标 Dijkstra。追到可出手的格子，允许绕路时暂时远离目标。
## 按累计移动消耗分桶，每格同时记录本回合能走到的最远路径前缀。
func pursuit_stop(unit: Dictionary, targets: Array, reach: Array) -> Vector2i:
	var goals := {}
	var radius := maxi(1, reach[1])
	var minimum := maxi(1, reach[0])
	for target: Dictionary in targets:
		if target.isDead:
			continue
		for dx in range(-radius, radius + 1):
			var span := radius - absi(dx)
			for dy in range(-span, span + 1):
				if absi(dx) + absi(dy) >= minimum:
					goals[target.position + Vector2i(dx, dy)] = true
	return move_toward_cells(unit, goals)


## 敌我双方的进攻与抵达目标共用最短路径和移动预算。
func move_toward_cells(unit: Dictionary, goals: Dictionary) -> Vector2i:
	var start: Vector2i = unit.position
	var budget: int = unit.stats.mov
	if goals.is_empty() or goals.has(start) or BuffSystem.trapped(unit):
		return start
	var buckets := [[start]]
	var stops := {start: start}
	var cost := 0
	while cost < buckets.size():
		for cell: Vector2i in buckets[cost]:
			if goals.has(cell) and cell_to_unit[cell.y][cell.x] == null:
				return stops[cell]
			for delta in DIRS:
				var next := cell + Vector2i(delta[0], delta[1])
				# 入格消耗只取决于目的格，首次从最低成本的邻格发现时已是最短路。
				if stops.has(next):
					continue
				var step := _move_cost(cell, next.x, next.y, unit.moveType, unit.faction)
				if step >= 99 or step > budget:
					continue
				var total := cost + step
				stops[next] = next if total <= budget and cell_to_unit[next.y][next.x] == null else stops[cell]
				while buckets.size() <= total:
					buckets.append([])
				buckets[total].append(next)
		cost += 1
	return start


## 计算单位的【移动范围】与【攻击范围】——两个相互独立的概念。
## attack_tiles 仅反映"原地能打到哪里"，与移动范围解耦（保留原设计意图）。
## 返回 { moveRange:{}, attackTiles:{}(用 set 语义的 Dictionary) }
func compute_attack_range(
	sx: int, sy: int, unit: Dictionary
) -> Dictionary:
	var move_range := compute_move_range(sx, sy, unit[&"moveType"], unit[&"stats"][&"mov"], unit[&"faction"])
	var r: Array = ProfessionData.unit_attack_range(unit)
	var min_r: int = r[0]
	var max_r: int = r[1]
	var attack_tiles: Dictionary = {}
	if max_r > 0:
		var visited: Dictionary = { _key(sx, sy): true }
		var q: Array = [{ &"x": sx, &"y": sy, &"d": 0 }]
		while not q.is_empty():
			var cur: Dictionary = q.pop_front()
			var d: int = cur[&"d"]
			if d >= max_r:
				continue
			for delta in DIRS:
				var nx: int = cur[&"x"] + delta[0]
				var ny: int = cur[&"y"] + delta[1]
				var k := _key(nx, ny)
				if visited.has(k) or not in_bounds(nx, ny):
					continue
				visited[k] = true
				var next_d: int = d + 1
				if next_d >= min_r and next_d <= max_r:
					attack_tiles[k] = true
				q.append({ &"x": nx, &"y": ny, &"d": next_d })
	return { &"moveRange": move_range, &"attackTiles": attack_tiles }


## A* 寻路（显示移动轨迹）。返回 [Vector2i, ...] 或空数组（无路）。
## 自由移动按步数计费，战斗默认按地形移动力计费。
func find_path(start: Vector2i, goal: Vector2i, move_type: StringName, max_cost: int,
		uniform_cost := false, can_cross := Callable()) -> Array:
	if start.x == goal.x and start.y == goal.y:
		return [start]
	if not in_bounds(goal.x, goal.y) or cell_to_unit[goal.y][goal.x] != null:
		return []
	var faction: StringName = &"" if uniform_cost else unit_at(start.x, start.y).get(&"faction", &"")
	var h := func(a: Vector2i, b: Vector2i) -> int: return abs(a.x - b.x) + abs(a.y - b.y)
	# Node = { pos, g, f, parent(Node|null) }
	var start_node := { &"pos": start, &"g": 0, &"f": h.call(start, goal), &"parent": null }
	var open: Array = [start_node]
	var closed: Dictionary = {}
	while not open.is_empty():
		open.sort_custom(func(a, b): return a[&"f"] < b[&"f"])
		var cur: Dictionary = open.pop_front()
		var ck := _key(cur[&"pos"].x, cur[&"pos"].y)
		if closed.has(ck):
			continue
		closed[ck] = true
		var cp: Vector2i = cur[&"pos"]
		if cp.x == goal.x and cp.y == goal.y:
			var path: Array = []
			var n: Variant = cur
			while n != null:
				path.push_front((n as Dictionary)[&"pos"])
				n = (n as Dictionary)[&"parent"]
			return path
		for delta in DIRS:
			var nx: int = cp.x + delta[0]
			var ny: int = cp.y + delta[1]
			var cost: int = _move_cost(cp, nx, ny, move_type, faction)
			if cost >= 99:
				continue
			if can_cross.is_valid() and not can_cross.call(cp, Vector2i(nx, ny)):
				continue
			var g: int = cur[&"g"] + (1 if uniform_cost else cost)
			if g > max_cost:
				continue
			var k := _key(nx, ny)
			if closed.has(k):
				continue
			open.append({
				&"pos": Vector2i(nx, ny), &"g": g,
				&"f": g + h.call(Vector2i(nx, ny), goal), &"parent": cur,
			})
	return []


## 曼哈顿距离
static func distance(a: Vector2i, b: Vector2i) -> int:
	return abs(a.x - b.x) + abs(a.y - b.y)

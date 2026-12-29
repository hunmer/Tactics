## core/reinforcement_spawner.gd — 按回合增援的共享刷入逻辑（FE 式波次援军）
##
## 职责：消费 chapter["reinforcements"] 波次（由 battlefield_loader 解析产出），
## 在敌方回合开始时把满足轮次或战场条件的单位刷入
## grid / turn / 对应阵营列表。battle.gd（带演出）与 battle_runner.gd
## （无头自动化）共用同一实现，保证两条链路行为一致。
##
## 落点策略：优先用声明坐标；被占/不可站立时在半径 SEARCH_RADIUS 内找最近
## 可站立空格；找不到则丢弃该单位并打日志（安全兜底，不阻塞回合）。
##
## 与胜利判定的链路：刷入的单位追加进 chapter.enemyUnits，check_victory 的
## 敌存活集合自然纳入；未到点的波次经 pending_units() 并入敌集合，避免
## 「初始敌全灭即胜」漏掉还在路上的增援。

class_name ReinforcementSpawner
extends RefCounted

const FacingRules = preload("res://scripts/systems/facing_rules.gd")

## 落点被占时的邻近搜索半径（曼哈顿环）
const SEARCH_RADIUS := 3


## 敌军清空时仅提前最早一波敌援。未触发的剧情事件和我方到场时间不变。
static func spawn_on_clear(chapter: Dictionary, grid: GridSystem, turn: TurnManager) -> Array:
	if chapter.get("reinforcements", []).is_empty() or chapter.enemyUnits.is_empty() \
			or chapter.enemyUnits.any(func(u): return not u.isDead):
		return []
	while true:
		var next_turn := 0
		for wave: Dictionary in chapter.reinforcements:
			if wave.get("faction") == &"player":
				continue
			if next_turn == 0 or wave.turn < next_turn:
				next_turn = wave.turn
		if next_turn == 0:
			break
		var spawned := spawn_due(chapter, grid, turn, next_turn, true)
		if not spawned.is_empty():
			for unit: Dictionary in spawned:
				unit.reinforcementArrivalTurn = turn.turn_number
				unit.hasActed = true
			return spawned
		# 概率未命中或落点全部失效，继续找下一波。
	return []


## 百分比交叉相乘，避免取整提前触发。人数直接比较。
static func _matches(condition: Dictionary, value: int, scale := 1) -> bool:
	if condition.has("lte"):
		return value <= scale * condition.lte
	return value >= scale * condition.gte


static func _due(wave: Dictionary, chapter: Dictionary, number: int) -> bool:
	if wave.has("and"):
		return wave["and"].all(func(child): return _due(child, chapter, number))
	if wave.has("or"):
		return wave["or"].any(func(child): return _due(child, chapter, number))
	if wave.has("turn"):
		return wave.turn <= number
	if wave.has("enemy_remaining_percent"):
		var enemies: Array = chapter.enemyUnits
		var total := enemies.size() + pending_units(chapter).size()
		var alive := total - enemies.filter(func(u): return u.isDead).size()
		return total > 0 and _matches(wave.enemy_remaining_percent, alive * 100, total)
	var allies: Array = chapter.playerUnits
	if wave.has("player_occupies"):
		return allies.any(func(u): return not u.isDead and u.position == wave.player_occupies)
	if wave.has("player_deaths"):
		return _matches(wave.player_deaths, allies.filter(func(u): return u.isDead).size())
	if wave.has("player_hp_percent"):
		var hp := 0
		var capacity := 0
		for ally: Dictionary in allies:
			capacity += EquipmentData.capacity_hp(ally)
			if not ally.isDead:
				hp += int(ally.hp)
		return capacity > 0 and _matches(wave.player_hp_percent, hp * 100, capacity)
	return false


## 到点波次刷入。返回本回合实际刷入的单位列表（battle.gd 用它补 sprite）。
## 已消费（含整波丢弃）的波次从 chapter["reinforcements"] 移除，保证只触发一次
## （存档快照复制 chapter，恢复局不重复刷）。
static func spawn_due(chapter: Dictionary, grid: GridSystem, turn: TurnManager, turn_number: int, enemies_only := false) -> Array:
	var waves: Array = chapter.get("reinforcements", [])
	if waves.is_empty():
		return []
	var remaining: Array = []
	var spawned: Array = []
	# 先判定全部波次，避免新登场的单位改变同批次的血量、人数或占领状态。
	var due := []
	for w in waves:
		if (enemies_only and w.get("faction") == &"player") or not _due(w, chapter, turn_number):
			remaining.append(w)
		else:
			due.append(w)
	for w in due:
		var chance := float(w.get(&"chance", 1.0))
		if chance <= 0.0 or (chance < 1.0 and randf() >= chance):
			continue
		for u in ((w as Dictionary).get(&"units", []) as Array):
			var unit: Dictionary = u
			var pos: Vector2i = unit[&"position"]
			var spot := _find_spot(grid, pos)
			if spot.x < 0:
				push_warning("[reinforcement] 单位 %s 刷入失败：(%d,%d) 附近 %d 格内无空可站立格，已丢弃"
					% [String(unit.get(&"name", unit.get(&"id", &""))), pos.x, pos.y, SEARCH_RADIUS])
				continue
			if spot != pos:
				unit[&"position"] = spot
			unit[&"reinforcement"] = true
			grid.place_unit(unit, spot.x, spot.y)
			# 入场朝向：面向最近敌方（place_unit 的 face_move 对「出生即落位」零位移不设朝向）。
			FacingRules.orient_toward_nearest_enemy(unit, grid.units.values())
			(chapter["playerUnits" if unit.faction == &"player" else "enemyUnits"] as Array).append(unit)
			(turn.units as Array).append(unit)
			spawned.append(unit)
	chapter["reinforcements"] = remaining
	return spawned


## 未到点波次的敌军（并入 check_victory 的敌存活集合，防提前判胜）。
## dead 标志恒为 false（尚未入场），与 check_victory 只读 isDead 兼容。
static func pending_units(chapter: Dictionary) -> Array:
	var out: Array = []
	# 指定回合的援军必定会进入排程。条件事件未必触发，不能阻塞歼灭结算。
	for event: Dictionary in chapter.get("battle_events", []):
		if event.trigger.type != "turn" or event.id in chapter.get("triggered_events", []):
			continue
		if event.action.type == "reinforcement" and event.action.wave.get("faction") != &"player" and float(event.action.wave.get("chance", 1.0)) > 0.0:
			out.append_array(event.action.wave.units)
	for w in (chapter.get("reinforcements", []) as Array):
		if w.get("faction") == &"player" or float(w.get(&"chance", 1.0)) <= 0.0:
			continue
		for u in ((w as Dictionary).get(&"units", []) as Array):
			out.append(u)
	return out


## 找刷入落点：origin 可用直接用；否则按曼哈顿环由近到远找可站立空格。
## 返回 Vector2i(-1,-1) 表示放弃。
static func _find_spot(grid: GridSystem, origin: Vector2i) -> Vector2i:
	if _cell_free(grid, origin):
		return origin
	for r in range(1, SEARCH_RADIUS + 1):
		for dx in range(-r, r + 1):
			var dy := r - absi(dx)
			for cand: Vector2i in [Vector2i(origin.x + dx, origin.y + dy), Vector2i(origin.x + dx, origin.y - dy)]:
				if _cell_free(grid, cand):
					return cand
	return Vector2i(-1, -1)


static func _cell_free(grid: GridSystem, cell: Vector2i) -> bool:
	if not grid.in_bounds(cell.x, cell.y):
		return false
	# 建筑占用格不可刷入（与单位放置/传送共用 is_building_cell 阻挡语义）
	if grid.is_building_cell(cell.x, cell.y):
		return false
	if not grid.unit_at(cell.x, cell.y).is_empty():
		return false
	var tile: Dictionary = grid.tile_at(cell.x, cell.y)
	if not bool(tile.get(&"walkable", false)):
		return false
	return int(tile[&"move_cost"].get(&"foot", 99)) < 99

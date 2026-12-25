## 战斗范围预览。共用场景的棋盘、标记层和精灵表，维护路径、目标与危险格缓存。
extends RefCounted

const BattleThreatDataScript = preload("res://scripts/battle/battle_threat_data.gd")
const FacingRules = preload("res://scripts/systems/facing_rules.gd")
const PincerRules = preload("res://scripts/systems/pincer_rules.gd")

var grid: GridSystem
var range_overlay: RangeOverlay
var _unit_sprites: Dictionary
## 当前移动落点预览可攻击的敌方单位 ID。
var _attack_preview_ids: Dictionary = {}
## 固定范围按单位 ID 保存；签名变化时才重新计算危险格。
var _pinned_enemy_ids: Dictionary = {}
var _show_all_enemy_danger: bool = false
var _danger_signature: String = ""
## engage 标记缓存 key：hover/目标变化时才重查（_process 每帧调用，避免重复判定）。
var _engage_marks_key := ""


func _init(board_grid: GridSystem, overlay: RangeOverlay, sprites: Dictionary) -> void:
	grid = board_grid
	range_overlay = overlay
	_unit_sprites = sprites


## 统一更新入口（_process 每帧调）：defender 为空或场景不符时清理。
## 判定复用共享权威逻辑（PincerRules/FacingRules，与 CombatSystem.preview 同源），
## 表现层不复写结算口径。
func update_engagement_marks(selected_unit: Dictionary, defender: Dictionary, allies: Array, tile_count: int) -> void:
	if defender.is_empty() or selected_unit.is_empty():
		if not _engage_marks_key.is_empty():
			_engage_marks_key = ""
			range_overlay.clear_engagement_marks()
		return
	var key := "%s>%s|%d" % [String(selected_unit.get(&"id", &"")),
		String(defender.get(&"id", &"")), tile_count]
	if key == _engage_marks_key:
		return
	_engage_marks_key = key
	range_overlay.show_engagement_marks(build_engagement_marks(selected_unit, defender, allies))


## 组装背击/追击标记数据：背击=目标格（FacingRules.is_backstab，与预览面板
## atkBackstab 同式，不分武器类型）；追击=对侧友军格（物理武器才提示——
## PincerRules.pincer_partner + is_physical_weapon，与 preview/结算同口径）。
## allies 池由调用方传全量单位（turn.units / grid.units.values()），
## PincerRules 内部按阵营/存活/位置过滤。静态纯函数：契约测试直调。
static func build_engagement_marks(attacker: Dictionary, defender: Dictionary, allies: Array) -> Array:
	var marks: Array = []
	if FacingRules.is_backstab(attacker.position, defender):
		marks.append({
			cell = defender.position,
			kind = &"backstab",
			aim = _attack_line_dir(attacker.position, defender.position),
		})
	if PincerRules.is_physical_weapon(attacker):
		var partner: Dictionary = PincerRules.pincer_partner(attacker, defender, allies)
		if not partner.is_empty():
			marks.append({
				cell = partner.position,
				kind = &"pincer",
				aim = _attack_line_dir(partner.position, defender.position),
			})
	return marks


## 正交攻击线方向（斜向或同格返回 ZERO → 无向标记）。
static func _attack_line_dir(from: Vector2i, to: Vector2i) -> Vector2i:
	var dir := to - from
	if (dir.x != 0 and dir.y != 0) or dir == Vector2i.ZERO:
		return Vector2i.ZERO
	if dir.x != 0:
		return Vector2i(signi(dir.x), 0)
	return Vector2i(0, signi(dir.y))


func clear_attack_preview_targets() -> void:
	for unit_id: Variant in _attack_preview_ids.keys():
		var sprite := _unit_sprites.get(unit_id) as UnitSprite3D
		if is_instance_valid(sprite):
			sprite.set_attack_preview(false)
	_attack_preview_ids.clear()


func update_attack_preview_targets(selected_unit: Dictionary, target: Vector2i) -> void:
	var preview_targets: Dictionary = {}
	var reach: Array = ProfessionData.unit_attack_range(selected_unit)
	for enemy: Dictionary in _living_enemies():
		var distance: int = GridSystem.distance(target, enemy[&"position"])
		if distance < int(reach[0]) or distance > int(reach[1]):
			continue
		var unit_id: Variant = enemy.get(&"id", &"")
		preview_targets[unit_id] = true
	for unit_id: Variant in _attack_preview_ids.keys():
		if preview_targets.has(unit_id):
			continue
		var old_sprite := _unit_sprites.get(unit_id) as UnitSprite3D
		if is_instance_valid(old_sprite):
			old_sprite.set_attack_preview(false)
	for unit_id: Variant in preview_targets.keys():
		var sprite := _unit_sprites.get(unit_id) as UnitSprite3D
		if is_instance_valid(sprite):
			sprite.set_attack_preview(true)
	_attack_preview_ids = preview_targets


## hover 路径指示：选中单位时，按 hover 格类型画路径——
## - hover 移动范围内的空格 → 蓝色路径（移动路径，单位走过去）
## - hover 攻击范围内的敌方单位 → 红色路径（攻击路径）：找一个「武器射程内、可到达且未被他人占用」
##   的攻击站位，画从单位→站位的红色路径（单位走到站位就能打到目标）。
##   要求该站位在移动范围内（单位可达）——否则不显示（单位打不到该目标）。
## 否则清路径。
func update_hover_path(hover_cell: Vector2i, selected_unit: Dictionary, current_move_range: Dictionary) -> void:
	if selected_unit.is_empty():
		range_overlay.clear_path()
		range_overlay.clear_threat_arrows()
		clear_attack_preview_targets()
		return
	var key := "%d,%d" % [hover_cell.x, hover_cell.y]
	if current_move_range.has(key):
		update_attack_preview_targets(selected_unit, hover_cell)
	else:
		clear_attack_preview_targets()
	var hover_unit := grid.unit_at(hover_cell.x, hover_cell.y)
	if not hover_unit.is_empty() and hover_unit.faction != &"player":
		clear_attack_preview_targets()
		var stand := find_attack_stand(hover_cell, selected_unit, current_move_range)
		if stand.x >= 0:
			var atk_path := grid.find_path(selected_unit.position, stand, selected_unit.moveType, selected_unit.stats.mov)
			if not atk_path.is_empty() and atk_path.size() >= 2:
				range_overlay.show_path(atk_path, Color(1.0, 0.25, 0.25))
				range_overlay.clear_threat_arrows()
				return
		range_overlay.clear_path()
		range_overlay.clear_threat_arrows()
		return
	# 移动路径：hover 移动范围内的空格 → 蓝色路径 + 所有威胁该落点的敌人抛物线。
	if current_move_range.has(key):
		update_threat_arrows(selected_unit, hover_cell)
		var path := grid.find_path(selected_unit.position, hover_cell, selected_unit.moveType, selected_unit.stats.mov)
		if not path.is_empty() and path.size() >= 2:
			range_overlay.show_path(path, Color(0.25, 0.55, 1.0))   # 蓝
		else:
			# 当前站位也可能被敌方下回合攻击；无移动路径不能清掉威胁线。
			range_overlay.clear_path()
		return
	range_overlay.clear_path()
	range_overlay.clear_threat_arrows()


## —— 敌方危险预览与技能辅助范围（数据源 battle_threat_data.gd；钉住/全局两层） ——


## 按敌方下回合移动后的完整射程预警，每个能攻击落点的存活敌人各产生一条线。
func update_threat_arrows(selected_unit: Dictionary, target: Vector2i) -> void:
	if selected_unit.is_empty():
		range_overlay.clear_threat_arrows()
		return
	var sources: Array = BattleThreatDataScript.threats_to(
		grid, _living_enemies(), selected_unit, target,
		BattleThreatDataScript.DEFAULT_CRIT_THRESHOLD, true)
	range_overlay.show_threat_arrows(sources, target)


func _living_enemies() -> Array:
	var enemies: Array = []
	for unit_value: Variant in grid.units.values():
		var unit: Dictionary = unit_value
		if not bool(unit.get(&"isDead", false)) and unit.get(&"faction", &"") != &"player":
			enemies.append(unit)
	return enemies


func show_area_preview(unit: Dictionary, skill_id: StringName, center: Vector2i, valid: bool) -> void:
	var skill := SkillData.get_skill(skill_id)
	var centers := BattleThreatDataScript.tiles_in_range(grid, unit.position, skill.range)
	var coverage := BattleThreatDataScript.area_tiles(grid, unit.position, center, skill) if valid else {}
	range_overlay.show_area_tiles(centers, coverage)


func show_support_range(unit: Dictionary, skill_id: StringName) -> void:
	var skill: Dictionary = SkillData.get_skill(skill_id)
	if skill.get(&"targetType", &"") not in [&"self", &"ally", &"aoe_ally"]:
		clear_support_range()
		return
	var support: Dictionary = BattleThreatDataScript.tiles_in_range(grid, unit[&"position"], skill.get(&"range", [0, 0]))
	if skill.get(&"targetType", &"") == &"self":
		var pos: Vector2i = unit[&"position"]
		support = {"%d,%d" % [pos.x, pos.y]: true}
	range_overlay.show_support_tiles(support)


func clear_support_range() -> void:
	range_overlay.clear_support_tiles()


func toggle_enemy_danger(id: StringName) -> void:
	if _pinned_enemy_ids.has(id):
		_pinned_enemy_ids.erase(id)
	else:
		_pinned_enemy_ids[id] = true


func toggle_all_enemy_danger() -> void:
	_show_all_enemy_danger = not _show_all_enemy_danger


func refresh_enemy_danger(inspected_unit: Dictionary, mode: int) -> void:
	var inspected_id: StringName = &""
	if inspected_unit.get(&"faction", &"player") != &"player":
		inspected_id = inspected_unit.id
	# 没有要显示的危险范围时，避免每帧把全部单位的属性和武器转成字符串。
	if not _show_all_enemy_danger and _pinned_enemy_ids.is_empty() and inspected_id == &"":
		if not _danger_signature.is_empty():
			_danger_signature = ""
			range_overlay.clear_danger_tiles()
		return
	var enemies: Array = _living_enemies()
	var shown: Array = []
	var signature_parts: Array[String] = [str(_show_all_enemy_danger), str(mode)]
	for unit_value: Variant in grid.units.values():
		var unit: Dictionary = unit_value
		signature_parts.append(str([unit.get(&"id"), unit.get(&"position"), unit.get(&"isDead"), unit.get(&"stats"), unit.get(&"weapon"), unit.get(&"attackRange")]))
	for enemy: Dictionary in enemies:
		var id: StringName = enemy.get(&"id", &"")
		if _show_all_enemy_danger or _pinned_enemy_ids.has(id) or id == inspected_id:
			shown.append(enemy)
			signature_parts.append("显示:" + String(id))
	var signature: String = "|".join(signature_parts)
	if signature == _danger_signature:
		return
	_danger_signature = signature
	range_overlay.show_danger_tiles(BattleThreatDataScript.danger_tiles(grid, shown))


## 返回站位 Vector2i；找不到返回 Vector2i(-1,-1)。
func find_attack_stand(target_cell: Vector2i, selected_unit: Dictionary, current_move_range: Dictionary) -> Vector2i:
	var best := Vector2i(-1, -1)
	var best_len := 9999
	var attack_range: Array = ProfessionData.unit_attack_range(selected_unit)
	var min_range: int = int(attack_range[0])
	var max_range: int = int(attack_range[1])
	for move_key in current_move_range.keys():
		var p := (move_key as String).split(",")
		var stand := Vector2i(p[0].to_int(), p[1].to_int())
		if stand != selected_unit.position and not grid.unit_at(stand.x, stand.y).is_empty():
			continue
		var attack_dist := absi(stand.x - target_cell.x) + absi(stand.y - target_cell.y)
		if attack_dist < min_range or attack_dist > max_range:
			continue
		var path := grid.find_path(selected_unit.position, stand, selected_unit.moveType, selected_unit.stats.mov)
		if not path.is_empty() and path.size() < best_len:
			best_len = path.size()
			best = stand
	return best

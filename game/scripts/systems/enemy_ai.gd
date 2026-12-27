## systems/enemy_ai.gd — 敌方 AI 决策（对应 src/systems/EnemyAI.ts）
##
## 决策流程（从「只普攻」扩展为「普攻/技能/物品」三选一）：
##   1. 收集可停留格子 stops（移动范围内、未被占）。
##   2. 对每个 stop 枚举三类候选：
##      - 普攻：(stop, enemy_unit) → 伤害评分
##      - 技能：(stop, skill, skill_targets) → 技能效果评分
##      - 物品：(stop, item, item_targets) → 物品效果评分
##   3. 选全局最高分，返回 {moveTarget, action:{type, ...}}。
##   4. 无攻击/技能/物品候选时，按移动消耗追向可达攻击格。
##
## 返回结构：
##   { moveTarget: Vector2i|null,
##     attackTarget: UnitData|{},              # 向后兼容（普攻目标）
##     action: { type: "normal"/"skill"/"item", skillId?, itemId?, targets:[UnitData] } }
## 无技能/物品可用时 action.type="normal"，attackTarget 即旧字段。
##
## 难度：decide 第 4 参 difficulty（缺省 normal）。评分公式按 AIDifficulty.profile
## 正常及以上评估地形、命中率和移动施法，困难再考虑集火与夹击。

class_name EnemyAI
extends RefCounted

const AIDifficulty := preload("res://scripts/systems/ai_difficulty.gd")
const AIDifficultyScoring := preload("res://scripts/systems/ai_difficulty_scoring.gd")
## 状态收益权重：每点属性/HP × 剩余回合的估值（3 回合时与旧 buffValue×10 大致等价）。
const STATUS_VALUE_PER_TURN := 3.0
## 控制状态按"剥夺目标行动"估值，高于普通属性；每层的 value 为 -1。
const STATUS_CONTROL_WEIGHT := 10.0


static func alert_guard(unit: Dictionary) -> void:
	if unit.get("ai", "hunt") == "guard":
		unit.alerted = true


static func dormant(unit: Dictionary, opponents: Array) -> bool:
	if unit.get("ai", "hunt") != "guard" or unit.get("alerted", false):
		return false
	for opponent in opponents:
		if not opponent.get("isDead", false) and opponent.faction != unit.faction \
				and GridSystem.distance(unit.position, opponent.position) <= int(unit.get("guard_radius", 5)):
			return false
	return true


## AI 决策。players = 要攻击的目标列表（敌方阵营）。difficulty = 难度档名。
## limit_targets = 优先目标集（空 = 不限定）。非空时技能/物品等从 grid 重取目标的
## 候选必须命中优先目标：单体攻击候选只打优先目标；AOE 候选需覆盖至少一个优先目标
## （波及其他敌人允许）；heal/buff 等友方候选不受约束（不构成"越过优先目标攻击"）。
static func decide(
	enemy: Dictionary, grid: GridSystem, players: Array,
	difficulty: StringName = AIDifficulty.DEFAULT,
	limit_targets: Array = [], tactical_positioning := false
) -> Dictionary:
	if players.is_empty() or enemy.get("awaitingRecruit", false) or dormant(enemy, players):
		return { &"moveTarget": null, &"attackTarget": {}, &"action": { &"type": &"normal" } }

	alert_guard(enemy)
	var prof: Dictionary = AIDifficulty.profile(difficulty)
	tactical_positioning = tactical_positioning or AIDifficulty.normalize(difficulty) == AIDifficulty.HARD
	var ep: Vector2i = enemy[&"position"]
	var hold: bool = enemy.get("ai", "hunt") == "hold"
	var staff: bool = prof.mobile_skills and WeaponData.unit_weapon(enemy).type == &"staff"
	var move_range := grid.compute_move_range(ep.x, ep.y, enemy.moveType, 0 if hold else int(enemy.stats.mov), enemy.faction)

	# 收集可停留格子
	var stops: Array = []
	for k in move_range.keys():
		var parts := (k as String).split(",")
		var x: int = parts[0].to_int()
		var y: int = parts[1].to_int()
		var u: Dictionary = grid.unit_at(x, y)
		if u.is_empty() or u[&"id"] == enemy[&"id"]:
			stops.append(Vector2i(x, y))

	var attack_range: Array = ProfessionData.unit_attack_range(enemy)
	var best: Dictionary = {}  # { stop, score, action }
	var allies := grid.units.values() if tactical_positioning else []

	# 候选 1：普攻（每个 stop × 每个敌方单位）
	var can_attack := not staff and WeaponData.remaining(enemy) > 0
	for stop in stops if can_attack else []:
		var attacker := enemy
		if stop != ep:
			attacker = enemy.duplicate()
			attacker[&"position"] = stop
		for p in players:
			if p.get(&"isDead", false):
				continue
			var dist := absi(stop.x - p[&"position"].x) + absi(stop.y - p[&"position"].y)
			if dist < attack_range[0] or dist > attack_range[1]:
				continue
			var prev := CombatSystem.preview_at(attacker, p, grid, allies)
			var score: float = AIDifficultyScoring.attack_score(prev, p, prof)
			score += AIDifficultyScoring.terrain_bonus(grid, stop, prof)
			if tactical_positioning:
				score += _positioning_bonus(prev)
			_try_best(best, stop, score, { &"type": &"normal", &"targets": [p] }, prof)

	# 候选 2：技能。支援单位优先选有实际收益的治疗与强化。
	var support := {}
	_evaluate_skill_candidates(enemy, grid, stops if prof.mobile_skills else [ep], best, support, prof, limit_targets)
	# 候选 3：物品
	_evaluate_item_candidates(enemy, grid, players, best, ep, prof, limit_targets)

	if not support.is_empty():
		best = support
	if not best.is_empty():
		var act: Dictionary = best[&"action"]
		var first_target: Dictionary = {}
		var tgts: Array = act.get(&"targets", [])
		if not tgts.is_empty():
			first_target = tgts[0]
		return {
			&"moveTarget": best[&"stop"],
			&"attackTarget": first_target,
			&"action": act,
		}

	# 无任何行动候选 → 按移动消耗追向可达攻击格
	if hold or not AIDifficultyScoring.should_pursue(prof):
		return { &"moveTarget": null, &"attackTarget": {}, &"action": { &"type": &"normal" } }
	var pursuit := players
	if enemy.get("ai") == "support" or staff:
		# 够不到敌人时支援者留在后方，需要时赶往伤员身边。
		pursuit = []
		for sk in SkillData.usable_skills(enemy):
			if sk.type == &"heal" and sk.targetType == &"ally":
				attack_range = sk.range
				for ally in grid.units.values():
					if ally.faction == enemy.faction and ally.id != enemy.id and not ally.isDead and SkillSystem.needs_healing(ally):
						pursuit.append(ally)
				break
	var closest := grid.pursuit_stop(enemy, pursuit, attack_range)
	return {
		&"moveTarget": closest,
		&"attackTarget": {},
		&"action": { &"type": &"normal" },
	}


# ============================================================
# 候选评估
# ============================================================

static func _positioning_bonus(preview: Dictionary) -> float:
	var pincer: Dictionary = preview.get(&"pincer", {})
	return (4.0 if bool(preview.get(&"atkBackstab", false)) else 0.0) + float(pincer.get(&"damage", 0))


static func _evaluate_skill_candidates(
	caster: Dictionary, grid: GridSystem, stops: Array,
	best: Dictionary, support: Dictionary, prof: Dictionary,
	limit_targets: Array = []
) -> void:
	for sk in SkillData.usable_skills(caster):
		var sid: StringName = sk.id
		if not SkillSystem.can_use(caster, sid):
			continue
		var friendly: bool = sk.targetType in [&"ally", &"aoe_ally"]
		var prefer: bool = caster.get("ai", "hunt") == "support" and sk.type in [&"heal", &"buff"]
		var choices := support if prefer else best
		if sk.targetType == &"self":
			var targets := SkillSystem.targets_for(caster, sid, grid)
			if not targets.is_empty():
				_score_cast(choices, caster, grid, sk, targets, prof, prefer)
			continue
		# 锥形最远可达中心外 2 × 半径。先按移动力筛掉整轮碰不到的目标，再筛施法格。
		var reach := int(sk.range[1]) + 2 * int(sk.get("areaRadius", 0))
		var movement := int(caster.stats.mov) if stops.size() > 1 else 0
		var candidates := []
		for other in grid.units.values():
			if other.get("isDead", false) or (other.faction == caster.faction) != friendly:
				continue
			if sk.type == &"heal" and not SkillSystem.needs_healing(other):
				continue
			if GridSystem.distance(caster.position, other.position) <= movement + reach:
				candidates.append(other)
		if candidates.is_empty():
			continue
		for stop: Vector2i in stops:
			var nearby := []
			for other in candidates:
				if other.id == caster.id or GridSystem.distance(stop, other.position) <= reach:
					nearby.append(other)
			if nearby.is_empty():
				continue
			var projected := caster.duplicate()
			projected.position = stop
			if sk.get("areaRadius", 0) > 0:
				var options := SkillSystem.area_options(projected, sid, grid, nearby)
				for center in options:
					var targets := _filter_by_limit(options[center], String(sk.targetType), limit_targets)
					if not targets.is_empty():
						_score_cast(choices, projected, grid, sk, targets, prof, prefer, center)
			else:
				var targets := SkillSystem.targets_for(projected, sid, grid, Vector2i(-1, -1), nearby)
				for target in _filter_by_limit(targets, String(sk.targetType), limit_targets):
					_score_cast(choices, projected, grid, sk, [target], prof, prefer)


static func _score_cast(
	choices: Dictionary, caster: Dictionary, grid: GridSystem, sk: Dictionary, targets: Array,
	prof: Dictionary, prefer: bool, center := Vector2i(-1, -1)
) -> void:
	var score := _score_skill(caster, sk, targets, prof, grid)
	if prefer and score <= 0.0:
		return
	var action := {type = &"skill", skillId = sk.id, targets = targets}
	if center != Vector2i(-1, -1):
		action.area_center = center
	score += AIDifficultyScoring.terrain_bonus(grid, caster.position, prof)
	_try_best(choices, caster.position, score, action, prof)


## 枚举背包可用物品，评估每个 (item, targets) 组合的分数。
static func _evaluate_item_candidates(
	user: Dictionary, grid: GridSystem, _enemies: Array,
	best: Dictionary, user_pos: Vector2i, prof: Dictionary,
	limit_targets: Array = []
) -> void:
	for ie in ItemData.usable_items(user):
		var entry: Dictionary = ie[&"entry"]
		var idef: Dictionary = ie[&"def"]
		var iid: StringName = idef[&"id"]
		var targets: Array = ItemSystem.targets_for(user, iid, grid)
		targets = _filter_by_limit(targets, String(idef.get(&"target", &"")), limit_targets)
		if targets.is_empty():
			continue
		var score: float = _score_item(user, idef, targets, prof)
		_try_best(best, user_pos, score, {
			&"type": &"item", &"itemId": iid, &"entry": entry, &"targets": targets,
		}, prof)


## 优先目标过滤（limit_targets 空 = 不限定）：
##   - 单体攻击（targetType==enemy）：目标集收紧为 ∩ 优先目标（只打优先目标）
##   - AOE（targetType 含 aoe_enemy）：需覆盖至少一个优先目标，波及其他敌人允许
##   - 友方/自身候选（heal/buff 等）：不构成"越过优先目标攻击"，原样保留
static func _filter_by_limit(targets: Array, target_type: String, limit_targets: Array) -> Array:
	if limit_targets.is_empty() or targets.is_empty():
		return targets
	if target_type == "enemy":
		var kept: Array = []
		for t in targets:
			for l in limit_targets:
				if t == l:
					kept.append(t)
					break
		return kept
	if target_type.contains("aoe_enemy"):
		var has_priority := false
		for t in targets:
			for l in limit_targets:
				if t == l:
					has_priority = true
					break
			if has_priority:
				break
		return targets if has_priority else []
	return targets


## 技能评分：伤害型按总伤害+击杀；治疗型按恢复量；buff/debuff 按价值。
## 击杀加分按难度档（prof.skill_kill_bonus）参数化。
static func _score_skill(caster: Dictionary, sk: Dictionary, targets: Array, prof: Dictionary, grid: GridSystem = null) -> float:
	var skill_kill: int = int(prof[&"skill_kill_bonus"])
	var score: float = 0.0
	var condition: Dictionary = sk.get("condition", {})
	match sk[&"type"]:
		&"damage", &"aoe":
			var weight := 2.5 if sk.type == &"aoe" else 2.0
			for t in targets:
				var preview_dmg := SkillSystem._skill_damage(caster, t, sk)
				var value := preview_dmg * weight + (skill_kill if preview_dmg >= int(t.hp) else 0)
				var chance := SkillSystem._skill_hit(caster, t, sk, grid)
				score += value * AIDifficultyScoring.hit_factor(chance, prof)
				score += AIDifficultyScoring.focus_bonus(t, prof)
				if preview_dmg < int(t.hp) and not condition.is_empty():
					score += _condition_score(caster, t, sk, condition, grid)
		&"heal":
			for t in targets:
				var missing: int = EquipmentData.capacity_hp(t) - int(t[&"hp"])
				if missing > 5 or caster.get("ai") == "support":
					score += mini(missing, int(sk[&"power"])) * 1.5
				if not condition.is_empty():
					score += _condition_score(caster, t, sk, condition)
		&"buff", &"debuff":
			var status := {
				stat = sk[&"stat"], value = int(sk[&"buffValue"]),
				turns = int(sk[&"buffTurns"]), label = String(sk[&"name"]),
				stacks = 1,
			}
			for t in targets:
				# 比较应用前后实际收益：同 stat+label 替换，叠层/延长只计差额。
				score += _status_gain(caster, t, status)
				if not condition.is_empty():
					score += _condition_score(caster, t, sk, condition)
	if not sk.get("onHit", {}).is_empty():
		var missing := maxi(0, EquipmentData.capacity_hp(caster) - int(caster.hp))
		for target in targets:
			var loss := mini(int(target.hp), SkillSystem._skill_damage(caster, target, sk))
			var extra := SkillSystem.hit_effects(sk.onHit, caster, target, loss, loss >= int(target.hp), grid)
			var drain := mini(missing, extra.drain)
			missing -= drain
			var bonus := drain * 1.5 + float(extra.pushed)
			if not extra.status.is_empty():
				var hit_status: Dictionary = extra.status.duplicate()
				hit_status[&"label"] = String(sk[&"name"])
				hit_status[&"stacks"] = 1
				bonus += _status_gain(caster, target, hit_status)
			score += bonus * SkillSystem._skill_hit(caster, target, sk, grid) / 100.0
	# 技能有 MP 成本，轻微惩罚（避免无脑用技能不用普攻）
	score -= int(sk[&"mpCost"]) * 0.5
	return score


## 条件（condition）命中后的期望状态收益；免疫/已击杀/死亡目标为 0。
## 伤害类按命中率加权；buff/debuff/heal 类无命中判定，直接生效。
static func _condition_score(caster: Dictionary, target: Dictionary, sk: Dictionary, condition: Dictionary, grid: GridSystem = null) -> float:
	if int(target.get(&"hp", 0)) <= 0 or bool(target.get(&"isDead", false)):
		return 0.0
	var outcome: Dictionary = SkillSystem._condition_result(target, condition)
	var status: Dictionary = outcome.get(&"status", {})
	if status.is_empty():
		return 0.0
	var gain := _status_gain(caster, target, status)
	if sk[&"type"] in [&"damage", &"aoe"]:
		gain *= SkillSystem._skill_hit(caster, target, sk, grid) / 100.0
	return gain


## 对目标应用一条状态后的实际收益增量（在副本上比较，不改原单位、不触发 RNG）。
## 同 stat+label 会被 BuffSystem.apply_buff 替换，因此只计层数/剩余回合的差额，
## 不重复计入已有层数，也不会因为覆盖更强状态而产生负收益。
static func _status_gain(caster: Dictionary, target: Dictionary, status: Dictionary) -> float:
	var stat: StringName = StringName(status.get(&"stat", &""))
	if stat == &"":
		return 0.0
	var turns: int = int(status.get(&"turns", 0))
	if turns <= 0:
		return 0.0
	var value: int = int(status.get(&"value", 0))
	var label: String = String(status.get(&"label", ""))
	var stacks: int = int(status.get(&"stacks", 1))
	var before := _status_worth(caster, target)
	var clone: Dictionary = target.duplicate(true)
	BuffSystem.apply_buff(clone, stat, value, turns, label, stacks)
	return maxf(0.0, _status_worth(caster, clone) - before)


## 单位身上 buff 列表按"对施法者阵营的收益"估值：
## 友方有益状态记正、敌方有益状态记负；负值 debuff/控制落在敌方时为正收益。
## 普通 buff 按阶段 tick、DOT/条件按目标回合 tick，这里统一用状态自身剩余回合数计价。
static func _status_worth(caster: Dictionary, unit: Dictionary) -> float:
	var ally: bool = StringName(unit.get(&"faction", &"")) == StringName(caster.get(&"faction", &""))
	var sign_f := 1.0 if ally else -1.0
	var worth: float = 0.0
	for buff in unit.get(&"buffs", []):
		var stat: StringName = StringName(buff.get(&"stat", &""))
		var turns: int = int(buff.get(&"turns", 0))
		if turns <= 0:
			continue
		var value := float(buff.get(&"value", 0))
		if stat in BuffSystem.PERIODIC:
			worth += sign_f * value * float(turns) * STATUS_VALUE_PER_TURN
		elif BuffSystem.CONDITIONS.has(stat):
			worth += sign_f * value * float(turns) * STATUS_CONTROL_WEIGHT
		else:
			worth += sign_f * value * float(turns) * STATUS_VALUE_PER_TURN
	return worth


## 物品评分：投掷物按伤害；消耗品按恢复；buff 按价值。物品不耗 MP，优先级略低于强力技能。
## 击杀加分按难度档（prof.item_kill_bonus）参数化。
static func _score_item(_user: Dictionary, idef: Dictionary, targets: Array, prof: Dictionary) -> float:
	var item_kill: int = int(prof[&"item_kill_bonus"])
	var score: float = 0.0
	match idef[&"effect"]:
		&"damage":
			for t in targets:
				score += int(idef[&"power"]) * 2.0
				if int(idef[&"power"]) >= int(t[&"hp"]):
					score += item_kill
				# 投掷伤害物品与普攻同款残血集火（hard）
				score += AIDifficultyScoring.focus_bonus(t, prof)
		&"heal_hp":
			for t in targets:
				var missing: int = int(t[&"stats"][&"hp"]) - int(t[&"hp"])
				if missing > 5:
					score += mini(missing, int(idef[&"power"])) * 1.2
		&"heal_mp":
			score += 50.0   # 回 MP 价值较低，缺蓝时才用
		&"buff":
			score += int(idef[&"buffValue"]) * 8.0 * targets.size()
		&"cleanse":
			score += 80.0
	return score


# ============================================================
# 工具
# ============================================================

## 更新 best（best 档取更高分；novice 的 worst 档取更低分）。
static func _try_best(best: Dictionary, stop: Vector2i, score: float, action: Dictionary, prof: Dictionary) -> void:
	if best.is_empty() or AIDifficultyScoring.better(score, float(best[&"score"]), prof):
		best.clear()
		best[&"stop"] = stop
		best[&"score"] = score
		best[&"action"] = action

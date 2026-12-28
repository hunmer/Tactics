## 战役胜利结算。按出征快照生成待保存的档案与收据，重试时复用同一令牌的掉落。
extends RefCounted

const CampaignConfigScript := preload("res://scripts/campaign/campaign_config.gd")
const Recruitment := preload("res://scripts/campaign/campaign_recruitment.gd")
const Roster := preload("res://scripts/campaign/campaign_roster.gd")
const ItemDataScript := preload("res://scripts/core/items.gd")
const CampaignDifficultyScript := preload("res://scripts/campaign/campaign_difficulty.gd")
const Supports := preload("res://scripts/campaign/support_graph.gd")

var _state: Dictionary
var _attempt: Dictionary
var _studio_source: Dictionary


func _init(state: Dictionary, attempt: Dictionary, studio_source: Dictionary) -> void:
	_state = state
	_attempt = attempt
	_studio_source = studio_source


func prepare_win(level_id: String, level_name: String, chapter: Dictionary) -> Dictionary:
	var units: Variant = chapter.get("playerUnits", [])
	if units is not Array or units.is_empty():
		return {"ok": false, "error": "胜利结算缺少终局战场数据（playerUnits）"}
	var permanent_losses := CampaignDifficultyScript.permanent_losses(
		str(_state.get("difficulty_preset", "")), _state.get("difficulty_overrides", {}))
	var imported: Dictionary = Roster.import_victory(chapter, _state.roster, permanent_losses)
	if not imported.get("ok", false):
		return {"ok": false, "error": str(imported.error)}
	# 升级差分只在这里做（按 id 对位出征前快照 vs 吸收后队伍，不重放 RNG，
	# 不侵入 Roster 吸收逻辑）；落盘失败路径不携带 level_ups —— 差分随成功
	# payload 一起发布。
	var level_ups: Array = _diff_level_ups(_attempt.snapshot.roster, imported.roster_new)
	var first_clear: bool = not _state.completed_levels.has(level_id)
	var rewards := difficulty_rewards(_state, level_id, first_clear)
	var kill_gold := BattleActionResolver.dropped_gold(chapter.get("enemyUnits", []))
	rewards.gold = int(rewards.gold) + kill_gold
	var gold_before := int(_state.gold)
	var inventory_new: Array = _state.inventory.duplicate(true)
	for inst: Variant in imported.recovered:
		if inst is Dictionary:
			inventory_new.append((inst as Dictionary).duplicate(true))
	var items_awarded: Array = []
	for reward_item: Variant in rewards.items:
		var iid := StringName(String(reward_item.get("id", "")))
		if iid == &"":
			continue
		var max_uses := maxi(1, int(ItemDataScript.get_item(iid).get("uses", 0)))
		var count := maxi(0, int(reward_item.get("count", 0)))
		for c in count:
			inventory_new.append({"id": iid, "uses": max_uses})
		items_awarded.append({
			"id": String(iid),
			"name": str(reward_item.get("name", String(iid))),
			"uses": max_uses,
			"count": count,
		})
	# 掉落（关卡 loot_table 掷骰 + 战斗层击杀积累 pending_loot）只入胜利账：
	# 失败/撤退路径不经过这里，inventory 由快照恢复出征前精确值。
	var loot_award: Array = _victory_loot(rewards, chapter)
	for loot_entry: Variant in loot_award:
		var loot_id := StringName(String(loot_entry.get("id", "")))
		var loot_uses := maxi(1, int(loot_entry.get("uses", 1)))
		for c in int(loot_entry.get("count", 0)):
			inventory_new.append({"id": loot_id, "uses": loot_uses})
	var completed_new: Array = _state.completed_levels.duplicate(true)
	if first_clear:
		completed_new.append(level_id)
	# 名册、携带模板、入队及剧情离场与首胜收据一起提交，失败重试不污染原档。
	var staged := _state.duplicate()
	var departed := []
	if first_clear:
		for member: Dictionary in imported.roster_new.duplicate():
			if member.name in chapter.get("departures", []):
				inventory_new.append_array(member.get("items", []))
				imported.roster_new.erase(member)
				departed.append(member.name)
	var templates_final := _templates_for_survivors(imported.roster_new)
	staged.merge({
		"gold": gold_before + int(rewards.gold),
		"roster": imported.roster_new,
		"recruitment": _state.get("recruitment", {}).duplicate(true),
		"inventory": inventory_new,
		"completed_levels": completed_new,
		"supports": Supports.settle(Supports.read(_studio_source), _state.get("supports", {}), units),
		"carry_templates": templates_final,
		"saved_at": Time.get_unix_time_from_system(),
	}, true)
	var persuaded := Recruitment.settle_recruits(staged, chapter, _state.roster, permanent_losses)
	if persuaded.has("error"):
		return {"ok": false, "error": persuaded.error}
	var recruit_receipts: Array = persuaded.receipts
	if first_clear:
		var recruited := Recruitment.first_clear(staged, level_id, chapter, _state.roster)
		if recruited.has("error"):
			return {"ok": false, "error": recruited.error}
		recruit_receipts.append_array(recruited.receipts)
	# 剧情前进和胜利奖励原子提交。重打其他地图、战败和撤退都不改路线。
	var route := CampaignConfigScript.story_route()
	if not route.is_empty():
		var cursor: Dictionary = _state.story_cursor
		if cursor.stage == "battle" and route.battles.get(cursor.flow) == level_id:
			staged.story_cursor = {"flow": cursor.flow, "stage": "after", "next": cursor.get("next", "")}
	var gold_awarded := int(rewards.gold)
	var payload := {
		"ok": true,
		"error": "",
		"result": "win",
		"level_id": level_id,
		"level_name": level_name,
		"first_clear": first_clear,
		"gold": gold_awarded,
		"gold_awarded": gold_awarded,
		"kill_gold": kill_gold,
		"items": items_awarded,
		"items_awarded": items_awarded,
		"loot": loot_award,
		"gold_before": gold_before,
		"gold_after": int(staged.gold),
		"items_recovered": int(imported.recovered.size()),
		"recruits": recruit_receipts,
		"departures": departed,
		"level_ups": level_ups,
	}
	return {ok = true, staged = staged, receipt = payload}


static func difficulty_rewards(state: Dictionary, level_id: String, first_clear: bool) -> Dictionary:
	var rewards := CampaignConfigScript.rewards_for(level_id, first_clear)
	return CampaignDifficultyScript.adjust_rewards(rewards, str(state.get("difficulty_preset", "")))


func _templates_for_survivors(survivors: Array) -> Array:
	var templates: Array = _state.carry_templates
	if survivors.size() == (_state.roster as Array).size():
		return templates.duplicate()
	var remaining := {}
	for unit: Dictionary in survivors:
		remaining[str(unit["id"])] = true
	var result: Array = []
	for i in (_state.roster as Array).size():
		if remaining.has(str(_state.roster[i]["id"])):
			result.append(templates[i] if i < templates.size() else [])
	return result


## 胜利结算的升级差分：按 id 对位出征前快照 roster 与吸收后 roster_new，
## 只有等级提升的单位才列入（exp 变化未升级不列）。stat_deltas 取 stats
## 上限差（新-旧，只含双方都有且非零的键）。宽松形状：非 Dictionary 单位、
## 缺 id/level、对位缺失一律跳过，绝不抛错。
func _diff_level_ups(before_roster: Array, after_roster: Array) -> Array:
	var before_by_id := {}
	for unit: Variant in before_roster:
		if unit is Dictionary and (unit as Dictionary).has("id"):
			before_by_id[String((unit as Dictionary).id)] = unit
	var level_ups: Array = []
	for unit: Variant in after_roster:
		if unit is not Dictionary or not (unit as Dictionary).has("id"):
			continue
		var after_unit: Dictionary = unit
		var before_unit: Variant = before_by_id.get(String(after_unit.id))
		if before_unit is not Dictionary:
			continue
		var from_level := maxi(1, int((before_unit as Dictionary).get("level", 1)))
		var to_level := maxi(1, int(after_unit.get("level", 1)))
		if to_level <= from_level:
			continue
		var stat_deltas := {}
		var before_stats: Dictionary = (before_unit as Dictionary).get("stats", {})
		var after_stats: Dictionary = after_unit.get("stats", {})
		for stat_key: Variant in after_stats.keys():
			if not before_stats.has(stat_key):
				continue
			var delta := int(after_stats[stat_key]) - int(before_stats[stat_key])
			if delta != 0:
				stat_deltas[String(stat_key)] = delta
		level_ups.append({
			"id": String(after_unit.id),
			"name": str(after_unit.get("name", (before_unit as Dictionary).get("name", after_unit.id))),
			"from_level": from_level,
			"to_level": to_level,
			"stat_deltas": stat_deltas,
		})
	return level_ups


## 胜利掉落：关卡 loot_table 掷骰（独立 RandomNumberGenerator，种子为出征时
## 生成并随中断标记保存的 _attempt.loot_seed（int，非 RNG 对象），绝不触碰战斗全局随机流）
## 合并战斗层积累的 chapter.pending_loot[{id,count}]（对 chapter 只读，未知物品
## 条目跳过），同 id 合并计数、按首次出现序输出
## [{id:StringName, name:String, count:int, uses:int}]（uses = 掉落统一满充）。
## 掷出结果缓存于内存 _attempt.loot_rolled：落盘失败重试直接复用绝不重掷
## （「保存失败重试不重掷」）；进程重启后用保存的 loot_seed 重算同一结果，
## 上一次未入账的结算可安全重试。
func _victory_loot(rewards: Dictionary, chapter: Dictionary) -> Array:
	if _attempt.has("loot_rolled"):
		return (_attempt.loot_rolled as Array).duplicate(true)
	var merged := {}
	var order: Array = []
	var loot_table: Array = rewards.get("loot_table", [])
	var loot_rolls := int(rewards.get("loot_rolls", 0))
	if not loot_table.is_empty() and loot_rolls > 0:
		var rng := RandomNumberGenerator.new()
		rng.seed = int(_attempt.loot_seed) if _attempt.has("loot_seed") else randi()
		for rolled: Variant in CampaignConfigScript.roll_loot(loot_table, loot_rolls, rng):
			if rolled is not Dictionary:
				continue
			var rolled_id := StringName(String((rolled as Dictionary).get("id", "")))
			if rolled_id == &"":
				continue
			_merge_loot_entry(merged, order, rolled_id, maxi(0, int((rolled as Dictionary).get("count", 0))))
	var pending: Variant = chapter.get("pending_loot", [])
	if pending is Array:
		for raw: Variant in pending:
			if raw is not Dictionary:
				continue
			var pending_id := StringName(String((raw as Dictionary).get("id", "")))
			if pending_id == &"" or ItemDataScript.get_item(pending_id).get("id", &"") != pending_id:
				continue
			_merge_loot_entry(merged, order, pending_id, maxi(1, int((raw as Dictionary).get("count", 1))))
	var out: Array = []
	for key: Variant in order:
		var entry: Dictionary = merged[key]
		out.append({
			"id": entry.id,
			"name": str(entry.name),
			"count": int(entry.count),
			"uses": maxi(1, int(ItemDataScript.get_item(entry.id).get("uses", 0))),
		})
	_attempt["loot_rolled"] = out.duplicate(true)
	return out


func _merge_loot_entry(merged: Dictionary, order: Array, item_id: StringName, count: int) -> void:
	if count <= 0:
		return
	var key := String(item_id)
	if merged.has(key):
		(merged[key] as Dictionary)["count"] = int((merged[key] as Dictionary).count) + count
	else:
		merged[key] = {
			"id": item_id,
			"name": str(ItemDataScript.item_name(item_id)),
			"count": count,
		}
		order.append(key)

## 战役胜利结算。按出征快照生成待保存的档案与收据，重试时复用同一令牌的掉落。
extends RefCounted

const CampaignConfigScript := preload("res://scripts/campaign/campaign_config.gd")
const Route := preload("res://scripts/campaign/campaign_route.gd")
const Roster := preload("res://scripts/campaign/campaign_roster.gd")
const ItemDataScript := preload("res://scripts/core/items.gd")
const CampaignDifficultyScript := preload("res://scripts/campaign/campaign_difficulty.gd")
const Supports := preload("res://scripts/campaign/support_graph.gd")

## 官方样章前两章 UUID 与首胜入队身份（限定招募范围：任何自定义/换皮战役
## 即使候补携带司祭也不触发；与 game-archive 关卡 JSON 同源，勿改）。
const STORY_CH01_ID := "2d4d289f-b10c-4051-b376-b7d3c675a721"
const STORY_CH02_ID := "1d42ffaf-aa46-4293-ad27-bbfe13bf3ca5"
const STORY_RECRUIT_CLASS := &"priest"
const STORY_RECRUIT_NAME := "随军司祭"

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
	# 首胜入队：仅战役首章首通且存在次章时执行，入队信息随同一次 staged 落盘。
	# 按需安装时次章可能还没下载，先保存入队资格，不阻塞首胜结算。
	var staged := _state.duplicate()
	var recruits: Array = []
	if first_clear:
		recruits = _recruit_next_chapter_healer(level_id, imported.roster_new, staged)
	var roster_final: Array = imported.roster_new
	var templates_final := _templates_for_survivors(imported.roster_new)
	var recruit_receipts: Array = []
	if not recruits.is_empty():
		roster_final = imported.roster_new.duplicate()
		for recruit: Dictionary in recruits:
			roster_final.append(recruit["unit"])
			templates_final.append(recruit["template"])
			for entry: Variant in recruit["items"]:
				if entry is Dictionary:
					inventory_new.append((entry as Dictionary).duplicate(true))
			recruit_receipts.append({
				"id": String(recruit["unit"].get("id", "")),
				"class": String(recruit["unit"].get("classId", "")),
				"name": String(recruit["unit"].get("name", "")),
				"level": int(recruit["unit"].get("level", 1)),
			})
	staged.merge({
		"gold": gold_before + int(rewards.gold),
		"roster": roster_final,
		"inventory": inventory_new,
		"completed_levels": completed_new,
		"supports": Supports.settle(Supports.read(_studio_source), _state.get("supports", {}), units),
		"carry_templates": templates_final,
		"saved_at": Time.get_unix_time_from_system(),
	}, true)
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
		"level_ups": level_ups,
	}
	return {ok = true, staged = staged, receipt = payload}


static func difficulty_rewards(state: Dictionary, level_id: String, first_clear: bool) -> Dictionary:
	var rewards := CampaignConfigScript.rewards_for(level_id, first_clear)
	return CampaignDifficultyScript.adjust_rewards(rewards, str(state.get("difficulty_preset", "")))


## 首胜入队（官方样章限定）：刚结算的关卡是官方样章首章（CH01 UUID）且次章
## 仍是官方样章（CH02 UUID、后继章节）时，把次章候补名册里的第一个「随军司祭」
## 编入队伍——次章开战前即有治疗可用。返回 [{unit, template, items}]（空=无入队）。
## 设计约束：
## - UUID 门控：自定义 / 换皮战役（含 priest 的）一律不招，先校验再装载次章；
## - 只招 initialRoster 中 class=priest 且 name=随军司祭 的首个（多个司祭不全招）；
## - 身份匹配走固定数据（classId+name）；r_id 每档不稳定，不用 id 匹配；
## - 防重复：战前 _state.roster 与战后 roster 任一已有同身份司祭（含阵亡，不复活）
##   则跳过，重打首章不重复入队；
## - ID 冲突：新单位序号取战前与战后两份队伍 r_N 最大值 +1，队尾老兵阵亡被
##   剔除时也不复用其 id；weaponBag owner 同步改指新 id；
## - 库存：候补初始携带按模板数从 ItemData 满充生成；template 对齐队尾；
## - 无法读取按需名册时只保留序号，随次章整备原子提交，重打不重复领取。
func _recruit_next_chapter_healer(level_id: String, roster: Array, staged: Dictionary) -> Array:
	# UUID 门控：只有官方样章首章首胜、且剧情指向官方次章才执行。
	if level_id != STORY_CH01_ID:
		return []
	var next_level: Dictionary = CampaignConfigScript.get_level(STORY_CH02_ID)
	var route := CampaignConfigScript.story_route()
	if next_level.is_empty():
		return []
	if route.is_empty():
		if next_level.index != 1:
			return []
	elif STORY_CH02_ID not in Route.destinations(route, _state.story_cursor.flow, true).values():
		return []
	# 防重复：战前或战后队伍已存在同身份司祭（含本次战斗阵亡被剔除的）都不招。
	if _identity_in_entries(_state.roster, STORY_RECRUIT_CLASS, STORY_RECRUIT_NAME) \
			or _identity_in_entries(roster, STORY_RECRUIT_CLASS, STORY_RECRUIT_NAME):
		return []
	var index := maxi(_next_roster_index(_state.roster), _next_roster_index(roster))
	var probe: Dictionary = CampaignConfigScript.load_level_source(str(next_level.get("source", "")))
	if not probe.get("ok", false):
		if _studio_source.has("deferred_sources"):
			staged.pending_healer_index = index
		return []
	return _healer_from_chapter(probe.chapter, index)


## 只兑现本档首胜时明确留下的资格，旧档或阵亡角色不会凭通关记录被重新添加。
func prepare_pending_recruit(level_id: String) -> Dictionary:
	var reserved := int(_state.get("pending_healer_index", -1))
	if reserved < 0 or level_id != STORY_CH02_ID or not _attempt.is_empty():
		return {}
	var loaded := CampaignConfigScript.load_level_source(CampaignConfigScript.get_level(level_id).source)
	if not loaded.ok:
		return {error = loaded.error}
	var staged := _state.duplicate(true)
	staged.pending_healer_index = -1
	if not _identity_in_entries(staged.roster, STORY_RECRUIT_CLASS, STORY_RECRUIT_NAME):
		for recruit: Dictionary in _healer_from_chapter(loaded.chapter, maxi(reserved, _next_roster_index(staged.roster))):
			staged.roster.append(recruit.unit)
			staged.carry_templates.append(recruit.template)
			staged.inventory.append_array(recruit.items)
	staged.saved_at = Time.get_unix_time_from_system()
	return {staged = staged}


func _healer_from_chapter(chapter: Dictionary, index: int) -> Array:
	var reserve: Array = chapter.get("initialRoster", [])
	# 只把候补名册中首个「随军司祭」当入队来源：其余候参与次章固定出场位
	# （playerUnits）都留在次章战场。浅复制战场，只替换出场位与候补名册。
	var target: Dictionary = {}
	for raw: Variant in reserve:
		if raw is not Dictionary:
			continue
		var entry: Dictionary = raw
		var entry_class := String(entry.get("class", entry.get("classId", "")))
		if StringName(entry_class) == STORY_RECRUIT_CLASS and String(entry.get("name", "")) == STORY_RECRUIT_NAME:
			target = entry
			break
	if target.is_empty():
		return []
	var filtered: Dictionary = chapter.duplicate()
	filtered["playerUnits"] = []
	filtered["initialRoster"] = [target.duplicate(true)]
	var built: Dictionary = Roster.build_initial_from_chapter(filtered)
	if not bool(built.get("ok", false)):
		return []
	var candidates: Array = built.get("roster", [])
	var templates: Array = built.get("templates", [])
	if candidates.is_empty() or templates.is_empty():
		return []
	var unit: Dictionary = candidates[0]
	var template: Array = templates[0]
	var old_id := String(unit.get("id", ""))
	# r_N 序号取战前与战后队伍最大值 +1：队尾老兵阵亡被剔除（permadeath 档）时
	# 不复用其 id。
	var new_id := StringName("r_%d" % index)
	unit["id"] = new_id
	for entry: Variant in unit.get("weaponBag", []):
		if entry is Dictionary and String((entry as Dictionary).get("owner", "")) == old_id:
			(entry as Dictionary)["owner"] = String(new_id)
	var items: Array = []
	for raw: Variant in template:
		if raw is not Dictionary:
			continue
		var iid := StringName(String((raw as Dictionary).get("id", "")))
		if iid == &"" or ItemDataScript.get_item(iid).get("id", &"") != iid:
			continue
		var max_uses := maxi(1, int(ItemDataScript.get_item(iid).get("uses", 0)))
		for c in int((raw as Dictionary).get("count", 0)):
			items.append({"id": iid, "uses": max_uses})
	return [{"unit": unit, "template": template, "items": items}]


## 队伍里下一个可用的 r_N 序号（r_0..r_n 连续命名；未知形状安全跳过）。
func _next_roster_index(roster: Array) -> int:
	var next_index := 0
	for member: Variant in roster:
		if member is not Dictionary:
			continue
		var mid := String((member as Dictionary).get("id", ""))
		if mid.begins_with("r_") and mid.substr(2).is_valid_int():
			next_index = maxi(next_index, int(mid.substr(2)) + 1)
	return next_index


## 固定数据身份（classId+name）在单位集合里是否已存在。roster 用 classId 字段、
## initialRoster 原始条目用 class 字段，两种口径都兼容。
func _identity_in_entries(entries: Array, class_id: StringName, unit_name: String) -> bool:
	for raw: Variant in entries:
		if raw is not Dictionary:
			continue
		var entry: Dictionary = raw
		var entry_class := String(entry.get("class", entry.get("classId", "")))
		if StringName(entry_class) == class_id and String(entry.get("name", "")) == unit_name:
			return true
	return false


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

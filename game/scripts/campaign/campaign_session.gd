## campaign_session.gd — 冒险模式会话服务（autoload CampaignSession）
##
## 职责：多档案管理（创建/加载/重命名/删除/列表）、公共库存、剧情连线与无剧情战役的线性解锁、
## 出征部署（prepare_battle，防重复出征）与战后结算（settle_battle，win/lose/abandon；
## 胜利 receipt 附 level_ups 升级差分，按 id 对位出征前快照，等级提升才列）、
## 商店购买（list_shop/buy_item，限购周期 = completed_levels.size()，先落盘后切内存）、
## live 战役战场热更事务（studio_live_source / prepare_live_reload / commit_live_reload，
## docs/plans/godot_content_sdk.md P3：准备在副本上零副作用，提交原子换代 + 落盘，
## 失败恢复旧会话）。
##
## 磁盘契约（user://campaign_saves/，经 CampaignProfileStore 原子写）：
## 磁盘永远是"安全态"——出征挂起时落盘的是出征前快照 + attempt 标记；胜利结算
## 先落盘新态、成功才提交内存（失败可重试、不重复发奖）；失败/放弃回滚内存后
## 重新落盘（标记自愈）。重新载入带 attempt 标记的档案 = 恢复出征前状态。
##
## 集成约定：settle_battle 对终局 chapter 只读（battle 演出层结算后还要用）；
## prepare_battle 返回的 chapter 是深拷贝；测试用 configure_store_dir 隔离目录。

extends Node

signal changed(reason: String)
signal feedback_requested(cue: StringName)

const DEFAULT_STORE_DIR := "user://campaign_saves"

const CampaignConfigScript := preload("res://scripts/campaign/campaign_config.gd")
const Route := preload("res://scripts/campaign/campaign_route.gd")
const LiveReload := preload("res://scripts/campaign/campaign_live_reload.gd")
const Profiles := preload("res://scripts/campaign/campaign_profiles.gd")
const Roster := preload("res://scripts/campaign/campaign_roster.gd")
const StoreScript := preload("res://scripts/campaign/campaign_profile_store.gd")
const BattleSaveCodecScript := preload("res://scripts/core/battle_save_codec.gd")
const Settlement := preload("res://scripts/campaign/campaign_settlement.gd")
const Recruitment := preload("res://scripts/campaign/campaign_recruitment.gd")
const Shop := preload("res://scripts/campaign/campaign_trade.gd")
const CampaignDifficultyScript := preload("res://scripts/campaign/campaign_difficulty.gd")
const AIDifficultyScript := preload("res://scripts/systems/ai_difficulty.gd")
const Equipment := preload("res://scripts/campaign/campaign_equipment.gd")
const Supports := preload("res://scripts/campaign/support_graph.gd")
const Sidequests := preload("res://scripts/campaign/town_sidequests.gd")
const StoryProgressScript := preload("res://scripts/story/story_progress.gd")
const StudioLocalSyncScript := preload("res://scripts/studio/studio_local_sync.gd")
const CampaignProject := preload("res://scripts/campaign/campaign_project.gd")

## 存档根目录（测试可改；改动在下次访问 store 时生效）。
var base_dir: String = DEFAULT_STORE_DIR

var _store: StoreScript
var _battle_writes := preload("res://scripts/core/battle_save_queue.gd").new()
var _state: Dictionary = {}
var _attempt: Dictionary = {}
var _last_result: Dictionary = {}
var _last_settled_token := ""
var _project := CampaignProject.new()
var _builtin_store_dir := ""
var _live_reload := LiveReload.new(self)


## 先验证固定版本的关卡，再切换配置与档案根目录。
func open_studio_campaign(installed: Dictionary, level_loader: Callable) -> Dictionary:
	_battle_writes.flush()
	var candidate := CampaignProject.new(installed, level_loader)
	var root := _builtin_store_dir if is_studio_campaign() else base_dir
	var result := candidate.open(root)
	if not result.ok:
		return result
	_builtin_store_dir = root
	_project = candidate
	configure_store_dir(CampaignProject.store_dir(root, candidate.identity))
	return {"ok": true}


## 仅按需安装的远程战役由界面在切换关卡前补齐文件。
func studio_download_source(story := false) -> Dictionary:
	return _project.download_source(story)


func studio_identity() -> Array:
	return _project.identity.duplicate()


## 当前战斗的 live 出征来源（战场热更 P1-P3 链路的锚点）。
## 返回 {} 表示本场战斗不适用热更（非 studio / 非本地 live 视图 / 无挂起出征）。
## 返回 installed 绑定（root/server_id/project_id/version/manifest 引用等）
## 附加 level_id；watcher/diff/prepare_live_reload 均以它为输入。
func studio_live_source() -> Dictionary:
	return _project.live_source(_attempt)


func open_installed_campaign(installer: StudioInstaller, installed: Dictionary) -> Dictionary:
	return open_studio_campaign(installed, func(source: String) -> Dictionary:
		return installer.load_campaign_level(installed, source))


## 只恢复用户选过的档案。来源失效时交还选择页，不从其他档案猜测。
func restore_installed_campaign(installer: StudioInstaller = null, preferred: Array = [], local_root := "", remote := false) -> void:
	if is_studio_campaign() or has_campaign_content() or preferred.size() != 3 or not preferred.all(func(v: Variant) -> bool: return v is String and not v.is_empty()):
		return
	if not local_root.is_empty():
		var local := StudioLocalSyncScript.new(local_root)
		if local.server_id() != preferred[0]:
			return
		var source := local.load_project(preferred[1], preferred[2])
		if source.get("ok", false):
			open_studio_campaign(source, func(path: String) -> Dictionary: return local.load_level(source, path))
		return
	if installer == null:
		installer = StudioInstaller.new()
	var cleaned := clean_installed_versions(installer, preferred[0], preferred[1])
	if cleaned.ok:
		open_installed_campaign(installer, installer.load_entry_chapter(preferred[0], preferred[1], "", remote))


func clean_installed_versions(installer: StudioInstaller, server: String, project: String) -> Dictionary:
	var root := _builtin_store_dir if is_studio_campaign() else base_dir
	return CampaignProject.clean_versions(root, installer, server, project)


func campaign_world_map() -> Dictionary:
	return preload("res://scripts/campaign/campaign_world_map.gd").read(_project.installed)


func campaign_opening() -> Dictionary:
	return _project.campaign_opening()


## 旧安装包可补读剧情，但只允许进入当前版本实际发布的地图。
func story_map_target(map_id: String) -> Dictionary:
	return _project.story_map_target(map_id)


## 剧情进度与主存档一同保存。已完成的战场可以重打，但不会改变当前路线。
func story_position() -> Dictionary:
	var route := CampaignConfigScript.story_route()
	if route.is_empty() or _state.get("story_cursor", {}).is_empty():
		return {}
	var cursor: Dictionary = _state.story_cursor
	var group: Dictionary = route.groups.get(cursor.flow, {})
	var position := cursor.duplicate()
	position["level_id"] = Route.target(route, cursor)
	if group.is_empty() or (cursor.stage == "battle" and position.level_id.is_empty()):
		position["error"] = "当前版本缺少存档对应的剧情章节 %s，请更新档案。" % cursor.flow
	elif cursor.stage == "after" and group.get("transitions", []).is_empty():
		position.stage = "end"
		if group.get("legacy", false):
			position["error"] = "此版本没有打包后续剧情，请更新工作室档案。"
	return position


func battle_story_group(level_id: String) -> Dictionary:
	var route := CampaignConfigScript.story_route()
	var flow: String = _state.get("story_cursor", {}).get("flow", "")
	if route.is_empty() or route.battles.get(flow) != level_id:
		return {}
	return route.groups[flow]


func save_story_position(flow: String, stage: String, step := "", next := "") -> String:
	var route := CampaignConfigScript.story_route()
	if route.is_empty() or _state.is_empty():
		return ""
	var current: Dictionary = _state.story_cursor
	if not _attempt.is_empty() or not route.groups.has(flow) or stage not in ["play", "battle", "end"]:
		return "无法更新剧情进度。"
	if flow != current.flow:
		var exits: Array = route.groups.get(current.flow, {}).get("transitions", [])
		if stage != "play" or current.stage not in ["play", "after"] or current.get("next", "") not in ["", flow] \
				or not exits.any(func(edge): return edge.to == flow):
			return "当前剧情没有通向该章节的连线。"
	elif current.stage == stage and (step.is_empty() or (current.get("step") == step and current.get("next", "") == next)):
		return ""
	elif current.stage != "play" or (stage == "battle" and not route.battles.has(flow)):
		return "当前剧情尚未到达该战场。"
	var staged := _state.duplicate()
	staged.story_cursor = {"flow": flow, "stage": stage}
	if not step.is_empty():
		staged.story_cursor.step = step
	if not next.is_empty():
		staged.story_cursor.next = next
	staged.saved_at = Time.get_unix_time_from_system()
	var saved := _persist(staged)
	if not saved.ok:
		return "剧情进度保存失败：%s" % saved.error
	_state = staged
	return ""


func has_campaign_content() -> bool:
	return CampaignConfigScript.level_count() > 0


func is_studio_campaign() -> bool:
	return _project.is_bound()


func _exit_tree() -> void:
	# 在脚本资源卸载前释放战役配置持有的加载回调及其版本快照。
	leave_studio_campaign()


func leave_studio_campaign() -> void:
	_battle_writes.flush()
	if not is_studio_campaign():
		return
	CampaignConfigScript.clear_context()
	GameContentContext.deactivate()
	_project = CampaignProject.new()
	configure_store_dir(_builtin_store_dir)
	_builtin_store_dir = ""


# ============================================================
# 目录与查询
# ============================================================

## 切换存档根目录（测试隔离用）。清空内存会话态（等价 leave_profile）后切换，
## 保证返回后新目录干净隔离；restore 时传回 DEFAULT_STORE_DIR 即可。
func configure_store_dir(path: String) -> void:
	_reset_memory()
	base_dir = path
	_store = null


## 当前档案概览；未加载返回 {}。
func get_profile() -> Dictionary:
	if _state.is_empty():
		return {}
	return {
		"id": str(_state.id),
		"name": str(_state.name),
		"gold": int(_state.gold),
		"roster": _state.roster.duplicate(true),
		"recruited": _state.get("recruitment", {}).keys(),
		"inventory": _state.inventory.duplicate(true),
		"completed_levels": _state.completed_levels.duplicate(true),
		"story_cursor": _state.story_cursor.duplicate(),
		"sidequests": _state.get("sidequests", {}).duplicate(true),
		"supports": _state.get("supports", {}).duplicate(true),
		"tracked_quest": Sidequests.tracked_id(_state),
		"saved_at": float(_state.saved_at),
		"last_opened_level": str(_state.get("last_opened_level", "")),
		"difficulty": StringName(str(_state.get("difficulty", AIDifficultyScript.DEFAULT))),
		"difficulty_preset": str(_state.get("difficulty_preset", "")),
		"difficulty_overrides": (_state.get("difficulty_overrides", {}) as Dictionary).duplicate(),
	}


## 上次成功出征的关卡。未出征、关卡已不存在或当前未解锁时返回 {}。
## 否则返回 {id, name, unlocked, completed}，供基地「继续上次战斗」直接开战。
func get_last_opened_level() -> Dictionary:
	if _state.is_empty():
		return {}
	var level_id := str(_state.get("last_opened_level", "")).strip_edges()
	if level_id == "":
		return {}
	var level: Dictionary = CampaignConfigScript.get_level(level_id)
	if level.is_empty():
		return {}
	var completed: Array = _state.completed_levels if _state.completed_levels is Array else []
	if not _level_unlocked(level, completed):
		return {}
	return {
		"id": str(level.id),
		"name": str(level.get("name", level_id)),
		"unlocked": true,
		"completed": completed.has(str(level.id)),
	}


## 全部档案摘要（saved_at 降序）。与 load_profile 同口径做 codec 级主/备选择：
## 结构坏主档+合法备份 → loadable=true + 备份恢复 notice；新版本/双损坏 →
## loadable=false + notice。保证列表与实际加载结果一致。
func list_profiles() -> Array:
	return Profiles.list_profiles(_ensure_store())


## 场景不参与战役进度或出征。章回舞台只供剧情使用，不列入可前往的场景。
func scene_maps() -> Array:
	return CampaignConfigScript.load_config().get("config", {}).get("scenes", []).filter(
		func(entry: Dictionary) -> bool: return not entry.get("story", false))


## 出入口的目标场景：按地图文档 id 查本战役已发布的场景，没有则返回 {}。
func scene_for_map(map_id: String) -> Dictionary:
	for entry: Dictionary in scene_maps():
		if entry.get("map_id", "") == map_id:
			return entry
	return {}


func has_home_map() -> bool:
	return not CampaignConfigScript.load_config().get("config", {}).get("home", {}).is_empty()


func scene_map_entry(scene_id := "") -> Dictionary:
	var config: Dictionary = CampaignConfigScript.load_config().get("config", {})
	if scene_id.is_empty():
		return config.get("home", {})
	for entry: Dictionary in config.get("scenes", []):
		if entry.id == scene_id:
			return entry
	return {}


func load_scene_map(scene_id := "") -> Dictionary:
	var target := scene_map_entry(scene_id)
	if target.is_empty() or _state.is_empty():
		return {}
	var loaded := CampaignConfigScript.load_level_source(target.source)
	if loaded.get("ok", false):
		loaded.chapter["scene_source"] = target.source
	return loaded


## 关卡列表（含解锁/通关/奖励信息）。配置无效时返回 []。
func list_levels() -> Array:
	var levels: Array = CampaignConfigScript.levels()
	if levels.is_empty():
		return []
	var completed: Array = [] if _state.is_empty() else _state.completed_levels
	var out: Array = []
	for level: Variant in levels:
		var level_id := str(level.id)
		var first_rewards := _difficulty_rewards(level_id, true)
		var repeat_rewards := _difficulty_rewards(level_id, false)
		var reward_items: Array = []
		for raw_item: Variant in first_rewards.items:
			reward_items.append({
				"id": str(raw_item.id),
				"name": str(raw_item.name),
				"count": int(raw_item.count),
			})
		var reward_items_repeat: Array = []
		for raw_item: Variant in repeat_rewards.items:
			reward_items_repeat.append({
				"id": str(raw_item.id),
				"name": str(raw_item.name),
				"count": int(raw_item.count),
			})
		out.append({
			"id": level_id,
			"name": str(level.name),
			"source": str(level.source),
			"unlocked": _level_unlocked(level, completed),
			"on_demand": _project.installed.has("deferred_sources"),
			"completed": completed.has(level_id),
			"reward_gold": int(first_rewards.gold),
			"reward_items": reward_items,
			"reward_gold_repeat": int(repeat_rewards.gold),
			"reward_items_repeat": reward_items_repeat,
			"index": int(level.index),
		})
	return out


## 最近一次结算结果（或 {}）。
func get_last_result() -> Dictionary:
	return _last_result.duplicate(true)


func clear_last_result() -> void:
	_last_result = {}


# ============================================================
# 档案管理
# ============================================================

## 创建新档案。接受三档冒险预设及覆盖项，同时兼容旧入口的三档 AI 难度。
## 创建后即成为当前档案；难度持久化并在出征时注入战斗。
func create_profile(profile_name: String, difficulty: Variant = AIDifficultyScript.DEFAULT, overrides: Dictionary = {}, first_flow := "") -> Dictionary:
	var created := Profiles.create_profile(_ensure_store(), profile_name, difficulty, overrides, first_flow)
	if not created.ok:
		return created
	_activate_profile(created.state, {})
	_emit_changed("created")
	return {"ok": true, "error": "", "profile_id": str(created.state.id)}


func load_profile(profile_id: String) -> Dictionary:
	var loaded := Profiles.load_profile(_ensure_store(), profile_id)
	if not loaded.ok:
		return loaded
	if loaded.attempt.is_empty() and not loaded.state.get("legacy_recruit_levels", []).is_empty():
		var migration := Recruitment.prepare(loaded.state, "", {})
		if migration.has("error"):
			return {"ok": false, "error": migration.error}
		if migration.has("staged"):
			loaded.state = migration.staged
	_activate_profile(loaded.state, loaded.attempt)
	var route := CampaignConfigScript.story_route()
	if not route.is_empty() and _state.story_cursor.is_empty():
		_state.story_cursor = Route.recover(route, _state.completed_levels, story_seen_scenes("@opening"), _state.last_opened_level)
	var result := {"ok": true, "error": "", "notice": loaded.notice}
	var interrupted_level := str(_attempt.get("level_id", ""))
	if interrupted_level != "":
		result["interrupted_level_id"] = interrupted_level
		result["battle_record"] = _attempt.get("battle_record", {}).duplicate(true)
	_emit_changed("loaded")
	return result


func _activate_profile(state: Dictionary, attempt: Dictionary) -> void:
	Roster.gear_owners(state.roster, true)
	_state = state
	_attempt = attempt
	_last_result = {}
	_last_settled_token = ""
	_ensure_store().set_latest_profile(str(state.id))


func rename_profile(profile_id: String, new_name: String) -> Dictionary:
	var result := Profiles.rename_profile(_ensure_store(), profile_id, new_name, _state, _attempt)
	if result.ok and not _state.is_empty() and str(_state.id) == profile_id:
		_emit_changed("renamed")
	return result


func copy_profile(profile_id: String, copy_name: String) -> Dictionary:
	var result := Profiles.copy_profile(_ensure_store(), profile_id, copy_name)
	if result.ok:
		_emit_changed("copied")
	return result


func delete_profile(profile_id: String) -> Dictionary:
	if profile_id == "":
		return {"ok": false, "error": "档案 id 为空"}
	var res: Dictionary = _ensure_store().delete_profile(profile_id)
	if not res.get("ok", false):
		return {"ok": false, "error": str(res.error)}
	if not _state.is_empty() and str(_state.id) == profile_id:
		_reset_memory()
	_emit_changed("deleted")
	return {"ok": true, "error": ""}


## Hub 手动保存。战斗进行中（出征挂起）禁止。
func save_current() -> Dictionary:
	if _state.is_empty():
		return {"ok": false, "error": "尚未加载冒险档案"}
	if not _attempt.is_empty():
		return {"ok": false, "error": "战斗进行中，不能手动保存"}
	var persisted := _persist_safe()
	if not persisted.get("ok", false):
		return {"ok": false, "error": "保存失败：%s" % str(persisted.error)}
	feedback_requested.emit(&"save")
	_emit_changed("saved")
	return {"ok": true, "error": "", "saved_at": float(_state.saved_at)}


## 营地沿用商店的首通进度。首关出征前为第 1 章。
func available_supports() -> Array:
	if _state.is_empty() or not _attempt.is_empty():
		return []
	return Supports.available(Supports.read(_project.installed), _state.get("supports", {}),
		_state.completed_levels.size() + 1, _state.roster, story_choices("ch10") + story_choices("ch11"))


func finish_support(id: String) -> bool:
	if not available_supports().any(func(scene): return scene.id == id):
		return false
	var staged := _state.duplicate(true)
	var progress: Dictionary = staged.get_or_add("supports", {})
	progress.get_or_add("seen", []).append(id)
	staged.saved_at = Time.get_unix_time_from_system()
	if not _persist(staged).ok:
		return false
	_state = staged
	feedback_requested.emit(&"ui_bond")
	_emit_changed("support")
	return true


func town_quest_context() -> Dictionary:
	if _state.is_empty():
		return {}
	return {"chapter": _state.completed_levels.size() + 1, "records": _state.get("sidequests", {}).duplicate(true),
		"tracked_quest": Sidequests.tracked_id(_state)}


func track_town_quest(id: String) -> bool:
	if _state.is_empty() or not _attempt.is_empty():
		return false
	var staged := _state.duplicate()
	staged["tracked_quest"] = id
	if Sidequests.tracked_id(staged) != id:
		return false
	return _save_quests(staged).ok


func town_quest_action(npc: String, id: String, action: String) -> String:
	if _state.is_empty() or not _attempt.is_empty():
		return "请先返回当前冒险的营地。"
	var context := town_quest_context()
	var message := Sidequests.apply(context.records, context.chapter, npc, id, action)
	if message.is_empty():
		return "委托状态已改变，请重新交谈。"
	var staged := _state.duplicate()
	staged["sidequests"] = context.records
	staged["tracked_quest"] = Sidequests.tracked_id(staged)
	var result := _save_quests(staged)
	if result.ok and id == "13" and action in ["A", "B"]:
		message += "\n获得报酬：幸运坠饰 ×1"
	if result.ok and action == "accept":
		feedback_requested.emit(&"ui_quest")
	return message if result.ok else "无法保存委托进度，请重试。%s" % result.error


func _save_quests(staged: Dictionary) -> Dictionary:
	staged["saved_at"] = Time.get_unix_time_from_system()
	var result := _persist(staged)
	if result.ok:
		_state = staged
		_emit_changed("sidequest")
	return result


## 退出当前档案（只清内存，不删盘）。
func leave_profile() -> void:
	if _state.is_empty() and _attempt.is_empty():
		return
	_reset_memory()
	_emit_changed("left")


# ============================================================
# 商店（购买原子性：先落盘成功才切内存态；失败完整回滚无副作用）
# ============================================================

func _shop() -> Shop:
	return Shop.new(_state, not _attempt.is_empty())


func list_shop() -> Dictionary:
	return _shop().list_shop()


func buy_item(item_id: String, count: Variant = 1) -> Dictionary:
	return _commit_trade(_shop().buy_item(item_id, count), "purchased")


func sell_item(item_id: String, count: Variant = 1) -> Dictionary:
	return _commit_trade(_shop().sell_item(item_id, count), "sold")


func weapon_offers() -> Array[Dictionary]:
	return _shop().weapon_offers()


func purchase_weapon_offer(offer_id: String, count: Variant = 1) -> Dictionary:
	return _commit_trade(_shop().purchase_weapon_offer(offer_id, count), "weapon_trade")


func _commit_trade(trade: Dictionary, reason: String) -> Dictionary:
	if not trade.ok:
		return trade
	var persisted := _persist(trade.staged)
	if not persisted.ok:
		match reason:
			"purchased":
				return {ok = false, error = "购买落盘失败，未扣费（可重试）：%s" % str(persisted.error)}
			"sold":
				return {ok = false, error = "卖出落盘失败，物品与金币未变动：%s" % str(persisted.error)}
			_:
				return {ok = false, error = "交易未保存，未扣款"}
	_state = trade.staged
	var offer: Dictionary = trade.get("offer", {})
	if reason == "sold":
		feedback_requested.emit(&"ui_coin_gain")
	elif offer.get("category") == "forge":
		feedback_requested.emit(&"ui_forge")
	else:
		feedback_requested.emit(&"ui_coin")
		if int(offer.get("quality", 0)) > 0:
			feedback_requested.emit(&"ui_rare")
	_emit_changed(reason)
	return trade.receipt


func equip_item(roster_id: String, entry_id: String, replace_broken := false) -> Dictionary:
	if not Roster.gear_unlocked(entry_id, _state.get("sidequests", {})):
		return {ok = false, error = "完成对应的委托后才能装备"}
	var owner: Dictionary = Roster.gear_owners(_state.get("roster", [])).get(entry_id, {})
	if not owner.is_empty() and owner.id != roster_id and not replace_broken:
		return {ok = false, error = "已由%s穿戴，请先卸下" % owner.name}
	return _edit_gear(roster_id, Equipment.equip.bind(int(_state.get("gold", 0)), entry_id, replace_broken), "equipped")


func smart_equip(roster_id: String, all_members: bool) -> Dictionary:
	if _state.is_empty() or not _attempt.is_empty():
		return {ok = false, error = "仅可在战前整备时更换装备"}
	var staged := _state.duplicate(true)
	var targets: Array = staged.roster if all_members else [Roster.find_unit(staged, roster_id)]
	var changed := 0
	for unit in targets:
		if unit.is_empty() or unit.get("isDead", false):
			if not all_members:
				return {ok = false, error = "队员不可用"}
			continue
		changed += Equipment.smart_equip(unit, Roster.gear_owners(staged.roster), staged.get("sidequests", {}))
	var receipt := {ok = true, changed = changed}
	return _commit_preparation(staged, receipt, "equipped") if changed > 0 else receipt


func unequip_item(roster_id: String, slot: String) -> Dictionary:
	return _edit_gear(roster_id, Equipment.unequip.bind(slot), "unequipped")


func _edit_gear(roster_id: String, edit: Callable, reason: String) -> Dictionary:
	if _state.is_empty():
		return {"ok": false, "error": "尚未加载冒险档案"}
	if not _attempt.is_empty():
		return {"ok": false, "error": "战斗进行中，不能更换装备"}
	var staged: Dictionary = _state.duplicate(true)
	var unit := Roster.find_unit(staged, roster_id)
	if unit.is_empty():
		return {"ok": false, "error": "档内单位不存在：%s" % str(roster_id)}
	return _commit_preparation(staged, edit.call(unit), reason)


func change_appearance(roster_id: String, job: StringName, job_outfit: bool) -> Dictionary:
	if _state.is_empty() or not _attempt.is_empty():
		return {ok = false, error = "仅可在战前整备时转职或换装"}
	var staged := _state.duplicate(true)
	var result := Equipment.change_appearance(staged, roster_id, job, job_outfit)
	var previous := Roster.find_unit(_state, roster_id)
	var changed_job: bool = not previous.is_empty() and previous.classId != job
	var receipt := _commit_preparation(staged, result, "appearance")
	if receipt.ok and changed_job:
		feedback_requested.emit(&"promote")
	return receipt


func edit_stars(roster_id: String, node_id: String, reset: bool) -> Dictionary:
	if _state.is_empty() or not _attempt.is_empty():
		return {ok=false, error="仅可在战前整备时调整星盘"}
	var staged := _state.duplicate(true)
	var unit := Roster.find_unit(staged, roster_id)
	if unit.is_empty():
		return {ok=false, error="队员不存在"}
	var result := preload("res://scripts/core/skill_stars.gd").edit(unit, node_id, reset)
	return _commit_preparation(staged, result, "stars")


## 在副本上移动完整实例，保留剩余使用次数。存档成功后才发布两个容器的变化。
func transfer_item(unit_id: String, item_id: StringName, count: int, withdraw: bool) -> Dictionary:
	if _state.is_empty() or not _attempt.is_empty():
		return {ok = false, error = "当前不可存取物品"}
	if count < 1 or ItemData.get_item(item_id).get("id") != item_id:
		return {ok = false, error = "物品或数量无效"}
	var staged := _state.duplicate(true)
	var member := Roster.find_unit(staged, unit_id)
	if member.is_empty() or member.get("isDead", false):
		return {ok = false, error = "队员不可用"}
	var bag: Array = member.get_or_add("items", [])
	var source: Array = staged.inventory if withdraw else bag
	var target: Array = bag if withdraw else staged.inventory
	var remaining := count
	var kept := []
	for item: Dictionary in source:
		if remaining > 0 and item.id == item_id:
			target.append(item)
			remaining -= 1
		else:
			kept.append(item)
	if remaining > 0:
		return {ok = false, error = "持有数量不足"}
	source.assign(kept)
	staged.saved_at = Time.get_unix_time_from_system()
	return _commit_preparation(staged, {ok = true, count = count}, "item_moved")


func discard_item(item_id: StringName, count: int) -> Dictionary:
	if _state.is_empty() or not _attempt.is_empty():
		return {ok = false, error = "当前不可丢弃物品"}
	if not ItemData.can_discard(item_id) or count < 1:
		return {ok = false, error = "物品不可丢弃或数量无效"}
	var kept: Array = []
	var remaining := count
	for item: Dictionary in _state.inventory:
		if remaining > 0 and item.id == item_id:
			remaining -= 1
		else:
			kept.append(item)
	if remaining > 0:
		return {ok = false, error = "持有数量不足"}
	var staged := _state.duplicate()
	staged.inventory = kept
	staged.saved_at = Time.get_unix_time_from_system()
	return _commit_preparation(staged, {ok = true, count = count}, "discarded")


func configure_party(members: Array) -> Dictionary:
	if _state.is_empty() or not _attempt.is_empty():
		return {ok = false, error = "当前不可调整队伍"}
	var staged := _state.duplicate(true)
	return _commit_preparation(staged, Equipment.configure_party(staged, members), "appearance")


## 只有整备校验及写盘都成功后，才替换内存并通知 UI。
func _commit_preparation(staged: Dictionary, receipt: Dictionary, reason: String) -> Dictionary:
	if not receipt.ok:
		return receipt
	var persisted := _persist(staged)
	if not persisted.ok:
		if reason in ["appearance", "discarded", "item_moved"]:
			return persisted
		var action := "装备" if reason == "equipped" else "卸下"
		return {ok = false, error = "%s落盘失败，未生效（可重试）：%s" % [action, persisted.error]}
	_state = staged
	_emit_changed(reason)
	return receipt


# ============================================================
# 出征与结算
# ============================================================

## 出征：校验解锁与无挂起战斗 -> 部署档内队伍到战场（按难度布阵，携带个人背包）->
## 落盘出征前快照 + attempt 标记（失败则回滚并取消出征）。返回 {ok, chapter,
## token, level_id, deployed_count, extra_ids, sit_out_ids(恒空), difficulty
## (档案难度档，出征注入战斗)}。chapter 为深拷贝，可直传战斗。
func prepare_battle(level_id: String, plan: Array = []) -> Dictionary:
	if _state.is_empty():
		return {"ok": false, "error": "尚未加载冒险档案"}
	if not _attempt.is_empty():
		return {"ok": false, "error": "已有出征中的战斗（%s），请先完成或退出" % str(_attempt.level_id)}
	var level: Dictionary = CampaignConfigScript.get_level(level_id)
	if level.is_empty():
		return {"ok": false, "error": "未知关卡：%s" % level_id}
	if not _level_unlocked(level, _state.completed_levels):
		return {"ok": false, "error": "关卡未解锁：%s" % str(level.name)}
	var position := story_position()
	if not position.is_empty() and position.stage != "battle" and level_id not in _state.completed_levels:
		return {"ok": false, "error": "请先完成当前章节的战前剧情。"}
	var probe: Dictionary = CampaignConfigScript.load_level_source(str(level.source))
	if not probe.get("ok", false):
		return {"ok": false, "error": "战场装载失败：%s" % str(probe.error)}
	var recruitment_error := _complete_recruitment(level_id, probe.chapter)
	if not recruitment_error.is_empty():
		return {"ok": false, "error": recruitment_error}
	var snapshot := Profiles.battle_snapshot(_state)
	var deployment: Dictionary = Roster.deploy(probe.chapter, _state.roster, _state.inventory, _state.carry_templates, str(_state.get("difficulty_preset", "")), plan, false, _state.get("recruitment", {}).keys())
	if not deployment.get("ok", false):
		_state["inventory"] = snapshot.inventory
		return {"ok": false, "error": "队伍部署失败：%s" % str(deployment.error)}
	Route.apply_objectives(deployment.chapter, position)
	CampaignDifficultyScript.apply_chapter(deployment.chapter, str(_state.get("difficulty_preset", "")), _state.get("difficulty_overrides", {}))
	Supports.apply_ranks(Supports.read(_project.installed), _state.get("supports", {}), deployment.chapter.playerUnits)
	var token := Profiles.new_token()
	var previous_opened := str(_state.get("last_opened_level", ""))
	_state["last_opened_level"] = str(level.id)
	_attempt = {
		"token": token,
		"level_id": str(level.id),
		"prepared_at": Time.get_unix_time_from_system(),
		"snapshot": snapshot,
		"initial_chapter": deployment.chapter.duplicate(true),
		"plan": plan.duplicate(true),
		"loot_seed": randi(),
	}
	# 出征前快照必须落盘成功：失败则回滚出征扣减与挂起态，阻止进入战斗
	# （没有安全快照不允许出征，绝不静默继续）。
	var persisted := _persist_safe()
	if not persisted.get("ok", false):
		_state["inventory"] = snapshot.inventory
		_state["last_opened_level"] = previous_opened
		_attempt = {}
		return {"ok": false, "error": "出征前存档写入失败，已取消出征（可重试）：%s" % str(persisted.error)}
	var out := {
		"ok": true,
		"error": "",
		"chapter": deployment.chapter,
		"token": token,
		"level_id": str(level.id),
		"deployed_count": int(deployment.deployed_count),
		"extra_ids": deployment.extra_ids,
		"sit_out_ids": deployment.sit_out_ids,
		"difficulty": str(_state.get("difficulty", AIDifficultyScript.DEFAULT)),
	}
	_emit_changed("prepared")
	return out


func get_interrupted_battle() -> Dictionary:
	_battle_writes.flush()
	if _attempt.is_empty():
		return {}
	var out := {"level_id": str(_attempt.get("level_id", "")), "token": str(_attempt.get("token", ""))}
	var record: Variant = _attempt.get("battle_record", null)
	if record is Dictionary:
		var restored: Dictionary = BattleSaveCodecScript.restore(record)
		if bool(restored.get("ok", false)):
			out["chapter"] = restored.chapter
			out["state"] = restored.state
			_attempt["initial_chapter"] = restored.initial.duplicate(true)
	return out


## 默认同步返回落盘结果。战场自动保存传入独立快照和回调，完成后在主线程交付结果。
func save_battle_progress(token: String, chapter: Dictionary, battle_state: Dictionary, completed := Callable()) -> Dictionary:
	if _attempt.is_empty() or str(_attempt.get("token", "")) != token:
		return {"ok": false, "error": "出征令牌不匹配，战斗快照未保存"}
	var level: Dictionary = CampaignConfigScript.get_level(str(_attempt.level_id))
	if level.is_empty():
		return {"ok": false, "error": "中断关卡不存在，战斗快照未保存"}
	if not completed.is_valid():
		_battle_writes.flush()
		return _write_progress(_profile_store(), _state, _attempt, str(level.source), chapter, battle_state)

	# 出征初始地图只读。旧的战斗记录即将替换，无需再复制两份地图。
	var attempt := _attempt.duplicate()
	attempt.erase("battle_record")
	attempt.snapshot = _attempt.snapshot.duplicate(true)
	var state := _state.duplicate(true)
	var write := _write_progress.bind(_profile_store(), state, attempt, str(level.source), chapter, battle_state)
	_battle_writes.submit(write, func(result: Dictionary) -> void:
		if token == _attempt.get("token"):
			if attempt.has("battle_record"):
				_attempt.battle_record = attempt.battle_record
			if result.ok:
				_state.saved_at = state.saved_at
		if completed.is_valid():
			completed.call(result)
	)
	return {"ok": true, "queued": true}


static func _write_progress(store: StoreScript, state: Dictionary, attempt: Dictionary, source: String,
		chapter: Dictionary, battle_state: Dictionary) -> Dictionary:
	var initial: Dictionary = attempt.get("initial_chapter", {})
	var captured: Dictionary = BattleSaveCodecScript.capture(
		"campaign:%s:%s" % [str(state.id), str(attempt.level_id)],
		"battlefield", source, chapter if initial.is_empty() else initial, chapter, battle_state, "")
	if not bool(captured.get("ok", false)):
		return captured
	attempt["battle_record"] = captured.record
	var persisted := Profiles.persist_safe(store, state, attempt)
	if not bool(persisted.get("ok", false)):
		return {"ok": false, "error": "战斗快照落盘失败：%s" % str(persisted.get("error", ""))}
	return {"ok": true}


## 重开时直接提交新的出征记录，失败保留原战斗快照供重试。
func restart_interrupted_battle() -> Dictionary:
	_battle_writes.flush()
	if _attempt.is_empty():
		return {"ok": false, "error": "没有可重开的中断战斗"}
	var previous_state: Dictionary = _state.duplicate(true)
	var previous_attempt: Dictionary = _attempt
	var snapshot: Dictionary = previous_attempt.snapshot
	_state.merge({
		"gold": snapshot.gold,
		"roster": snapshot.roster.duplicate(true),
		"inventory": snapshot.inventory.duplicate(true),
		"completed_levels": snapshot.completed.duplicate(true),
	}, true)
	_attempt = {}
	var prepared: Dictionary = prepare_battle(str(previous_attempt.level_id), previous_attempt.get("plan", []))
	if not bool(prepared.get("ok", false)):
		_state = previous_state
		_attempt = previous_attempt
	return prepared


# ============================================================
# 战场内容热更事务（P3，docs/plans/godot_content_sdk.md §五）
# ============================================================

## 准备仅产生候选，预建战场就绪后才提交。失败时旧令牌仍可继续使用。
func prepare_live_reload(token: String, candidate: Dictionary) -> Dictionary:
	return _live_reload.prepare(token, candidate)


func commit_live_reload(token: String, prepared: Dictionary) -> Dictionary:
	_battle_writes.flush()
	return _live_reload.commit(token, prepared)


## 结算（幂等）：result 兼容 String/StringName 的 "win"/"lose"/"abandon"。
## - win：从终局 chapter（只读）吸收成长 -> 组装新态 -> 落盘成功才提交内存并清
##   attempt；落盘失败返回 {ok:false, retryable:true}，内存不动，可同 token 重试。
##   成功 receipt 附 level_ups（按出征前后等级差分，失败/撤退不产生）。
## - lose/abandon：回滚出征前快照，重新落盘（标记自愈）。
## 同 token 重复结算返回缓存结果 + already_settled=true。
func settle_battle(token: String, result: Variant, chapter: Dictionary = {}) -> Dictionary:
	_battle_writes.flush()
	var result_str := _normalize_result(result)
	if result_str == "":
		return {"ok": false, "error": "未知战斗结果：%s（期望 win/lose/abandon）" % str(result)}
	if token == "":
		return {"ok": false, "error": "出征令牌为空"}
	if _last_settled_token == token and not _last_result.is_empty():
		var cached: Dictionary = _last_result.duplicate(true)
		cached["already_settled"] = true
		return cached
	if _attempt.is_empty():
		return {"ok": false, "error": "当前没有出征中的战斗"}
	if str(_attempt.token) != token:
		return {"ok": false, "error": "出征令牌不匹配"}
	var level_id := str(_attempt.level_id)
	var level: Dictionary = CampaignConfigScript.get_level(level_id)
	var level_name := str(level.get("name", level_id))
	if result_str == "win":
		return _settle_win(token, level_id, level_name, chapter)
	return _settle_restore(token, result_str, level_id, level_name, chapter.get("defeat_reason", ""))


# ============================================================
# 内部：结算实现
# ============================================================

func _settle_win(token: String, level_id: String, level_name: String, chapter: Dictionary) -> Dictionary:
	var settlement := Settlement.new(_state, _attempt, _project.installed)
	var win := settlement.prepare_win(level_id, level_name, chapter)
	if not win.ok:
		return win
	var persisted := _persist(win.staged)
	if not persisted.get("ok", false):
		return {
			"ok": false,
			"error": "胜利结算落盘失败，可重试（奖励未入账）：%s" % str(persisted.error),
			"retryable": true,
			"level_id": level_id,
			"level_name": level_name,
		}
	_state = win.staged
	_attempt = {}
	win.receipt.persisted = true
	if not win.receipt.get("recruits", []).is_empty():
		feedback_requested.emit(&"ui_join")
	return _record_settlement(token, win.receipt)


func _difficulty_rewards(level_id: String, first_clear: bool) -> Dictionary:
	return Settlement.difficulty_rewards(_state, level_id, first_clear)


## 整备与直接出征共用同一套入队逻辑，未解锁章节不可提前领取。
func complete_pending_recruit(level_id: String) -> String:
	if _state.is_empty() or not _attempt.is_empty():
		return ""
	var level := CampaignConfigScript.get_level(level_id)
	if level.is_empty() or not _level_unlocked(level, _state.completed_levels):
		return "关卡未解锁"
	var loaded := CampaignConfigScript.load_level_source(level.source)
	if not loaded.ok:
		return loaded.error
	return _complete_recruitment(level_id, loaded.chapter)


func _complete_recruitment(level_id: String, chapter: Dictionary) -> String:
	var recruit := Recruitment.prepare(_state, level_id, chapter)
	if not recruit.has("staged"):
		return recruit.get("error", "")
	var staged: Dictionary = recruit.staged
	var saved := _persist(staged)
	if not saved.ok:
		return "入队进度保存失败：%s" % saved.error
	if staged.roster.size() > _state.roster.size():
		feedback_requested.emit(&"ui_join")
	_state = staged
	return ""


func _settle_restore(token: String, result_str: String, level_id: String, level_name: String, defeat_reason: String) -> Dictionary:
	var snapshot: Dictionary = _attempt.snapshot
	_state["gold"] = int(snapshot.gold)
	_state["roster"] = snapshot.roster
	_state["inventory"] = snapshot.inventory
	_state["completed_levels"] = snapshot.completed
	_attempt = {}
	var payload := {
		"ok": true,
		"error": "",
		"result": result_str,
		"defeat_reason": defeat_reason,
		"level_id": level_id,
		"level_name": level_name,
		"restored": true,
		"persisted": true,
	}
	var persisted := _persist_safe()
	if not persisted.get("ok", false):
		payload["persisted"] = false
		payload["persist_warning"] = "回Hub存档写入失败（%s）：下次保存将自动重试" % str(persisted.error)
	return _record_settlement(token, payload)


func _record_settlement(token: String, payload: Dictionary) -> Dictionary:
	_last_settled_token = token
	_last_result = payload
	_emit_changed("settled")
	return payload


# ============================================================
# 章回剧情观看标记（sidecar 持久化，不改 codec 存档契约）
# ============================================================

## 某章已看过的幕 id 列表（battle 装配剧情幕时拉取，注入调度器幂等去重）。
## chapter_id 为 captions 的 chapter_id（如 "ch01"）。无档案/无标记返回空数组；
## sidecar 损坏也返回空（按全部未看处理，代价只是重播一次对话）。
func story_seen_scenes(chapter_id: String) -> Array:
	if chapter_id == "" or _state.is_empty():
		return []
	return StoryProgressScript.load_seen(_story_progress_path(), chapter_id)


## 标记一幕已看（battle 在播放前调用；原子写 sidecar，写失败仅告警——标记
## 丢失的代价是重播一次对话，不阻断游戏）。与结算随机流、战旗存档互不相干。
func mark_story_scene_seen(chapter_id: String, scene_id: String) -> void:
	if chapter_id == "" or scene_id == "" or _state.is_empty():
		return
	StoryProgressScript.save_seen(_story_progress_path(), chapter_id, scene_id)


## 含候补队员，供战前及战中剧情判断同伴是否已加入。
func story_party() -> Array:
	return _state.get("roster", []).map(func(u): return u.name)


## 本章已做出的剧情抉择 id，供剧情调度与专属招降判断。
func story_choices(chapter_id: String) -> Array:
	if chapter_id == "" or _state.is_empty():
		return []
	return StoryProgressScript.load_choices(_story_progress_path(), chapter_id)


func record_story_choice(chapter_id: String, choice_id: String) -> void:
	if _state.is_empty():
		return
	StoryProgressScript.save_choice(_story_progress_path(), chapter_id, choice_id)


## 当前档案的剧情标记 sidecar 路径（<stem>.story.json，随档案删除一并清理）。
func _story_progress_path() -> String:
	return _profile_store().story_progress_path(str(_state.get("id", "")))


# ============================================================
# 内部：持久化与工具
# ============================================================

func _ensure_store() -> StoreScript:
	_battle_writes.flush()
	return _profile_store()


func _profile_store() -> StoreScript:
	if _store == null or _store.base_dir != base_dir:
		_store = StoreScript.new()
		_store.base_dir = base_dir
	return _store


func _persist(state: Dictionary) -> Dictionary:
	return Profiles.persist(_ensure_store(), state)


func _persist_safe() -> Dictionary:
	return Profiles.persist_safe(_ensure_store(), _state, _attempt)


func _level_unlocked(level: Dictionary, completed: Array) -> bool:
	var route := CampaignConfigScript.story_route()
	if not route.is_empty():
		return level.id in completed or level.id == Route.target(route, _state.get("story_cursor", {}))
	var index: int = level.index
	if index <= 0:
		return true
	var levels: Array = CampaignConfigScript.levels()
	if index >= levels.size():
		return false
	return completed.has(str(level.id)) or completed.has(str(levels[index - 1].id))


func _normalize_result(result: Variant) -> String:
	var s := str(result)
	if s == "win" or s == "lose" or s == "abandon":
		return s
	return ""


func _reset_memory() -> void:
	_battle_writes.flush()
	_state = {}
	_attempt = {}
	_last_result = {}
	_last_settled_token = ""


func _emit_changed(reason: String) -> void:
	changed.emit(reason)

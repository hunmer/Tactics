## scripts/campaign/srpg_campaign_adapter.gd — 新 SRPG UI（ui/srpg）↔ 冒险模式权威数据的只读模型适配器
##
## 职责：把 CampaignSession / CampaignConfig / BattlefieldLoader / EquipmentData /
## SkillData / WeaponData / Settings 的真实数据整理成 ui/srpg 各屏渲染所需的
## Dictionary 模型（键名见 handoff/2026-12-02-srpg-ui-prototype.md「八屏」）。
## 纯静态、无状态、不落盘、不改任何权威状态：所有会话调用经
## CampaignFormatScript.call_*（桩会话/缺方法一律回退约定形状，绝不抛错）。
## 原型里的示例关卡 / 血量 / 预测结果一律不出现；缺真实系统的屏（如
## 部署选择）只输出「占位 + 禁用消费」模型，由 UI 层明示「未接入」。
## 战前简报（剧情屏）已移除：出征不再经过简报，整备出击直接进战斗。
## 会话动作（存档 / 购买 / 装卸 / 出征 / 结算）不在本类，由 campaign_main 转发。
extends RefCounted

class_name SrpgCampaignAdapter

const CharacterNames := preload("res://scripts/story/character_names.gd")

const Riding := preload("res://scripts/characters/riding_frames.gd")
const Roster := preload("res://scripts/campaign/campaign_roster.gd")
const Loader := preload("res://scripts/core/battlefield_loader.gd")
const CampaignFormatScript := preload("res://scripts/scenes/campaign_format.gd")
const EquipmentDataScript := preload("res://scripts/core/equipment.gd")
const EquipmentIconsScript := preload("res://scripts/core/equipment_icons.gd")
const SkillDataScript := preload("res://scripts/core/skills.gd")
const ItemDataScript := preload("res://scripts/core/items.gd")
const WeaponDataScript := preload("res://scripts/core/weapons.gd")
const ProfessionDataScript := preload("res://scripts/core/professions.gd")
const ProfessionVisualScript := preload("res://scripts/iso/profession_visual.gd")
const CampaignDifficultyScript := preload("res://scripts/campaign/campaign_difficulty.gd")
const AIDifficultyScript := preload("res://scripts/systems/ai_difficulty.gd")
const CampaignConfigScript := preload("res://scripts/campaign/campaign_config.gd")
## 槽位中文标签（EquipmentData.SLOTS 是契约 id，标签只在 UI 层）。
const SLOT_LABELS := {
	"weapon": "武器", "shield": "盾牌", "staff": "法杖", "relic": "秘宝",
}

## 地形类型 → 中文名（TerrainData.TERRAIN 键）。
const TERRAIN_LABELS := {
	"plain": "平原", "forest": "森林", "mountain": "山地", "water": "河流",
	"fort": "要塞", "village": "村庄", "wall": "城墙", "sand": "沙漠",
	"snow": "雪原", "grass": "草原", "rocky": "碎石地",
}

## 占位系统统一提示（UI 原样显示；不触发任何消费）。
const NOTICE_SKILLTREE := "此处展示已学技能。请在角色进化页晋升，或在背包使用转职证进行同阶转职。"
const NOTICE_UIKIT := "素材与立绘来自 srpg-ui-prototype 原型目录；设置为游戏真实设置。"

## 可由设置屏修改的真实 Settings 键 → {label, kind, options?}。
const SETTINGS_KEYS := {
	"music_volume": {"label": "音乐音量", "kind": "volume", "tab": "sound", "description": "调整主菜单与世界背景音乐的音量。"},
	"effects_volume": {"label": "音效音量", "kind": "volume", "tab": "sound", "description": "调整战斗、地形与环境音效的音量。"},
	"system_volume": {"label": "系统音量", "kind": "volume", "tab": "sound", "description": "调整菜单操作和存档提示音的音量。"},
	"battle_immersive_presentation": {"label": "沉浸舞台演出", "kind": "bool", "tab": "game", "description": "开启后在交战时使用沉浸镜头。"},
	"battle_shake_flash": {"label": "画面震动与闪光", "kind": "bool", "tab": "game", "description": "控制命中时的镜头震动、受击闪白和边框闪光。关闭后仍显示伤害数字。"},
	"battle_anim_speed": {"label": "演出速度", "kind": "option", "tab": "game", "description": "切换战斗演出倍速（1×/2×/4×）；按住 Shift 可临时加速。"},
	"skip_enemy_anim": {"label": "跳过敌方演出", "kind": "bool", "tab": "game", "description": "开启后跳过敌方行动演出；按住 Shift 可临时加速。"},
	"enemy_ai_difficulty": {"label": "敌方 AI 难度", "kind": "option", "tab": "game", "description": "设置自由战斗的敌方 AI。冒险关卡使用档案记录的难度。"},
	"host_ai_difficulty": {"label": "托管 AI 难度", "kind": "option", "tab": "game", "description": "设置自动战斗时玩家队伍的 AI 难度。"},
	"fullscreen": {"label": "显示模式", "kind": "bool", "tab": "general", "description": "在窗口与全屏模式之间切换。"},
	"tile_edge_blend": {"label": "方块融边", "kind": "bool", "tab": "general", "description": "让同高度的相邻地块自然过渡，保留高差和水岸轮廓。"},
	"text_speed": {"label": "对话文字速度", "kind": "option", "tab": "general", "description": "调整剧情对话和地图气泡中每秒显示的字数。"},
	"dialogue_auto": {"label": "自动播放对话", "kind": "bool", "tab": "general", "description": "显示全文后自动推进。需要选择时会等待操作。"},
}


# ============================================================
# 标题屏
# ============================================================

## 标题屏模型：档案列表（saved_at 新→旧，含最近标记 / 可加载性 / 警示）、
## 当前档案摘要、继续入口（上次出征关卡）、难度选项。
static func saves_model(session: Node) -> Dictionary:
	return {"profiles": _profiles(session), "can_create": session != null and session.has_method("create_profile")}


static func _profiles(session: Node) -> Array:
	var profiles: Array = []
	for raw: Variant in CampaignFormatScript.call_array(session, "list_profiles"):
		if raw is not Dictionary:
			continue
		var p: Dictionary = raw
		profiles.append({
			"id": String(p.get("id", "")),
			"name": String(p.get("name", "未命名存档")),
			"gold": CampaignFormatScript.as_int(p.get("gold", 0), 0),
			"completed_count": CampaignFormatScript.as_int(p.get("completed_count", 0), 0),
			"level_count": CampaignConfigScript.level_count(),
			"saved_at": CampaignFormatScript.as_int(p.get("saved_at", 0), 0),
			"saved_at_text": CampaignFormatScript.format_saved_at(p.get("saved_at", null)),
			"chapter_name": str(CampaignConfigScript.get_level(str(p.get("last_opened_level", ""))).get("name", "")),
			"difficulty": String(p.get("difficulty", String(AIDifficultyScript.DEFAULT))),
			"difficulty_label": CampaignFormatScript.profile_difficulty_label(p),
			"loadable": bool(p.get("loadable", false)),
			"notice": String(p.get("notice", "")),
			"is_recent": bool(p.get("is_recent", false)),
		})
	return profiles


static func title_model(session: Node) -> Dictionary:
	var profiles := _profiles(session)
	var can_continue := profiles.any(func(profile: Dictionary) -> bool: return bool(profile.get("loadable", false)))
	var profile: Dictionary = CampaignFormatScript.call_raw_dict(session, "get_profile")
	var has_profile := not profile.is_empty()
	var continue_level: Dictionary = CampaignFormatScript.call_raw_dict(session, "get_last_opened_level") if has_profile else {}
	var new_adventure := new_adventure_model(session)
	return {
		"profiles": profiles,
		"has_profile": has_profile,
		"can_continue": has_profile or can_continue,
		"profile_name": CampaignFormatScript.profile_name(profile) if has_profile else "",
		"profile_summary": _profile_summary(profile),
		"continue_level": {
			"id": String(continue_level.get("id", "")),
			"name": String(continue_level.get("name", "")),
			"completed": bool(continue_level.get("completed", false)),
			"available": not continue_level.is_empty(),
		},
		"difficulty_options": new_adventure["difficulty_options"],
		"default_difficulty": new_adventure["default_difficulty"],
		"placeholder_notice": "",
	}


static func new_adventure_model(session: Node) -> Dictionary:
	var catalog := CampaignDifficultyScript.catalog()
	return {
		"difficulty_options": catalog["presets"],
		"default_difficulty": catalog["default"],
		"can_create": session != null and session.has_method("create_profile"),
	}


static func _profile_summary(profile: Dictionary) -> Dictionary:
	if profile.is_empty():
		return {}
	var completed: Variant = profile.get("completed_levels", [])
	return {
		"name": CampaignFormatScript.profile_name(profile),
		"gold": CampaignFormatScript.as_int(profile.get("gold", 0), 0),
		"completed_count": completed.size() if completed is Array else 0,
		"level_count": CampaignConfigScript.level_count(),
		"difficulty": String(profile.get("difficulty", String(AIDifficultyScript.DEFAULT))),
		"difficulty_label": CampaignFormatScript.profile_difficulty_label(profile),
		"roster_count": profile.get("roster", []).size() if profile.get("roster", []) is Array else 0,
	}


# ============================================================
# 战略地图（选关）
# ============================================================

## 战略地图模型：全部关卡（来自 CampaignConfig + 各自战场 JSON 的真实简报）。
## current_chapter_id 为空时自动取「下一个未通关且已解锁」的关卡。
static func worldmap_model(session: Node, current_chapter_id := "") -> Dictionary:
	var levels: Array = CampaignFormatScript.call_array(session, "list_levels")
	var profile: Dictionary = CampaignFormatScript.call_raw_dict(session, "get_profile")
	var chapters: Array = []
	var next_id := ""
	for raw: Variant in levels:
		if raw is not Dictionary:
			continue
		var level: Dictionary = raw
		var chapter := _chapter_model(level, chapters.size(), profile, true)
		chapters.append(chapter)
		if next_id == "" and chapter.unlocked and not chapter.completed:
			next_id = String(chapter.id)
	if current_chapter_id == "" or not _has_chapter(chapters, current_chapter_id):
		var target := str(CampaignFormatScript.call_raw_dict(session, "story_position").get("level_id", ""))
		current_chapter_id = target if not target.is_empty() else (next_id if next_id != "" else _first_available_id(chapters))
	return {
		"travel_look": FreeCharacterSheet.look_for_unit(profile.roster[0]) if not profile.get("roster", []).is_empty() else &"hero",
		"chapters": chapters,
		"world_map": CampaignFormatScript.call_raw_dict(session, "campaign_world_map"),
		"current_chapter_id": current_chapter_id,
		"current_chapter": _find_chapter(chapters, current_chapter_id),
		"funds": CampaignFormatScript.as_int(profile.get("gold", 0), 0),
		"profile_name": CampaignFormatScript.profile_name(profile) if not profile.is_empty() else "",
		"progress": {
			"completed": chapters.filter(func(c): return c.completed).size(),
			"total": chapters.size(),
		},
		"has_profile": not profile.is_empty(),
		"placeholder_notice": "",
	}


static func _has_chapter(chapters: Array, id: String) -> bool:
	for chapter: Dictionary in chapters:
		if String(chapter.id) == id:
			return true
	return false


static func _find_chapter(chapters: Array, id: String) -> Dictionary:
	for chapter: Dictionary in chapters:
		if String(chapter.id) == id:
			return chapter
	return {}


static func _first_available_id(chapters: Array) -> String:
	for chapter: Dictionary in chapters:
		if chapter.unlocked:
			return String(chapter.id)
	return String(chapters[0].id) if not chapters.is_empty() else ""


## 单关卡模型（worldmap 行项；prep 屏的 chapter 也复用）。
static func chapter_model(session: Node, chapter_id: String, preview := false) -> Dictionary:
	var levels: Array = CampaignFormatScript.call_array(session, "list_levels")
	var index := 0
	for raw: Variant in levels:
		if raw is not Dictionary:
			continue
		var level: Dictionary = raw
		if String(level.get("id", "")) == chapter_id:
			var profile := CampaignFormatScript.call_raw_dict(session, "get_profile")
			return _chapter_model(level, index, profile, preview)
		index += 1
	return {}


static func _chapter_model(level: Dictionary, position_index: int, profile: Dictionary, preview: bool) -> Dictionary:
	# 选图不逐关打开文件。未下载的关卡仍可按正常解锁规则进入整备。
	if preview and level.get("on_demand", false):
		var row := level.duplicate()
		row["number"] = position_index + 1
		row["position"] = _chapter_position(position_index, CampaignConfigScript.level_count())
		row["status"] = "completed" if level.completed else ("available" if level.unlocked else "locked")
		row["summary"] = "进入整备时自动检查并下载本关内容。"
		return row
	var level_id := String(level.get("id", ""))
	var formation := Loader.select_formation(_load_chapter(level), str(profile.get("difficulty_preset", "")))
	var chapter: Dictionary = formation.get("chapter", formation)
	var roster: Array = profile.get("roster", [])
	var order := Roster.deployment_order(chapter, roster)
	# 预览需要考虑从名册补位的角色，不能给档案里的单位加临时标记。
	if not order.is_empty():
		var formation_units := []
		for slot in order.size():
			var index: int = order[slot]
			formation_units.append((roster[index] if index >= 0 else chapter.playerUnits[slot]).duplicate())
		chapter.playerUnits = formation_units
	chapter["all_members_deployed"] = not roster.is_empty() and order.size() - order.count(-1) == roster.size()
	preload("res://scripts/campaign/campaign_route.gd").apply_objectives(chapter, profile.get("story_cursor", {}))
	CampaignDifficultyScript.apply_chapter(chapter, str(profile.get("difficulty_preset", "")), profile.get("difficulty_overrides", {}))
	var victory: Dictionary = chapter.get("victory", {})
	var completed := bool(level.get("completed", false))
	var unlocked := bool(level.get("unlocked", false))
	var enemy_units: Array = chapter.get("enemyUnits", []) if chapter.get("enemyUnits", []) is Array else []
	var player_units: Array = chapter.get("playerUnits", []) if chapter.get("playerUnits", []) is Array else []
	var status := "locked"
	if completed:
		status = "completed"
	elif unlocked:
		status = "available"
	var rewards_first: Dictionary = _rewards_for(level_id, true)
	var rewards_repeat: Dictionary = _rewards_for(level_id, false)
	return {
		"id": level_id,
		"name": String(level.get("name", level_id)),
		"number": CampaignFormatScript.as_int(level.get("index", position_index), position_index) + 1,
		"source": String(level.get("source", "")),
		"status": status,
		"unlocked": unlocked,
		"completed": completed,
		"summary": String(chapter.get("description", "")),
		"victory": victory_text(victory),
		"victory_type": String((chapter.get("victory", {}) as Dictionary).get("type", &"rout")),
		"defeat": defeat_text(victory, chapter.get("defeat", {})),
		"boss": CharacterNames.display(String(victory["boss_name"])) if victory.has("boss_name") else _boss_name(enemy_units),
		"region": _region_name(chapter.get("map", [])),
		"terrain_note": _terrain_note(chapter.get("map", [])),
		"position": _chapter_position(position_index, CampaignConfigScript.level_count()),
		"icon": "",
		"size": "%d×%d" % [
			CampaignFormatScript.as_int(chapter.get("width", 0), 0),
			CampaignFormatScript.as_int(chapter.get("height", 0), 0),
		],
		"enemy_count": enemy_units.size(),
		"player_count": order.size() if not order.is_empty() else player_units.size(),
		"deployment_limit": int(chapter.get("deploymentLimit", order.size())),
		"deployment_order": order,
		"reinforcement_ids": Roster.reinforcement_ids(chapter, roster),
		"critical": chapter.get("defeat", {}).get("critical", []),
		"absent": chapter.get("absent", []),
		"enemy_levels": _level_range(enemy_units),
		"has_reinforcements": not (chapter.get("reinforcements", []) as Array).is_empty() if chapter.get("reinforcements", []) is Array else false,
		"hosting": bool(chapter.get("hosting", false)),
		"reward_gold": CampaignFormatScript.as_int(level.get("reward_gold", rewards_first.get("gold", 0)), 0),
		"reward_items": _reward_items(level.get("reward_items", rewards_first.get("items", []))),
		"reward_gold_repeat": CampaignFormatScript.as_int(level.get("reward_gold_repeat", rewards_repeat.get("gold", 0)), 0),
		"reward_items_repeat": _reward_items(level.get("reward_items_repeat", rewards_repeat.get("items", []))),
		"load_ok": bool(chapter.get("ok", true)),
		"load_error": String(chapter.get("error", "")),
	}


static func _rewards_for(level_id: String, first_clear: bool) -> Dictionary:
	var rewards: Dictionary = CampaignConfigScript.rewards_for(level_id, first_clear)
	return rewards if rewards is Dictionary else {}


## 关卡节点归一化坐标（纯布局：按顺序沿一条折线铺开，不含任何游戏语义）。
static func _chapter_position(index: int, total: int) -> Vector2:
	var lane := index % 3
	var span := float(maxi(1, total - 1))
	return Vector2(
		clampf(0.10 + 0.80 * float(index) / span, 0.08, 0.92),
		[0.62, 0.40, 0.52][lane]
	)


static func _load_chapter(level: Dictionary) -> Dictionary:
	var source := String(level.get("source", ""))
	if source == "":
		return {}
	var loaded: Dictionary = CampaignConfigScript.load_level_source(source)
	if not bool(loaded.get("ok", false)):
		return {"ok": false, "error": String(loaded.get("error", "战场加载失败"))}
	var chapter: Variant = loaded.get("chapter", {})
	if chapter is not Dictionary:
		return {}
	# chapter 不含简报文本；简报在 info.description / info.hosting，合并进同一只读视图。
	var info: Variant = loaded.get("info", {})
	if info is Dictionary:
		if String((chapter as Dictionary).get("description", "")) == "":
			(chapter as Dictionary)["description"] = String((info as Dictionary).get("description", ""))
		(chapter as Dictionary)["hosting"] = bool((info as Dictionary).get("hosting", false))
	return chapter


static func victory_text(victory: Variant) -> String:
	if victory is not Dictionary or (victory as Dictionary).is_empty():
		return "歼灭全部敌军"
	var v: Dictionary = victory
	var prerequisite := "击败%s并" % v.require_defeated if v.has("require_defeated") else ""
	match String(v.get("type", "rout")):
		"reach_zone":
			var zone: Array = v.zone
			var dest := str(v.get("label", "(%d, %d)–(%d, %d)" % zone))
			var who := "%d名我军" % v.min_units if v.has("min_units") else str(v.get("unit", "我方任一单位"))
			var goal := "%s抵达%s" % [who, dest]
			if v.has("hold_turns"):
				goal = "守住%s%d回合" % [dest, v.hold_turns]
			return prerequisite + goal + ("或击败%s" % v.or_defeat if v.has("or_defeat") else "")
		"boss_hp":
			return "击退%s（生命 ≤ %d%%）" % [CharacterNames.display(v.get("boss_name", "首领")), roundi(v.fraction * 100.0)]
		"defeat_boss":
			var target := "击败首领「%s」" % CharacterNames.display(String(v["boss_name"])) if v.has("boss_name") else "击败敌方首领"
			return prerequisite + target + ("或歼敌%d%%" % roundi(v.rout_fraction * 100) if v.has("rout_fraction") else "")
		"defend_turns":
			return "坚守 %d 回合" % CampaignFormatScript.as_int(v.get("turns", 0), 0)
		"seize":
			var label := String(v.get("label", "")).strip_edges()
			if not label.is_empty():
				return "占领「%s」" % label
			var cell: Variant = v.get("cell", Vector2i.ZERO)
			if cell is Vector2i:
				return "占领 (%d, %d)" % [(cell as Vector2i).x, (cell as Vector2i).y]
			return "占领目标点"
		_:
			return "歼灭全部敌军"


static func escape_text(escape: Dictionary) -> String:
	var subject := "车队" if escape.has("units") else "敌军"
	if escape.has("min_units"):
		subject = "%d名敌军" % escape.min_units
	var timing := "（第%d轮出发）" % escape.start_turn if escape.has("start_turn") else ""
	return "%s抵达%s%s" % [subject, escape.get("label", "撤离区"), timing]


static func defeat_text(victory: Dictionary, defeat: Dictionary = {}) -> String:
	var deadline := int(defeat.get(&"turn_limit", victory.get(&"turn_limit", 0)))
	var loss := "正式队员全部阵亡（援军不计）" if defeat.get("require_roster_survivor", false) else "我方全军阵亡"
	var protected: Array = defeat.get("critical", []).duplicate()
	for member in defeat.get("protect", []):
		if member not in protected:
			protected.append(member)
	if not protected.is_empty():
		loss = "、".join(protected) + ("中任一人阵亡" if protected.size() > 1 else "阵亡")
	if defeat.has("escape"):
		loss += "或" + escape_text(defeat.escape)
	return loss + "或第 %d 回合结束时仍未达成目标" % deadline if deadline > 0 else loss


## 敌将：等级最高的敌军（同等级取先出现者）；无名敌军显示职业名。
static func _boss_name(enemy_units: Array) -> String:
	var best := ""
	var best_level := -1
	for raw: Variant in enemy_units:
		if raw is not Dictionary:
			continue
		var u: Dictionary = raw
		var lv := CampaignFormatScript.as_int(u.get("level", 0), 0)
		if lv > best_level:
			best_level = lv
			best = _unit_display_name(u)
	return best


static func _unit_display_name(u: Dictionary) -> String:
	var name := CharacterNames.display(String(u.get("name", "")))
	if name == "":
		name = ProfessionDataScript.profession_name(StringName(String(u.get("classId", ""))))
	return "%s Lv%d" % [name, CampaignFormatScript.as_int(u.get("level", 1), 1)] if name != "" else ""


static func _level_range(units: Array) -> String:
	var lo := -1
	var hi := -1
	for raw: Variant in units:
		if raw is not Dictionary:
			continue
		var lv := CampaignFormatScript.as_int((raw as Dictionary).get("level", 0), 0)
		lo = lv if lo == -1 else mini(lo, lv)
		hi = lv if hi == -1 else maxi(hi, lv)
	if lo == -1:
		return ""
	return "Lv%d" % lo if lo == hi else "Lv%d–%d" % [lo, hi]


## 区域名：按地图格子多数地形归类（真实地形统计，不是配置里的虚构区域）。
static func _region_name(map: Variant) -> String:
	var counts := _terrain_counts(map)
	if counts.is_empty():
		return "未知区域"
	var best := ""
	var best_count := -1
	for key: Variant in counts:
		if int(counts[key]) > best_count:
			best_count = int(counts[key])
			best = String(key)
	return String(TERRAIN_LABELS.get(best, best))


static func _terrain_note(map: Variant) -> String:
	var counts := _terrain_counts(map)
	if counts.is_empty():
		return "暂无地形数据"
	var parts: Array[String] = []
	var keys := counts.keys()
	keys.sort_custom(func(a, b): return int(counts[a]) > int(counts[b]))
	for key: Variant in keys:
		parts.append("%s %d" % [String(TERRAIN_LABELS.get(String(key), String(key))), int(counts[key])])
	return " · ".join(parts)


static func _terrain_counts(map: Variant) -> Dictionary:
	var counts := {}
	if map is not Array:
		return counts
	for row: Variant in map:
		if row is not Array:
			continue
		for cell: Variant in row:
			var t := String(cell)
			counts[t] = int(counts.get(t, 0)) + 1
	return counts


static func _reward_items(raw: Variant) -> Array:
	var out: Array = []
	if raw is not Array:
		return out
	for item: Variant in raw:
		if item is Dictionary:
			out.append({
				"id": String((item as Dictionary).get("id", "")),
				"name": String((item as Dictionary).get("name", "")),
				"count": CampaignFormatScript.as_int((item as Dictionary).get("count", 0), 0),
			})
	return out


# ============================================================
# 整备（出征准备）
# ============================================================

## 整备屏模型：真实档案花名册 + 装备（EquipmentData 权威）+ 共享背包 + 关卡简报。
## 与实际出征共用角色顺序与人数上限。
static func prep_model(session: Node, chapter_id: String, selected_unit_id := "", active_tab := "units", selected_entry_id := "") -> Dictionary:
	var profile: Dictionary = CampaignFormatScript.call_raw_dict(session, "get_profile")
	var chapter := chapter_model(session, chapter_id)
	return _prep_for_chapter(profile, chapter, selected_unit_id, active_tab, selected_entry_id)


## 营地进化使用完整名册，不受当前关卡的增援与出击配置影响。
static func evolution_model(session: Node, selected_unit_id: String) -> Dictionary:
	var profile := CampaignFormatScript.call_raw_dict(session, "get_profile")
	var units := []
	var roster: Array = profile.get("roster", [])
	for unit: Dictionary in roster:
		units.append(_unit_model(unit, int(profile.get("gold", 0)), {}, profile.get("sidequests", {})))
	var selected := _selected_unit(units, selected_unit_id)
	if not selected.is_empty():
		var source := _selected_unit(roster, selected.id)
		selected.promotions = ProfessionDataScript.promotion_options(source)
		for option in selected.promotions:
			option.stats = Roster.reclass_stats(source, option.id)
	return {"units": units, "selected_unit_id": selected.get("id", ""), "selected_unit": selected,
		"chapter": {"name": "角色进化"}, "town": true}


static func transfer_options(profile: Dictionary, unit_id: String) -> Array:
	var source := Roster.find_unit(profile, unit_id)
	if source.is_empty() or source.get("isDead", false):
		return []
	var options := ProfessionDataScript.transfer_options(source, source.get("items", []) + profile.get("inventory", []))
	for option in options:
		option.stats = Roster.reclass_stats(source, option.id)
	return options


static func _prep_for_chapter(profile: Dictionary, chapter: Dictionary, selected_unit_id: String, active_tab: String, selected_entry_id: String) -> Dictionary:
	var roster: Variant = profile.get("roster", [])
	var permanent := CampaignDifficultyScript.permanent_losses(str(profile.get("difficulty_preset", "")), profile.get("difficulty_overrides", {}))
	var units: Array = []
	if roster is Array:
		var owners := Roster.gear_owners(roster)
		var delayed: Dictionary = chapter.get("reinforcement_ids", {})
		for index in roster.size():
			var raw: Variant = roster[index]
			if raw is Dictionary and str(raw.get("id", "")) not in delayed:
				var model := _unit_model(raw, int(profile.get("gold", 0)), owners, profile.get("sidequests", {}))
				model["critical"] = permanent and raw.get("name", "") in CampaignDifficultyScript.catalog().critical
				model["absent"] = raw.get("name", "") in chapter.get("absent", [])
				if chapter.has("deployment_order"):
					model["deployed"] = index in chapter.deployment_order
				units.append(model)
	var selected := _selected_unit(units, selected_unit_id)
	var inventory: Array = selected.get("items", [])
	var selected_entry := _selected_entry(selected, inventory, selected_entry_id)
	return {
		"chapter": chapter,
		"units": units,
		"selected_unit_id": String(selected.get("id", "")),
		"selected_unit": selected,
		"deployment_limit": chapter.get("deployment_limit", units.size()),
		"deployed_count": chapter.get("player_count", units.size()),
		"active_tab": active_tab if active_tab in ["inventory", "warehouse"] else "units",
		"tabs": ["units", "inventory", "warehouse"],
		"inventory": inventory,
		"warehouse": _inventory_model(profile.get("inventory", [])),
		"selected_entry_id": String(selected_entry.get("id", "")),
		"selected_entry": selected_entry,
		"funds": CampaignFormatScript.as_int(profile.get("gold", 0), 0),
		"profile_name": CampaignFormatScript.profile_name(profile) if not profile.is_empty() else "",
		"has_profile": not profile.is_empty(),
		"placeholder_notice": "",
		"can_launch": not chapter.is_empty() and bool(chapter.get("unlocked", false)),
	}


## 整备「选中条目详情」：先在选中单位的装备目录找，再找背包；找不到返回空字典
## （视图显示"未接入/未选择"）。只读，不触发任何装备规则。
static func _selected_entry(unit: Dictionary, inventory: Array, entry_id: String) -> Dictionary:
	if entry_id.is_empty():
		return {}
	for raw: Variant in unit.get("catalog", []):
		if raw is Dictionary and String(raw.get("id", "")) == entry_id:
			var entry: Dictionary = raw
			return {
				"id": entry_id, "name": String(entry.get("name", entry_id)),
				"description": "装备目录 · %s" % String(entry.get("slot_label", "")),
				"stats": entry.get("stats", {}), "icon": entry.get("icon", null),
				"can_equip": bool(entry.get("can_equip", false)),
				"reason": String(entry.get("reason", "")),
				"equipped": bool(entry.get("equipped", false)), "source": "catalog",
			}
	for raw: Variant in inventory:
		if raw is Dictionary and String(raw.get("id", "")) == entry_id:
			var entry: Dictionary = raw
			return {
				"id": entry_id, "name": String(entry.get("name", entry_id)),
				"description": String(entry.get("desc", "")), "icon": entry.get("icon", null),
				"count": int(entry.get("count", 1)), "source": "inventory",
			}
	return {}


static func _selected_unit(units: Array, selected_unit_id: String) -> Dictionary:
	for unit: Dictionary in units:
		if String(unit.id) == selected_unit_id:
			return unit
	return units[0] if not units.is_empty() else {}


## 档内单位 → 整备屏单位模型（数值全部来自权威 API，不含原型示例值）。
## 主武器排首位，其余类型按熟练度降序，同分沿用武器表顺序。
static func _weapon_ranks(unit: Dictionary, primary: StringName) -> Array[Dictionary]:
	var ranks: Array[Dictionary] = []
	for kind in Enums.WEAPON_TYPES:
		var points := WeaponDataScript.mastery(unit, kind)
		var index := ranks.size()
		while index > 0 and ranks[index - 1].type != primary and (kind == primary or ranks[index - 1].points < points):
			index -= 1
		ranks.insert(index, {"type": kind, "level": WeaponDataScript.rank_for(unit, kind), "points": points})
	return ranks


static func _unit_model(unit: Dictionary, gold: int, owners := {}, records := {}) -> Dictionary:
	var uid := String(unit.get("id", ""))
	var class_id := StringName(String(unit.get("classId", "")))
	var stats: Dictionary = unit.get("stats", {}) if unit.get("stats", {}) is Dictionary else {}
	var bonuses: Dictionary = EquipmentDataScript.stat_bonuses(unit)
	var equipped: Dictionary = EquipmentDataScript.equipment_of(unit)
	var equipment: Dictionary = {}
	for slot: StringName in EquipmentDataScript.SLOTS:
		var entry_id := String(equipped.get(slot, equipped.get(String(slot), "")))
		var entry: Dictionary = EquipmentDataScript.get_entry(StringName(entry_id)) if entry_id != "" else {}
		equipment[String(slot)] = {
			"slot": String(slot),
			"slot_label": String(SLOT_LABELS.get(String(slot), String(slot))),
			"id": entry_id,
			"name": EquipmentDataScript.entry_name(StringName(entry_id)) if entry_id != "" else "（未装备）",
			"icon_id": String(entry.get(&"icon_id", "")) if not entry.is_empty() else "",
			"icon": EquipmentIconsScript.get_texture(StringName(String(entry.get(&"icon_id", "01")))) if not entry.is_empty() else null,
			"stats": (entry.get(&"stats", {}) as Dictionary).duplicate() if not entry.is_empty() else {},
			"equipped": entry_id != "",
		}
	var catalog: Array = []
	var listed := {}
	for item: Variant in Roster.gear_catalog(class_id, unit, records):
		if item is not Dictionary:
			continue
		var entry: Dictionary = item
		var entry_id := String(entry.get("id", ""))
		var check: Dictionary = EquipmentDataScript.can_equip(unit, StringName(entry_id))
		var wid := StringName(EquipmentDataScript.get_entry(StringName(entry_id)).get(&"weapon_id", &""))
		if owners.has(entry_id) and owners[entry_id].id != uid:
			check = {ok = false, reason = "已由%s穿戴，请先卸下" % CharacterNames.display(owners[entry_id].name)}
		listed[wid] = true
		var stock := WeaponDataScript.stock(unit, wid)
		var emergency := WeaponDataScript.emergency_replacement(unit, wid, gold)
		if wid != &"" and not emergency and (stock.copies.is_empty() or stock.depleted):
			check = {ok = false, reason = "请前往商店维修" if stock.depleted else "请前往商店购买"}
		var durability := PackedStringArray()
		for copy in stock.copies:
			durability.append(WeaponDataScript.instance_summary(copy))
		catalog.append({
			"id": entry_id,
			"name": String(entry.get("name", entry_id)),
			"slot": String(entry.get("slot", "")),
			"slot_label": String(SLOT_LABELS.get(String(entry.get("slot", "")), String(entry.get("slot", "")))),
			"icon_id": String(entry.get("icon_id", "")),
			"icon": EquipmentIconsScript.get_texture(StringName(String(entry.get("icon_id", "01")))),
			"stats": (entry.get("stats", {}) as Dictionary).duplicate(),
			"universal": bool(entry.get("universal", false)),
			"can_equip": bool(check.get("ok", false)),
			"durability": "、".join(durability),
			"replace_broken": emergency,
			"weapon_id": String(wid),
			"reason": String(check.get("reason", "")),
			"equipped": equipped.values().has(StringName(entry_id)) or equipped.values().has(entry_id),
		})
	for copy in unit.get("weaponBag", []):
		if listed.has(copy.id):
			continue
		listed[copy.id] = true
		var stock := WeaponDataScript.stock(unit, copy.id)
		var emergency := WeaponDataScript.emergency_replacement(unit, copy.id, gold)
		var base: Dictionary = WeaponDataScript.WEAPONS[copy.id]
		var durability := PackedStringArray()
		for instance in stock.copies:
			durability.append(WeaponDataScript.instance_summary(instance))
		catalog.append({
			"id": String(copy.id), "name": String(base.name),
			"slot": "staff" if base.type == &"staff" else "weapon",
			"durability": "、".join(durability), "replace_broken": emergency,
			"can_equip": emergency, "equipped": not stock.depleted, "reason": "请前往商店维修" if stock.depleted else "初始武器",
		})
	var weapon: Dictionary = WeaponDataScript.unit_weapon(unit)
	var primary := StringName(weapon.get("type", ""))
	if primary == &"" and ProfessionDataScript.has_profession(class_id):
		primary = ProfessionDataScript.get_profession(class_id).weaponType
	var skills: Array = []
	for sk: Dictionary in SkillDataScript.owned_skills(unit):
		var sid: StringName = sk.id
		skills.append({
			"id": String(sk.get(&"id", "")),
			"name": String(sk.get(&"name", "")),
			"desc": String(sk.get(&"desc", "")),
			"type": String(sk.get(&"type", "")),
			"element": String(sk.get(&"element", "")),
			"mp_cost": int(sk.get(&"mpCost", 0)),
			"cooldown": int(sk.get(&"cooldown", 0)),
			"cooldown_left": int((unit.get("skillCooldowns", {}) as Dictionary).get(sid, 0)) if unit.get("skillCooldowns", {}) is Dictionary else 0,
			"range": (sk.get(&"range", [0, 0]) as Array).duplicate(),
			"power": int(sk.get(&"power", 0)),
			"icon_id": String(sk.get(&"iconId", "")),
			"icon": SkillDataScript.skill_icon(StringName(String(sid))),
		})
	var level := CampaignFormatScript.as_int(unit.get("level", 1), 1)
	return {
		"id": uid,
		"name": CharacterNames.display(CampaignFormatScript.as_text(unit.get("name", uid), uid)),
		"class_id": String(class_id),
		"character_id": String(FreeCharacterSheet.character_for_unit(unit)),
		"look": FreeCharacterSheet.look_for_unit(unit),
		"mount_id": Riding.selected(unit),
		"job_outfit": unit.get("jobOutfit", false),
		"can_transfer": not unit.get("isDead", false) and (ProfessionDataScript.PROMOTIONS.has(class_id) or ProfessionDataScript.ADVANCED_BASE.has(class_id)),
		"can_customize": not unit.get("isDead", false) and (FreeCharacterSheet.can_dress(unit) or Riding.supports(unit)),
		"can_dress": FreeCharacterSheet.can_dress(unit) and FreeCharacterSheet.Outfits.JOBS.has(class_id),
		"class_name": ProfessionDataScript.profession_name(class_id),
		"level": level,
		"exp": CampaignFormatScript.as_int(unit.get("exp", 0), 0),
		"exp_next": WeaponDataScript.exp_to_next(maxi(1, level)),
		"hp": CampaignFormatScript.as_int(unit.get("hp", 0), 0),
		"max_hp": EquipmentDataScript.capacity_hp(unit),
		"mp": CampaignFormatScript.as_int(unit.get("mp", 0), 0),
		"max_mp": EquipmentDataScript.capacity_mp(unit),
		"stats": stats.duplicate(),
		"stat_bonuses": bonuses,
		"mov": CampaignFormatScript.as_int(stats.get("mov", 0), 0),
		"move_type": String(unit.get("moveType", "")),
		"attack_range": (ProfessionDataScript.unit_attack_range(unit) as Array).duplicate(),
		"deployed": true,
		"can_change_deployment": false,
		"portrait": ProfessionVisualScript.unit_portrait_path(unit),
		"equipment": equipment,
		"equipped_weapon_id": EquipmentDataScript.equipped_weapon_id(unit),
		"catalog": catalog,
		"weapon_ranks": _weapon_ranks(unit, primary),
		"weapon": {
			"id": String(weapon.get("id", "")),
			"name": String(weapon.get("name", "")),
			"type": String(weapon.get("type", "")),
			"might": CampaignFormatScript.as_int(weapon.get("might", 0), 0),
			"hit": CampaignFormatScript.as_int(weapon.get("hit", 0), 0),
			"crit": CampaignFormatScript.as_int(weapon.get("crit", 0), 0),
			"range": (weapon.get("range", [1, 1]) as Array).duplicate() if weapon.get("range", []) is Array else [1, 1],
			"weight": CampaignFormatScript.as_int(weapon.get("weight", 0), 0),
			"uses": CampaignFormatScript.as_int(weapon.get("uses", 0), 0),
		},
		"skills": skills,
		"items": _inventory_model(unit.get("items", [])),
	}


static func shop_model(session: Node) -> Dictionary:
	var catalog := CampaignFormatScript.call_dict(session, "list_shop")
	if not bool(catalog.get("ok", false)):
		return {"stock": [], "error": str(catalog.get("error", "商店服务不可用。"))}
	var gold := int(catalog.get("gold", 0))
	var profile := CampaignFormatScript.call_raw_dict(session, "get_profile")
	var owned := {}
	for entry: Dictionary in _inventory_model(profile.get("inventory", [])):
		owned[entry["id"]] = int(entry["count"])
	var stock: Array[Dictionary] = []
	for value: Variant in catalog.get("stock", []):
		if not value is Dictionary:
			continue
		var id := str(value.get("id", ""))
		if id.is_empty():
			continue
		var price := int(value.get("price", 0))
		var remaining := int(value.get("remaining", -1))
		var reason := ""
		if remaining == 0:
			reason = "本周期已售罄"
		elif price > gold:
			reason = "金币不足"
		elif int(value.get("max_buyable", 0)) == 0 or not session.has_method("buy_item"):
			reason = "当前不可购买"
		var item := ItemDataScript.get_item(StringName(id))
		var owned_count := int(owned.get(id, 0))
		var sell_price := int(value.get("sell_price", 0))
		stock.append({
			"id": id, "name": str(value.get("name", id)), "price": price, "remaining": remaining,
			"max_buyable": int(value.get("max_buyable", 1)),
			"category": "relics" if item.get(&"type") == &"equip" else "items",
			"description": str(item.get(&"desc", "")), "icon": ItemDataScript.item_icon(StringName(id)),
			"owned": owned_count, "can_buy": reason.is_empty(), "reason": reason,
			"sell_price": sell_price, "can_sell": sell_price > 0 and owned_count > 0 and session.has_method("sell_item"),
		})
	var roster := {}
	for unit in profile.get("roster", []):
		roster[unit.id] = unit
	if session.has_method("weapon_offers"):
		for offer in session.call("weapon_offers"):
			var unit: Dictionary = roster[offer.unit_id]
			var w: Dictionary = WeaponDataScript.WEAPONS[offer.weapon_id]
			var title := "%s · %s" % [CharacterNames.display(unit.name), w.name]
			var detail := ""
			var quality := int(offer.get("quality", 0))
			if offer.category == "weapons":
				title += " · " + WeaponDataScript.QUALITIES[offer.quality]
				detail = "威力 %d · 命中 %d · 耐久 %d" % [w.might + offer.quality, w.hit, w.uses]
				if offer.quality == 2:
					detail += " · 仅限%s使用" % CharacterNames.display(unit.name)
			else:
				var entry: Dictionary = unit.weaponBag[offer.slot]
				quality = int(entry.get("quality", 0))
				title = "%s #%d · %s" % [CharacterNames.display(unit.name), offer.slot + 1, WeaponDataScript.display_name(entry)]
				if offer.category == "repairs":
					detail = "耐久 %s → %d/%d" % [WeaponDataScript.durability_text(entry), w.uses, w.uses]
				else:
					var might := int(w.might) + WeaponDataScript.bonus(entry)
					detail = "强化至 +%d · 威力 %d → %d · 伤害战技和治疗量 +1" % [entry.get("upgrade", 0) + 1, might, might + 1]
			stock.append({
				"id": offer.id, "name": title, "category": offer.category, "quality": quality,
				"description": detail, "price": offer.price, "remaining": -1,
				"owned": WeaponDataScript.stock(unit, w.id).copies.size(), "can_buy": gold >= offer.price,
				"reason": "" if gold >= offer.price else "金币不足", "sell_price": 0, "can_sell": false,
				"icon": EquipmentIconsScript.get_texture(EquipmentDataScript.get_entry(w.id).get(&"icon_id", "01")),
			})
	return {"gold": gold, "stock": stock}


static func _inventory_model(raw: Variant) -> Array:
	var out: Array = []
	if raw is not Array:
		return out
	# 同一容器里同 id 多实例合并计数，保持首次出现序。
	var order: Array = []
	var merged := {}
	for entry: Variant in raw:
		if entry is not Dictionary:
			continue
		var iid := String((entry as Dictionary).get("id", ""))
		if iid == "":
			continue
		if not merged.has(iid):
			var def: Dictionary = ItemDataScript.get_item(StringName(iid))
			merged[iid] = {
				"id": iid,
				"name": ItemDataScript.item_name(StringName(iid)),
				"desc": String(def.get(&"desc", "")),
				"type": String(def.get(&"type", "")),
				"count": 0,
				"uses": CampaignFormatScript.as_int((entry as Dictionary).get("uses", 0), 0),
				"max_uses": int(def.get(&"uses", 0)),
				"total_uses": 0,
				"icon_id": String(def.get(&"iconId", "")),
				"icon": ItemDataScript.item_icon(StringName(iid)),
			}
			order.append(iid)
		merged[iid]["count"] = int(merged[iid]["count"]) + 1
		merged[iid]["total_uses"] += maxi(0, CampaignFormatScript.as_int(entry.get("uses", 0), 0))
	for iid: Variant in order:
		out.append(merged[iid])
	return out


# ============================================================
# 职业星盘与已学技能预览
# ============================================================

## 星盘几何约定（与 ui/srpg/views/srpg_skill_graph.gd 统一坐标函数一致）：
## 归一化圆心 (0.5, 0.92)、单位半径 0.5；节点 position = 圆心 + 0.5·r·(cos θ, −sin θ)，θ 以度计
## （0=右、90=上、180=左），r∈(0,1]。视图按 s = min(宽, 高) 等比映射到像素，非方形宽高不拉成椭圆。
const Stars := preload("res://scripts/core/skill_stars.gd")
const SKILLTREE_CENTER := Vector2(0.5, 0.92)
const SKILLTREE_RADIUS := 0.5
## 三支示意：攻击（右 30°）/ 核心（中 90°）/ 辅助（左 150°），tier 越高离圆心越远。
const SKILLTREE_BRANCHES := [
	{"id": "offense", "deg": 30.0, "label": "攻击", "types": ["damage", "aoe"]},
	{"id": "core", "deg": 90.0, "label": "核心", "types": ["debuff"]},
	{"id": "support", "deg": 150.0, "label": "辅助", "types": ["heal", "buff"]},
]
const SKILLTREE_TIERS := [0.34, 0.64, 0.94]
## 技能类型 → 原型 UI 图标文件名（仅星盘外观；真实技能图标见 icon_texture / icon_id）。
const SKILLTREE_TYPE_ICONS := {
	"damage": "icon_flame.png", "aoe": "icon_vortex.png", "heal": "icon_heart.png",
	"buff": "icon_crystal.png", "debuff": "icon_skull.png",
}
const SKILLTREE_SLOT_NOTICE := "该职业暂未开放独立星盘，当前分支仅展示已学技能。"


## 星盘节点归一化坐标（tier r 分数 × 半径，θ 度）。
static func skilltree_node_position(r: float, deg: float) -> Vector2:
	var angle := deg_to_rad(deg)
	return SKILLTREE_CENTER + Vector2(cos(angle), -sin(angle)) * (SKILLTREE_RADIUS * clampf(r, 0.0, 1.0))


static func _skilltree_branch(skill_type: String) -> Dictionary:
	for branch: Dictionary in SKILLTREE_BRANCHES:
		if (branch.get("types", []) as Array).has(skill_type):
			return branch
	return SKILLTREE_BRANCHES[1]


## 已配置职业按独立星盘展示，其余职业保留只读技能分类。
static func skilltree_model(session: Node, unit_id: String, selected_node_id := "") -> Dictionary:
	var profile: Dictionary = CampaignFormatScript.call_raw_dict(session, "get_profile")
	var unit := _unit_by_id(profile.get("roster", []), unit_id)
	var unit_name := CharacterNames.display(CampaignFormatScript.as_text(unit.get("name", unit_id), unit_id))
	var class_id := StringName(String(unit.get("classId", "")))
	var class_label := ProfessionDataScript.profession_name(class_id) if not unit.is_empty() else ""
	if not Stars.board(unit).is_empty():
		return _star_model(unit, unit_name, class_label, selected_node_id)
	var nodes: Array = []
	var links: Array = []
	var skills: Array = unit.get("skills", []) if unit.get("skills", []) is Array else []
	# 三支 × 三层槽位：先放占位，再把真实技能按类型填入对应支的下一空位。
	var slots: Dictionary = {}
	for branch: Dictionary in SKILLTREE_BRANCHES:
		var branch_id := String(branch.get("id", ""))
		slots[branch_id] = []
		for tier in range(SKILLTREE_TIERS.size()):
			var slot_id := "slot_%s_%d" % [branch_id, tier + 1]
			slots[branch_id].append(slot_id)
			nodes.append({
				"id": slot_id,
				"name": "未解锁 · %s %d" % [String(branch.get("label", "")), tier + 1],
				"description": SKILLTREE_SLOT_NOTICE,
				"cost": 0,
				"state": "locked",
				"position": skilltree_node_position(float(SKILLTREE_TIERS[tier]), float(branch.get("deg", 0.0))),
				"icon": "",
				"kind": "slot",
				"branch": branch_id,
				"tier": tier + 1,
				"placeholder": true,
			})
	var fill_index: Dictionary = {&"offense": 0, &"core": 0, &"support": 0}
	for raw_skill: Variant in skills:
		var skill_id := StringName(String(raw_skill))
		var sk: Dictionary = SkillDataScript.get_skill(skill_id)
		if sk.is_empty():
			continue
		var branch: Dictionary = _skilltree_branch(String(sk.get(&"type", "")))
		var branch_id := String(branch.get("id", ""))
		var tier := int(fill_index.get(StringName(branch_id), 0))
		if tier >= SKILLTREE_TIERS.size():
			continue
		var node_id := "skill_%s" % String(sk.get(&"id", skill_id))
		var slot_id := String((slots[branch_id] as Array)[tier])
		for i in range(nodes.size()):
			if String((nodes[i] as Dictionary).get("id", "")) == slot_id:
				nodes[i] = {
					"id": node_id,
					"name": String(sk.get(&"name", skill_id)),
					"description": String(sk.get(&"desc", "")),
					"cost": 0,
					"state": "unlocked",
					"position": skilltree_node_position(float(SKILLTREE_TIERS[tier]), float(branch.get("deg", 0.0))),
					"icon": SKILLTREE_TYPE_ICONS.get(String(sk.get(&"type", "")), "icon_crystal.png"),
					"icon_texture": SkillDataScript.skill_icon(skill_id),
					"icon_id": String(sk.get(&"iconId", "")),
					"kind": "skill",
					"branch": branch_id,
					"tier": tier + 1,
					"mp_cost": SkillDataScript.mp_cost(unit, sk),
					"range": sk.get(&"range", []),
					"cooldown": int(sk.get(&"cooldown", 0)),
					"placeholder": false,
				}
				slots[branch_id][tier] = node_id
				break
		fill_index[StringName(branch_id)] = tier + 1
	# 根节点 = 单位本身（真实职业立绘），位于圆心；连线：根 → 第一层 → 第二层 → 第三层。
	# 视图节点图标取原型 UI 素材文件名（SrpgAssets.ui_path）；真实技能纹理 / 职业立绘另以 *_texture 键附带。
	var root_portrait: String = ProfessionVisualScript.unit_portrait_path(unit)
	nodes.append({
		"id": "root",
		"name": unit_name,
		"description": "%s · Lv%d" % [class_label, int(CampaignFormatScript.as_int(unit.get("level", 1), 1))] if class_label != "" else unit_name,
		"cost": 0,
		"state": "unlocked",
		"position": SKILLTREE_CENTER,
		"icon": "icon_helmet.png",
		"icon_texture": root_portrait,
		"kind": "root",
		"placeholder": false,
	})
	for branch: Dictionary in SKILLTREE_BRANCHES:
		var previous := "root"
		for slot_id: Variant in slots.get(String(branch.get("id", "")), []):
			links.append({"from": previous, "to": String(slot_id), "kind": "line"})
			previous = String(slot_id)
	return {
		"unit_id": unit_id,
		"unit_name": unit_name,
		"class_name": class_label,
		"points": 0,
		"selected_node_id": selected_node_id,
		"nodes": nodes,
		"links": links,
		"branches": SKILLTREE_BRANCHES.duplicate(true),
		"can_unlock": false,
		"can_reset": false,
		"placeholder": true,
		"placeholder_notice": "%s %s" % [NOTICE_SKILLTREE, SKILLTREE_SLOT_NOTICE],
	}


static func _star_model(unit: Dictionary, unit_name: String, job: String, selected: String) -> Dictionary:
	var b := Stars.board(unit)
	var d := Stars.depths(unit)
	var points := Stars.points(unit)
	var nodes := []
	var links := []
	var branches := []
	for i in 3:
		var label: String = b.branches[i]
		var angle := 150.0 - 60.0 * i
		branches.push_front({id=label, label=label, deg=angle})
		var previous := "root"
		for tier in range(1, 4):
			var index := i * 3 + tier
			var id := Stars.node_id(b, i, tier)
			var state := "locked"
			if tier <= d[i]:
				state = "unlocked"
			elif tier == d[i]+1 and points > 0:
				state = "available"
			var node := {id=id, name=b.nodes[index][0], description=b.nodes[index][1], state=state,
				branch=label, tier=tier, kind=["", "skill", "passive", "ultimate"][tier], cost=1,
				icon_texture=Stars.icon(b, index), position=skilltree_node_position(SKILLTREE_TIERS[tier-1], angle)}
			if tier == 1:
				var base := SkillDataScript.get_skill(b.active[i])
				var skill := SkillDataScript.for_unit(unit, b.active[i])
				node.merge({mp_cost=skill.mpCost, range=skill.range, cooldown=skill.cooldown,
					base_mp_cost=base.mpCost, base_range=base.range, base_cooldown=base.cooldown})
			elif tier > d[i]+1:
				node.requires = b.nodes[index-1][0]
			nodes.append(node)
			links.append({from=previous, to=id, kind="line"})
			previous = id
	nodes.append({id="root", name=b.nodes[0][0], description=b.nodes[0][1], state="unlocked",
		kind="root", position=SKILLTREE_CENTER, icon_texture=Stars.icon(b, 0)})
	return {"unit_id": str(unit.id), "unit_name": unit_name, "class_name": job, "title": b.title, "tint": Color(b.tint),
		"points": points, "selected_node_id": selected, "nodes": nodes, "links": links, "branches": branches,
		"can_unlock": points > 0, "can_reset": points < Stars.budget(unit), "placeholder": false}


static func _unit_by_id(raw: Variant, unit_id: String) -> Dictionary:
	if raw is not Array:
		return {}
	for unit: Variant in raw:
		if unit is Dictionary and String((unit as Dictionary).get("id", "")) == unit_id:
			return unit
	return {}


# ============================================================
# 结算
# ============================================================

## 结算屏模型：来自 CampaignSession.get_last_result()（真实结算回执）；无回执时
## 输出占位（outcome 为空、按钮禁用），绝不伪造奖励。
static func results_model(session: Node) -> Dictionary:
	var receipt: Dictionary = CampaignFormatScript.call_raw_dict(session, "get_last_result")
	var profile: Dictionary = CampaignFormatScript.call_raw_dict(session, "get_profile")
	if receipt.is_empty():
		return {
			"outcome": "",
			"title": "暂无结算数据",
			"summary": "尚无战斗结算记录。",
			"rewards": [],
			"unit_gains": [],
			"gold_before": 0,
			"gold_after": CampaignFormatScript.as_int(profile.get("gold", 0), 0),
			"first_clear": false,
			"can_continue": true,
			"can_retry": false,
			"level_id": "",
			"placeholder": true,
			"placeholder_notice": "未接入结算数据：请先完成一场战斗。",
		}
	var outcome := String(receipt.get("result", ""))
	var rewards: Array = []
	if outcome == "win":
		for recruit: Dictionary in receipt.get("recruits", []):
			var unit := _unit_by_id(profile.get("roster", []), str(recruit.id))
			if unit.is_empty():
				unit = {"name": recruit.name, "classId": recruit.get("class", "")}
			rewards.append({
				"kind": "recruit", "id": str(recruit.id),
				"name": CharacterNames.display(recruit.name),
				"portrait": ProfessionVisualScript.unit_portrait_path(unit, true),
			})
		var gold_awarded := CampaignFormatScript.as_int(receipt.get("gold_awarded", receipt.get("gold", 0)), 0)
		rewards.append({"kind": "gold", "label": "金币", "amount": gold_awarded})
		for raw: Variant in receipt.get("items", []):
			if raw is Dictionary:
				rewards.append({
					"kind": "item", "label": "道具", "id": str(raw.get("id", "")),
					"name": String((raw as Dictionary).get("name", (raw as Dictionary).get("id", ""))),
					"count": CampaignFormatScript.as_int((raw as Dictionary).get("count", 0), 0),
				})
		for raw: Variant in receipt.get("loot", []):
			if raw is Dictionary:
				rewards.append({
					"kind": "loot", "label": "掉落", "id": str(raw.get("id", "")),
					"name": String((raw as Dictionary).get("name", (raw as Dictionary).get("id", ""))),
					"count": CampaignFormatScript.as_int((raw as Dictionary).get("count", 0), 0),
				})
	var unit_gains: Array = []
	for raw: Variant in receipt.get("level_ups", []):
		if raw is Dictionary:
			unit_gains.append({
				"id": String((raw as Dictionary).get("id", "")),
				"name": CharacterNames.display(String((raw as Dictionary).get("name", ""))),
				"level_before": CampaignFormatScript.as_int((raw as Dictionary).get("from_level", 0), 0),
				"level_after": CampaignFormatScript.as_int((raw as Dictionary).get("to_level", 0), 0),
				"level_up": true,
				"stat_deltas": (raw as Dictionary).get("stat_deltas", {}),
				"stat_deltas_text": "   ".join(CampaignFormatScript.stat_growth_labels(raw.get("stat_deltas", {}))),
			})
	var summary := ""
	match outcome:
		"win":
			for departing: String in receipt.get("departures", []):
				summary += "%s已离队。" % CharacterNames.display(departing)
		"lose":
			summary = "战败：已恢复到出征前状态（金币、花名册、背包、进度）。"
			if not str(receipt.get("defeat_reason", "")).is_empty():
				summary = "%s，战败。已恢复到出征前状态。" % receipt.defeat_reason
		"abandon":
			summary = "已撤离：已恢复到出征前状态，本次出征不计入进度。"
		_:
			summary = "结算：%s" % (outcome if outcome != "" else "无记录")
	if not bool(receipt.get("persisted", true)):
		summary += ("\n" if not summary.is_empty() else "") + "注意：%s" % String(receipt.get("persist_warning", "存档写入失败，下次保存将自动重试。"))
	return {
		"outcome": outcome,
		"title": String(receipt.get("level_name", "")),
		"level_id": String(receipt.get("level_id", "")),
		"summary": summary,
		"rewards": rewards,
		"unit_gains": unit_gains,
		"gold_before": CampaignFormatScript.as_int(receipt.get("gold_before", 0), 0),
		"gold_after": CampaignFormatScript.as_int(receipt.get("gold_after", profile.get("gold", 0)), 0),
		"first_clear": bool(receipt.get("first_clear", false)),
		"can_continue": true,
		"can_retry": outcome == "lose" or outcome == "abandon",
		"persisted": bool(receipt.get("persisted", true)),
		"placeholder": false,
		"placeholder_notice": "",
	}


# ============================================================
# 设置 / 图鉴（UI kit）
# ============================================================

## 设置 + 素材图鉴模型：设置项读写真实 Settings 单例（值只在此读取）；
## 图鉴列出 srpg-ui-prototype 目录内真实存在的素材名。
static func settings_model(settings: Node) -> Dictionary:
	var items: Array[Dictionary] = []
	var available := is_instance_valid(settings)
	for key: String in SETTINGS_KEYS:
		var entry: Dictionary = SETTINGS_KEYS[key].duplicate()
		entry["id"] = key
		if entry["kind"] == "volume":
			var volume := int(settings.call("get_volume", key)) if available else 100
			entry["value"] = volume
			var options: Array[Dictionary] = []
			for level in range(0, 101, 5):
				options.append({"id": level, "label": "%d%%" % level})
			if volume % 5 != 0:
				options.insert(floori(volume / 5.0) + 1, {"id": volume, "label": "%d%%" % volume})
			entry["options"] = options
		elif entry["kind"] == "bool":
			var captions: Array = {
				"fullscreen": ["窗口", "全屏"],
			}.get(key, ["关闭", "开启"])
			entry["value"] = _settings_get(settings, key)
			entry["options"] = [{"id": false, "label": captions[0]}, {"id": true, "label": captions[1]}]
		else:
			entry["value"] = _settings_get(settings, key)
			entry["options"] = _option_choices(key)
		items.append(entry)
	return {"settings": items, "can_change": available}


static func uikit_model(settings: Node) -> Dictionary:
	var items: Array = []
	for key: String in SETTINGS_KEYS:
		var spec: Dictionary = SETTINGS_KEYS[key]
		if spec["tab"] != "game":
			continue
		var entry := {
			"id": key,
			"label": String(spec.get("label", key)),
			"kind": String(spec.get("kind", "bool")),
			"value": _settings_get(settings, key),
		}
		if String(spec.get("kind", "")) == "option":
			var options: Array = []
			for option: Variant in _option_choices(key):
				var opt: Dictionary = option
				var opt_id: Variant = opt.get("id", "")
				options.append({
					"id": String(opt_id) if opt_id is StringName else opt_id,
					"label": String(opt.get("label", "")),
				})
			entry["options"] = options
		items.append(entry)
	return {
		"settings": items,
		"assets": _ui_assets(),
		"portraits": _portrait_keys(),
		"placeholder_notice": NOTICE_UIKIT,
		"can_change": settings != null and is_instance_valid(settings),
	}


static func _settings_get(settings: Node, key: String) -> Variant:
	if settings == null or not is_instance_valid(settings):
		return _settings_fallback(key)
	var value: Variant = settings.get(key)
	if value == null:
		return _settings_fallback(key)
	return value


static func _settings_fallback(key: String) -> Variant:
	if key == "text_speed":
		return 40
	if key == "battle_shake_flash":
		return true
	var kind := String(SETTINGS_KEYS[key].get("kind", ""))
	if kind == "bool":
		return false
	if key == "battle_anim_speed":
		return 1
	return String(AIDifficultyScript.DEFAULT)


static func _option_choices(key: String) -> Array:
	if key == "text_speed":
		return [{"id": 20, "label": "慢 · 20 字"}, {"id": 40, "label": "中 · 40 字"},
			{"id": 80, "label": "快 · 80 字"}, {"id": 0, "label": "立即显示"}]
	if key == "battle_anim_speed":
		return [
			{"id": 1, "label": "1×"},
			{"id": 2, "label": "2×"},
			{"id": 4, "label": "4×"},
		]
	return AIDifficultyScript.OPTIONS


## 通过 Settings 单例真实 setter 应用设置（白名单键；返回 {ok,error}）。
static func apply_setting(settings: Node, key: String, value: Variant) -> Dictionary:
	if settings == null or not is_instance_valid(settings):
		return {"ok": false, "error": "Settings 单例不可用。"}
	if not SETTINGS_KEYS.has(key):
		return {"ok": false, "error": "未知设置项：%s" % key}
	match SETTINGS_KEYS[key]["kind"]:
		"volume":
			if not (value is int and value >= 0 and value <= 100):
				return {"ok": false, "error": "音量必须在 0 至 100 之间。"}
			settings.call("set_volume", key, value)
			return {"ok": true, "error": ""}
		"bool":
			if value is not bool:
				return {"ok": false, "error": "设置项需要开关值。"}
		"option":
			if key == "text_speed":
				if value is not int or value not in [20, 40, 80, 0]:
					return {"ok": false, "error": "无效的文字速度。"}
			elif key == "battle_anim_speed":
				if typeof(value) != TYPE_INT or int(value) not in [1, 2, 4]:
					return {"ok": false, "error": "演出速度只支持 1×、2×、4×。"}
			elif not AIDifficultyScript.validate(value):
				return {"ok": false, "error": "未知 AI 难度。"}
	match key:
		"text_speed":
			settings.call("set_text_speed", value)
		"dialogue_auto":
			settings.call("set_dialogue_auto", value)
		"fullscreen":
			settings.call("set_fullscreen", value)
		"tile_edge_blend":
			settings.call("set_tile_edge_blend", value)
		"battle_immersive_presentation":
			settings.call("set_battle_immersive_presentation", value)
		"battle_shake_flash":
			settings.call("set_battle_shake_flash", value)
		"battle_anim_speed":
			settings.call("set_battle_anim_speed", int(value))
		"skip_enemy_anim":
			settings.call("set_skip_enemy_anim", bool(value))
		"enemy_ai_difficulty":
			settings.call("set_ai_difficulty", "enemy", String(value))
		"host_ai_difficulty":
			settings.call("set_ai_difficulty", "host", String(value))
	return {"ok": true, "error": ""}


## 原型 UI 素材文件名（含扩展名，可直接喂 SrpgAssets.ui_path / 图鉴画廊）。
static func _ui_assets() -> Array:
	var dir := DirAccess.open("res://srpg-ui-prototype/assets/ui")
	var out: Array = []
	if dir == null:
		return out
	for file: String in dir.get_files():
		if file.get_extension() == "png":
			out.append(file)
	out.sort()
	return out


static func _portrait_keys() -> Array:
	var dir := DirAccess.open("res://srpg-ui-prototype/assets/portraits")
	var keys := {}
	if dir == null:
		return []
	for file: String in dir.get_files():
		if file.get_extension() != "png":
			continue
		var base := file.get_basename()
		keys[base.trim_suffix("_head").trim_suffix("_bust")] = true
	var out: Array = keys.keys()
	out.sort()
	return out

## campaign_profiles.gd — 档案创建、主备选择、复制与安全态读写。由会话决定何时切换当前档案。
extends RefCounted

const CampaignConfigScript := preload("res://scripts/campaign/campaign_config.gd")
const Codec := preload("res://scripts/campaign/campaign_profile_codec.gd")
const Roster := preload("res://scripts/campaign/campaign_roster.gd")
const StoreScript := preload("res://scripts/campaign/campaign_profile_store.gd")
const BattleSaveCodecScript := preload("res://scripts/core/battle_save_codec.gd")
const CampaignDifficultyScript := preload("res://scripts/campaign/campaign_difficulty.gd")
const AIDifficultyScript := preload("res://scripts/systems/ai_difficulty.gd")


static func list_profiles(store: StoreScript) -> Array:
	var entries: Array = store.list_records()
	var out: Array = []
	for entry: Variant in entries:
		if entry is Dictionary:
			out.append(_summarize_entry(entry))
	out.sort_custom(func(a, b): return float(a.saved_at) > float(b.saved_at))
	# 最近使用标记（UI 聚焦用）：优先磁盘索引记录的最近加载/新建档；
	# 索引缺失/失配时回退最新保存的可读档案。
	var recent_id := store.load_latest_profile()
	var stamped := false
	for s: Variant in out:
		s["is_recent"] = false
	if recent_id != "":
		for s: Variant in out:
			if str(s.get("id", "")) == recent_id:
				s["is_recent"] = true
				stamped = true
				break
	if not stamped:
		for s: Variant in out:
			if bool(s.get("loadable", false)):
				s["is_recent"] = true
				break
	return out


## 单条档案列表摘要：与 load_profile 完全同口径（_resolve_codec_layers），
## 避免"列表判定不可加载、实际加载却成功（或反之）"的不一致。
static func _summarize_entry(entry: Dictionary) -> Dictionary:
	var raw: Dictionary = {}
	var raw_value: Variant = entry.get("record")
	if raw_value is Dictionary:
		raw = raw_value
	var fallback_id := str(entry.get("file", ""))
	var resolved: Dictionary = _resolve_codec_layers(entry.get("main", {}), entry.get("bak", {}))
	if str(resolved.get("status", "")) == "ok":
		var state: Dictionary = resolved.state
		return {
			"id": str(state.id),
			"name": str(state.name),
			"gold": int(state.gold),
			"completed_count": int(state.completed_levels.size()),
			"last_opened_level": str(state.get("last_opened_level", "")),
			"saved_at": float(state.saved_at),
			"difficulty": str(state.get("difficulty", AIDifficultyScript.DEFAULT)),
			"difficulty_preset": str(state.get("difficulty_preset", "")),
			"difficulty_overrides": state.get("difficulty_overrides", {}),
			"loadable": true,
			"notice": _notice(resolved),
		}
	var notice := str(resolved.get("error", "档案无法读取"))
	var broken_id := fallback_id
	var broken_name := "（损坏档案）"
	var broken_saved_at := 0.0
	if not raw.is_empty():
		broken_id = str(raw.get("id", fallback_id))
		broken_name = str(raw.get("name", "（未知档案）"))
		broken_saved_at = float(raw.get("saved_at", 0.0))
	return {
		"id": broken_id,
		"name": broken_name,
		"gold": 0,
		"completed_count": 0,
		"saved_at": broken_saved_at,
		"loadable": false,
		"notice": notice,
	}


static func _notice(resolved: Dictionary) -> String:
	var hints: Array[String] = []
	if resolved.from_bak:
		hints.append("主档损坏，已从备份恢复")
	if resolved.state.get("attempt") is Dictionary:
		hints.append("上次战斗中断")
	return "；".join(hints)


static func _read(store: StoreScript, profile_id: String) -> Dictionary:
	var layers := store.read_layers(profile_id)
	if layers.missing:
		return {"status": "missing", "error": "档案不存在"}
	return _resolve_codec_layers(layers.main, layers.bak)


## codec 级分层解析（list 与 load 共用同一业务口径）：
## 主档 restore 成功 → 用主档；newer → 直接拒绝（绝不回退旧版本备份）；
## 主档"合法 JSON 但结构损坏" → 尝试验证后的备份（from_bak=true）；
## 全部不可用 → broken（错误信息与 load_profile 历史文案一致）。
static func _resolve_codec_layers(main_layer: Dictionary, bak_layer: Dictionary) -> Dictionary:
	if main_layer.has("record"):
		var main_restored: Dictionary = Codec.restore(main_layer.record)
		if main_restored.get("ok", false):
			return {"status": "ok", "state": main_restored.state, "from_bak": false}
		if main_restored.get("newer", false):
			return {"status": "newer", "error": str(main_restored.error)}
	if bak_layer.has("record"):
		var bak_restored: Dictionary = Codec.restore(bak_layer.record)
		if bak_restored.get("ok", false):
			return {"status": "ok", "state": bak_restored.state, "from_bak": true}
		if bak_restored.get("newer", false):
			return {"status": "newer", "error": str(bak_restored.error)}
		var detail := str(bak_restored.error)
		if main_layer.has("record"):
			return {"status": "broken", "error": "主档结构损坏且备份校验失败：%s" % detail}
		return {"status": "broken", "error": "备份校验失败：%s" % detail}
	if main_layer.has("broken") or bak_layer.has("broken"):
		return {"status": "broken", "error": "主档损坏且无可用备份"}
	return {"status": "broken", "error": "主档结构校验失败且无可用备份"}


static func create_profile(store: StoreScript, profile_name: String, difficulty: Variant, overrides: Dictionary, first_flow: String) -> Dictionary:
	var name_check := _validate_name(profile_name)
	if not name_check.get("ok", false):
		return {"ok": false, "error": str(name_check.error)}
	var preset := CampaignDifficultyScript.preset(str(difficulty))
	var preset_id := str(preset.get("id", ""))
	var ai_difficulty: Variant = preset.get("ai", difficulty)
	if not AIDifficultyScript.validate(ai_difficulty):
		return {"ok": false, "error": "未知难度档：%s" % str(difficulty)}
	if not CampaignDifficultyScript.validate_overrides(preset_id, overrides):
		return {"ok": false, "error": "冒险难度规则非法"}
	var route := CampaignConfigScript.story_route()
	var first_level := CampaignConfigScript.first_level_id()
	var cursor := {}
	if not route.is_empty():
		cursor = {"flow": route.start, "stage": "play"}
		if not first_flow.is_empty():
			first_level = route.first.get(first_flow, "")
			cursor = {"flow": first_flow, "stage": "battle"}
		if first_level.is_empty():
			return {"ok": false, "error": "请先沿剧情选择首战。"}
	if first_level == "":
		return {"ok": false, "error": "未安装战役内容：请先通过 game-archive 工作台发布并安装战役，再创建冒险档案"}
	var built: Dictionary = Roster.build_initial(first_level, preset_id)
	if not built.get("ok", false):
		return {"ok": false, "error": "初始队伍构建失败：%s" % str(built.error)}
	var inventory := CampaignDifficultyScript.initial_inventory(built.inventory, preset_id)
	Roster.distribute_initial(built.roster, built.templates, inventory)
	var now := Time.get_unix_time_from_system()
	var state := {
		"id": _gen_profile_id(store),
		"name": str(name_check.name),
		"gold": 0,
		"roster": built.roster,
		"inventory": inventory,
		"completed_levels": [],
		"story_cursor": cursor,
		"carry_templates": built.templates,
		"shop_purchases": {"clear_index": 0, "counts": {}},
		"created_at": now,
		"saved_at": now,
		"last_opened_level": "",
		"difficulty": str(ai_difficulty),
		"difficulty_preset": preset_id,
		"difficulty_overrides": overrides.duplicate(),
	}
	var persisted := persist(store, state)
	if not persisted.get("ok", false):
		return {"ok": false, "error": "创建档案失败（未落盘）：%s" % str(persisted.error)}
	return {"ok": true, "state": state}


## 只恢复到临时副本。会话在整份档案校验通过后接管。
static func load_profile(store: StoreScript, profile_id: String) -> Dictionary:
	if profile_id.strip_edges() == "":
		return {"ok": false, "error": "档案 id 为空"}
	var resolved := _read(store, profile_id)
	var status := str(resolved.get("status", ""))
	if status == "newer":
		return {"ok": false, "error": str(resolved.error), "newer": true}
	if status != "ok":
		return {"ok": false, "error": str(resolved.error)}
	var state: Dictionary = resolved.state
	var notice := _notice(resolved)
	var attempt := {}
	var interrupted_level := ""
	var attempt_marker: Variant = state.get("attempt", null)
	if attempt_marker is Dictionary:
		interrupted_level = str(attempt_marker.get("level_id", ""))
		var attempt_token := str(attempt_marker.get("token", ""))
		if attempt_token.is_empty():
			attempt_token = new_token()
		var attempt_loot_seed: Variant = attempt_marker.get("loot_seed", null)
		if attempt_loot_seed is not int:
			attempt_loot_seed = randi()
		attempt = {
			"token": attempt_token,
			"level_id": interrupted_level,
			"prepared_at": float(attempt_marker.get("prepared_at", Time.get_unix_time_from_system())),
			"snapshot": battle_snapshot(state),
			"loot_seed": int(attempt_loot_seed),
		}
		if attempt_marker.get("battle_record", null) is Dictionary:
			attempt["battle_record"] = attempt_marker.battle_record.duplicate(true)
			var recovered_record: Dictionary = BattleSaveCodecScript.restore(attempt_marker.battle_record)
			if bool(recovered_record.get("ok", false)):
				attempt["initial_chapter"] = recovered_record.initial.duplicate(true)
				state["inventory"] = (attempt_marker.get("battle_inventory", state.inventory) as Array).duplicate(true)
	if str(state.get("last_opened_level", "")).is_empty() and interrupted_level != "":
		state["last_opened_level"] = interrupted_level
	state.erase("attempt")
	return {"ok": true, "state": state, "attempt": attempt, "notice": notice}


static func battle_snapshot(state: Dictionary) -> Dictionary:
	return {
		"gold": int(state.gold),
		"roster": state.roster.duplicate(true),
		"inventory": state.inventory.duplicate(true),
		"completed": state.completed_levels.duplicate(true),
	}


## 重命名当前档时保留出征状态。其他档案从磁盘读取，不切换当前会话。
static func rename_profile(store: StoreScript, profile_id: String, new_name: String, state: Dictionary, attempt: Dictionary) -> Dictionary:
	var name_check := _validate_name(new_name)
	if not name_check.get("ok", false):
		return {"ok": false, "error": str(name_check.error)}
	var persisted: Dictionary
	if not state.is_empty() and str(state.id) == profile_id:
		persisted = persist_safe(store, state, attempt, name_check.name)
	else:
		var resolved := _read(store, profile_id)
		match resolved.status:
			"missing":
				return {"ok": false, "error": "档案不存在或读取失败"}
			"newer":
				return {"ok": false, "newer": true, "error": "档案为未来版本，已拒绝重命名"}
			"ok":
				resolved.state["name"] = name_check.name
				persisted = persist(store, resolved.state)
			_:
				return {"ok": false, "error": "档案结构校验失败，已拒绝重命名：%s" % str(resolved.error)}
	if not persisted.get("ok", false):
		return {"ok": false, "error": "重命名落盘失败：%s" % str(persisted.error)}
	return {"ok": true, "error": ""}


## 从磁盘安全态复制独立档案，保留出征前进度，清除挂起标记。
static func copy_profile(store: StoreScript, profile_id: String, copy_name: String) -> Dictionary:
	var name_check := _validate_name(copy_name)
	if not name_check.get("ok", false):
		return name_check
	var resolved := _read(store, profile_id)
	if str(resolved.get("status", "")) != "ok":
		return {"ok": false, "error": str(resolved.get("error", "档案无法读取"))}
	var state: Dictionary = resolved.state
	var attempt: Variant = state.get("attempt")
	if str(state.get("last_opened_level", "")).is_empty() and attempt is Dictionary:
		state["last_opened_level"] = str(attempt.get("level_id", ""))
	state.erase("attempt")
	state["id"] = _gen_profile_id(store)
	state["name"] = str(name_check.name)
	state["created_at"] = Time.get_unix_time_from_system()
	state["saved_at"] = state["created_at"]
	var persisted := persist(store, state)
	if not persisted.get("ok", false):
		return persisted
	return {"ok": true, "profile_id": state.id}


static func persist(store: StoreScript, state: Dictionary) -> Dictionary:
	var captured := Codec.capture(state)
	if not captured.get("ok", false):
		return {"ok": false, "error": str(captured.error)}
	return store.save_profile(captured.record)


## 落盘"安全态"：出征挂起时用出征前快照 + attempt 标记；否则当前态。
## override_name 非空时用新名落盘（重命名场景）。成功后同步内存 saved_at/名字。
static func persist_safe(store: StoreScript, state: Dictionary, attempt: Dictionary, override_name := "") -> Dictionary:
	var now := Time.get_unix_time_from_system()
	var st := state.duplicate(attempt.is_empty())
	st["saved_at"] = now
	if override_name != "":
		st["name"] = override_name
	if not attempt.is_empty():
		var snapshot: Dictionary = attempt.snapshot
		st.merge({
			"gold": int(snapshot.gold),
			"roster": snapshot.roster,
			"inventory": snapshot.inventory,
			"completed_levels": snapshot.completed,
		}, true)
		var marker := {
			"level_id": str(attempt.level_id),
			"prepared_at": float(attempt.prepared_at),
			"token": str(attempt.token),
			"loot_seed": int(attempt.loot_seed),
			"battle_inventory": state.inventory.duplicate(true),
		}
		if attempt.get("battle_record", null) is Dictionary:
			marker["battle_record"] = attempt.battle_record.duplicate(true)
		st["attempt"] = marker
	var persisted := persist(store, st)
	if persisted.get("ok", false):
		state["saved_at"] = now
		if override_name != "":
			state["name"] = override_name
	return persisted


static func _validate_name(profile_name: String) -> Dictionary:
	var stripped := profile_name.strip_edges()
	if stripped == "":
		return {"ok": false, "error": "档案名不能为空"}
	if stripped.length() > 32:
		return {"ok": false, "error": "档案名过长（最多 32 字符）"}
	return {"ok": true, "error": "", "name": stripped}


static func _gen_profile_id(store: StoreScript) -> String:
	var existing := {}
	for entry: Variant in store.list_records():
		if entry is Dictionary and entry.get("record") is Dictionary:
			existing[str((entry.record as Dictionary).get("id", ""))] = true
	var stamp := int(Time.get_unix_time_from_system())
	for i in 16:
		var candidate := "p_%x_%06x" % [stamp, randi() & 0xFFFFFF]
		if not existing.has(candidate):
			return candidate
	return "p_%x_%x" % [stamp, randi()]


static func new_token() -> String:
	return "t_%x_%06x" % [int(Time.get_unix_time_from_system()), randi() & 0xFFFFFF]

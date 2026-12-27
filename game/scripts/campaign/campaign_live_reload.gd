## campaign_live_reload.gd — 在出征前快照的副本上部署候选，保存成功后才交接战役会话。
extends RefCounted

const CampaignProject := preload("res://scripts/campaign/campaign_project.gd")
const Profiles := preload("res://scripts/campaign/campaign_profiles.gd")
const Roster := preload("res://scripts/campaign/campaign_roster.gd")
const CampaignDifficultyScript := preload("res://scripts/campaign/campaign_difficulty.gd")
const AIDifficultyScript := preload("res://scripts/systems/ai_difficulty.gd")
const StudioLocalSyncScript := preload("res://scripts/studio/studio_local_sync.gd")

var _session: Node


func _init(session: Node) -> void:
	_session = session


func _token_error(token: String) -> String:
	if _session._attempt.is_empty():
		return "当前没有出征中的战斗"
	if str(_session._attempt.get("token", "")) != token:
		return "出征令牌不匹配"
	return ""


func prepare(token: String, candidate: Dictionary) -> Dictionary:
	var error := _token_error(token)
	if not error.is_empty():
		return {"ok": false, "error": error}
	if String(candidate.get("status", "")) != "reload":
		return {"ok": false, "error": "变化候选状态不支持战场内应用（%s）" % str(candidate.get("status", ""))}
	var installed: Dictionary = candidate.get("installed") if candidate.get("installed") is Dictionary else {}
	var chapter: Dictionary = candidate.get("chapter") if candidate.get("chapter") is Dictionary else {}
	if not bool(installed.get("ok", false)) or not installed.get("campaign_document") is Dictionary \
			or String(installed.get("root", "")).is_empty():
		return {"ok": false, "error": "热更候选缺少有效的 live 清单装载结果"}
	if String(installed.get("version", "")) != StudioLocalSyncScript.LIVE_VERSION:
		return {"ok": false, "error": "热更候选不是 live 视图（%s）" % str(installed.get("version", ""))}
	if CampaignProject.identity_for(installed) != _session._project.identity:
		return {"ok": false, "error": "热更候选与当前战役身份不一致"}
	var level_id := str(_session._attempt.get("level_id", ""))
	if String(installed.get("level_id", "")) != level_id:
		return {"ok": false, "error": "热更候选关卡与当前战斗不一致（%s vs %s）" % [str(installed.get("level_id", "")), level_id]}
	if chapter.is_empty() or not chapter.get("playerUnits") is Array or (chapter.playerUnits.is_empty() and chapter.get("initialRoster", []).is_empty()):
		return {"ok": false, "error": "热更候选缺少带玩家槽位的战场章节"}
	# 轮询只读取清单，确认后重开 live 获取完整的规则快照。
	var reopened: Dictionary = StudioLocalSyncScript.new(String(installed.get("root", ""))).load_project(
		String(installed.get("project_id", "")), StudioLocalSyncScript.LIVE_VERSION)
	if not bool(reopened.get("ok", false)) or not (reopened.get("content_snapshot") is Dictionary):
		return {"ok": false, "error": "热更候选重开实时视图失败（原局继续）：%s" % str(reopened.get("error", ""))}
	reopened["level_id"] = level_id
	# deploy 会从 inventory 取走补给。重复准备、取消或提交失败都不能改动原快照。
	var state: Dictionary = _session._state
	var snapshot: Dictionary = _session._attempt.snapshot
	var inventory: Array = snapshot.inventory.duplicate(true)
	var deployment: Dictionary = Roster.deploy(
		chapter, snapshot.roster, inventory, state.carry_templates, str(state.get("difficulty_preset", "")),
		[], false, state.get("recruitment", {}).keys())
	if not deployment.get("ok", false):
		return {"ok": false, "error": "热更重部署失败：%s" % str(deployment.error)}
	CampaignDifficultyScript.apply_chapter(
		deployment.chapter, str(state.get("difficulty_preset", "")), state.get("difficulty_overrides", {}))
	return {
		"ok": true,
		"error": "",
		# 与 prepare_battle 同口径（campaign_battle_bridge.battle_args_for 直接消费）
		"chapter": deployment.chapter,
		"token": Profiles.new_token(),
		"level_id": level_id,
		"deployed_count": int(deployment.deployed_count),
		"extra_ids": deployment.extra_ids,
		"sit_out_ids": deployment.sit_out_ids,
		"difficulty": str(state.get("difficulty", AIDifficultyScript.DEFAULT)),
		# 事务载荷（仅 commit_live_reload 消费；battle 侧原样透传）
		"live_transaction": {
			"old_token": token,
			"loot_seed": randi(),
			"inventory": inventory,
			"installed": reopened,
		},
	}


func commit(token: String, prepared: Dictionary) -> Dictionary:
	var error := _token_error(token)
	if not error.is_empty():
		return {"ok": false, "error": error}
	var transaction: Dictionary = prepared.get("live_transaction") if prepared.get("live_transaction") is Dictionary else {}
	var chapter: Dictionary = prepared.get("chapter") if prepared.get("chapter") is Dictionary else {}
	var installed: Dictionary = transaction.get("installed") if transaction.get("installed") is Dictionary else {}
	var new_token := str(prepared.get("token", ""))
	var level_id := str(_session._attempt.get("level_id", ""))
	if not bool(prepared.get("ok", false)) or transaction.is_empty() or chapter.is_empty() \
			or new_token.is_empty() or new_token == token or not installed.get("content_snapshot") is Dictionary \
			or not installed.get("campaign_document") is Dictionary or not transaction.get("inventory") is Array:
		return {"ok": false, "error": "热更事务无效（须用 prepare_live_reload 的结果提交）"}
	if str(transaction.get("old_token", "")) != token:
		return {"ok": false, "error": "热更事务与当前出征令牌不匹配"}
	if String(installed.get("level_id", "")) != level_id:
		return {"ok": false, "error": "热更事务关卡不一致"}
	# 准备后载荷仍可变。核对最终绑定，禁止同名关卡跨项目提交。
	var candidate := CampaignProject.new(installed, _studio_loader_for(installed))
	if candidate.identity != _session._project.identity:
		return {"ok": false, "error": "热更事务与当前战役身份不一致"}
	var switched := candidate.activate()
	if not switched.ok:
		return {"ok": false, "error": "新代战役校验失败，原局继续（可重试）：%s" % str(switched.get("error", ""))}
	var next_attempt := {
		"token": new_token,
		"level_id": level_id,
		"prepared_at": Time.get_unix_time_from_system(),
		"snapshot": _session._attempt.snapshot,
		"initial_chapter": chapter.duplicate(true),
		"loot_seed": int(transaction.get("loot_seed", 0)),
	}
	# 仅规则上下文已切换。原会话、出征令牌和库存保持不变直到写入成功。
	var staged: Dictionary = _session._state.duplicate()
	staged.inventory = transaction.inventory.duplicate(true)
	var persisted := Profiles.persist_safe(_session._ensure_store(), staged, next_attempt)
	if not persisted.ok:
		var restored: Dictionary = _session._project.activate()
		var note := ""
		if not bool(restored.get("ok", false)):
			note = "；旧代规则上下文恢复失败（%s），请返回选关重新载入档案" % str(restored.get("error", ""))
		return {"ok": false, "error": "热更出征态写入失败，已回滚（原局继续，可重试）：%s%s" % [str(persisted.get("error", "")), note]}
	_session._state = staged
	_session._attempt = next_attempt
	_session._project = candidate
	_session._emit_changed("live_reloaded")
	return {"ok": true, "error": "", "token": new_token, "level_id": level_id}


## 为 installed 绑定构造关卡加载器（新 StudioLocalSync 实例，root 取自
## installed.root；baked_base 用缺省与 studio_projects 同口径）。
func _studio_loader_for(installed: Dictionary) -> Callable:
	var sync := StudioLocalSyncScript.new(str(installed.get("root", "")))
	var binding: Dictionary = installed.duplicate()
	return func(source: String) -> Dictionary:
		return sync.load_level(binding, source)

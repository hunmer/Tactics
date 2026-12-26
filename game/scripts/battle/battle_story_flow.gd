## battle_story_flow.gd — 章回剧情幕（story/captions 幕/lines 通道）表现编排。
##
## 从 battle.gd 拆出的功能件：装配（绑定表匹配 → captions 解析 → 触发调度器）
## 与四类钩子（战前/回合/BOSS 接战/胜利后）的播放。播一幕期间 mode=ANIMATING
## 锁输入并隐藏战斗 HUD，播完精确恢复；幕标记播放前经 CampaignSession 落盘
## （幂等：崩溃/重试/读档不重播）。纯表现层：不写战斗状态与随机流，素材缺失
## 一律降级不阻断。与 studio_dialogue（graph nodes 通道）并行，互不复用。
##
## 组合模式（battle_save.gd 同款）：装配参数与 HUD/mode 回调由 battle.gd 注入，
## 不持有本场景（battle.gd）引用；scheduler 管触发与幂等，本模块管遮挡与播放。
extends Node

signal retreat_started(unit: Dictionary)
signal talk_voice(clip: String)

var talk := preload("res://scripts/battle/battle_talk.gd").new()

const StoryBindingsScript = preload("res://scripts/story/story_bindings.gd")
const StoryCaptionsLoaderScript = preload("res://scripts/story/story_captions_loader.gd")
const StoryActSchedulerScript = preload("res://scripts/battle/story_act_scheduler.gd")
const StoryCaptionsOverlayScript = preload("res://scripts/battle/story_captions_overlay.gd")
const StageHost := preload("res://scripts/battle/battle_cutscene_host.gd")
const StagePlayer := preload("res://scripts/story/cutscene_player.gd")
var stage: Node2D

## captions 解析产物（空 = 未装配，各钩子零行为）。
var _captions: Dictionary = {}
var _scheduler = null
var _chapter_id := ""
var _battle_ui: CanvasLayer = null
## 会话替身注入口（契约测试用）；生产恒为 null，走 CampaignSession 查找。
var _session_override: Node = null
var _mode_now: Callable
var _set_mode: Callable
var _animating_mode := -1
var _enemies: Array = []
var _retreats: Array[Dictionary] = []
var retreat_view: SrpgView
var _active_act: StoryCaptionsOverlayScript


## CampaignSession 查找（测试可经 _session_override 注入替身）。
func _session() -> Node:
	if _session_override != null:
		return _session_override
	return get_tree().root.get_node_or_null("CampaignSession")


## 装配剧情幕：campaign 战斗按绑定表（campaign_level_id > 战场 id > 名称包含）
## 定位章回 captions 并解析（绑定表 res://data/story_bindings.json）。非
## campaign、绑定未命中、文件缺失/解析失败 → 保持空装配（各钩子零行为），
## 缺失 push_warning 登记，不阻断战斗。
func setup_captions(chapter: Dictionary, campaign_token: String) -> void:
	var campaign_level_id := String(SceneArgs.battle_args.get("campaign_level_id", "")) if not campaign_token.is_empty() else ""
	var binding: Dictionary = StoryBindingsScript.match(chapter, campaign_level_id)
	var session := _session()
	var group := {}
	if not campaign_token.is_empty() and session != null and session.has_method("battle_story_group"):
		group = session.battle_story_group(campaign_level_id)
	if campaign_token.is_empty() or (binding.is_empty() and group.is_empty()):
		_chapter_id = binding.get("chapter_id", "")
		talk.setup(chapter, _chapter_id)
		return
	var loaded := _load_chapter(session, binding, group)
	var active_id: String = loaded.get("captions", {}).get("chapter_id", binding.get("chapter_id", ""))
	_chapter_id = active_id
	talk.setup(chapter, active_id)
	if active_id != binding.get("chapter_id"):
		binding = {}
	if not bool(loaded.get("ok", false)):
		push_warning("[story] 章回剧情幕禁用：%s" % String(loaded.get("error", "")))
		return
	var captions: Dictionary = loaded["captions"]
	var chapter_id := String(captions.get("chapter_id", ""))
	if chapter_id.is_empty():
		return
	var scheduler = StoryActSchedulerScript.new()
	scheduler.setup(captions, binding.get("trigger_overrides", {}), binding.get("required_scenes", []))
	_enemies = chapter.get("enemyUnits", [])
	# 幂等底座：战役侧已看标记注入调度器（读档/重试不重播）。
	if session != null and session.has_method("story_seen_scenes"):
		var seen: Array = session.story_seen_scenes(chapter_id)
		scheduler.mark_seen(seen)
		# 旧版只记录整段开场完成，没有逐幕标记。保留战中、战后事件。
		if chapter_id == "ch01" and seen.is_empty() and "chain_done" in session.story_seen_scenes("@opening"):
			for scene: Dictionary in captions.scenes:
				if scene.trigger in StoryActSchedulerScript.PRE_TRIGGERS:
					scheduler.mark_seen([scene.id])
	if session != null and session.has_method("story_choices"):
		scheduler.add_choices(session.story_choices(chapter_id))
	_captions = captions
	_scheduler = scheduler
	print("[story] 章回剧情幕已装配 chapter=%s scenes=%d" % [
		chapter_id, (captions.get("scenes", []) as Array).size()])


func chapter_code() -> String:
	return _chapter_id


## 开场移交的战中、战后幕继续使用同一发布版本，未打包的章回沿用工作区来源。
func _load_chapter(session: Node, binding: Dictionary, group: Dictionary) -> Dictionary:
	if session != null and session.has_method("campaign_opening"):
		var opening: Dictionary = session.campaign_opening()
		var refs := {}
		for node: Dictionary in group.get("nodes", []):
			if node.kind == "scene":
				refs[node.refId] = true
		for chapter: Variant in opening.get("chapters", []):
			if chapter is not Dictionary:
				continue
			var source: Dictionary = chapter.duplicate()
			if refs.is_empty():
				if chapter.get("chapter_id") != binding.get("chapter_id"):
					continue
			else:
				source.scenes = chapter.scenes.filter(func(scene): return refs.has(scene.id))
				if source.scenes.is_empty():
					continue
			var parsed := StoryCaptions.parse_document(source)
			if parsed.ok:
				parsed.captions.backgrounds = opening.get("backgrounds", {})
				return parsed
	return StoryCaptionsLoaderScript.load_for_binding(binding)


## 表现接线：HUD 遮挡与 mode 锁经回调（状态机仍属 battle.gd；animating_mode
## 传 battle.gd 的 Mode.ANIMATING 值，避免反向依赖枚举定义）。
func setup_presentation(hud: CanvasLayer, mode_now: Callable, set_mode: Callable, animating_mode: int) -> void:
	_battle_ui = hud
	_mode_now = mode_now
	_set_mode = set_mode
	_animating_mode = animating_mode


## 先收齐同一行动的退场者。舞台和地图死亡演出共用此队列。
func queue_retreat(unit: Dictionary, line: String) -> void:
	var entries := talk.fallen(unit)
	if entries.is_empty():
		_retreats.append({unit = unit, line = line})
	else:
		_retreats.append_array(entries)


func queue_low(unit: Dictionary) -> void:
	_retreats.append_array(talk.low(unit))


func play_entries(entries: Array) -> void:
	_retreats.append_array(entries)
	await play_retreats()


func queue_duel(actor: Dictionary, target: Dictionary) -> void:
	_retreats.append_array(talk.duel(actor, target))


func play_duels(actor: Dictionary, targets: Array) -> void:
	for target in targets:
		queue_duel(actor, target)
	await play_retreats()


func talk_options(actor: Dictionary) -> Array:
	var allowed := false
	if talk.role(actor) == "best_friend":
		var session := _session()
		allowed = session != null and session.has_method("story_choices") and "allow_convoy" in session.story_choices("ch10")
	return talk.options(actor, allowed)


func dialogue_active() -> bool:
	return is_instance_valid(retreat_view) or is_instance_valid(_active_act)


func has_retreats() -> bool:
	return not _retreats.is_empty()


func play_retreats() -> void:
	if _retreats.is_empty() or not is_inside_tree():
		return
	var hud_visible := _battle_ui.visible
	var previous_mode: int = _mode_now.call()
	_set_mode.call(_animating_mode)
	_battle_ui.hide()
	var overlay := CanvasLayer.new()
	overlay.name = "RetreatDialogue"
	overlay.layer = 120
	add_child(overlay)
	retreat_view = preload("res://ui/srpg/views/srpg_dialogue_view.gd").new()
	overlay.add_child(retreat_view)
	while not _retreats.is_empty():
		var entry: Dictionary = _retreats.pop_front()
		var unit: Dictionary = entry.unit
		retreat_view.set_model({
			"chapter_title": entry.get("title", "我方退场"), "speaker": unit.name, "text": entry.line,
			"left_portrait": SrpgBattleAdapter.portrait_for(unit).portrait,
			"show_back": false, "show_skip": false, "advance_on_text_click": true,
			"advance_text": "继续战斗" if _retreats.is_empty() else "继续",
		})
		if entry.has("clip"):
			talk_voice.emit(entry.clip)
		else:
			retreat_started.emit(unit)
		retreat_view.focus_first()
		await retreat_view.action_requested
		if entry.has("clip"):
			talk_voice.emit("")
		if not is_inside_tree():
			return
	overlay.hide()
	overlay.queue_free()
	retreat_view = null
	_battle_ui.visible = hud_visible
	_set_mode.call(previous_mode)


func pre_battle_act() -> void:
	await _play_all(func() -> Dictionary: return _scheduler.pre_battle_act(), "开始战斗")


func turn_act(turn_num: int) -> void:
	await boss_state_act()
	await _play_all(func() -> Dictionary: return _scheduler.act_for_boss_or_turn(turn_num))


func event_act(act_id: String) -> void:
	await _play_all(func() -> Dictionary: return _scheduler.scene_by_id(act_id))


func boss_engage_act(attacker: Dictionary, defender: Dictionary) -> void:
	if bool(attacker.get("is_boss", false)) or bool(defender.get("is_boss", false)):
		# boss 接战无视回合门槛（turn -1）：接战本身即命中条件。
		await _play_all(func() -> Dictionary: return _scheduler.boss_engage_act(-1))
	await boss_state_act()


## boss 血量过半 / 阵亡幕：行动结算后调用，只读单位状态。
func boss_state_act() -> void:
	for unit: Dictionary in _enemies:
		if not bool(unit.get("is_boss", false)):
			continue
		var defeated := bool(unit.get("isDead", false))
		var below_half := int(unit.get("hp", 0)) * 2 < int(unit.get("stats", {}).get("hp", 0))
		await _play_all(func() -> Dictionary: return _scheduler.boss_state_act(below_half, defeated))


func post_battle_act() -> void:
	await _play_all(func() -> Dictionary: return _scheduler.post_battle_act())


# ---------------------------------------------------------------------------
# 序章（ch00）：仅样章战役 ch01 首战的开场链三幕，先于章回战前幕播完。
# ---------------------------------------------------------------------------

## 序章章 id。ch00 在绑定表无 level_ids（章前叙事不绑定战斗），只接 ch01
## 首战的第一次出征，不接管其他自定义战役；真实样章关卡 UUID 由 ch01
## 条目的 level_ids 提供唯一命中。
const PROLOGUE_CHAPTER_ID := "ch00"


## 序章待播幕（battle.gd 开场链判定与契约测试共用；空数组 = 不播）。
## 判定全部满足才播：本场关卡在 ch01 绑定 level_ids（样章首战语境）；未通关
## （重打旧档不重播）；未看过 ch01 开场（旧档已越过章首叙事）；ch00 还有
## 未看幕（CampaignSession 已看标记断点续播）。恢复局/热重载由 battle.gd
## 传空 campaign_level_id 排除，不属于本方法职责。
func prologue_scenes_for(campaign_level_id: String) -> Array:
	return _prologue_payload(campaign_level_id).get("pending", [])


## 播序章三幕：按 captions JSON 原序逐个播（不能用触发调度器——三幕原
## trigger 为 pre_battle/mid_event/post_battle，走调度会漏掉中间幕）。
## 播放与 ch01 装配隔离：临时换入 ch00 字幕/章节、清空调度器（ch00 幕无
## 抉择，_play_act 不会触碰调度器），播完精确恢复。幂等复用 _play_act 的
## 幕前落盘（崩溃/重试只续播剩余）；末幕推进按钮「开始战斗」其余「继续」。
func pre_battle_prologue(campaign_level_id: String) -> void:
	if _battle_ui == null:
		return
	var payload: Dictionary = _prologue_payload(campaign_level_id)
	var pending: Array = payload.get("pending", [])
	if pending.is_empty():
		return
	var main_captions := _captions
	var main_chapter_id := _chapter_id
	var main_scheduler = _scheduler
	_captions = payload.get("captions", {})
	_chapter_id = PROLOGUE_CHAPTER_ID
	_scheduler = null
	for index: int in pending.size():
		if not is_inside_tree():
			break
		var end_label := "开始战斗" if index == pending.size() - 1 else "继续"
		await _play_act(pending[index], end_label)
	_captions = main_captions
	_chapter_id = main_chapter_id
	_scheduler = main_scheduler


## 序章判定 + 载入（两个入口共用）：非样章/已通关/已看 ch01 开场返回空。
## ch00 缺文件 push_warning 后降级为不播，不阻断战斗。
func _prologue_payload(campaign_level_id: String) -> Dictionary:
	var empty: Dictionary = {"captions": {}, "pending": []}
	if campaign_level_id.is_empty() or _battle_ui == null:
		return empty
	var session := _session()
	if session == null or not session.has_method("story_seen_scenes"):
		return empty
	var loaded_bindings: Dictionary = StoryBindingsScript.load_bindings()
	if not bool(loaded_bindings.get("ok", false)):
		return empty
	var bindings: Dictionary = loaded_bindings.get("bindings", {})
	var ch01_entry: Dictionary = bindings.get("ch01", {})
	if not (ch01_entry.get("level_ids", []) as Array).has(campaign_level_id):
		return empty
	if session.has_method("list_levels") and _level_completed(session, campaign_level_id):
		return empty
	if not (session.story_seen_scenes("ch01") as Array).is_empty() or "done" in session.story_seen_scenes("@opening"):
		return empty
	var binding: Dictionary = bindings.get(PROLOGUE_CHAPTER_ID, {})
	if binding.is_empty():
		return empty
	var loaded: Dictionary = StoryCaptionsLoaderScript.load_for_binding(binding)
	if not bool(loaded.get("ok", false)):
		push_warning("[story] 序章禁用：%s" % String(loaded.get("error", "")))
		return empty
	var captions: Dictionary = loaded.get("captions", {})
	var scenes: Array = captions.get("scenes", []) if captions.get("scenes", []) is Array else []
	var seen: Array = session.story_seen_scenes(PROLOGUE_CHAPTER_ID)
	var pending: Array = []
	for scene: Variant in scenes:
		if scene is Dictionary and not seen.has(String((scene as Dictionary).get("id", ""))):
			pending.append(scene)
	return {"captions": captions, "pending": pending}


static func _level_completed(session: Node, campaign_level_id: String) -> bool:
	for level: Variant in session.list_levels():
		if level is Dictionary and String((level as Dictionary).get("id", "")) == campaign_level_id:
			return bool((level as Dictionary).get("completed", false))
	return false


## 教学卡章节判定（battle.gd 首看/F1 重看共用）：绑定表 level_ids 反查
## 「关卡 → 首战 ch01 / 次战 ch02」。非样章关卡（自定义战役/非战役局）
## 返回空 = 教学无行为；判定只用绑定表，不依赖 CampaignSession。
func tutorial_chapter_for_level(campaign_level_id: String) -> String:
	if campaign_level_id.is_empty():
		return ""
	var loaded_bindings: Dictionary = StoryBindingsScript.load_bindings()
	if not bool(loaded_bindings.get("ok", false)):
		return ""
	var bindings: Dictionary = loaded_bindings.get("bindings", {})
	for chapter_id: Variant in ["ch01", "ch02"]:
		var entry: Dictionary = bindings.get(String(chapter_id), {})
		if (entry.get("level_ids", []) as Array).has(campaign_level_id):
			return String(chapter_id)
	return ""


## 连续播放同一时机的所有幕。
func _play_all(next_scene: Callable, end_label: String = "继续") -> void:
	if _scheduler == null or _battle_ui == null:
		return
	while is_inside_tree():
		var scene: Dictionary = next_scene.call()
		if scene.is_empty():
			return
		await _play_act(scene, end_label)


## 播一幕：幕标记在播放前落盘（战役侧 sidecar，崩溃/重试/读档都不重播，跳过
## 也算已看）；带抉择的幕改在选定后落盘，避免中途退出丢掉选项。幕期间
## mode=ANIMATING 锁输入并隐藏战斗 HUD（与 graph 战前对话同一遮挡理由：HUD
## layer 101 高于对话层 40 且参与命中测试），播完精确恢复。纯表现层，不写
## 战斗状态与随机流。抉择指向本章分支幕时紧接着播放。
func _play_act(scene: Dictionary, end_label: String = "继续") -> void:
	if scene.is_empty() or _captions.is_empty() or _battle_ui == null:
		return
	var session := _session()
	var scene_id := String(scene.get("id", ""))
	var choices: Array = scene.get("choices", [])
	if choices.is_empty() and session != null and session.has_method("mark_story_scene_seen"):
		session.mark_story_scene_seen(_chapter_id, scene_id)
	var hud_visible := _battle_ui.visible
	_battle_ui.visible = false
	var previous_mode: int = _mode_now.call()
	_set_mode.call(_animating_mode)
	var overlay := StoryCaptionsOverlayScript.new()
	_active_act = overlay
	overlay.battle_mode = true
	add_child(overlay)
	var picked: Array = [""]
	overlay.choice_selected.connect(func(choice_id: String) -> void: picked[0] = choice_id)
	var performance := _performance(scene) if choices.is_empty() else {}
	overlay.staged = not performance.is_empty()
	overlay.play(_captions, scene, end_label)
	if overlay.staged:
		var player := StagePlayer.new()
		add_child(player)
		overlay.skip_requested.connect(player.skip)
		await player.play(performance, StageHost.new(stage, overlay), _captions)
		player.queue_free()
		overlay.stop()
	else:
		await overlay.finished
	_active_act = null
	if not is_inside_tree():
		return
	_battle_ui.visible = hud_visible
	_set_mode.call(previous_mode)
	if picked[0].is_empty():
		return
	_scheduler.add_choices([picked[0]])
	if session != null and session.has_method("record_story_choice"):
		session.record_story_choice(_chapter_id, picked[0])
		session.mark_story_scene_seen(_chapter_id, scene_id)
	for choice: Dictionary in choices:
		if choice["id"] == picked[0]:
			if choice.has("reply"):
				await _play_act({"id": scene_id + "/" + str(choice.id), "title": scene.get("title", ""),
					"lines": choice.reply}, end_label)
			await _play_act(_scheduler.scene_by_id(choice["next_scene"]), end_label)
			return


## 旧剧场由手动触发。对白版本不匹配时保留整幕，避免漏句或越界。
func _performance(scene: Dictionary) -> Dictionary:
	if not is_instance_valid(stage):
		return {}
	for entry: Dictionary in stage.chapter.get("cutscenes", []):
		var ref: Dictionary = entry.get("captions", {})
		if ref.get("scene") != scene.id or ref.get("chapter") != _chapter_id:
			continue
		var lines: Array = []
		for step: Dictionary in entry.steps:
			if step.op == "say" and step.has("line"):
				lines.append(step.line)
		if lines == range(scene.lines.size()):
			var performance := entry.duplicate()
			performance.trigger = "story"
			return performance
	return {}

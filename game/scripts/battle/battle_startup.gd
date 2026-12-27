## battle_startup.gd — 战斗装配、预建接管、开场与首回合调度，管理教学卡首看与重看。
extends RefCounted

const EncounterTransitionScript = preload("res://scripts/battle/encounter_transition.gd")
const CampaignAdapter = preload("res://scripts/campaign/srpg_campaign_adapter.gd")
const BattlePresentationScript = preload("res://scripts/battle/battle_presentation.gd")
const TUTORIAL_SEEN_SLOT := "tutorial_v1"
const TUTORIAL_SCRIPT_PATH := "res://scripts/battle/battle_tutorial.gd"

var _battle: Node2D
var _campaign_level_id := ""
var _hot_reload_launch := false
var _tutorial_chapter := ""
var _guide_enabled := false
var _common_enabled := false
var _read_lessons: Array = []
var _tutorial_overlay: CanvasLayer = null
var _tip: Button
var _topic := ""
var _pending: Array[String] = []
var _slide: Tween
var _remaining := 0.0


func _init(battle: Node2D) -> void:
	_battle = battle


## 预览不创建回合和存档，预建只装配到输入锁定的就绪态。
func start() -> void:
	var b := _battle
	var web := b.get_node_or_null("/root/WebCampaign")
	if web != null:
		await web.stage("正在读取战场…", 0.35)
	if not b._configure_scene_args():
		if web != null:
			web.finish()
		_set_input(false)
		return
	var chapter: Dictionary = b.chapter
	if b._studio_map_preview and chapter.get("mapType") == "scene" and not chapter.playerUnits.is_empty():
		b.set_process(false)
		_set_input(false)
		b._open_preview_town(chapter)
		return
	b._configure_battle_grid()
	if b._studio_map_preview:
		b._setup_b2_render()
		for unit in b.grid.units.values():
			b._sprites.spawn(unit)
		b._sprites.orient_to_opponents()
		b.get_window().title = "地图预览 · %s" % chapter.get("name", "")
		b.set_process(false)
		b.set_process_input(false)
		return
	b._configure_battle_core()
	if web != null:
		await web.stage("正在布置地形与角色…", 0.55)
	b._configure_render_layer()
	if web != null:
		await web.stage("正在准备战斗界面…", 0.85)
	b._configure_ui_layer()
	b._configure_action_modules()
	if web != null:
		await web.stage("正在准备攻击特效…", 0.93)
		if not _active():
			return
		await web.prepare_attack(b)
		if not _active():
			return
	await b.get_tree().process_frame
	if web != null:
		web.finish()
	if not _active():
		return
	if web != null:
		web.quality.attach_battle(b)
	b._sprites.debug_print_alignment()
	b._configure_turn_signals()
	b.mode = b.Mode.ANIMATING
	_set_input(false)
	if b._prebuilt_mode:
		print("[Battle] PrebuiltReady units=%d" % b._unit_sprites.size())
		b.prebuilt_ready.emit()
		return
	await _open()


func configure_story(args: Dictionary) -> void:
	_hot_reload_launch = bool(args.get("hot_reload", false))
	_campaign_level_id = String(args.get("campaign_level_id", "")) if not _battle._campaign_token.is_empty() else ""
	_tutorial_chapter = _battle._story_flow.tutorial_chapter_for_level(_campaign_level_id)


func _set_input(enabled: bool) -> void:
	_battle.set_process_input(enabled)
	_battle.set_process_unhandled_input(enabled)


func _active() -> bool:
	return is_instance_valid(_battle) and _battle.is_inside_tree() and not _battle._battle_ended


## 旧局退出后才接管 BGM、天气音频和自动存档。
func start_prebuilt() -> void:
	if not _battle._prebuilt_mode or _battle._prebuilt_started:
		return
	_battle._prebuilt_started = true
	# 落盘解除休眠：从现在起完整行动边界恢复自动提交。
	if _battle._save != null:
		_battle._save.dormant = false
	# 延迟到此刻的续玩提示（预建期间弹 toast 会落在隐藏的候选上且被开场遮盖）。
	_battle.battle_ui.visible = true
	if not _battle._save_notice.is_empty():
		_battle.battle_ui.show_toast(_battle._save_notice)
	if not _battle.chapter.get("indoor", false):
		_battle.renderer.atmosphere.enable_weather_audio()
	_battle._apply_battle_bgm(String(_battle.chapter.get("bgm", "")))
	# 候选成为现役战场：挂自己的热重载控制器（新监听基线 = 本次提交后的指纹）。
	_battle._setup_hot_reload()
	_open()


## 常规启动与预建接管走同一条链。续玩跳过工作台对话，热重载跳过序章和教学首看。
func _open() -> void:
	var chapter: Dictionary = _battle.chapter
	var dialogue: Dictionary = chapter.get("studio_dialogue", {})
	if not dialogue.is_empty() and _battle._save_state.is_empty():
		var overlay := preload("res://scripts/battle/studio_dialogue_overlay.gd").new()
		_battle.add_child(overlay)
		# 高层 HUD 会遮住对话按钮并抢占点击。
		var hud_visible: bool = _battle._story_flow.begin_dialogue()
		overlay.speaker_changed.connect(_battle._story_flow.focus_speaker)
		overlay.start(dialogue, str(chapter.get("name", "战前对话")), {
			"root": String(chapter.get("studio_asset_root", "")),
			"snapshot": chapter.get("user_assets", {}) if chapter.get("user_assets", {}) is Dictionary else {},
			"blob_root": String(chapter.get("studio_blob_root", "")),
		})
		await overlay.finished
		if not _active():
			return
		_battle._story_flow.end_dialogue(hud_visible)
	await _battle._story_flow.pre_battle_prologue(_prologue_level_id())
	if not _active():
		return
	await _battle._story_flow.pre_battle_act()
	if not _active():
		return
	await _show_tutorial_opening()
	if not _active():
		return
	await _play_encounter_opening()
	if not _active():
		return
	_battle.renderer.atmosphere.focus_cursor = _battle.range_overlay.create_cursor_particles()
	_set_input(true)
	if not _battle._prebuilt_mode:
		_battle._install_debug_controls()
	print("[Battle] BattleReady units=%d" % _battle._unit_sprites.size())
	_start_first_turn_or_resume()


func _play_encounter_opening() -> void:
	var transition_mode: StringName = &"b2_reveal"
	_battle.battle_ui.set_phase_text("遭遇战", Color(0.95, 0.78, 0.32))
	_battle.encounter_started.emit(transition_mode)
	print("[Battle] EncounterStart mode=%s" % String(transition_mode))
	var transition := EncounterTransitionScript.new()
	_battle.add_child(transition)
	await transition.play(transition_mode)
	if not _active():
		return
	_battle._battle_presentation = BattlePresentationScript.new()
	_battle.add_child(_battle._battle_presentation)
	var presentation_camera: Camera3D = _battle.board.camera
	await _battle._battle_presentation.play_standoff(
		_battle._unit_sprites, presentation_camera, true
	)
	if not _active():
		return
	await _battle.battle_ui.play_opening(
		CampaignAdapter.victory_text(_battle.turn.victory), CampaignAdapter.defeat_text(_battle.turn.victory, _battle.turn.defeat)
	)


## 恢复进度或启动首个玩家回合，最后发出 battle_ready
## （battle_ready 语义 = 完全就绪，含首回合复位/冷却/buff tick）。
func _start_first_turn_or_resume() -> void:
	var resume_state: Dictionary = _battle._save.consume_pending_state()
	if not resume_state.is_empty():
		# 恢复进度：不复位列标志/不重跑开局 tick，直接进保存时的阶段
		_battle._apply_resume_state(resume_state)
	else:
		# 首个玩家回合必须在 battle_ready 之前启动：
		# 监听方恢复后会立即行动结算，若 start_player_phase 仍在其后执行，
		# 复位 hasActed 会覆盖已落地的结算置位。
		_battle.turn.start_player_phase()
	_battle.battle_ready.emit()


## 序章判定用的关卡 id：仅「非恢复、非热重载」的冒险出征（首战语境）。
## 恢复局（_save_state 非空，含 battle_save 断点重进）与热重载（预建或已
## 接管）返回空 → 序章零行为；判定与降级其余部分在 flow 内完成。
func _prologue_level_id() -> String:
	if _campaign_level_id.is_empty() or not _battle._save_state.is_empty() or _hot_reload_launch \
			or _battle._prebuilt_mode or _battle._prebuilt_started:
		return ""
	return _campaign_level_id


## 初始化首看记录。第二章概览等到玩家可以操作时再滑入。
func _show_tutorial_opening() -> void:
	_common_enabled = (not _campaign_level_id.is_empty() or _tutorial_chapter == "ch01") \
		and not _hot_reload_launch and not _battle._prebuilt_started
	_guide_enabled = _common_enabled and _tutorial_chapter == "ch01" and not _campaign_level_completed()
	if _common_enabled:
		var session := _battle.get_tree().root.get_node_or_null("CampaignSession")
		if session != null:
			_read_lessons = session.story_seen_scenes(TUTORIAL_SEEN_SLOT)
	if _tutorial_chapter == "ch01":
		return
	if _battle.battle_ui == null or not _tutorial_opening_context_ok() \
			or _tutorial_marker_seen(_tutorial_chapter) or _campaign_level_completed():
		return
	_pending.append("ch02")


## 教学首看的树内门槛（不含 session 侧的已看标记/已通关判定，另查）：
## 教学章节非空、卡未开、非恢复局（_save_state 为空）、非热重载接管
## （_prebuilt_started；预建语境 _ready 提前返回本就不走此链）。
func _tutorial_opening_context_ok() -> bool:
	return not _tutorial_chapter.is_empty() and _tutorial_overlay == null \
		and not _hot_reload_launch and not _battle._prebuilt_started and _battle._save_state.is_empty()


## 教学卡首看标记是否已写（session 侧幂等：完成或跳过后各章各一次）。
func _tutorial_marker_seen(chapter_id: String) -> bool:
	var session := _battle.get_tree().root.get_node_or_null("CampaignSession")
	if session == null or not session.has_method("story_seen_scenes"):
		return false
	return (session.story_seen_scenes(TUTORIAL_SEEN_SLOT) as Array).has(chapter_id)


## 写教学卡首看标记（CampaignSession → <stem>.story.json 原子落盘）。
func _mark_tutorial_seen(chapter_id: String) -> void:
	var session := _battle.get_tree().root.get_node_or_null("CampaignSession")
	if session != null and session.has_method("mark_story_scene_seen"):
		session.mark_story_scene_seen(TUTORIAL_SEEN_SLOT, chapter_id)


## 本场战役关卡是否已通关（重打旧档：序章/教学首看都不重播）。
func _campaign_level_completed() -> bool:
	if _campaign_level_id.is_empty():
		return false
	var session := _battle.get_tree().root.get_node_or_null("CampaignSession")
	if session == null or not session.has_method("list_levels"):
		return false
	for level: Variant in session.list_levels():
		if level is Dictionary and String((level as Dictionary).get("id", "")) == _campaign_level_id:
			return bool((level as Dictionary).get("completed", false))
	return false


## 运行时实例化教学卡（load 而非 preload：延迟到实际开卡才编译，battle.gd
## 不静态依赖教学卡脚本；缺文件只降级不开卡，不影响战斗场景装配）。
func _instantiate_tutorial() -> CanvasLayer:
	var script := load(TUTORIAL_SCRIPT_PATH) as GDScript
	if script == null or not script.can_instantiate():
		return null
	return script.new()


## F1 教学重看门槛：教学章节非空（非战役/自定义战役局无行为）、卡未开
## （防叠开：卡自身也吞 F1）、我方空闲（mode=IDLE 且非托管、无情报/目标
## 弹层——弹层自身已吞输入，这里只挡非弹层语境下的穿透）。
func _tutorial_replay_allowed() -> bool:
	if (_tutorial_chapter.is_empty() and _campaign_level_id.is_empty()) or _tutorial_overlay != null:
		return false
	if _battle.mode != _battle.Mode.IDLE:
		return false
	if _battle.turn_director != null and _battle.turn_director.is_hosting():
		return false
	if _battle.battle_ui != null and (_battle.battle_ui.is_intel_modal_open() or _battle.battle_ui.is_showing_objectives()):
		return false
	return true


## F1 重看入口（_unhandled_input 调用）：条件满足即开卡。重看不写标记、
## 每次新建实例从头播（卡实例页码归零）。
func try_replay_tutorial() -> bool:
	if not _tutorial_replay_allowed():
		return false
	_play_tutorial()
	return true


func teach(topic: String) -> void:
	if not _guide_enabled and (not _common_enabled or topic not in ["terrain", "weather", "equipment", "matchup"]):
		return
	if topic in _read_lessons or _tutorial_overlay != null or not _active():
		return
	if _battle.turn_director.is_hosting() or not _battle.battle_ui.visible:
		return
	if topic not in _pending:
		_pending.append(topic)
	update_tip(0.0)


## 演出和敌方行动期间不占用输入。卡片只在玩家能阅读、点击时计时。
func update_tip(delta: float) -> void:
	if _topic.is_empty() and _pending.is_empty():
		return
	var ready: bool = _active() and _tutorial_overlay == null and _battle.battle_ui.visible \
		and _battle.mode in [_battle.Mode.IDLE, _battle.Mode.UNIT_SELECTED, _battle.Mode.MENU] \
		and not _battle.turn_director.is_hosting() and not _battle.battle_ui.is_intel_modal_open() \
		and not _battle.battle_ui.is_showing_objectives()
	if not ready:
		if is_instance_valid(_tip):
			_tip.hide()
		return
	if not _topic.is_empty():
		_tip.show()
		if _tip.is_hovered() or _tip.button_pressed:
			return
		_remaining -= delta
		if _remaining > 0.0:
			return
		_dismiss_tip()
	if _pending.is_empty():
		return
	if _tip == null:
		_tip = preload("res://ui/layouts/tutorial_tip.tscn").instantiate()
		_battle.battle_ui.add_child(_tip)
		_tip.pressed.connect(_open_tip)
	_topic = _pending.pop_front()
	var page: Dictionary = load(TUTORIAL_SCRIPT_PATH).lesson(_topic)
	_tip.get_node("%TipTitle").text = page.title
	_tip.get_node("%TipText").text = page.tip
	_tip.size.x = minf(368.0, _battle.get_viewport_rect().size.x - 12.0)
	_tip.position.x = -_tip.size.x
	_tip.show()
	_battle.get_node("/root/Sfx").play(&"ui_page")
	_slide = _tip.create_tween()
	_slide.tween_property(_tip, "position:x", 0.0, 0.24).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_remaining = 6.0
	_read_lessons.append(_topic)
	_mark_tutorial_seen(_topic)


func _dismiss_tip() -> void:
	_slide.kill()
	_tip.hide()
	_topic = ""


func _open_tip() -> void:
	if _topic.is_empty() or _tutorial_overlay != null or not _tip.is_visible_in_tree():
		return
	var topic := _topic
	_dismiss_tip()
	_play_tutorial(topic)


func teach_weather() -> void:
	if _common_enabled and not _battle.chapter.get("indoor", false) and _battle.chapter.get("weather", "clear") != "clear":
		await teach("weather")


func teach_terrain(tile: Dictionary) -> void:
	if not _common_enabled or tile.is_empty() or not tile.walkable:
		return
	if tile.def_bonus or tile.avoid_bonus or tile.move_cost.foot > 1:
		await teach("terrain")


func teach_menu(topic: String) -> void:
	if _active() and _battle.mode == _battle.Mode.MENU:
		await teach(topic)


func teach_reinforcements(spawned: Array) -> void:
	if not _guide_enabled:
		return
	for unit: Dictionary in spawned:
		var topic := "enemy"
		if unit.get("is_boss", false):
			topic = "boss"
		elif unit.faction == &"player":
			topic = "ranged" if unit.classId == &"archer" else "ally"
		await teach(topic)


## 仅点击卡片或主动回看时锁定战场。
func _play_tutorial(topic := "") -> void:
	var overlay := _instantiate_tutorial()
	if overlay == null:
		return
	_tutorial_overlay = overlay
	var focus := _battle.get_viewport().gui_get_focus_owner()
	var hud_visible: bool = _battle.battle_ui.visible
	var previous_mode: int = _battle.mode
	var input_processing := _battle.is_processing_input()
	var unhandled_processing := _battle.is_processing_unhandled_input()
	_battle.mode = _battle.Mode.ANIMATING
	_set_input(false)
	_battle.battle_ui.visible = false
	_battle.add_child(overlay)
	if topic == "ch02":
		overlay.play("ch02")
	else:
		overlay.play_guide(topic, _tutorial_chapter)
	await overlay.finished
	if not is_instance_valid(_battle) or not _battle.is_inside_tree():
		return
	_tutorial_overlay = null
	_battle.mode = previous_mode
	_battle.set_process_input(input_processing)
	_battle.set_process_unhandled_input(unhandled_processing)
	_battle.battle_ui.visible = hud_visible
	if is_instance_valid(focus) and focus.is_visible_in_tree():
		focus.grab_focus()

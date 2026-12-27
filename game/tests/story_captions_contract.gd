## story_captions_contract.gd — 章回剧情幕（ch01 银泪烽烟）契约
##
## 覆盖（captions 解析 → 调度 → 幂等持久化 → 绑定 → 呈现容错）：
##   A. 真实 ch01 captions（仓库内 game-archive 根注入）解析：4 幕 trigger 映射、
##      speakers 6 人（side/color/portrait）、行数/地点/BGM
##   B. 调度触发链：pre_battle 幂等、turn_2_start、boss_engage_or_turn_4 的
##      回合兜底与 boss 先到、post_battle、已看标记注入去重
##   C. 幂等 sidecar（story_progress）：save/load 追加有序、去重、章节隔离、
##      损坏/版本不符回退全未看
##   D. 绑定表：battlefield id 精确 / 名称包含 / 未命中，条目规范化
##   E. 解析容错：非法 side 降级 center、非法 color 降级 null、超长 emotion
##      截断、坏结构拒绝（重复幕 id/未声明 speaker/非法 trigger/turn_0）
##   F. overlay 播放链（真实幕、资产缺失降级）：旁白居中无 active_side、
##      右侧说话人 active_side=right、立绘缺失不产生 texture 键、末行
##      advance_text 换 end_label、推进到 finished
##   G. 档案 store 的剧情 sidecar：story_progress_path 形状、delete_profile
##      连带清理 story 三件套
##   P. 序章（ch00）：样章战役 ch01 首战三幕按 JSON 原序接开场链（断点
##      续播/播放幂等/模式与 HUD 恢复/非样章与旧档排除）
##   T. 教学卡（battle_tutorial.gd 接线）：首战/次战章节判定、tutorial_v1
##      标记幂等、battle.gd 首看与 F1 重看门槛、卡重放公开契约
##
## 运行：godot --headless --path . --script res://tests/story_captions_contract.gd
extends SceneTree

const Captions := preload("res://scripts/story/story_captions.gd")
const Loader := preload("res://scripts/story/story_captions_loader.gd")
const Bindings := preload("res://scripts/story/story_bindings.gd")
const SchedulerScript := preload("res://scripts/battle/story_act_scheduler.gd")
const OverlayScript := preload("res://scripts/battle/story_captions_overlay.gd")
const Progress := preload("res://scripts/story/story_progress.gd")
const ProfileStore := preload("res://scripts/campaign/campaign_profile_store.gd")

const TMP := "res://.tmp/story_captions_tmp"
## 样章战役关卡 UUID（story_bindings.json ch01/ch02 条目 level_ids）。
const SAMPLE_LEVEL_CH01 := "2d4d289f-b10c-4051-b376-b7d3c675a721"
const SAMPLE_LEVEL_CH02 := "1d42ffaf-aa46-4293-ad27-bbfe13bf3ca5"
## ch00 序章三幕（ch00_prologue_ash_snow.json 原序）。
const PROLOGUE_SCENE_IDS := ["ch00_prologue_ritual", "ch00_prologue_fracture", "ch00_prologue_parting"]

var _failures: Array = []
var _checks := 0
var _captions: Dictionary = {}


func _initialize() -> void:
	call_deferred("_run")


func _expect(cond: bool, label: String) -> void:
	_checks += 1
	if not cond:
		_failures.append(label)


func _run() -> void:
	var settings := root.get_node("Settings")
	var previous_speed: int = settings.text_speed
	var previous_auto: bool = settings.dialogue_auto
	var had_settings := FileAccess.file_exists(settings.PATH)
	var saved := FileAccess.get_file_as_bytes(settings.PATH) if had_settings else PackedByteArray()
	settings.text_speed = 40
	settings.dialogue_auto = false
	_prepare_tmp()
	_group_a_parse_real_ch01()
	_group_b_scheduler()
	_group_c_progress_sidecar()
	_group_d_bindings()
	_group_e_parse_tolerance()
	await _test_typewriter()
	await _test_dialogue_wrap()
	_test_auto_advance()
	await _test_stage_sfx()
	await _group_f_overlay_flow()
	await _background_changes()
	await _expression_changes()
	_group_g_profile_store()
	_group_h_all_chapters()
	await _group_i_choice_flow()
	await _group_p_prologue()
	await _group_t_tutorial()
	_cleanup_tmp()
	settings.text_speed = previous_speed
	settings.dialogue_auto = previous_auto
	if had_settings:
		var file := FileAccess.open(settings.PATH, FileAccess.WRITE)
		file.store_buffer(saved)
		file.close()
	elif FileAccess.file_exists(settings.PATH):
		DirAccess.remove_absolute(settings.PATH)
	if _failures.is_empty():
		print("STORY_CAPTIONS_CONTRACT_OK checks=%d" % _checks)
		quit(0)
	else:
		push_error("STORY_CAPTIONS_FAIL checks=%d failures=%d" % [_checks, _failures.size()])
		for f in _failures:
			push_error("  - " + f)
		quit(1)


func _prepare_tmp() -> void:
	DirAccess.make_dir_recursive_absolute(TMP)


func _cleanup_tmp() -> void:
	if DirAccess.dir_exists_absolute(TMP):
		_remove_tree(TMP)


func _remove_tree(path: String) -> void:
	var dir := DirAccess.open(path)
	if dir == null:
		return
	dir.list_dir_begin()
	var name := dir.get_next()
	while name != "":
		if name == "." or name == "..":
			name = dir.get_next()
			continue
		var child := path.path_join(name)
		if dir.current_is_dir():
			_remove_tree(child)
		else:
			DirAccess.remove_absolute(child)
		name = dir.get_next()
	dir.list_dir_end()
	DirAccess.remove_absolute(path)


# ---------------------------------------------------------------------------
# A. 真实 ch01 解析（根注入仓库内 game-archive；不依赖用户数据目录）
# ---------------------------------------------------------------------------

func _group_a_parse_real_ch01() -> void:
	var repo_game_archive := ProjectSettings.globalize_path("res://../game-archive").simplify_path()
	var loaded := Loader.load_for_binding({"captions_file": "ch01_silver_tear_beacon.json"}, repo_game_archive)
	_expect(bool(loaded.get("ok", false)), "A1 真实 ch01 加载成功（%s）" % str(loaded.get("error", "")))
	if not bool(loaded.get("ok", false)):
		return
	_captions = loaded["captions"]
	_expect(str(_captions.get("chapter_id", "")) == "ch01", "A2 chapter_id=ch01")
	_expect(str(_captions.get("chapter_title", "")) == "第一章 · 银泪河的烽火", "A3 chapter_title")
	_expect(str(_captions.get("stage_name", "")) == "银泪烽烟", "A4 stage_name")
	var scenes: Array = _captions.get("scenes", [])
	_expect(scenes.size() == 4, "A5 四幕（实际 %d）" % scenes.size())
	if scenes.size() == 4:
		var expect_trigger := ["pre_battle", "turn_2_start", "boss_engage_or_turn_4", "post_battle"]
		var expect_id := ["ch01_pre_battle", "ch01_mid_rally", "ch01_mid_old_friend", "ch01_post_battle"]
		var expect_lines := [13, 9, 8, 6]
		for i in range(4):
			var scene: Dictionary = scenes[i]
			_expect(str(scene.get("trigger", "")) == expect_trigger[i], "A6 幕 %d trigger=%s" % [i, expect_trigger[i]])
			_expect(str(scene.get("id", "")) == expect_id[i], "A7 幕 %d id=%s" % [i, expect_id[i]])
			_expect((scene.get("lines", []) as Array).size() == expect_lines[i], "A8 幕 %d 行数=%d" % [i, expect_lines[i]])
	var speakers: Dictionary = _captions.get("speakers", {})
	_expect(speakers.size() == 6, "A9 speakers 6 人（实际 %d）" % speakers.size())
	_expect(str((speakers.get("narrator", {}) as Dictionary).get("side", "")) == "center", "A10 narrator 居中")
	var hero: Dictionary = speakers.get("hero", {})
	_expect(str(hero.get("side", "")) == "left", "A11 hero 左侧")
	_expect(str(hero.get("name", "")) == "[主角]", "A12 保留说话人原始称谓")
	_expect((hero.get("color", null) is Color) and (hero.get("color") as Color).is_equal_approx(Color("#66DBD8")), "A13 hero 颜色解析")
	_expect(str((speakers.get("imperial_friend", {}) as Dictionary).get("side", "")) == "right", "A14 imperial_friend 右侧")
	_expect(str((speakers.get("messenger", {}) as Dictionary).get("portrait", "")) == "", "A15 messenger 无立绘（空字符串）")
	# loader 根探测：注入根命中即返回，无需用户数据目录
	var missing := Loader.load_for_binding({"captions_file": "nope.json"}, repo_game_archive)
	_expect(not bool(missing.get("ok", false)), "A16 文件缺失返回错误不崩溃")


# ---------------------------------------------------------------------------
# B. 调度触发链（纯逻辑）
# ---------------------------------------------------------------------------

func _group_b_scheduler() -> void:
	if _captions.is_empty():
		_expect(false, "B0 前置：A 组解析失败，跳过 B 组")
		return
	var scheduler = SchedulerScript.new(_captions.duplicate(true))
	var act: Dictionary = scheduler.pre_battle_act()
	_expect(str(act.get("id", "")) == "ch01_pre_battle", "B1 战前幕返回 pre_battle 幕")
	_expect(scheduler.pre_battle_act().is_empty(), "B2 战前幕幂等（播过不再返回）")
	_expect(scheduler.act_for_boss_or_turn(1).is_empty(), "B3 第 1 回合无幕（turn_2 未到）")
	act = scheduler.act_for_boss_or_turn(2)
	_expect(str(act.get("id", "")) == "ch01_mid_rally", "B4 第 2 回合播 mid_rally")
	_expect(scheduler.act_for_boss_or_turn(3).is_empty(), "B5 第 3 回合无幕")
	act = scheduler.act_for_boss_or_turn(4)
	_expect(str(act.get("id", "")) == "ch01_mid_old_friend", "B6 第 4 回合兜底播 mid_old_friend（boss 未接战）")
	_expect(scheduler.act_for_boss_or_turn(4).is_empty(), "B7 boss 幕播过后回合兜底不再播")
	act = scheduler.post_battle_act()
	_expect(str(act.get("id", "")) == "ch01_post_battle", "B8 战后幕返回 post_battle 幕")
	_expect(scheduler.post_battle_act().is_empty(), "B9 战后幕幂等")
	# boss 接战先到：第 1 回合就接战 boss → 无视回合门槛立刻播
	var early = SchedulerScript.new(_captions.duplicate(true))
	act = early.boss_engage_act(-1)
	_expect(str(act.get("id", "")) == "ch01_mid_old_friend", "B10 boss 接战（-1 无视门槛）播 mid_old_friend")
	act = early.act_for_boss_or_turn(2)
	_expect(str(act.get("id", "")) == "ch01_mid_rally", "B11 boss 幕先播不吞 mid_rally（幕独立）")
	_expect(early.act_for_boss_or_turn(4).is_empty(), "B12 mid_old_friend 已播，第 4 回合兜底跳过")
	# 已看标记注入（战役侧持久化）→ 全部视为已播
	var seen = SchedulerScript.new(_captions.duplicate(true))
	seen.mark_seen(["ch01_pre_battle", "ch01_post_battle"])
	_expect(seen.pre_battle_act().is_empty(), "B13 已看战前幕不再播")
	_expect(seen.post_battle_act().is_empty(), "B14 已看战后幕不再播")
	_expect(not seen.act_for_boss_or_turn(2).is_empty(), "B15 未标记的战中幕照常播")
	var ford := SchedulerScript.new()
	ford.setup(_captions, Bindings.match({}, SAMPLE_LEVEL_CH01).trigger_overrides)
	for turn in range(1, 8):
		var expected := {5: "ch01_mid_rally", 7: "ch01_mid_old_friend"}
		_expect(ford.act_for_boss_or_turn(turn).get("id", "") == expected.get(turn, ""),
			"银泪河援军到场后才播对应剧情（第 %d 回合）" % turn)


# ---------------------------------------------------------------------------
# C. 幂等 sidecar（story_progress）
# ---------------------------------------------------------------------------

func _group_c_progress_sidecar() -> void:
	var path := TMP.path_join("progress.story.json")
	_expect(Progress.load_seen(path, "ch01").is_empty(), "C1 文件缺失按全未看")
	Progress.save_seen(path, "ch01", "ch01_pre_battle")
	var seen: Array = Progress.load_seen(path, "ch01")
	_expect(seen.size() == 1 and str(seen[0]) == "ch01_pre_battle", "C2 写入后可读")
	Progress.save_seen(path, "ch01", "ch01_mid_rally")
	seen = Progress.load_seen(path, "ch01")
	_expect(seen.size() == 2 and str(seen[1]) == "ch01_mid_rally", "C3 追加有序")
	Progress.save_seen(path, "ch01", "ch01_pre_battle")
	seen = Progress.load_seen(path, "ch01")
	_expect(seen.size() == 2, "C4 重复标记去重")
	Progress.save_seen(path, "ch02", "ch02_pre_battle")
	seen = Progress.load_seen(path, "ch02")
	_expect(seen.size() == 1 and str(seen[0]) == "ch02_pre_battle", "C5 章节隔离")
	seen = Progress.load_seen(path, "ch01")
	_expect(seen.size() == 2, "C6 他章写入不串章")
	var corrupt := FileAccess.open(path, FileAccess.WRITE)
	corrupt.store_string("{ not json")
	corrupt.close()
	_expect(Progress.load_seen(path, "ch01").is_empty(), "C7 损坏回退全未看")
	var bad_version := FileAccess.open(path, FileAccess.WRITE)
	bad_version.store_string('{"version": 99, "chapters": {"ch01": ["x"]}}')
	bad_version.close()
	_expect(Progress.load_seen(path, "ch01").is_empty(), "C8 版本不符回退全未看")


# ---------------------------------------------------------------------------
# D. 绑定表
# ---------------------------------------------------------------------------

func _group_d_bindings() -> void:
	var loaded: Dictionary = Bindings.load_bindings()
	_expect(bool(loaded.get("ok", false)), "D1 绑定表加载成功（%s）" % str(loaded.get("error", "")))
	if not bool(loaded.get("ok", false)):
		return
	var hit: Dictionary = Bindings.match({"id": "ch01_silver_tear_ford", "name": "别的名字"}, "")
	_expect(str(hit.get("chapter_id", "")) == "ch01", "D2 战场 id 精确命中")
	_expect(str(hit.get("captions_file", "")) == "ch01_silver_tear_beacon.json", "D3 命中条目带 captions_file")
	hit = Bindings.match({"id": "zzz", "name": "第一章 · 银泪河的烽火"}, "")
	_expect(str(hit.get("chapter_id", "")) == "ch01", "D4 战场名包含命中")
	hit = Bindings.match({"id": "zzz", "name": "完全无关"}, "")
	_expect(hit.is_empty(), "D5 未命中返回空")
	var normalized: Dictionary = Bindings._normalize_entry({
		"captions_file": "x.json", "project_id": "", "level_ids": ["L1", 5, ""],
	}, "chX")
	_expect(str(normalized.get("project_id", "")) == Bindings.DEFAULT_PROJECT_ID, "D6 project_id 缺省回默认项目")
	_expect((normalized.get("level_ids", []) as Array).size() == 2 and str((normalized.get("level_ids", [])[0])) == "L1" and str((normalized.get("level_ids", [])[1])) == "5", "D7 level_ids 规范化（字符串化+空项剔除）")
	_expect(Bindings._normalize_entry({"project_id": "p"}, "chX").is_empty(), "D8 缺 captions_file 拒绝")
	# 真实档案关卡 UUID 绑定（ch01/ch02 的 level_ids；campaign_level_id 路径不依赖名称）
	var ch01_level_id := "2d4d289f-b10c-4051-b376-b7d3c675a721"
	var ch02_level_id := "1d42ffaf-aa46-4293-ad27-bbfe13bf3ca5"
	hit = Bindings.match({"id": "zzz", "name": ""}, ch01_level_id)
	_expect(str(hit.get("chapter_id", "")) == "ch01", "D9 campaign 关卡 id 精确命中 ch01（真实档案 UUID）")
	hit = Bindings.match({"id": "zzz", "name": ""}, ch02_level_id)
	_expect(str(hit.get("chapter_id", "")) == "ch02", "D10 campaign 关卡 id 精确命中 ch02（真实档案 UUID）")
	hit = Bindings.match({"id": "zzz", "name": "第一章 · 银泪河的烽火"}, ch02_level_id)
	_expect(str(hit.get("chapter_id", "")) == "ch02", "D11 关卡 id 精确优先于名包含")
	hit = Bindings.match({"id": "ch01_silver_tear_ford", "name": "x"}, ch02_level_id)
	_expect(str(hit.get("chapter_id", "")) == "ch02", "D12 关卡 id 精确优先于战场 id")
	hit = Bindings.match({"id": "zzz", "name": "第二章 · 溃兵与商道"}, "11111111-2222-4333-8444-555555555555")
	_expect(str(hit.get("chapter_id", "")) == "ch02", "D13 未知关卡 id 回退名包含")
	hit = Bindings.match({"id": "zzz", "name": ""}, "11111111-2222-4333-8444-555555555555")
	_expect(hit.is_empty(), "D14 关卡 id 未知且无名称回退时返回空")
	var archive := ProjectSettings.globalize_path("res://../game-archive").simplify_path()
	for pair in [[ch01_level_id, "ch01", "第一章 · 银泪河的烽火"], [ch02_level_id, "ch02", "第二章 · 商会的算盘与雇佣兵的枪"]]:
		var binding: Dictionary = Bindings.match({"id": "zzz", "name": ""}, str(pair[0]))
		var loaded_by_level: Dictionary = Loader.load_for_binding(binding, archive)
		_expect(bool(loaded_by_level.get("ok", false)), "D15 %s 关卡 id 绑定可载入真实字幕（%s）" % [str(pair[1]), str(loaded_by_level.get("error", ""))])
		if bool(loaded_by_level.get("ok", false)):
			_expect(str(loaded_by_level.captions.get("chapter_id", "")) == str(pair[1])
				and str(loaded_by_level.captions.get("chapter_title", "")) == str(pair[2]),
				"D16 %s 关卡 id 绑定字幕 chapter_id/chapter_title 一致" % str(pair[1]))


# ---------------------------------------------------------------------------
# E. 解析容错
# ---------------------------------------------------------------------------

func _group_e_parse_tolerance() -> void:
	var raw := {
		"chapter_id": "test", "chapter_title": "t", "stage_name": "s",
		"speakers": {
			"a": {"name": "A", "side": "upside", "color": "nothex", "portrait": "res://nope.png"},
			"b": {"name": "B", "side": "right", "color": "#GGGGGG"},
		},
		"scenes": [{
			"id": "s1", "title": "幕", "trigger": "pre_battle", "location": "", "bgm": "",
			"lines": [
				{"speaker": "a", "emotion": "e".repeat(40), "text": "hi"},
				{"speaker": "b", "emotion": "neutral", "text": "yo"},
			],
		}],
	}
	var parsed: Dictionary = Captions.parse_document(raw)
	_expect(bool(parsed.get("ok", false)), "E1 表现字段非法仍可解析（%s）" % str(parsed.get("error", "")))
	if bool(parsed.get("ok", false)):
		var captions: Dictionary = parsed["captions"]
		var speakers: Dictionary = captions.get("speakers", {})
		_expect(str((speakers.get("a", {}) as Dictionary).get("side", "")) == "center", "E2 非法 side 降级 center")
		_expect((speakers.get("a", {}) as Dictionary).get("color", true) == null, "E3 非法 color 降级 null")
		_expect((speakers.get("b", {}) as Dictionary).get("color", true) == null, "E4 非十六进制 color 降级 null")
		var lines: Array = ((captions.get("scenes", []) as Array)[0] as Dictionary).get("lines", [])
		_expect(str((lines[0] as Dictionary).get("emotion", "")).length() == Captions.EMOTION_MAX_LEN, "E5 超长 emotion 截断 32")
	# display name：旁白与角色姓名
	_expect(Captions.speaker_display_name({"name": ""}) == "", "E6 空名不署名")
	_expect(Captions.speaker_display_name({"name": "[主角]"}) == "洛伊德", "E7 旧称谓显示实名")
	var names := Captions.CharacterNames
	_expect(names.template("[精灵同伴]与[主角]") == "{elf_companion}与{hero}", "旧称谓转角色 ID")
	_expect(names.CATALOG.data.size() == 20, "20 人实名")
	_expect(names.expand("{hero}、[主角挚友]和{elf_companion}，[中立国]{unknown}") == "洛伊德、雷因和艾露希娅，[中立国]{unknown}", "中日文以外的标记保留")
	_expect(names.expand("{hierarch}と{emperor}", "ja") == "メルキオールとベルガート", "双终局日文名")
	# trigger 语法
	_expect(Captions.trigger_turn_number("turn_2_start") == 2, "E8 turn_2_start -> 2")
	_expect(Captions.trigger_boss_turn_number("boss_engage_or_turn_4") == 4, "E9 boss_engage_or_turn_4 -> 4")
	_expect(not Captions.trigger_is_valid("turn_0_start"), "E10 turn_0 非法（N>=1）")
	_expect(not Captions.trigger_is_valid("boss_engage_or_turn_0"), "E11 boss_engage_or_turn_0 非法")
	_expect(not Captions.trigger_is_valid("whenever"), "E12 未知 trigger 非法")
	# 坏结构拒绝（严格）
	_expect(not bool(Captions.parse_text("not json").get("ok", false)), "E13 非 JSON 拒绝")
	var dup_scene := raw.duplicate(true)
	(dup_scene["scenes"] as Array).append((dup_scene["scenes"] as Array)[0].duplicate(true))
	_expect(not bool(Captions.parse_document(dup_scene).get("ok", false)), "E14 幕 id 重复拒绝")
	var unknown_speaker := raw.duplicate(true)
	(((unknown_speaker["scenes"] as Array)[0] as Dictionary)["lines"] as Array)[0]["speaker"] = "ghost"
	_expect(not bool(Captions.parse_document(unknown_speaker).get("ok", false)), "E15 未声明 speaker 拒绝")
	var bad_trigger := raw.duplicate(true)
	((bad_trigger["scenes"] as Array)[0] as Dictionary)["trigger"] = "whenever"
	_expect(not bool(Captions.parse_document(bad_trigger).get("ok", false)), "E16 非法 trigger 拒绝")
	var no_scenes := raw.duplicate(true)
	no_scenes["scenes"] = []
	_expect(not bool(Captions.parse_document(no_scenes).get("ok", false)), "E17 空 scenes 拒绝")


# ---------------------------------------------------------------------------
# F. overlay 播放链（真实幕、仓库无立绘/BGM 资产 → 降级不阻断）
# ---------------------------------------------------------------------------

func _check_speaker_plaque(view: Control, right: bool) -> void:
	await process_frame
	await process_frame
	var panel := view.find_child("DialoguePanel", true, false) as Control
	var heading := view.find_child("DialogueHeading", true, false) as Label
	var plaque := view.find_child("SpeakerPlaque", true, false) as Button
	var bounds := panel.get_global_rect()
	var rect := plaque.get_global_rect()
	var inset := bounds.end.x - rect.end.x if right else rect.position.x - bounds.position.x
	_expect(plaque.is_visible_in_tree() and is_equal_approx(inset, 30.0)
		and rect.position.y < bounds.position.y and rect.end.y > bounds.position.y, "名牌贴合发言人一侧的上沿")
	_expect(plaque.get_theme_stylebox("normal") is StyleBoxTexture and plaque.mouse_filter == Control.MOUSE_FILTER_IGNORE
		and plaque.focus_mode == Control.FOCUS_NONE, "名牌金边不拦截输入")
	_expect(heading.get_theme_constant("outline_size") == 5 and heading.get_theme_color("font_outline_color").get_luminance() < 0.1
		and heading.get_global_rect().get_center().distance_to(rect.get_center()) <= 0.75, "发言名居中并带深色描边")


func _test_typewriter() -> void:
	var overlay := OverlayScript.new()
	root.add_child(overlay)
	overlay.play({}, {"lines": [{"text": "这一句台词应该逐字显示。"}, {"text": "第二句重新开始。"}],
		"choices": [{"id": "yes", "label": "确定"}]})
	var view = overlay._view
	_expect(view._text.visible_characters == 1, "剧情首字立即显示")
	view._process(0.1)
	_expect(view._text.visible_characters == 5, "剧情每秒显示 40 字")
	view._advance.pressed.emit()
	_expect(overlay._index == 0 and view._text.visible_characters == -1 and not view.is_processing(), "首次继续只补全当前句")
	view._advance.pressed.emit()
	_expect(overlay._index == 1 and view._text.visible_characters == 1 and not view._choices.visible, "换句重置且不提前显示选项")
	view._advance.grab_focus()
	var key := InputEventKey.new()
	key.keycode = KEY_H
	key.pressed = true
	root.push_input(key)
	await process_frame
	await process_frame
	_expect(view._history.is_visible_in_tree() and view._history_close.has_focus(), "H 打开历史并聚焦返回")
	_expect(view._history_text.get_parsed_text() == "这一句台词应该逐字显示。\n\n第", "历史按顺序记录，当前句不剧透")
	view._process(1.0)
	_expect(view._text.visible_characters == 1 and overlay._index == 1, "回看时暂停打字和推进")
	key.keycode = KEY_ESCAPE
	root.push_input(key)
	_expect(not view._history.visible and view._advance.has_focus(), "Esc 返回对话并恢复原焦点")
	view._process(1.0)
	_expect(view._text.visible_characters == -1 and view._choices.visible and view._advance.disabled, "自然打完后等待选择")
	for i in 32:
		view.set_model({"speaker": "队长", "left_portrait": "elwin", "text": "第 %d 条消息" % i})
	view._history_button.pressed.emit()
	await process_frame
	await process_frame
	var bar: VScrollBar = view._history_text.get_v_scroll_bar()
	_expect(bar.max_value > bar.page and is_equal_approx(bar.value, bar.max_value - bar.page), "长记录可滚动且定位到最新一句")
	bar.value = 0
	view._history_close.pressed.emit()
	view._history_button.pressed.emit()
	await process_frame
	_expect(is_equal_approx(bar.value, bar.max_value - bar.page), "回看旧消息后重新打开仍定位到最新一句")
	overlay.stop()


func _test_dialogue_wrap() -> void:
	var overlay := OverlayScript.new()
	root.add_child(overlay)
	overlay.play({}, {"lines": [{"text": "雪落在城墙上。".repeat(12)}]})
	var view = overlay._view
	view.set_process(false)
	await process_frame
	await process_frame
	var body: Label = view._text
	var width := body.size.x
	var lines := body.get_line_count()
	_expect(lines >= 2 and view._typing, "长句在打字前已按全文换行")
	view._process((body.text.length() - 2.0) / view._text_speed)
	await process_frame
	await process_frame
	_expect(view._typing and body.size.x == width and body.get_line_count() == lines, "跨行打字保持正文宽度与换行")
	view._process(1.0)
	await process_frame
	await process_frame
	_expect(not view._typing and body.size.x == width and body.get_line_count() == lines, "推进标记出现时不挤压正文")
	overlay.stop()


func _test_auto_advance() -> void:
	var overlay := OverlayScript.new()
	root.add_child(overlay)
	overlay.play({}, {"lines": [{"text": "第一句。"}, {"text": "第二句。"}, {"text": "请选择。"}],
		"choices": [{"id": "yes", "label": "确定"}]})
	var view = overlay._view
	var button := view.find_child("DialogueAuto", true, false) as Button
	view._process(3.0)
	_expect(button.text == "自动·关" and not view.is_processing(), "默认手动推进")
	var mark: Label = view._advance_mark
	button.pressed.emit()
	_expect(mark.visible and mark.visible_characters == 1, "开启自动时显示一个推进标记")
	for count in [2, 1, 2]:
		view._process(0.5)
		_expect(mark.visible_characters == count, "自动等待时每半秒交替显示一个、两个标记")
	view._open_history()
	view._process(3.0)
	_expect(overlay._index == 0, "自动模式回看历史时暂停")
	view._close_history()
	view._process(0.5)
	_expect(overlay._index == 1 and button.text == "自动·开", "自动推进后保留开关状态")
	view._process(3.0)
	_expect(overlay._index == 1 and view._text.visible_characters == -1, "自动等待打字完成后再计时")
	button.pressed.emit()
	_expect(not view.is_processing() and mark.visible_characters == -1 and mark.text == "»»", "关闭自动取消等待并恢复静态双标记")
	button.pressed.emit()
	view._advance.pressed.emit()
	view._process(3.0)
	_expect(overlay._index == 2 and view._choices.visible and not view.is_processing(), "自动模式允许手动翻页并等待选择")
	_expect(root.get_node("Settings").dialogue_auto, "对话开关应同步系统偏好")
	button.pressed.emit()
	overlay.stop()


func _test_stage_sfx() -> void:
	if _captions.is_empty():
		return
	var overlay := OverlayScript.new()
	overlay.staged = true
	root.add_child(overlay)
	var scene: Dictionary = _captions.scenes[0]
	overlay.play(_captions, scene)
	var sound := overlay._line_sfx
	_expect(not sound.playing, "舞台就绪时不抢播首句音效")
	overlay.say({"line": 2, "speaker_key": "narrator", "speaker": {}})
	_expect(sound.playing and sound.bus == &"Effects" and sound.stream.resource_path.ends_with("/sfx_alarm.wav"),
		"第一幕警钟旁白进入时播放对应音效")
	overlay._on_action("dialogue.advance", {})
	_expect(not sound.playing, "推进停止本句音效")
	overlay.say({"line": 7, "speaker_key": "narrator", "speaker": {}})
	_expect(sound.playing and sound.stream.resource_path.ends_with("/sfx_street.wav"), "西街口火声和剑鞘敲击")
	overlay._on_action("dialogue.skip", {})
	_expect(not sound.playing, "跳幕立即停音")
	overlay.stop()
	await process_frame


func _group_f_overlay_flow() -> void:
	if _captions.is_empty():
		_expect(false, "F0 前置：A 组解析失败，跳过 F 组")
		return
	var scene: Dictionary = (_captions.get("scenes", []) as Array)[0]
	var overlay: CanvasLayer = OverlayScript.new()
	root.add_child(overlay)
	await process_frame
	var done: Array = [false]
	overlay.finished.connect(func() -> void: done[0] = true)
	overlay.play(_captions, scene, "开始战斗")
	await process_frame
	var view = overlay._view
	var model: Dictionary = view.model
	_expect(str(model.get("text", "")) == str((scene.get("lines", []) as Array)[0].get("text", "")), "F1 首行文本进入 model.text")
	_expect(model.get("speaker") == "" and not view._speaker_row.visible, "F2 旁白隐藏名牌")
	_expect(not model.has("active_side"), "F3 旁白居中无 active_side")
	_expect(str(model.get("advance_text", "")) == "继续", "F4 非末行推进文案=继续")
	# hero（左，立绘走 seed 内容通道）与 messenger（右，无立绘声明）在第一幕中：
	# 推到对应行断言左右站位与立绘降级。
	var lines: Array = scene.get("lines", [])
	var hero_index := -1
	var right_index := -1
	for i in range(lines.size()):
		var speaker := str((lines[i] as Dictionary).get("speaker", ""))
		if speaker == "hero" and hero_index < 0:
			hero_index = i
		if speaker == "messenger" and right_index < 0:
			right_index = i
	while overlay._index < hero_index and not done[0]:
		overlay._on_action("dialogue.advance", {})
	model = view.model
	_expect(str(model.get("active_side", "")) == "left", "F5 hero 行 active_side=left")
	await _check_speaker_plaque(view, false)
	_expect(model.has("left_texture") and model["left_texture"] is Texture2D, "F6 hero 立绘经 seed 内容通道解析出 left_texture")
	while overlay._index < right_index and not done[0]:
		overlay._on_action("dialogue.advance", {})
	model = view.model
	_expect(str(model.get("active_side", "")) == "right", "F7 右侧说话人 active_side=right")
	await _check_speaker_plaque(view, true)
	_expect(not model.has("right_texture"), "F8 无立绘声明不产生 right_texture（降级）")
	while overlay._index < lines.size() - 1 and not done[0]:
		overlay._on_action("dialogue.advance", {})
	model = view.model
	_expect(str(model.get("advance_text", "")) == "开始战斗", "F9 末行推进文案=end_label")
	overlay._on_action("dialogue.advance", {})
	await process_frame
	_expect(done[0], "F10 播完最后一行发 finished（BGM 缺失不阻断）")
	# 战场复用剧情头像框，无图角色接话时清空头像。
	var battle := OverlayScript.new()
	battle.battle_mode = true
	root.add_child(battle)
	battle.play(_captions, {"lines": [lines[right_index], lines[hero_index], lines[right_index]]})
	await _check_speaker_plaque(battle._view, true)
	battle._on_action("dialogue.advance", {})
	await _check_speaker_plaque(battle._view, false)
	var frame = battle._view._stage.get_node("Diamond")
	_expect(frame.is_visible_in_tree() and battle._view._left.texture is AtlasTexture
		and battle._view._body.offset_right == battle._view._portrait_inset, "战场显示表情头像框，正文留出头像位置")
	battle._on_action("dialogue.advance", {})
	_expect(not frame.visible and battle._view._left.texture == null and battle._view._right.texture == null
		and battle._view._body.offset_right == -battle._view._body.offset_left, "无图角色接话清空头像并恢复正文宽度")
	battle._view._open_history()
	_expect(battle._view.history_lines[0].avatar == null and battle._view.history_lines[1].avatar != null,
		"战场历史按发言人加载头像，缺图不继承上一位")
	battle._view._close_history()
	battle._on_action("dialogue.skip", {})
	await process_frame
	# 跳过：另开一幕直接 skip 也到 finished
	var scene2: Dictionary = (_captions.get("scenes", []) as Array)[3]
	var overlay2: CanvasLayer = OverlayScript.new()
	root.add_child(overlay2)
	await process_frame
	var done2: Array = [false]
	overlay2.finished.connect(func() -> void: done2[0] = true)
	overlay2.play(_captions, scene2, "返回营地")
	await process_frame
	overlay2._on_action("dialogue.skip", {})
	await process_frame
	_expect(done2[0], "F11 skip 直接收尾发 finished")

	# 用现有整句作为测试片段，模拟姓名前后多段及缺段回退。
	var segmented := OverlayScript.new()
	root.add_child(segmented)
	var split: Dictionary = lines[4].duplicate()
	split.text = "{hero}，等一下！"
	split.voice_ja_parts = [lines[9].voice_ja, lines[4].voice_ja, lines[9].voice_ja]
	var broken := split.duplicate()
	broken.voice_ja_parts = [lines[9].voice_ja, "../missing.ogg"]
	var parsed := Captions._parse_lines([split, broken, split], _captions.speakers, "segments")
	segmented.play(_captions, parsed)
	var audio := segmented._voice_player
	await process_frame
	_expect(segmented._view._text.text == "洛伊德，等一下！", "占位姓名 %s" % segmented._view._text.text)
	_expect(audio.stream.resource_path.ends_with(lines[9].voice_ja), "第一段 %s" % audio.stream.resource_path)
	audio.finished.emit()
	_expect(audio.stream.resource_path.ends_with(lines[4].voice_ja) and segmented._voice_queue.size() == 1, "接续姓名片段")
	segmented._on_action("dialogue.advance", {})
	_expect(audio.stream.resource_path.ends_with(lines[4].voice_ja) and segmented._voice_queue.is_empty(), "换行清队列、缺段回退整句")
	segmented._on_action("dialogue.advance", {})
	segmented._on_action("dialogue.skip", {})
	_expect(not audio.playing and segmented._voice_queue.is_empty(), "跳过清空分段")
	await process_frame

	# 使用第一章实际标注，在同一帧快速推进，验证每次换行都切断上一句。
	var voiced := OverlayScript.new()
	root.add_child(voiced)
	var fallback: Dictionary = lines[9].duplicate()
	fallback.erase("voice_ja")
	var sample := {"lines": [lines[4], fallback, lines[0], lines[4],
		{"speaker": "hero", "text": "未知语音", "voice_slot": "missing"}, lines[9]]}
	voiced.play(_captions, sample)
	var player := voiced._voice_player
	_expect(player != null and player.playing and not lines[4].get("text_ja", "").is_empty()
		and player.stream.resource_path.ends_with("/" + lines[4].voice_ja), "F12 优先播放主角日语整句并保留译文")
	voiced._on_action("dialogue.advance", {})
	_expect(player != null and player.playing and player.stream.resource_path.ends_with("/char_hero/question.ogg"), "F13 无日语整句时回退到询问槽")
	voiced._on_action("dialogue.advance", {})
	_expect(player != null and not player.playing, "F14 无标注行停止语音")
	voiced._on_action("dialogue.advance", {})
	voiced._on_action("dialogue.advance", {})
	_expect(player != null and not player.playing, "F15 未知槽静音")
	voiced._on_action("dialogue.advance", {})
	_expect(player != null and player.playing, "F16 缺失语音不阻断后续播放")
	voiced._on_action("dialogue.skip", {})
	_expect(player != null and not player.playing, "F17 跳过立即停声")
	await process_frame


# ---------------------------------------------------------------------------
# G. 档案 store：剧情 sidecar 路径与删除清理
# ---------------------------------------------------------------------------

func _group_g_profile_store() -> void:
	var store: CampaignProfileStore = ProfileStore.new()
	store.base_dir = TMP.path_join("saves")
	var story_path := store.story_progress_path("p1")
	_expect(story_path.ends_with(".story.json") and story_path.begins_with(store.base_dir), "G1 sidecar 路径=<stem>.story.json 同目录")
	_expect(store.story_progress_path("") == "", "G2 空 id 返回空路径")
	# 主档缺失但 sidecar 存在：delete_profile 按 identity 分支仍连带清理
	DirAccess.make_dir_recursive_absolute(store.base_dir)
	var file := FileAccess.open(story_path, FileAccess.WRITE)
	file.store_string('{"version": 1, "chapters": {"ch01": ["ch01_pre_battle"]}}')
	file.close()
	var res: Dictionary = store.delete_profile("p1")
	_expect(bool(res.get("ok", false)) and bool(res.get("deleted", false)), "G3 仅存 sidecar 也可删除（removed_any）")
	_expect(not FileAccess.file_exists(story_path), "G4 delete_profile 连带清理 story sidecar")


func _background_changes() -> void:
	var archive := ProjectSettings.globalize_path("res://../game-archive").simplify_path()
	var path := Loader.captions_path(Loader.DEFAULT_PROJECT_ID, "ch09_stele_of_ash_sea.json", archive)
	var chapter: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	chapter.scenes[1].lines[2]["transition"] = {"type": "fade_white", "duration_ms": 800}
	chapter.scenes[1].lines[4]["transition"] = {"type": "crossfade", "duration_ms": 400}
	var preview := preload("res://scripts/story/story_flow_preview_data.gd").new({
		"flow": {"nodes": [{"id": "truth", "kind": "scene"}], "edges": []},
		"chapters": [chapter], "backgrounds": _captions.get("backgrounds", {}),
	})
	var loaded := preview.dialogue("ch09_mid_truth")
	_expect(loaded.ok, "第九章换景数据加载")
	if not loaded.ok:
		return
	var scene: Dictionary = loaded.captions.scenes[0]
	var overlay := OverlayScript.new()
	root.add_child(overlay)
	overlay.play(loaded.captions, scene)
	var ruins := overlay._background.texture
	# 对照实际背景内容，避免素材重采样后旧分辨率失效。
	var expected := Image.load_from_file(loaded.captions.backgrounds["bg_ch09_altar_ruins_stele"])
	_expect(ruins != null and expected != null and ruins.get_image().get_data() == expected.get_data(), "首句显示祭坛遗址")
	overlay._on_action("dialogue.advance", {})
	_expect(overlay._background.texture == ruins, "无换景字段时沿用上一张背景")
	overlay._on_action("dialogue.advance", {})
	_expect(overlay._veil.visible and overlay._veil.color == Color.WHITE, "白场只覆盖背景")
	overlay._transition.custom_step(0.2)
	_expect(is_equal_approx(overlay._veil.modulate.a, 0.5), "800ms 白场的前 200ms 达到半透明")
	var altar := overlay._background.texture
	_expect(altar != null and altar != ruins, "回忆切换到纯白祭坛")
	overlay._on_action("dialogue.advance", {})
	_expect(not overlay._veil.visible and overlay._background.visible and overlay._transition == null, "快速推进结束白场")
	overlay._on_action("dialogue.advance", {})
	_expect(overlay._background.texture != altar and overlay._background.texture != null, "同一幕再次换回祭坛遗址")
	overlay._transition.custom_step(0.2)
	_expect(overlay._previous.texture == altar and is_equal_approx(overlay._background.modulate.a, 0.5), "交叉淡化中点")
	overlay._transition.custom_step(0.3)
	_expect(overlay._previous.texture == null and overlay._transition == null, "正常完成后释放旧图")
	for kind in ["slide_left", "slide_right", "fade_black"]:
		overlay._change_background(scene.lines[2].background, {"type": kind, "duration_ms": 600})
		overlay._transition.custom_step(0.15)
		if kind == "fade_black":
			_expect(overlay._veil.visible and overlay._veil.color == Color.BLACK, "黑场")
		else:
			var x := overlay._background.position.x
			_expect(x < 0 if kind == "slide_left" else x > 0, "滑入方向 " + kind)
			overlay._transition.custom_step(0.6)
			_expect(overlay._background.position == Vector2.ZERO, "滑入完成归位")
	overlay.stop()
	_expect(overlay._transition == null and not overlay._veil.visible, "跳过时清理动画")
	await process_frame


func _expression_changes() -> void:
	var overlay := OverlayScript.new()
	root.add_child(overlay)
	var lines := []
	for emotion in ["serious", "angry", "angry", "sad", "shock"]:
		lines.append({"speaker": "hero", "emotion": emotion, "text": emotion})
	lines.append({"speaker": "narrator", "text": "旁白"})
	overlay.play(_captions, {"lines": lines})
	var view = overlay._view
	var first := view._left.texture as AtlasTexture
	_expect(first != null and first.region == Rect2(0, 0, 512, 512), "表情图首格取代半身像")
	if first == null:
		overlay.stop()
		return
	view._portrait_fade.custom_step(0.2)
	overlay._on_action("dialogue.advance", {})
	var fade: Tween = view._portrait_fade
	fade.custom_step(0.05)
	_expect(view._left.texture == first and is_equal_approx(view._stage.modulate.a, 0.5), "旧表情渐隐")
	fade.custom_step(0.125)
	var angry := view._left.texture as AtlasTexture
	_expect(angry.atlas == first.atlas and angry.region == Rect2(1024, 512, 512, 512), "生气取第二行第三格")
	_expect(is_equal_approx(view._stage.modulate.a, 0.5), "新表情渐显")
	overlay._on_action("dialogue.advance", {})
	_expect(view._portrait_fade == fade, "连续相同表情不重启动画")
	fade.custom_step(0.2)
	overlay._on_action("dialogue.advance", {})
	view._portrait_fade.custom_step(0.04)
	overlay._on_action("dialogue.advance", {})
	view._portrait_fade.custom_step(0.4)
	_expect(view._left.texture.region == Rect2(0, 1024, 512, 512) and view._stage.modulate.a == 1.0, "快速切换后只显示最新表情")
	_expect(overlay._resolve_speaker_portrait(_captions.speakers.hero, "unknown") == first, "未知情绪回退首格")
	var fallback: Dictionary = _captions.speakers.hero.duplicate()
	fallback.erase("expression_sheet")
	_expect(overlay._resolve_speaker_portrait(fallback, "angry") != null, "无网格时回退半身像")
	overlay._on_action("dialogue.advance", {})
	view._portrait_fade.custom_step(0.2)
	_expect(view._left.texture == null and view._right.texture == null, "旁白清空表情")
	view._open_history()
	_expect(view.history_lines[0].avatar == first and view.history_lines[1].avatar == angry
		and view.history_lines.back().avatar == null, "历史保留发言时的表情，旁白不借用人物头像")
	_expect(view._history_text.get_parsed_text().contains("angry"), "头像旁保留台词")
	overlay.stop()
	await process_frame


# ---------------------------------------------------------------------------
# H. 全章节：都能载入、每一幕都有播放时机
# ---------------------------------------------------------------------------

func _group_h_all_chapters() -> void:
	var archive := ProjectSettings.globalize_path("res://../game-archive").simplify_path()
	var bindings: Dictionary = Bindings.load_bindings().get("bindings", {})
	_expect(bindings.size() == 20, "H1 除尾声外 20 章都有绑定（实际 %d）" % bindings.size())
	for key: String in bindings:
		var binding: Dictionary = bindings[key]
		var loaded := Loader.load_for_binding(binding, archive)
		_expect(bool(loaded.get("ok", false)), "H2 %s 载入（%s）" % [key, str(loaded.get("error", ""))])
		if not loaded.get("ok", false):
			continue
		var ids: Array = loaded.captions.scenes.map(func(scene: Dictionary) -> String: return scene.id)
		for scene_id: String in binding.trigger_overrides:
			_expect(ids.has(scene_id) and Captions.trigger_is_valid(binding.trigger_overrides[scene_id]), "H3 覆写有效 " + scene_id)
		for scene_id: String in binding.required_scenes:
			_expect(ids.has(scene_id), "H4 必播幕存在 " + scene_id)
		var picks: Array = []
		for scene: Dictionary in loaded.captions.scenes:
			_check_scene_sfx(scene)
			for choice: Dictionary in scene.get("choices", []):
				picks.append(choice.id)
		var scheduler = SchedulerScript.new()
		scheduler.setup(loaded.captions, binding.trigger_overrides, binding.required_scenes)
		scheduler.add_choices(picks)
		_drain(func() -> Dictionary: return scheduler.pre_battle_act())
		for turn_number in range(1, 9):
			_drain(func() -> Dictionary: return scheduler.act_for_boss_or_turn(turn_number))
		_drain(func() -> Dictionary: return scheduler.boss_engage_act(-1))
		_drain(func() -> Dictionary: return scheduler.boss_state_act(true, true))
		_drain(func() -> Dictionary: return scheduler.post_battle_act())
		for scene: Dictionary in loaded.captions.scenes:
			for choice: Dictionary in scene.get("choices", []):
				if ids.has(choice.next_scene):
					scheduler.scene_by_id(choice.next_scene)
		for scene_id: String in ids:
			_expect(scheduler.has_played(scene_id), "H5 %s 有播放时机" % scene_id)
	var epilogue := Loader.load_for_binding({"captions_file": "ch16_epilogue_endings.json"}, archive)
	_expect(bool(epilogue.get("ok", false)), "H6 尾声可解析")
	for scene: Dictionary in epilogue.get("captions", {}).get("scenes", []):
		_check_scene_sfx(scene)
	for bad: String in ["turn_x_start", "choice_", "camp_scene_0", "post_battle_nonsense"]:
		_expect(not Captions.trigger_is_valid(bad), "H7 仍拒绝 " + bad)


func _check_scene_sfx(scene: Dictionary) -> void:
	var sound := preload("res://scripts/story/story_sfx.gd").new()
	root.add_child(sound)
	for line: Dictionary in scene.lines:
		if line.has("sfx"):
			sound.play_cue(line.sfx, line.has("voice_ja"))
			_expect(sound.playing and sound.stream.get_length() > 0, scene.id + " 音效可播放 " + line.sfx)
			sound.stop()
	sound.free()


func _drain(next_scene: Callable) -> void:
	while not (next_scene.call() as Dictionary).is_empty():
		pass


# ---------------------------------------------------------------------------
# I. 抉择：跳过停在选项上、选定后接播分支、条件战后幕
# ---------------------------------------------------------------------------

func _group_i_choice_flow() -> void:
	var archive := ProjectSettings.globalize_path("res://../game-archive").simplify_path()
	var loaded := Loader.load_for_binding({"captions_file": "ch10_midnight_convoy.json"}, archive)
	if not loaded.get("ok", false):
		_expect(false, "I0 ch10 载入")
		return
	var flow = load("res://scripts/battle/battle_story_flow.gd").new()
	root.add_child(flow)
	var hud := CanvasLayer.new()
	root.add_child(hud)
	var mode: Array = [0]
	flow.setup_presentation(hud, func() -> int: return mode[0], func(value: int) -> void: mode[0] = value, 9)
	flow._captions = loaded.captions
	flow._scheduler = SchedulerScript.new(loaded.captions)
	flow._chapter_id = "ch10"
	flow.pre_battle_act()
	var overlay = flow.get_child(flow.get_child_count() - 1)
	overlay._on_action("dialogue.skip", {})
	var choices: Array = overlay._view.model.get("choices", [])
	_expect(choices.size() == 2, "I1 跳过停在两个选项上")
	overlay._on_action("dialogue.advance", {})
	_expect(not overlay._done, "I2 未选择不能推进")
	var view = overlay._view
	view.set_text_reveal(-1)
	await process_frame
	await process_frame
	var first: Button = view._choice_list.get_child(0)
	var second: Button = view._choice_list.get_child(1)
	_expect(first.has_focus(), "抉择弹窗默认聚焦第一项")
	_expect(first.get_global_rect().end.y <= second.get_global_rect().position.y
		and second.get_global_rect().end.y < view._text_scroll.get_global_rect().position.y,
		"抉择弹窗在对白上方纵向排列")
	second.pressed.emit()
	_expect(not view._choices.visible, "选择后收起弹窗")
	await process_frame
	var branch = flow.get_child(flow.get_child_count() - 1)
	_expect(str(branch._scene.get("id", "")) == "ch10_branch_intercept", "I3 接播所选分支")
	branch._on_action("dialogue.skip", {})
	await process_frame
	_expect(hud.visible and mode[0] == 0, "I4 HUD 与 mode 恢复")
	_expect(str(flow._scheduler.post_battle_act().get("id", "")) == "ch10_branch_intercept_post", "I5 条件战后幕")
	var other = SchedulerScript.new(loaded.captions)
	other.add_choices(["allow_convoy"])
	_expect(other.post_battle_act().is_empty(), "I6 另一分支不播截击战后幕")
	var path := TMP.path_join("choice.story.json")
	DirAccess.make_dir_recursive_absolute(TMP)
	Progress.save_choice(path, "ch10", "allow_convoy")
	Progress.save_seen(path, "ch10", "ch10_pre_choice")
	_expect(Progress.load_choices(path, "ch10") == ["allow_convoy"], "I7 抉择落盘且不被看过标记覆盖")
	DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(path + ".bak")
	flow.queue_free()
	hud.queue_free()


# ---------------------------------------------------------------------------
# P. 序章（ch00）：样章战役 ch01 首战三幕（顺序/断点/幂等/模式恢复/排除）
# ---------------------------------------------------------------------------

## CampaignSession 替身（battle_story_flow 只按 has_method 门控鸭子类型调用：
## story_seen_scenes / mark_story_scene_seen / list_levels），注入 root 供序章
## 判定读取；标记落在内存，验证幂等语义而非磁盘（磁盘侧组 C 已覆盖）。
class FakeCampaignSession:
	extends Node
	var seen: Dictionary = {}
	var levels: Array = []

	func story_seen_scenes(chapter_id: String) -> Array:
		return seen.get(chapter_id, [])

	func mark_story_scene_seen(chapter_id: String, scene_id: String) -> void:
		if not (seen.get(chapter_id, []) as Array).has(scene_id):
			if not seen.has(chapter_id):
				seen[chapter_id] = []
			(seen[chapter_id] as Array).append(scene_id)

	func list_levels() -> Array:
		return levels


func _group_p_prologue() -> void:
	var flow = load("res://scripts/battle/battle_story_flow.gd").new()
	var hud := CanvasLayer.new()
	root.add_child(hud)
	var mode: Array = [0]
	flow.setup_presentation(hud, func() -> int: return mode[0], func(value: int) -> void: mode[0] = value, 9)
	root.add_child(flow)
	# 契约环境里真实 CampaignSession autoload 在树（Panku 同批加载），同名为
	# 查找命中者；改走 _session_override 注入口把替身设为权威会话。
	var session := FakeCampaignSession.new()
	flow._session_override = session
	var _ids := func(scenes: Array) -> Array:
		return scenes.map(func(scene: Dictionary) -> String: return String(scene.get("id", "")))
	# P1 三幕按原序接 ch01 首战（未通关、未看 ch01、ch00 全未看的全新档案）。
	_expect(_ids.call(flow.prologue_scenes_for(SAMPLE_LEVEL_CH01)) == PROLOGUE_SCENE_IDS,
		"P1 序章三幕按原序接 ch01 首战（实际 %s）" % str(_ids.call(flow.prologue_scenes_for(SAMPLE_LEVEL_CH01))))
	# P2 断点续播：ch00 已看 ritual → 只播剩余两幕（中断能接剩余）。
	session.mark_story_scene_seen("ch00", PROLOGUE_SCENE_IDS[0])
	_expect(_ids.call(flow.prologue_scenes_for(SAMPLE_LEVEL_CH01)) == PROLOGUE_SCENE_IDS.slice(1),
		"P2 断点续播只播剩余两幕")
	session.mark_story_scene_seen("ch00", PROLOGUE_SCENE_IDS[1])
	session.mark_story_scene_seen("ch00", PROLOGUE_SCENE_IDS[2])
	_expect(flow.prologue_scenes_for(SAMPLE_LEVEL_CH01).is_empty(), "P2 ch00 全看后不播")
	# P3 播放链（重置为全新档案）：三幕逐个播、逐幕跳过；mode 与 HUD 精确恢复。
	session.seen = {}
	mode[0] = 3
	# 逐幕驱动（组 I 同款）：不 await 协程句柄，跳过一幕即 finished，
	# flow 续播下一幕；末幕跳过后数帧内恢复 mode/HUD 并收尾。
	flow.pre_battle_prologue(SAMPLE_LEVEL_CH01)
	var played: Array = []
	for _index: int in PROLOGUE_SCENE_IDS.size():
		await process_frame
		var overlay = flow.get_child(flow.get_child_count() - 1)
		played.append(String(overlay._scene.get("id", "")))
		var view = overlay._view
		_expect(overlay._background == null and not view._title.visible, "战场不创建背景、隐藏章节标题")
		_expect(not view._back.visible and view._skip.text == "退出对话" and view._skip.is_visible_in_tree(), "战场显示退出对话按钮")
		_expect(view._skip.get_global_rect().get_center().y > root.size.y * 0.5, "退出按钮位于地图下方")
		view._skip.pressed.emit()
		await process_frame
	for _settle: int in 4:
		await process_frame
	_expect(played == PROLOGUE_SCENE_IDS, "P3 三幕按序逐个播放（实际 %s）" % str(played))
	_expect(mode[0] == 3 and hud.visible, "P3 播后 mode 与 HUD 精确恢复")
	# P4 播放幂等：播完已看标记全写 → 再查为空（重打/崩溃续播语义）。
	_expect(flow.prologue_scenes_for(SAMPLE_LEVEL_CH01).is_empty(), "P4 播放后幂等（已看标记全写）")
	_expect((session.seen.get("ch00", []) as Array) == PROLOGUE_SCENE_IDS, "P4 ch00 标记按序落盘")
	# P5 排除项：非样章/恢复语境/ch02 次战/已通关/已看 ch01 开场的旧档。
	session.seen = {}
	_expect(flow.prologue_scenes_for(SAMPLE_LEVEL_CH02).is_empty(), "P5 ch02 次战关卡不接序章")
	_expect(flow.prologue_scenes_for("").is_empty(), "P5 空关卡 id（恢复/热重载语境不触发）")
	_expect(flow.prologue_scenes_for("00000000-0000-0000-0000-000000000000").is_empty(), "P5 未知 uuid 不触发")
	session.levels = [{"id": SAMPLE_LEVEL_CH01, "completed": true}]
	_expect(flow.prologue_scenes_for(SAMPLE_LEVEL_CH01).is_empty(), "P5 已通关旧档不重播序章")
	session.levels = []
	session.mark_story_scene_seen("ch01", "ch01_pre_battle")
	_expect(flow.prologue_scenes_for(SAMPLE_LEVEL_CH01).is_empty(), "P5 已看 ch01 开场的旧档不接序章")
	# P6 ch00 数据前提（序章直播路径不走调度器的前提是无抉择幕）。
	var archive := ProjectSettings.globalize_path("res://../game-archive").simplify_path()
	var loaded := Loader.load_for_binding({"captions_file": "ch00_prologue_ash_snow.json"}, archive)
	if bool(loaded.get("ok", false)):
		var scenes: Array = loaded.captions.scenes
		_expect(scenes.size() == 3, "P6 ch00 三幕结构")
		var has_choices := false
		for scene: Dictionary in scenes:
			has_choices = has_choices or not (scene.get("choices", []) as Array).is_empty()
		_expect(not has_choices, "P6 ch00 无抉择幕（_scheduler 置空的安全前提）")
	else:
		_expect(false, "P6 ch00 载入（%s）" % str(loaded.get("error", "")))
	session.free()
	flow.queue_free()
	hud.queue_free()


# ---------------------------------------------------------------------------
# T. 教学卡：章节判定 / tutorial_v1 标记幂等 / battle.gd 首看与 F1 重看门槛
# ---------------------------------------------------------------------------

func _group_t_tutorial() -> void:
	# T1 章节判定：绑定表 level_ids 反查（首战 ch01 / 次战 ch02 / 其余空）。
	var flow = load("res://scripts/battle/battle_story_flow.gd").new()
	root.add_child(flow)
	_expect(flow.tutorial_chapter_for_level(SAMPLE_LEVEL_CH01) == "ch01", "T1 首战关卡 → ch01")
	_expect(flow.tutorial_chapter_for_level(SAMPLE_LEVEL_CH02) == "ch02", "T1 次战关卡 → ch02")
	_expect(flow.tutorial_chapter_for_level("00000000-0000-0000-0000-000000000000") == "", "T1 非样章 → 空")
	_expect(flow.tutorial_chapter_for_level("") == "", "T1 空关卡 → 空（非战役局无行为）")
	flow.queue_free()
	# T2 首看标记幂等（StoryProgress 槽 tutorial_v1：CampaignSession 首看/跳过
	# 后写标记的同一通道；首战/次战各一次 = 各章值各写一次）。
	var path := TMP.path_join("tutorial.story.json")
	DirAccess.make_dir_recursive_absolute(TMP)
	Progress.save_seen(path, "tutorial_v1", "ch01")
	_expect(Progress.load_seen(path, "tutorial_v1") == ["ch01"], "T2 首看标记落盘（首战一次）")
	Progress.save_seen(path, "tutorial_v1", "ch01")
	_expect(Progress.load_seen(path, "tutorial_v1") == ["ch01"], "T2 标记幂等不重复")
	Progress.save_seen(path, "tutorial_v1", "ch02")
	_expect(Progress.load_seen(path, "tutorial_v1") == ["ch01", "ch02"], "T2 次战补写 ch02（各章各一次）")
	DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(path + ".bak")
	# T3 battle_startup.gd 首看/重看门槛（脚本实例离树驱动：new 后未入树，_ready 不
	# 触发，只考纯判定面；托管/弹层负例在实例上无注入面，由 F1 按键路由
	# 集成与人工验证覆盖）。
	var battle = load("res://scripts/scenes/battle.gd").new()
	var startup = battle._startup
	startup._tutorial_chapter = "ch01"
	_expect(startup._tutorial_opening_context_ok(), "T3 首看门槛默认放行（全新首战语境）")
	battle.set("_save_state", {"units": []})
	_expect(not startup._tutorial_opening_context_ok(), "T3 恢复局排除首看")
	battle.set("_save_state", {})
	battle.set("_prebuilt_started", true)
	_expect(not startup._tutorial_opening_context_ok(), "T3 热重载接管排除首看")
	battle.set("_prebuilt_started", false)
	var stub_overlay := CanvasLayer.new()
	startup._tutorial_overlay = stub_overlay
	_expect(not startup._tutorial_opening_context_ok(), "T3 卡已开排除首看（防叠开）")
	_expect(not startup._tutorial_replay_allowed(), "T3 卡已开排除重看（防叠开）")
	startup._tutorial_overlay = null
	_expect(startup._tutorial_replay_allowed(), "T3 重看门槛默认放行（IDLE/非托管/无弹层）")
	battle.set("mode", 3)
	_expect(not startup._tutorial_replay_allowed(), "T3 非 IDLE 拒绝重看")
	battle.set("mode", 0)
	startup._tutorial_chapter = ""
	_expect(not startup._tutorial_replay_allowed(), "T3 非样章局 F1 无行为")
	stub_overlay.free()
	battle.free()
	# T4 教学卡公开契约（battle_tutorial.gd 并行装配件维护，运行时 load）：
	# play 从头播、翻页推进、未知章节一次 finished 自释放、ESC 跳过一次
	# finished（battle.gd 首看/重看路径依赖这三条语义）。
	var tutorial_script := load("res://scripts/battle/battle_tutorial.gd") as GDScript
	if tutorial_script == null or not tutorial_script.can_instantiate():
		_expect(false, "T4 教学卡脚本可载入（并行装配件）")
		return
	var card = tutorial_script.new()
	root.add_child(card)
	card.play("ch01")
	_expect(card.get_page_index() == 0 and card.get_page_count() >= 1, "T4 卡从头播")
	card._go_next()
	card._go_next()
	_expect(card.get_page_index() == 2, "T4 翻页推进（实际 %d）" % card.get_page_index())
	var replay = tutorial_script.new()
	root.add_child(replay)
	replay.play("ch01")
	_expect(replay.get_page_index() == 0, "T4 重看=新实例从头播（F1 路径）")
	var card_done: Array = [0]
	card.finished.connect(func() -> void: card_done[0] += 1)
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	card._input(esc)
	for _i: int in 4:
		await process_frame
	_expect(card_done[0] == 1, "T4 ESC 跳过一次 finished（首看跳过路径）")
	_expect(not is_instance_valid(card), "T4 跳过后卡自释放")
	var other = tutorial_script.new()
	root.add_child(other)
	var other_done: Array = [0]
	other.finished.connect(func() -> void: other_done[0] += 1)
	other.play("nonsense-chapter")
	for _i: int in 4:
		await process_frame
	_expect(other_done[0] == 1, "T4 未知章节一次 finished（缺内容降级不挂死）")
	_expect(not is_instance_valid(other), "T4 未知章节卡自释放")
	replay.queue_free()

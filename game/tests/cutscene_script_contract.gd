## cutscene_script_contract.gd — 地图剧场脚本：解析/规范化、宽容降级、单位引用、台词展开，
## 以及真实数据回归（灰石关驿站地图的两个剧场 + ch02 captions 行引用）。纯逻辑，无场景。
extends SceneTree

const Workspace := preload("res://scripts/studio/workspace_scenes.gd")
const Cutscene := preload("res://scripts/story/cutscene_script.gd")
const Loader := preload("res://scripts/core/battlefield_loader.gd")
const Bindings := preload("res://scripts/story/story_bindings.gd")
const CaptionsLoader := preload("res://scripts/story/story_captions_loader.gd")
const ArchivePaths := preload("res://scripts/studio/archive_paths.gd")
const GREYSTONE := "projects/2d6d852c-42f8-4276-a3b7-5bcd6cf66f4a/maps/d4d35c80-4afa-4359-9e30-0d0f74e5cd88"

var _fails := 0


func _initialize() -> void:
	_check_parse()
	_check_degrade()
	_check_units()
	_check_say()
	_check_loader()
	_check_real_data()
	_check_story_stage()
	_check_story_maps()
	if _fails == 0:
		print("CUTSCENE_SCRIPT_CONTRACT_OK")
	quit(1 if _fails > 0 else 0)


func _check_parse() -> void:
	_check(Cutscene.parse(null).ok and Cutscene.parse(null).cutscenes.is_empty(), "缺省 cutscenes 视为空列表")
	_check(not Cutscene.parse({}).ok, "非数组整体拒绝")
	var parsed := Cutscene.parse([{
		"id": "a", "captions": {"chapter": "ch02", "scene": "s"}, "cast": {"hero": "@leader"},
		"steps": [
			{"op": "cinematic", "on": true},
			{"op": "camera", "focus": [3, 4]},
			{"op": "move", "actor": "hero", "to": "npc_noble", "async": true},
			{"op": "say", "line": 2},
			{"op": "follow", "actor": null},
			{"op": "wait", "seconds": 1},
			{"op": "join"},
		],
	}])
	_check(parsed.ok and parsed.warnings.is_empty(), "合法剧场无 warning")
	var cutscene: Dictionary = parsed.cutscenes[0]
	_check(cutscene.title == "a" and cutscene.trigger == "manual", "title 缺省取 id、trigger 缺省 manual")
	_check(cutscene.steps[1].focus == Vector2i(3, 4) and is_equal_approx(cutscene.steps[1].seconds, Cutscene.DEFAULT_CAMERA_SECONDS),
		"格子转 Vector2i、镜头时长补默认值")
	_check(cutscene.steps[2].to == "npc_noble" and cutscene.steps[2].async and not cutscene.steps[2].run, "move 目标可为演员、标志位补默认")
	_check(cutscene.steps[4].actor == "", "follow null 规范化为空串（停止跟随）")
	_check(Cutscene.find(parsed.cutscenes, "a") == cutscene and Cutscene.find(parsed.cutscenes, "b").is_empty(), "按 id 查剧场")


func _check_degrade() -> void:
	var parsed := Cutscene.parse([
		{"id": "ok", "steps": [
			{"op": "teleport"},
			{"op": "say", "line": 0},
			{"op": "say", "text": "无说话人"},
			{"op": "move", "actor": "a", "to": [-1, 0]},
			{"op": "wait", "seconds": 99},
			{"op": "say", "actor": "a", "text": "保留", "style": "shout"},
			{"op": "say", "actor": "a", "text": "保留"},
		]},
		{"id": "ok", "steps": []},
		{"id": "", "steps": []},
		{"id": "bad_trigger", "trigger": "on_exit", "steps": []},
		"oops",
	])
	_check(parsed.ok and parsed.cutscenes.size() == 1, "坏剧场丢弃、重复 id 只留首个")
	_check(parsed.cutscenes[0].steps.size() == 1 and parsed.cutscenes[0].steps[0].text == "保留", "坏步骤逐个丢弃")
	_check(parsed.warnings.size() == 10, "每个丢弃项一条 warning（实际 %d）" % parsed.warnings.size())


func _check_units() -> void:
	var units := [
		{"id": &"u_p_0", "name": "队长", "characterId": &"hero_c"},
		{"id": &"u_n_0", "name": "大娘", "assetId": &"npc_refugee"},
		{"id": &"u_n_1", "name": "妇人", "assetId": &"npc_refugee"},
		{"id": &"u_n_2", "name": "亡者", "assetId": &"npc_ghost", "isDead": true},
	]
	_check(Cutscene.match_unit(units, "npc_refugee").id == &"u_n_0", "assetId 取首个")
	_check(Cutscene.match_unit(units, "npc_refugee#1").id == &"u_n_1", "#n 取第 n 个")
	_check(Cutscene.match_unit(units, "npc_refugee#2").is_empty(), "#n 越界为空")
	_check(Cutscene.match_unit(units, "hero_c").id == &"u_p_0", "characterId 匹配")
	_check(Cutscene.match_unit(units, "妇人").id == &"u_n_1", "显示名兜底")
	_check(Cutscene.match_unit(units, "npc_ghost").is_empty(), "阵亡单位不参演")
	var cutscene := {"cast": {"hero": "@leader"}}
	_check(Cutscene.unit_ref(cutscene, "hero") == "@leader" and Cutscene.unit_ref(cutscene, "npc_x") == "npc_x", "cast 优先、否则原样")


func _check_say() -> void:
	var captions := {"speakers": {"narrator": {"name": ""}, "envoy": {"name": "[议员]"}, "hero": {"name": "[主角]"}},
		"scenes": [{"id": "s", "lines": [
			{"speaker": "narrator", "emotion": "neutral", "text": "旁白"},
			{"speaker": "envoy", "emotion": "angry", "text": "不准进城"},
			{"speaker": "hero", "emotion": "serious", "text": "我需要补给"},
		]}]}
	var cutscene := {"captions": {"chapter": "c", "scene": "s"}, "cast": {"envoy": "npc_noble"}}
	var narrator := Cutscene.expand_say(cutscene, {"line": 0, "actor": "", "style": ""}, captions)
	_check(narrator.style == "box" and narrator.actor_key == "" and narrator.text == "旁白", "旁白走对话框")
	var envoy := Cutscene.expand_say(cutscene, {"line": 1, "actor": "", "style": ""}, captions)
	_check(envoy.style == "bubble" and envoy.actor_key == "envoy" and envoy.emotion == "angry" and envoy.speaker_name == "[议员]",
		"cast 里的说话人走气泡")
	var uncast := Cutscene.expand_say(cutscene, {"line": 2, "actor": "", "style": ""}, captions)
	_check(uncast.style == "box" and uncast.speaker_name == "洛伊德", "未入 cast 的说话人降级对话框")
	var forced := Cutscene.expand_say(cutscene, {"line": 1, "actor": "", "style": "box"}, captions)
	_check(forced.style == "box" and forced.actor_key == "envoy", "显式 style 优先")
	_check(Cutscene.expand_say(cutscene, {"line": 9, "actor": "", "style": ""}, captions).is_empty(), "行号越界返回空")
	_check(Cutscene.expand_say(cutscene, {"line": 0, "actor": "", "style": ""}, {}).is_empty(), "captions 缺失返回空")
	var text := Cutscene.expand_say({}, {"text": "你好", "actor": "a", "style": ""}, {})
	_check(text.style == "bubble" and text.text == "你好", "纯文本台词")


func _check_story_stage() -> void:
	var parsed := Cutscene.parse([{"id": "a", "trigger": "story", "captions": {"chapter": "ch", "scene": "s"}, "steps": [
		{"op": "place", "actor": "a", "to": [2, 3]}, {"op": "place", "actor": "a", "to": null},
		{"op": "weather", "mode": "snow"}, {"op": "weather", "mode": "fog"},
		{"op": "weather", "mode": "sandstorm", "level": 5.0},
		{"op": "weather", "mode": "snow", "level": 2}, {"op": "weather", "mode": "rain", "level": 4.0},
		{"op": "weather", "mode": "clear", "level": 3}, {"op": "weather", "mode": "fog", "level": 1.5},
		{"op": "place", "actor": "a", "to": "b"}, {"op": "weather", "mode": "storm"}]}])
	_check(parsed.ok and parsed.cutscenes[0].trigger == "story" and parsed.warnings.size() == 4, "章回触发合法，错误的落位、天气及等级逐条警告")
	var steps: Array = parsed.cutscenes[0].steps
	_check(steps.size() == 7 and steps[0].to == Vector2i(2, 3) and steps[1].to == null
		and steps[2].mode == "snow" and steps[3].mode == "fog" and not steps[3].has("level")
		and steps[4].mode == "sandstorm" and steps[4].get("level") is int and steps[4].level == 5
		and steps[5].mode == "snow" and steps[5].get("level") == 2
		and steps[6].mode == "rain" and steps[6].get("level") is int and steps[6].level == 4, "出场、退场及可选天气等级")
	var said := Cutscene.expand_say(parsed.cutscenes[0], {"text": "你好", "actor": "a", "style": ""}, {})
	_check(said.style == "box" and said.line == -1, "章回剧场的台词默认走底部对话框")


## 序章及主线独立舞台：每幕台词从头到尾恰好说一遍，演员都在地图上。
func _check_story_maps() -> void:
	var root := ArchivePaths.data_root().path_join("projects/%s" % ArchivePaths.BUILTIN_PROJECT_ID)
	var scenes := {}
	for file in ["ch00_prologue_ash_snow", "ch01_silver_tear_beacon",
			"ch02_merchant_and_mercenary", "ch03_white_reinforcements", "ch06_valley_fortress"]:
		for scene: Dictionary in JSON.parse_string(FileAccess.get_file_as_string(root.path_join("story/captions/%s.json" % file))).scenes:
			scenes[scene.id] = scene
	var emotes := []
	var played: Array[String] = []
	for suffix in ["00", "01", "02", "03", "06"]:
		var id := "1f6a0c52-7b0e-4d0a-9c1e-5a3d00c0a1" + str(suffix)
		var folder := root.path_join("maps").path_join(id)
		var document := Workspace.read_document(folder)
		var parsed := Cutscene.parse(document.cutscenes)
		_check(parsed.ok and parsed.warnings.is_empty(), "舞台剧场无 warning（%s）" % str(parsed.warnings))
		var loaded := Loader.load_battlefield_inline(document)
		_check(loaded.ok, "舞台地图加载：%s" % loaded.get("error", ""))
		if not loaded.ok:
			continue
		var units: Array = loaded.chapter.playerUnits + loaded.chapter.npcUnits
		for cutscene: Dictionary in loaded.chapter.cutscenes:
			played.append(cutscene.captions.scene)
			if cutscene.captions.scene == "ch00_prologue_ritual":
				var oath: Array = cutscene.steps.filter(func(step): return step.op == "say" and step.line == 2)
				if not oath.is_empty():
					var line := Cutscene.expand_say(cutscene, oath[0], {"scenes": scenes.values()})
					_check(line.actor_key == "former_hierarch" and line.get("gesture") == "raise_staff", "前代圣座宣誓时举杖")
			if cutscene.captions.scene == "ch00_prologue_fracture":
				var disguised := Cutscene.match_unit(units, cutscene.cast.elf_chieftain)
				var cleric := Cutscene.match_unit(units, cutscene.cast.cleric1)
				_check(not disguised.is_empty() and disguised.get("assetId") == cleric.get("assetId"), "族长与内圈司祭穿着相同")
				var procession: Array = cutscene.steps.filter(func(step): return step.op == "move")
				_check(procession.map(func(step): return step.actor) == ["cleric1", "elf_chieftain", "cleric2"]
					and procession.all(func(step): return step.async and not step.run), "族长随队前行，守卫不迎战")
				_check(scenes.ch00_prologue_fracture.lines.all(func(line): return line.speaker == "narrator"), "夺卷前没有暴露身份的对峙台词")
			for step in cutscene.steps:
				if step.has("emote") and cutscene.captions.scene.begins_with("ch00"):
					var said := Cutscene.expand_say(cutscene, step, {"scenes": scenes.values()})
					emotes.append([said.actor_key, said.emote])
			var lines: Array = cutscene.steps.filter(func(step): return step.op == "say").map(func(step): return int(step.line))
			_check(lines == range(scenes[cutscene.captions.scene].lines.size()), "%s 台词完整且顺序一致" % cutscene.id)
			for key: String in cutscene.cast:
				var ref: String = cutscene.cast[key]
				_check(ref == Cutscene.LEADER_REF or not Cutscene.match_unit(units, ref).is_empty(), "%s 的 %s 在地图上" % [cutscene.id, key])
	_check(emotes == [["young_priest", "alert"],
		["young_priest", "silence"], ["young_hierarch", "question"]], "序章表情绑定说话人")
	_check(played == ["ch00_prologue_ritual", "ch00_prologue_fracture", "ch00_prologue_parting", "ch01_pre_battle",
		"ch02_pre_hire_allies", "ch03_ranch_whistle", "ch06_mid_thief_defects", "ch06_mid_vault_breach"], "开场和入队各幕已绑定舞台")


func _check_loader() -> void:
	var base := {"mapType": "scene", "rows": ["...", "..."], "playerUnits": [{"class": "swordsman", "x": 0, "y": 0}]}
	var plain := Loader.load_battlefield_inline(base.duplicate(true))
	_check(plain.ok and not plain.chapter.has("cutscenes"), "无剧场的地图 chapter 不变（不进确定性快照）")
	var with := base.duplicate(true)
	with.cutscenes = [{"id": "x", "steps": [{"op": "wait", "seconds": 0}]}]
	with.cutscene_captions = {"ch": {}}
	var loaded := Loader.load_battlefield_inline(with)
	_check(loaded.ok and loaded.chapter.cutscenes.size() == 1 and loaded.chapter.cutscene_captions.has("ch"), "loader 规范化透传")
	var bad := base.duplicate(true)
	bad.cutscenes = {"id": "x"}
	_check(not Loader.load_battlefield_inline(bad).ok, "cutscenes 非数组拒绝地图")


## 真实数据：灰石关驿站地图（game-archive 工作区）→ loader → 剧场全部合法；
## 剧场 1 引用的 ch02 captions 行都存在，cast 角色都在地图上。
func _check_real_data() -> void:
	var root := ArchivePaths.data_root()
	var info_path := root.path_join(GREYSTONE).path_join("info.json")
	if not FileAccess.file_exists(info_path):
		_check(false, "找不到灰石关驿站地图：%s" % info_path)
		return
	var document := Workspace.read_document(info_path.get_base_dir())
	var raw := Cutscene.parse(document.get("cutscenes"))
	_check(raw.ok and raw.warnings.is_empty() and raw.cutscenes.size() == 2, "真实剧场无 warning（%s）" % str(raw.warnings))
	var loaded := Loader.load_battlefield_inline(document)
	_check(loaded.ok, "真实地图加载：%s" % loaded.get("error", ""))
	if not loaded.ok:
		return
	var units: Array = loaded.chapter.playerUnits + loaded.chapter.npcUnits
	var binding: Dictionary = Bindings.load_bindings().bindings.get("ch02", {})
	var captions_loaded := CaptionsLoader.load_for_binding(binding)
	_check(captions_loaded.ok, "ch02 captions 可加载：%s" % captions_loaded.get("error", ""))
	for cutscene: Dictionary in loaded.chapter.cutscenes:
		for key: String in cutscene.cast:
			var ref: String = cutscene.cast[key]
			_check(ref == Cutscene.LEADER_REF or not Cutscene.match_unit(units, ref).is_empty(), "%s 的 cast %s=%s 在地图上" % [cutscene.id, key, ref])
		for step: Dictionary in cutscene.steps:
			if step.op == "say" and captions_loaded.ok:
				var said := Cutscene.expand_say(cutscene, step, captions_loaded.captions)
				_check(not said.is_empty() and not String(said.text).is_empty(), "%s 台词可展开：%s" % [cutscene.id, str(step)])


func _check(condition: bool, message: String) -> void:
	if not condition:
		_fails += 1
		push_error("[cutscene_script] " + message)

## story_captions.gd — 章回剧情 captions（幕/lines 格式）解析与校验。
##
## 数据源：game-archive 项目 story/captions/<file>.json（网页工作台 story 编辑器
## 产出；ch01_silver_tear_beacon.json 即第一章「银泪烽烟」四幕对话）。与战前
## graph 对话（studio_dialogue.gd，nodes 图格式）是两种并行格式，互不复用。
##
## 解析严格、呈现容错：结构/字段错误返回 {ok:false,error}（上层禁用剧情演出并
## 记日志，不阻断战斗）；side/color 等纯表现字段非法时降级（center/无色）而不
## 拒绝整份文件。角色称谓与 {character_id} 在展示时解析。
class_name StoryCaptions
extends RefCounted

const CharacterNames := preload("res://scripts/story/character_names.gd")

## 支持的触发器语法见 FIXED_TRIGGERS / NUMBERED_TRIGGERS（另有 choice_<选项id>）。
## 解析只认语法；何时播放由 StoryActScheduler 决定，没有对应战斗事件的触发器
## 靠绑定表 trigger_overrides 指定时机。
const BACKGROUND_TRANSITIONS := ["crossfade", "fade_black", "fade_white", "slide_left", "slide_right"]

const TRIGGER_PRE_BATTLE := "pre_battle"
const TRIGGER_POST_BATTLE := "post_battle"
const TRIGGER_TURN_PREFIX := "turn_"
const TRIGGER_TURN_SUFFIX := "_start"
const TRIGGER_BOSS_PREFIX := "boss_engage_or_turn_"

const FIXED_TRIGGERS: Array[String] = [
	"pre_battle", "pre_battle_prep", "pre_battle_clash", "mid_event", "mid_battle_cutscene",
	"boss_engage", "boss_defeated", "boss_hp_below_50",
	"vault_engage", "palace_stairs_engage", "visit_post_station",
	"post_battle", "post_battle_night", "post_battle_choice", "camp_night",
	"post_battle_intercept_convoy", "post_battle_route_a", "post_battle_route_b",
	"branch_execute", "branch_spare",
]
## [前缀, 后缀]，中间必须是 >=1 的整数。
const NUMBERED_TRIGGERS := [
	["turn_", "_start"], ["turn_", "_or_reach_cage"], ["turn_", "_or_crisis"],
	["reach_altar_or_turn_", ""], ["boss_engage_or_turn_", ""],
	["interlude_after_turn_", ""], ["camp_scene_", ""], ["ending_", ""],
]
const CHOICE_PREFIX := "choice_"
const SIDES: Array[String] = ["left", "right", "center"]
const EMOTION_MAX_LEN := 32


## JSON 文本 -> {ok, error, captions}。captions 结构：
## {chapter_id, chapter_title, stage_name, speakers:{key:{name,title,side,portrait,expression_sheet,color(Color|null)}},
##  scenes:[{id,title,trigger,location,bgm,choices?:[{id,label,next_scene}],lines:[{speaker,emotion,text,text_ja?,voice_ja?,voice_ja_parts?,voice_slot?,sfx?,background?,transition?:{type,duration_ms}}]}]}
static func parse_text(json_text: String) -> Dictionary:
	if json_text.strip_edges().is_empty():
		return {"ok": false, "error": "captions 文本为空"}
	var json := JSON.new()
	if json.parse(json_text) != OK:
		return {"ok": false, "error": "JSON 解析失败（行 %d）" % json.get_error_line()}
	if not json.data is Dictionary:
		return {"ok": false, "error": "captions 根节点不是对象"}
	return parse_document(json.data)


## 已解析的 Dictionary -> 规范化结构（同上返回形状）。
static func parse_document(raw: Variant) -> Dictionary:
	if not raw is Dictionary:
		return {"ok": false, "error": "captions 根节点不是对象"}
	var doc: Dictionary = raw
	var chapter_id := str(doc.get("chapter_id", "")).strip_edges()
	if chapter_id.is_empty():
		return {"ok": false, "error": "chapter_id 为空"}
	var chapter_title := str(doc.get("chapter_title", ""))
	var speakers_result := _parse_speakers(doc.get("speakers", null))
	if not speakers_result.get("ok", false):
		return speakers_result
	var scenes_result := _parse_scenes(doc.get("scenes", null), speakers_result["speakers"])
	if not scenes_result.get("ok", false):
		return scenes_result
	var captions := {
		"chapter_id": chapter_id,
		"chapter_title": chapter_title,
		"stage_name": str(doc.get("stage_name", "")),
		"speakers": speakers_result["speakers"],
		"scenes": scenes_result["scenes"],
	}
	return {"ok": true, "error": "", "captions": captions}


## 选募角色缺席时保留幕和行号，换人说话的行不沿用原配音。见 story/fallbacks。
const RECRUIT_LINES := {
	"ch07_mid_capture": ["黑市窃贼", "thief", "adjutant", "蜡封铜管是真的，但口令得他自己开口。"],
	"ch09_post_battle": ["烬民狂战士", "berserker", "ash_mother", "谁想再弄出一片烬海，烬民跟他拼命。"],
	"ch10_pre_choice": ["黑市窃贼", "thief", "pegasus", "他愿交出苍脊山脉的军情图，条件是今夜放行黑松峡谷的帝国车队。",
		"我摸进峡谷看了，后十二辆车里全是帝国兵。车辙直奔青石边镇，那里没有守军！"],
	"ch10_branch_intercept": ["黑市窃贼", "thief", "mercenary", "暗哨清干净了，蓬布底下果然是兵。"],
	"ch12b_mid_brother": ["年轻圣裁骑士", "young_inquisitor", "priest", "……我也曾信过那些话。先把伤员送出去吧。"],
	"ch14b_pre_battle": ["烬民狂战士", "berserker", "shield_vet", "帝国想拿卷轴当救世主？先过我们这关。"],
	"ch15a_pre_battle": ["烬民狂战士", "berserker", "pegasus", "灰潮到圣城脚下了，给死掉的人一个交代。"],
}


static func for_party(scene: Dictionary, members: Array, surrendered := false) -> Dictionary:
	var rule: Array = RECRUIT_LINES.get(scene.id, [])
	var capture: bool = scene.id == "ch07_mid_capture" and surrendered
	if not capture and (rule.is_empty() or rule[0] in members):
		return scene
	var result := scene.duplicate()
	result.lines = scene.lines.duplicate()
	var next := 3
	for i in result.lines.size():
		var line: Dictionary = result.lines[i]
		if capture and i == 0 and line.speaker == "narrator":
			result.lines[i] = {speaker = "narrator", text = "帝国降将把重剑横放在泥地上，抬手示意身后的士兵放下武器。"}
		elif rule[0] not in members and line.speaker == rule[1] and next < rule.size():
			result.lines[i] = {speaker = rule[2], text = rule[next]}
			next += 1
		else:
			continue
		for key in ["background", "transition"]:
			if line.has(key):
				result.lines[i][key] = line[key]
	return result


## 兼容旧称谓与姓名占位符，空名不显示名牌。
static func speaker_display_name(speaker: Dictionary) -> String:
	return CharacterNames.display(str(speaker.get("name", "")).strip_edges())


## 十六进制颜色 -> Color；空/非法返回 null（呈现层降级为默认色，不拒绝）。
static func color_from_hex(hex: Variant) -> Variant:
	var text := str(hex).strip_edges()
	if text.is_empty():
		return null
	if text.length() == 6:
		text = "#" + text
	if not text.begins_with("#") or text.length() != 7:
		return null
	for i in range(1, 7):
		if not text[i].is_valid_hex_number():
			return null
	return Color.html(text)


static func _parse_speakers(raw: Variant) -> Dictionary:
	if not raw is Dictionary or (raw as Dictionary).is_empty():
		return {"ok": false, "error": "speakers 不是非空对象"}
	var speakers: Dictionary = {}
	for key: Variant in (raw as Dictionary).keys():
		var speaker_key := str(key)
		var entry: Variant = (raw as Dictionary)[key]
		if not entry is Dictionary:
			return {"ok": false, "error": "speakers.%s 不是对象" % speaker_key}
		var record: Dictionary = entry
		var side := str(record.get("side", "center"))
		if not SIDES.has(side):
			# 纯表现字段：非法 side 降级为 center（居中无立绘），不拒绝整份文件。
			side = "center"
		var color_value: Variant = record.get("color", null)
		var color: Variant = color_from_hex(color_value) if color_value != null else null
		speakers[speaker_key] = {
			"name": str(record.get("name", "")),
			"title": str(record.get("title", "")),
			"side": side,
			"portrait": str(record.get("portrait", "")),
			"expression_sheet": str(record.get("expression_sheet", "")).strip_edges(),
			"color": color,
		}
	return {"ok": true, "error": "", "speakers": speakers}


static func _parse_scenes(raw: Variant, speakers: Dictionary) -> Dictionary:
	if not raw is Array or (raw as Array).is_empty():
		return {"ok": false, "error": "scenes 不是非空数组"}
	var scenes: Array = []
	var seen_ids: Dictionary = {}
	for index: int in range((raw as Array).size()):
		var value: Variant = (raw as Array)[index]
		if not value is Dictionary:
			return {"ok": false, "error": "scenes[%d] 不是对象" % index}
		var scene: Dictionary = value
		var scene_id := str(scene.get("id", "")).strip_edges()
		if scene_id.is_empty():
			return {"ok": false, "error": "scenes[%d].id 为空" % index}
		if seen_ids.has(scene_id):
			return {"ok": false, "error": "scenes 幕 id 重复：%s" % scene_id}
		seen_ids[scene_id] = true
		var trigger := str(scene.get("trigger", "")).strip_edges()
		if not trigger_is_valid(trigger):
			return {"ok": false, "error": "scenes[%d]（%s）触发器非法：%s" % [index, scene_id, trigger]}
		var lines_result := _parse_lines(scene.get("lines", null), speakers, scene_id)
		if not lines_result.get("ok", false):
			return lines_result
		var parsed_scene := {
			"id": scene_id,
			"title": str(scene.get("title", "")),
			"trigger": trigger,
			"location": str(scene.get("location", "")),
			"bgm": str(scene.get("bgm", "")),
			"lines": lines_result["lines"],
		}
		var choices: Array = []
		if scene.get("choices") is Array:
			for option: Variant in scene["choices"]:
				if not option is Dictionary or str(option.get("id", "")).strip_edges().is_empty():
					return {"ok": false, "error": "幕 %s 的 choices 缺少 id" % scene_id}
				var next: Variant = option.get("next_scene")
				var choice := {
					"id": str(option["id"]).strip_edges(),
					"label": str(option.get("label", option["id"])),
					"next_scene": next if next is String else "",
				}
				var reply: Variant = option.get("reply_lines", option.get("response_lines"))
				if reply != null:
					var response := _parse_lines(reply, speakers, scene_id)
					if not response.ok:
						return response
					choice.reply = response.lines
				choices.append(choice)
		if not choices.is_empty():
			parsed_scene["choices"] = choices
		scenes.append(parsed_scene)
	return {"ok": true, "error": "", "scenes": scenes}


static func _parse_lines(raw: Variant, speakers: Dictionary, scene_id: String) -> Dictionary:
	if not raw is Array or (raw as Array).is_empty():
		return {"ok": false, "error": "幕 %s 的 lines 不是非空数组" % scene_id}
	var lines: Array = []
	for index: int in range((raw as Array).size()):
		var value: Variant = (raw as Array)[index]
		if not value is Dictionary:
			return {"ok": false, "error": "幕 %s lines[%d] 不是对象" % [scene_id, index]}
		var line: Dictionary = value
		var speaker := str(line.get("speaker", "")).strip_edges()
		if speaker.is_empty():
			return {"ok": false, "error": "幕 %s lines[%d].speaker 为空" % [scene_id, index]}
		if not speakers.has(speaker):
			return {"ok": false, "error": "幕 %s lines[%d].speaker 未在 speakers 中声明：%s" % [scene_id, index, speaker]}
		var text := str(line.get("text", ""))
		if text.strip_edges().is_empty():
			return {"ok": false, "error": "幕 %s lines[%d].text 为空" % [scene_id, index]}
		var emotion := str(line.get("emotion", "neutral"))
		if emotion.length() > EMOTION_MAX_LEN:
			# 表现字段：超长情绪名截断，不拒绝（未知情绪使用默认表情）。
			emotion = emotion.substr(0, EMOTION_MAX_LEN)
		var parsed := {"speaker": speaker, "emotion": emotion, "text": CharacterNames.template(text)}
		for field in ["text_ja", "voice_ja", "sfx"]:
			var field_value: Variant = line.get(field)
			if field_value is String and not field_value.strip_edges().is_empty():
				parsed[field] = field_value.strip_edges()
		var parts: Variant = line.get("voice_ja_parts")
		if parts is Array and not parts.is_empty():
			parsed["voice_ja_parts"] = parts
		var slot: Variant = line.get("voice_slot")
		if slot is String and not slot.strip_edges().is_empty():
			parsed["voice_slot"] = slot.strip_edges()
		var background: Variant = line.get("background")
		if background is String and not background.strip_edges().is_empty():
			parsed["background"] = background.strip_edges()
			var effect: Variant = line.get("transition")
			if effect is Dictionary and effect.get("type") in BACKGROUND_TRANSITIONS:
				var ms: Variant = effect.get("duration_ms", 600)
				if (ms is int or ms is float) and ms >= 100 and ms <= 5000:
					parsed["transition"] = {"type": effect.type, "duration_ms": int(ms)}
		lines.append(parsed)
	return {"ok": true, "error": "", "lines": lines}


## 触发器语法校验：固定名 + 带回合号/序号的名字 + choice_<选项id>。
static func trigger_is_valid(trigger: String) -> bool:
	if FIXED_TRIGGERS.has(trigger):
		return true
	if trigger.begins_with(CHOICE_PREFIX):
		return trigger.length() > CHOICE_PREFIX.length()
	for pattern: Array in NUMBERED_TRIGGERS:
		if _number_between(trigger, pattern[0], pattern[1]) >= 1:
			return true
	return false


static func _number_between(text: String, prefix: String, suffix: String) -> int:
	if not (text.begins_with(prefix) and text.ends_with(suffix)):
		return -1
	var middle := text.substr(prefix.length(), text.length() - prefix.length() - suffix.length())
	return int(middle) if middle.is_valid_int() else -1


## 触发器对应的回合号（该回合开始时可播）；与回合无关返回 -1。
static func trigger_fire_turn(trigger: String) -> int:
	for pattern: Array in [["turn_", "_start"], ["turn_", "_or_reach_cage"], ["turn_", "_or_crisis"], ["reach_altar_or_turn_", ""]]:
		var number := _number_between(trigger, pattern[0], pattern[1])
		if number >= 1:
			return number
	var after := _number_between(trigger, "interlude_after_turn_", "")
	return after + 1 if after >= 1 else -1


## turn_<N>_start -> N；非该语法返回 -1。
static func trigger_turn_number(trigger: String) -> int:
	if not (trigger.begins_with(TRIGGER_TURN_PREFIX) and trigger.ends_with(TRIGGER_TURN_SUFFIX)):
		return -1
	var middle := trigger.substr(
		TRIGGER_TURN_PREFIX.length(),
		trigger.length() - TRIGGER_TURN_PREFIX.length() - TRIGGER_TURN_SUFFIX.length())
	if not middle.is_valid_int():
		return -1
	return int(middle)


## boss_engage_or_turn_<N> -> N；非该语法返回 -1。
static func trigger_boss_turn_number(trigger: String) -> int:
	if not trigger.begins_with(TRIGGER_BOSS_PREFIX):
		return -1
	var suffix := trigger.substr(TRIGGER_BOSS_PREFIX.length())
	if not suffix.is_valid_int():
		return -1
	return int(suffix)

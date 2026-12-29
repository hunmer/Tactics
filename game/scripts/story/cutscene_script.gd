## cutscene_script.gd — 地图剧场（cutscene）脚本：解析、校验与台词展开（纯逻辑）。
##
## 数据源：地图文档顶层可选字段 `cutscenes`（game-archive 地图编辑器「剧场」面板
## 编写，battlefield_loader 透传为 chapter.cutscenes）。一张地图可挂多个剧场：
##   { id, title?, trigger?: "manual"|"on_enter"|"story", captions?: {chapter, scene},
##     cast?: {角色键: 单位引用}, steps: [ {op, ...} ] }
## trigger=story：章回流程播到 captions 指定的幕时，在这张地图上演出（台词默认走底部对话框）。
## 单位引用：`@leader`（场景主角）或 assetId / characterId / 显示名，可带 `#n`
## 取第 n 个同名单位（0 起）。步骤里的 actor 先查 cast 键，查不到按单位引用处理。
## 台词不在这里重写：say.line 引用 captions 幕的第 N 行（story/captions 仍是唯一
## 文本来源），speaker 经 cast 找到演员；旁白或无演员的行降级为对话框。
## 与 game-archive/shared/cutscene.mjs 是同一契约的两端实现（改字段两边同步）：
## Web 端严格（保存即拒绝），本端宽容（坏步骤丢弃并记 warning，不阻断场景）。
## 纯表现数据：不参与地形/素材确定性快照与任何随机种子。
extends RefCounted

const CharacterNames := preload("res://scripts/story/character_names.gd")

const OPS: Array[String] = ["cinematic", "camera", "follow", "move", "face", "say", "wait", "join", "place", "weather"]
const TRIGGERS: Array[String] = ["manual", "on_enter", "story"]
const WEATHERS: Array[String] = ["clear", "rain", "snow", "fog", "sandstorm"]
const LEVELED_WEATHERS: Array[String] = ["rain", "snow", "fog", "sandstorm"]
const DEFAULT_WEATHER_LEVEL := 3
const STYLES: Array[String] = ["bubble", "box"]
const LEADER_REF := "@leader"
const NARRATOR := "narrator"
const MAX_CUTSCENES := 64
const MAX_STEPS := 500
const MAX_TEXT := 400
const MAX_REF := 64
const MAX_SECONDS := 30.0
const DEFAULT_CAMERA_SECONDS := 0.6


## 地图文档的 cutscenes 原值 → {ok, error, cutscenes: Array, warnings: Array}。
## 缺省（null）视为空列表；非数组整体拒绝（ok=false）；单个剧场或步骤非法则
## 丢弃并记 warning。返回的剧场均已规范化（步骤字段补默认值、cell 转 Vector2i）。
static func parse(raw: Variant) -> Dictionary:
	var result := {"ok": true, "error": "", "cutscenes": [], "warnings": []}
	if raw == null:
		return result
	if not raw is Array:
		return {"ok": false, "error": "\"cutscenes\" 必须是数组", "cutscenes": [], "warnings": []}
	var seen := {}
	for index in mini((raw as Array).size(), MAX_CUTSCENES):
		var parsed := parse_cutscene((raw as Array)[index])
		var label := "cutscenes[%d]" % index
		if not parsed.ok:
			result.warnings.append("%s：%s" % [label, parsed.error])
			continue
		var cutscene: Dictionary = parsed.cutscene
		if seen.has(cutscene.id):
			result.warnings.append("%s：剧场 id 重复 \"%s\"" % [label, cutscene.id])
			continue
		seen[cutscene.id] = true
		for warning: String in parsed.warnings:
			result.warnings.append("%s（%s）：%s" % [label, cutscene.id, warning])
		result.cutscenes.append(cutscene)
	if (raw as Array).size() > MAX_CUTSCENES:
		result.warnings.append("剧场超过 %d 个，其余已忽略" % MAX_CUTSCENES)
	return result


## 单个剧场 → {ok, error, cutscene, warnings}。
static func parse_cutscene(raw: Variant) -> Dictionary:
	if not raw is Dictionary:
		return _fail("剧场必须是对象")
	var source: Dictionary = raw
	var id := _text(source.get("id"))
	if id.is_empty() or id.length() > 128:
		return _fail("id 必须是 1..128 字的字符串")
	var trigger := _text(source.get("trigger", "manual"))
	if not TRIGGERS.has(trigger):
		return _fail("trigger 只支持 %s" % "/".join(TRIGGERS))
	var cutscene := {"id": id, "title": _text(source.get("title", id)), "trigger": trigger,
		"captions": {}, "cast": {}, "steps": []}
	if cutscene.title.is_empty():
		cutscene.title = id
	var captions: Variant = source.get("captions")
	if captions != null:
		if not captions is Dictionary or _text(captions.get("chapter")).is_empty() or _text(captions.get("scene")).is_empty():
			return _fail("captions 必须是 {chapter, scene}")
		cutscene.captions = {"chapter": _text(captions.chapter), "scene": _text(captions.scene)}
	var cast: Variant = source.get("cast")
	if cast != null:
		if not cast is Dictionary:
			return _fail("cast 必须是对象（角色键 → 单位引用）")
		for key: Variant in cast:
			if not _valid_ref(key) or not _valid_ref(cast[key]):
				return _fail("cast 的键与值必须是 1..%d 字的字符串" % MAX_REF)
			cutscene.cast[String(key)] = String(cast[key])
	var steps: Variant = source.get("steps")
	if not steps is Array:
		return _fail("steps 必须是数组")
	var warnings: Array = []
	for index in mini((steps as Array).size(), MAX_STEPS):
		var step := parse_step((steps as Array)[index], not cutscene.captions.is_empty())
		if step.has("error"):
			warnings.append("steps[%d] 已跳过：%s" % [index, step.error])
		else:
			cutscene.steps.append(step)
	if (steps as Array).size() > MAX_STEPS:
		warnings.append("步骤超过 %d 个，其余已忽略" % MAX_STEPS)
	return {"ok": true, "error": "", "cutscene": cutscene, "warnings": warnings}


## 单步 → 规范化 dict；非法时返回 {error}。has_captions 决定 say.line 是否可用。
static func parse_step(raw: Variant, has_captions := false) -> Dictionary:
	if not raw is Dictionary:
		return {"error": "步骤必须是对象"}
	var source: Dictionary = raw
	var op := _text(source.get("op"))
	if not OPS.has(op):
		return {"error": "未知 op \"%s\"（可用: %s）" % [op, "/".join(OPS)]}
	var step := {"op": op}
	match op:
		"cinematic":
			if not source.get("on") is bool:
				return {"error": "cinematic.on 必须是布尔值"}
			step.on = source.on
		"camera":
			var focus: Variant = _target(source.get("focus"))
			if focus == null:
				return {"error": "camera.focus 必须是演员引用或 [x, y]"}
			step.focus = focus
			var seconds := _seconds(source.get("seconds", DEFAULT_CAMERA_SECONDS))
			if seconds < 0.0:
				return {"error": "camera.seconds 必须是 0..%d 的数值" % int(MAX_SECONDS)}
			step.seconds = seconds
		"follow":
			var target: Variant = source.get("actor")
			if target != null and not _valid_ref(target):
				return {"error": "follow.actor 必须是演员引用或 null（停止跟随）"}
			step.actor = String(target) if target != null else ""
		"move":
			if not _valid_ref(source.get("actor")):
				return {"error": "move.actor 必须是演员引用"}
			var to: Variant = _target(source.get("to"))
			if to == null:
				return {"error": "move.to 必须是 [x, y] 或演员引用（走到其身旁）"}
			for flag in ["async", "run"]:
				if source.has(flag) and not source[flag] is bool:
					return {"error": "move.%s 必须是布尔值" % flag}
			step.merge({"actor": String(source.actor), "to": to,
				"async": bool(source.get("async", false)), "run": bool(source.get("run", false))})
		"face":
			if not _valid_ref(source.get("actor")):
				return {"error": "face.actor 必须是演员引用"}
			var to: Variant = _target(source.get("to"))
			if to == null:
				return {"error": "face.to 必须是演员引用或 [x, y]"}
			step.merge({"actor": String(source.actor), "to": to})
		"say":
			var has_line := source.has("line")
			var has_text := source.has("text")
			if has_line == has_text:
				return {"error": "say 需要 line（captions 行号）或 text 二选一"}
			if has_line:
				if not has_captions:
					return {"error": "say.line 需要剧场声明 captions"}
				if not _is_int(source.line) or int(source.line) < 0:
					return {"error": "say.line 必须是 >= 0 的整数"}
				step.line = int(source.line)
			else:
				var text := _text(source.text)
				if text.is_empty() or text.length() > MAX_TEXT:
					return {"error": "say.text 必须是 1..%d 字" % MAX_TEXT}
				step.text = text
			if source.has("actor") and not _valid_ref(source.actor):
				return {"error": "say.actor 必须是演员引用"}
			if not has_line and not source.has("actor"):
				return {"error": "say.text 需要 actor（说话人）"}
			step.actor = String(source.get("actor", ""))
			var style := _text(source.get("style", ""))
			if not style.is_empty() and not STYLES.has(style):
				return {"error": "say.style 只支持 bubble/box"}
			step.style = style
			if source.has("gesture"):
				if source.gesture != "raise_staff":
					return {"error": "say.gesture 只支持 raise_staff"}
				step.gesture = source.gesture
			if source.has("emote"):
				if not source.emote in ["alert", "question", "silence", "anger"]:
					return {"error": "say.emote 只支持 alert/question/silence/anger"}
				step.emote = source.emote
		"wait":
			var seconds := _seconds(source.get("seconds"))
			if seconds < 0.0:
				return {"error": "wait.seconds 必须是 0..%d 的数值" % int(MAX_SECONDS)}
			step.seconds = seconds
		"place":
			if not _valid_ref(source.get("actor")):
				return {"error": "place.actor 必须是演员引用"}
			var to: Variant = _target(source.get("to"))
			if source.get("to") != null and not to is Vector2i:
				return {"error": "place.to 必须是 [x, y] 或 null（退场）"}
			step.merge({"actor": String(source.actor), "to": to})
		"weather":
			var mode := _text(source.get("mode"))
			if not WEATHERS.has(mode):
				return {"error": "weather.mode 只支持 %s" % "/".join(WEATHERS)}
			step.mode = mode
			if source.has("level"):
				if not valid_weather_level(mode, source.level):
					return {"error": "weather.level 仅用于 %s，必须是 1..5 的整数" % "/".join(LEVELED_WEATHERS)}
				step.level = int(source.level)
	return step


static func valid_weather_level(mode: String, level: Variant) -> bool:
	return mode in LEVELED_WEATHERS and _is_int(level) and level >= 1 and level <= 5


## 按 id 查剧场；找不到返回 {}。
static func find(cutscenes: Array, id: String) -> Dictionary:
	for cutscene: Dictionary in cutscenes:
		if cutscene.id == id:
			return cutscene
	return {}


## 演员键 → 单位引用（cast 优先，否则原样当单位引用）。
static func unit_ref(cutscene: Dictionary, actor_key: String) -> String:
	return String(cutscene.get("cast", {}).get(actor_key, actor_key))


## say 步骤展开为可播放台词：
## {actor_key, speaker_key, speaker（captions 说话人条目，可空）, speaker_name, text, emotion, style,
## line（captions 行号，自写台词为 -1）}。
## captions 为 StoryCaptions 解析产物（可空）；line 越界或幕不存在返回 {}。
## 未显式给 style 时：有演员 → bubble，旁白/无演员或 story 剧场 → box。actor 写 "narrator" 即
## 自写旁白（text 台词、无说话人名）。
static func expand_say(cutscene: Dictionary, step: Dictionary, captions: Dictionary) -> Dictionary:
	var said := {"actor_key": String(step.get("actor", "")), "speaker_key": "", "speaker": {}, "speaker_name": "",
		"text": String(step.get("text", "")), "emotion": "neutral", "style": String(step.get("style", "")), "line": int(step.get("line", -1))}
	if step.has("gesture"):
		said.gesture = step.gesture
	if step.has("emote"):
		said.emote = step.emote
	if said.actor_key == NARRATOR:
		said.actor_key = ""
		said.speaker_key = NARRATOR
	if step.has("line"):
		var scene := scene_of(cutscene, captions)
		var lines: Array = scene.get("lines", [])
		var index := int(step.line)
		if index < 0 or index >= lines.size():
			return {}
		var line: Dictionary = lines[index]
		said.speaker_key = String(line.get("speaker", ""))
		said.text = String(line.get("text", ""))
		said.emotion = String(line.get("emotion", "neutral"))
		if said.actor_key.is_empty() and said.speaker_key != NARRATOR and cutscene.get("cast", {}).has(said.speaker_key):
			said.actor_key = said.speaker_key
		var speaker: Dictionary = captions.get("speakers", {}).get(said.speaker_key, {})
		said.speaker = speaker
		said.speaker_name = CharacterNames.display(String(speaker.get("name", "")))
	said.text = CharacterNames.expand(said.text)
	if said.style.is_empty():
		said.style = "box" if said.actor_key.is_empty() or cutscene.get("trigger") == "story" else "bubble"
	return said


## 剧场引用的 captions 幕（StoryCaptions 解析产物里按 scene id 查）；无则 {}。
static func scene_of(cutscene: Dictionary, captions: Dictionary) -> Dictionary:
	var scene_id := String(cutscene.get("captions", {}).get("scene", ""))
	if scene_id.is_empty():
		return {}
	for scene: Variant in captions.get("scenes", []):
		if scene is Dictionary and String(scene.get("id", "")) == scene_id:
			return scene
	return {}


## 单位引用解析：在 units（unit dict 数组）里找 `@leader` 以外的引用。
## 匹配顺序 assetId → characterId → name；`#n` 取第 n 个命中（0 起）。找不到返回 {}。
static func match_unit(units: Array, ref: String) -> Dictionary:
	var key := ref
	var nth := 0
	var hash := ref.rfind("#")
	if hash > 0 and ref.substr(hash + 1).is_valid_int():
		key = ref.substr(0, hash)
		nth = int(ref.substr(hash + 1))
	for field in [&"assetId", &"characterId", &"name"]:
		var hits := units.filter(func(unit: Dictionary) -> bool:
			return not bool(unit.get(&"isDead", false)) and String(unit.get(field, "")) == key)
		if hits.size() > nth:
			return hits[nth]
	return {}


static func _target(raw: Variant) -> Variant:
	if _valid_ref(raw):
		return String(raw)
	if raw is Array and raw.size() == 2 and _is_int(raw[0]) and _is_int(raw[1]) and int(raw[0]) >= 0 and int(raw[1]) >= 0:
		return Vector2i(int(raw[0]), int(raw[1]))
	return null


static func _seconds(raw: Variant) -> float:
	if not (raw is int or raw is float):
		return -1.0
	var value := float(raw)
	return value if is_finite(value) and value >= 0.0 and value <= MAX_SECONDS else -1.0


static func _is_int(raw: Variant) -> bool:
	return raw is int or (raw is float and is_finite(raw) and floorf(raw) == raw)


static func _valid_ref(raw: Variant) -> bool:
	return raw is String and not (raw as String).strip_edges().is_empty() and (raw as String).length() <= MAX_REF


static func _text(raw: Variant) -> String:
	return (raw as String).strip_edges() if raw is String else ""


static func _fail(message: String) -> Dictionary:
	return {"ok": false, "error": message, "cutscene": {}, "warnings": []}

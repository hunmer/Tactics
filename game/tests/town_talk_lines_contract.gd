## town_talk_lines_contract.gd — 居民交谈台词：固定组配对的 .talk 组轮播、回落招呼语、气泡不播 .talk
extends SceneTree

const Residents = preload("res://scripts/scenes/town_residents.gd")
const Bubbles = preload("res://scripts/scenes/town_bubbles.gd")

var failed := false


func _initialize() -> void:
	_run()
	quit(1 if failed else 0)


func _check(ok: bool, label: String) -> void:
	if not ok:
		failed = true
		printerr(label)


func _run() -> void:
	var chapter := {"id": "fr_test", "user_assets": {"npc_villager": {"profile": {"dialogues": [
		{"id": "fr_test.widow", "name": "气泡", "conditions": [{"type": "map", "value": "fr_test"}],
			"messages": [{"senderId": "", "text": "气泡台词"}]},
		{"id": "fr_test.widow.talk", "name": "交谈", "conditions": [{"type": "map", "value": "fr_test"}],
			"messages": [{"senderId": "", "text": "第一句"}, {"senderId": "npc_guard", "text": "别人说的"},
				{"senderId": "", "text": "  "}, {"senderId": "", "text": "第二句"}]},
	]}}}}
	var widow := {"id": "u_n0", "assetId": "npc_villager", "dialogueId": "fr_test.widow"}
	_check(Residents.talk_line(chapter, widow, 0) == "第一句", "首次交谈播 .talk 组第一句")
	_check(Residents.talk_line(chapter, widow, 1) == "第二句", "跳过他人与空白台词后轮到第二句")
	_check(Residents.talk_line(chapter, widow, 2) == "第一句", "台词按交谈次数循环")
	var plain := {"id": "u_n1", "assetId": "npc_villager"}
	_check(Residents.talk_line(chapter, plain, 0) == Residents.GREETINGS["npc_villager"], "无固定组回落素材招呼语")
	var broken := {"id": "u_n2", "assetId": "npc_villager", "dialogueId": "fr_test.missing"}
	_check(Residents.talk_line(chapter, broken, 0) == Residents.GREETINGS["npc_villager"], "缺 .talk 组回落招呼语")
	_check(Residents.talk_line({"user_assets": "坏数据"}, widow, 0) == Residents.GREETINGS["npc_villager"], "素材快照异常时不报错")
	_check(Residents.talk_line({}, {"assetId": "npc_unknown", "dialogueId": "x"}, 0) == "队长，路上小心。", "未知素材用通用招呼")
	# 气泡：未固定组时按条件随机，.talk 组不进候选。
	var bubbles := Bubbles.new()
	bubbles._assets = chapter.user_assets
	bubbles._map_id = "fr_test"
	for i in 12:
		var group: Dictionary = bubbles._select_group(plain)
		_check(str(group.get("id", "")) == "fr_test.widow", "气泡候选排除 .talk 组")
	_check(str(bubbles._select_group(widow).get("id", "")) == "fr_test.widow", "固定组仍播自身")
	bubbles.free()

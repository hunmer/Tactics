## 仅在展示层解析。角色称谓仍用于地图、存档、羁绊和素材匹配。
extends RefCounted

const CATALOG := preload("res://config/character_names.json")

static var _labels := {}


static func display(value: String, language := "zh") -> String:
	if _labels.is_empty():
		for id in CATALOG.data:
			var entry: Dictionary = CATALOG.data[id]
			for key in [entry.role, "[" + entry.role + "]", "{" + id + "}"]:
				_labels[key] = entry
	return _labels.get(value, {}).get(language, value)


## 旧章节保留原稿，读入时把角色标记统一成 {character_id}。
static func template(text: String) -> String:
	if "[" in text:
		for id in CATALOG.data:
			text = text.replace("[" + CATALOG.data[id].role + "]", "{" + id + "}")
	return text


static func expand(text: String, language := "zh") -> String:
	text = template(text)
	if not "{" in text:
		return text
	for id in CATALOG.data:
		var entry: Dictionary = CATALOG.data[id]
		var label: String = entry.get(language, entry.zh)
		text = text.replace("{" + id + "}", label)
	return text

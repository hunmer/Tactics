## scene_portals.gd — 场景地图出入口（地图文档顶层 "portals"）的解析。
##
## 每个入口：{ id, label, x, y, to: { map, x, y } }。x/y 是本图门口格，to.map 是目标地图
## 文档的 id（如 "in_moonbay_tavern"），to.x/to.y 是到达后主角站立的格子。
## 与 game-archive/shared/portal.mjs 同一契约；Web 端严格，这里宽容：坏条目丢弃并给出
## warning，不阻断地图加载。入口只在 mapType="scene" 时生效，不参与战斗与确定性哈希。
extends RefCounted

const MAX_PORTALS := 32
const MAX_ID := 128
const MAX_LABEL := 32
const KEYS: Array[String] = ["id", "label", "x", "y", "to"]
const TARGET_KEYS: Array[String] = ["map", "x", "y"]


## → { ok, error, warnings, portals: [{ id, label, cell: Vector2i, map, arrival: Vector2i }] }
static func parse(raw: Variant, width: int, height: int) -> Dictionary:
	if not raw is Array:
		return {"ok": false, "error": "\"portals\" 必须是数组", "warnings": [], "portals": []}
	var warnings: Array[String] = []
	var portals: Array = []
	var ids := {}
	var cells := {}
	for i in (raw as Array).size():
		if portals.size() >= MAX_PORTALS:
			warnings.append("出入口最多 %d 个，其余忽略" % MAX_PORTALS)
			break
		var entry: Variant = raw[i]
		var problem := _problem(entry, width, height)
		if problem.is_empty() and ids.has(entry.id):
			problem = "id 重复"
		var cell := Vector2i(int(entry.x), int(entry.y)) if problem.is_empty() else Vector2i.ZERO
		if problem.is_empty() and cells.has(cell):
			problem = "与其他出入口同格"
		if not problem.is_empty():
			warnings.append("portals[%d] 已忽略：%s" % [i, problem])
			continue
		ids[entry.id] = true
		cells[cell] = true
		portals.append({
			"id": String(entry.id), "label": String(entry.label).strip_edges(), "cell": cell,
			"map": String(entry.to.map), "arrival": Vector2i(int(entry.to.x), int(entry.to.y)),
		})
	return {"ok": true, "error": "", "warnings": warnings, "portals": portals}


static func _problem(entry: Variant, width: int, height: int) -> String:
	if not entry is Dictionary:
		return "必须是对象"
	if entry.keys().any(func(key): return key not in KEYS):
		return "含未知字段"
	if not _is_text(entry.get("id"), MAX_ID):
		return "id 必须是 1..%d 字的字符串" % MAX_ID
	if not _is_text(entry.get("label"), MAX_LABEL):
		return "label 必须是 1..%d 字的字符串" % MAX_LABEL
	if not _is_index(entry.get("x")) or not _is_index(entry.get("y")) or entry.x >= width or entry.y >= height:
		return "x/y 必须是地图内的格子"
	var to: Variant = entry.get("to")
	if not to is Dictionary or to.keys().any(func(key): return key not in TARGET_KEYS):
		return "to 必须是 { map, x, y }"
	if not _is_text(to.get("map"), MAX_ID):
		return "to.map 必须是目标地图 id"
	if not _is_index(to.get("x")) or not _is_index(to.get("y")):
		return "to.x/to.y 必须是非负整数"
	return ""


static func _is_text(value: Variant, limit: int) -> bool:
	return value is String and not value.strip_edges().is_empty() and value.length() <= limit


static func _is_index(value: Variant) -> bool:
	return typeof(value) in [TYPE_INT, TYPE_FLOAT] and value == floorf(value) and value >= 0

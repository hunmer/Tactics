## 技能星盘只读展示，分支层数仅表示位置。
extends SrpgView

const STATES := {"unlocked": "已学会", "available": "可学习", "locked": "未解锁"}

var _layout: Control
var _graph: SrpgSkillGraph
var _details: PixelVBox
var _branches := {}


func _init() -> void:
	super._init()
	screen_id = "skilltree"
	_layout = preload("res://ui/layouts/skilltree.tscn").instantiate()
	add_child(_layout)
	_graph = _layout.get_node("%SkillGraph")
	_details = _layout.get_node("%Details")
	_touch_size(_layout.get_node("%Frame2"), 0, 400)
	_touch_labels(_details)
	var back := _layout.get_node("%BackButton") as Button
	back.pressed.connect(func() -> void: emit_action("skilltree.back", {"unit_id": str(model.get("unit_id", ""))}))
	_graph.node_selected.connect(_on_node_selected)


func _rebuild() -> void:
	var preview := bool(model.get("placeholder", false))
	var counts := {}
	var learned := 0
	var first := ""
	var selected := str(model.get("selected_node_id", ""))
	var found := false
	for node: Dictionary in model.get("nodes", []):
		var id := str(node.get("id", ""))
		found = found or id == selected
		if node.get("kind") == "skill" and node.get("state") == "unlocked":
			learned += 1
			var branch := str(node.get("branch", ""))
			counts[branch] = int(counts.get(branch, 0)) + 1
			if first.is_empty():
				first = id
	_branches.clear()
	var summaries: Array[String] = []
	for branch: Dictionary in model.get("branches", []):
		_branches[branch.id] = branch.label
		# 星盘从左至右对应角度从大到小。
		summaries.push_front("%s  %d" % [branch.label, counts.get(branch.id, 0)])
	_layout.get_node("%BranchSummary").text = "　　 ".join(summaries) if not summaries.is_empty() else "技能分支"
	_layout.get_node("%Guide").text = "分支示意 · 连线仅表示分类，选择节点查看详情" if preview else "选择节点查看详情"
	_layout.get_node("%Points").text = "星盘已学  %d" % learned if preview else "可用技能点  %s" % model.get("points", "—")
	_layout.get_node("%Unit").text = str(model.get("unit_name", model.get("unit_id", "未选择")))
	if preview and not found:
		selected = first if not first.is_empty() else "root"
	_graph.set_model(model.merged({"selected_node_id": selected}, true))
	_rebuild_details()


func _on_node_selected(node_id: String) -> void:
	emit_action("skilltree.select", {"node_id": node_id, "unit_id": str(model.get("unit_id", ""))})
	# 独立预览没有战役控制器回填选中项。
	if _graph.selected_node_id != node_id:
		_graph.set_model(model.merged({"selected_node_id": node_id}, true))
		_rebuild_details()
	if is_visible_in_tree() and get_viewport().gui_get_focus_owner() == null:
		var button := _graph.get_node_or_null("SkillNode_" + node_id) as Button
		if button:
			button.grab_focus()


func _rebuild_details() -> void:
	var node := {}
	for entry: Dictionary in _graph.nodes:
		if entry.get("id") == _graph.selected_node_id:
			node = entry
			break
	_details.get_parent().scroll_vertical = 0
	var slot := bool(node.get("placeholder", false))
	var state := str(node.get("state", "locked"))
	var root: bool = node.get("kind") == "root"
	var branch := str(_branches.get(node.get("branch", ""), ""))
	_details.get_node("Halo/Art").texture = SrpgSkillGraph.node_texture(node) if not node.is_empty() else null
	_details.get_node("SkillTitle").text = "预留位置" if slot else str(node.get("name", "选择技能"))
	var status := _details.get_node("SkillState") as Label
	status.visible = not node.is_empty()
	status.text = "角色" if root else "暂未开放" if slot else STATES.get(state, "未解锁")
	status.theme_type_variation = {"unlocked": &"SrpgGreen", "available": &"SrpgBlue"}.get(state, &"SrpgMuted")
	var position := _details.get_node("Branch") as Label
	position.visible = not branch.is_empty()
	position.text = "%s分支 · 第 %d 层" % [branch, node.get("tier", 1)]
	var cost := _details.get_node("Cost") as Label
	cost.visible = node.has("mp_cost") or (node.get("cost", 0) > 0 and not model.get("placeholder", false))
	cost.text = "消耗  %d MP" % node.mp_cost if node.has("mp_cost") else "学习消耗  %d 技能点" % node.get("cost", 0)
	var cooldown := _details.get_node("Cooldown") as Label
	cooldown.visible = node.has("cooldown")
	cooldown.text = "冷却  %d 回合" % node.cooldown if node.get("cooldown", 0) > 0 else "无冷却"
	var reach: Array = node.get("range", [])
	var distance := _details.get_node("Range") as Label
	distance.visible = reach.size() == 2
	if distance.visible:
		distance.text = "射程  %d–%d 格" % reach if reach[0] != reach[1] else "射程  %d 格" % reach[0]
	_details.get_node("Description").text = "此处仅展示分支位置，暂不支持学习技能。" if slot else str(node.get("description", "选择节点查看说明"))

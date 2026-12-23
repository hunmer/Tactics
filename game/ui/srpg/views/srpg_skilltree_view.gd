## srpg_skilltree_view.gd — 技能星盘与节点详情；首发只读查看已学技能，不提供解锁/重置
extends SrpgView

const Ui = preload("res://ui/srpg/srpg_ui.gd")

var _points: Label
var _unit: Label
var _graph: SrpgSkillGraph
var _details: PixelVBox


func _init() -> void:
	super._init()
	screen_id = "skilltree"
	var layout := preload("res://ui/layouts/skilltree.tscn").instantiate()
	add_child(layout)
	_unit = layout.get_node("%Unit")
	_points = layout.get_node("%Points")
	_graph = layout.get_node("%SkillGraph")
	_details = layout.get_node("%Details")
	var back := layout.get_node("%BackButton") as Button
	back.pressed.connect(func() -> void: emit_action("skilltree.back", {"unit_id": str(model.get("unit_id", ""))}))
	_graph.node_selected.connect(_on_node_selected)


func _rebuild() -> void:
	_points.text = "可用技能点 %s" % str(model.get("points", "—"))
	_unit.text = "单位 · %s" % str(model.get("unit_name", model.get("unit_id", "未选择")))
	_graph.set_model(model)
	_rebuild_details()


func _selected_node() -> Dictionary:
	var selected_id := str(model.get("selected_node_id", ""))
	for value: Variant in model.get("nodes", []):
		if value is Dictionary and str(value.get("id", "")) == selected_id:
			return value
	return {}


func _on_node_selected(node_id: String) -> void:
	model["selected_node_id"] = node_id
	emit_action("skilltree.select", {"node_id": node_id, "unit_id": str(model.get("unit_id", ""))})
	_graph.set_model(model)
	_rebuild_details()


func _rebuild_details() -> void:
	Ui.clear_children(_details)
	var node := _selected_node()
	if node.is_empty():
		_details.add_child(Ui.placeholder(str(model.get("placeholder_notice", "选择星盘节点\n三态由成长系统提供"))))
		return
	var node_id := str(node.get("id", ""))
	_details.add_child(Ui.label(str(node.get("name", node_id)), ComponentThemeScript.SRPG_TITLE, true))
	_details.add_child(Ui.label("状态 · %s" % str(node.get("state", "locked")), ComponentThemeScript.SRPG_BLUE))
	_details.add_child(Ui.label("消耗 · %s 技能点" % str(node.get("cost", "—")), ComponentThemeScript.SRPG_GOLD))
	_details.add_child(Ui.divider())
	_details.add_child(Ui.label(str(node.get("description", "暂无节点说明")), ComponentThemeScript.SRPG_TEXT, true))
	_details.add_child(Ui.spacer())

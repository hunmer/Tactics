## srpg_results_view.gd — 胜利/失败权威结果展示；UI 不生成奖励、成长或持久化状态
extends SrpgView

const Ui = preload("res://ui/srpg/srpg_ui.gd")

var _layout: Control


func _init() -> void:
	super._init()
	screen_id = "results"
	_layout = preload("res://ui/layouts/results.tscn").instantiate()
	add_child(_layout)
	_layout.get_node("%RetryButton").pressed.connect(func() -> void:
		emit_action("results.retry", {"level_id": str(model.get("level_id", ""))}))
	_layout.get_node("%ContinueButton").pressed.connect(func() -> void:
		emit_action("results.continue", {"level_id": str(model.get("level_id", ""))}))


func _rebuild() -> void:
	var reward_list := _layout.get_node("%Rewards") as VBoxContainer
	var growth_list := _layout.get_node("%Growth") as VBoxContainer
	Ui.clear_children(reward_list)
	Ui.clear_children(growth_list)
	var outcome := str(model.get("outcome", "unknown"))
	var defeat := outcome in ["defeat", "lose", "failure"]
	_layout.get_node("%PanelBorder").theme_type_variation = ComponentThemeScript.SRPG_PANEL_RED if defeat else ComponentThemeScript.SRPG_PANEL
	_layout.get_node("%ResultTitle").text = str(model.get("title", "战斗结束"))
	_layout.get_node("%Summary").text = str(model.get("summary", model.get("placeholder_notice", "等待战斗结算结果")))
	_layout.get_node("%Persistence").text = "结果状态 · %s · %s" % [outcome, "已持久化" if bool(model.get("persisted", false)) else "未确认持久化"]
	_layout.get_node("%RetryButton").disabled = not bool(model.get("can_retry", false))
	_layout.get_node("%ContinueButton").disabled = not bool(model.get("can_continue", false))
	var rewards: Array = model.get("rewards", [])
	if rewards.is_empty():
		reward_list.add_child(Ui.placeholder("无奖励数据"))
	for value: Variant in rewards:
		if value is Dictionary:
			var label := str(value.get("label", value.get("name", value.get("kind", "奖励"))))
			if value.has("amount"):
				label += " ×%s" % str(value["amount"])
			elif value.has("count"):
				label += " ×%s" % str(value["count"])
			reward_list.add_child(Ui.label(label, ComponentThemeScript.SRPG_TEXT))
		else:
			reward_list.add_child(Ui.label(str(value), ComponentThemeScript.SRPG_TEXT))
	var gains: Array = model.get("unit_gains", [])
	if gains.is_empty():
		growth_list.add_child(Ui.placeholder("无成长数据"))
	for value: Variant in gains:
		if not value is Dictionary:
			continue
		var gain: Dictionary = value
		var line := "%s · Lv.%s → Lv.%s" % [str(gain.get("name", gain.get("id", "单位"))), str(gain.get("level_before", "—")), str(gain.get("level_after", "—"))]
		growth_list.add_child(Ui.label(line, ComponentThemeScript.SRPG_BLUE if bool(gain.get("level_up", false)) else ComponentThemeScript.SRPG_TEXT))
		growth_list.add_child(Ui.label(str(gain.get("stat_deltas_text", gain.get("stat_deltas", ""))), ComponentThemeScript.SRPG_CAPTION, true))

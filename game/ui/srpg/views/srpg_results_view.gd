## srpg_results_view.gd — 胜利/失败权威结果展示；UI 不生成奖励、成长或持久化状态
extends SrpgView

const Rows = preload("res://ui/srpg/srpg_result_rows.gd")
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
	_layout.get_node("%ResultBanner").show_outcome(outcome)
	_layout.get_node("%ResultsScroll").scroll_vertical = 0
	var title := _layout.get_node("%ResultTitle") as Label
	title.text = str(model.get("title", ""))
	title.visible = not title.text.is_empty() and title.text not in ["胜利", "失败", "战斗结束"]
	title.tooltip_text = title.text
	_layout.get_node("%Summary").text = str(model.get("summary", model.get("placeholder_notice", "等待战斗结算结果")))
	var saved := _layout.get_node("%Persistence") as Label
	saved.visible = model.has("persisted")
	saved.text = "进度已保存" if model.get("persisted", false) else "进度尚未保存"
	saved.theme_type_variation = ComponentThemeScript.SRPG_CAPTION if model.get("persisted", false) else ComponentThemeScript.SRPG_RED
	if outcome in ["win", "victory"] and model.has("gold_before") and model.has("gold_after"):
		saved.text = "资金  %d G → %d G    ·    %s" % [model.gold_before, model.gold_after, saved.text]
	_layout.get_node("%RetryButton").disabled = not bool(model.get("can_retry", false))
	_layout.get_node("%ContinueButton").disabled = not bool(model.get("can_continue", false))
	for entry in model.get("rewards", []):
		if entry is Dictionary:
			reward_list.add_child(Rows.reward(entry))
		else:
			reward_list.add_child(Ui.label(str(entry), ComponentThemeScript.SRPG_TEXT, true))
	for entry in model.get("unit_gains", []):
		if entry is Dictionary:
			growth_list.add_child(Rows.growth(entry))
	reward_list.visible = reward_list.get_child_count() > 0
	growth_list.visible = growth_list.get_child_count() > 0
	_layout.get_node("%RewardsHeading").visible = reward_list.visible
	_layout.get_node("%Divider01").visible = reward_list.visible
	_layout.get_node("%GrowthHeading").visible = growth_list.visible
	_layout.get_node("%Divider07").visible = growth_list.visible

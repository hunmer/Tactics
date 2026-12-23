## scripts/scenes/campaign_hub.gd — 冒险 Hub 屏（只读四数据 + 保存/出征入口）
##
## 四数据：金币、随身物品、角色队伍、关卡进度。胜利/失败/撤退后回到本屏
## 时用 get_last_result 弹一次结算（并 clear_last_result，防重复入账展示）；
## 胜利文案含 level_ups 升级行，角色行 unit_label 带 EXP 当前/阈值。
## 所有按钮走 UIFactory + PixelButton 语义变体；布局只用六薄容器。
extends Control

const UIThemeScript = preload("res://scripts/ui/ui_theme.gd")
const UIFactoryScript = preload("res://scripts/ui/ui_factory.gd")
const ComponentThemeScript = preload("res://ui/theme/component_theme.gd")
const CampaignFormatScript = preload("res://scripts/scenes/campaign_format.gd")
const EquipmentPanelScript = preload("res://scripts/scenes/campaign_equipment.gd")

var _main: Control
var _profile_title: Label
var _gold_label: Label
var _gold_value: Label
var _progress_label: Label
var _progress_fill: Range
var _roster_list: VBoxContainer
var _inventory_list: VBoxContainer
var _save_btn: Button
var _continue_btn: Button
var _map_btn: Button
var _shop_btn: Button
var _switch_btn: Button
var _gold_caption: Label


func setup(main_ref: Control) -> void:
	_main = main_ref


func _ready() -> void:
	_build()
	visible = false


func _build() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var layout := preload("res://ui/layouts/campaign_hub.tscn").instantiate()
	add_child(layout)
	_profile_title = layout.get_node("%ProfileTitle")
	_gold_label = layout.get_node("%GoldLabel")
	_roster_list = layout.get_node("%RosterList")
	_inventory_list = layout.get_node("%InventoryList")
	_gold_value = layout.get_node("%GoldValue")
	_gold_caption = layout.get_node("%GoldCaption")
	_progress_label = layout.get_node("%ProgressLabel")
	_progress_fill = layout.get_node("%ProgressFill")
	_save_btn = layout.get_node("%SaveNowBtn")
	_continue_btn = layout.get_node("%ContinueLastBtn")
	_map_btn = layout.get_node("%MapBtn")
	_shop_btn = layout.get_node("%ShopBtn")
	_switch_btn = layout.get_node("%SwitchProfileBtn")
	_save_btn.pressed.connect(_on_save_now)
	_continue_btn.pressed.connect(_on_continue_last)
	_map_btn.pressed.connect(_on_open_map)
	_shop_btn.pressed.connect(_on_open_shop)
	_switch_btn.pressed.connect(_on_switch_profile)


func on_shown() -> void:
	refresh()
	if not bool(_main.call("modal_open")) and CampaignFormatScript.can_grab_focus(_save_btn):
		_save_btn.grab_focus()
	_present_last_result()


func on_data_changed() -> void:
	if visible:
		refresh()


func refresh() -> void:
	var session: Node = _main.call("session")
	var profile: Dictionary = CampaignFormatScript.call_raw_dict(session, "get_profile")
	if profile.is_empty():
		_main.call("go_save_select")
		return
	_profile_title.text = CampaignFormatScript.profile_name(profile)
	var gold := CampaignFormatScript.as_int(profile.get("gold", 0), 0)
	var difficulty := CampaignFormatScript.profile_difficulty_label(profile)
	_gold_label.text = "难度 %s · 金币 %d" % [difficulty, gold]
	_gold_value.text = "%d" % gold
	var levels: Array = CampaignFormatScript.call_array(session, "list_levels")
	_fill_roster(profile.get("roster", []))
	_fill_inventory(profile.get("inventory", []))
	_fill_progress(profile, levels)
	_update_gold_caption(levels)
	_refresh_continue(session)


func _fill_roster(roster: Variant) -> void:
	CampaignFormatScript.detach_children(_roster_list)
	var units: Array = roster if roster is Array else []
	var index := 0
	for entry: Variant in units:
		var unit: Dictionary = entry if entry is Dictionary else {}
		var row := _make_detail_button(CampaignFormatScript.unit_label(unit), unit, true)
		row.name = "UnitRow_%d" % index
		_roster_list.add_child(row)
		index += 1
	if units.is_empty():
		_roster_list.add_child(_make_empty_label("（暂无角色：首次出征后队伍将固定）", "RosterEmpty"))


func _fill_inventory(inventory: Variant) -> void:
	CampaignFormatScript.detach_children(_inventory_list)
	var items: Array = inventory if inventory is Array else []
	var index := 0
	for entry: Variant in items:
		var item: Dictionary = entry if entry is Dictionary else {}
		var row := _make_detail_button(CampaignFormatScript.item_label(item), item)
		row.name = "ItemRow_%d" % index
		_inventory_list.add_child(row)
		index += 1
	if items.is_empty():
		_inventory_list.add_child(_make_empty_label("（暂无物品：首胜奖励将自动发放）", "InventoryEmpty"))


func _make_empty_label(text: String, node_name: String) -> Label:
	var label: Label = UIFactoryScript.label(
		text, ComponentThemeScript.FONT_BODY, UIThemeScript.TEXT_DIM
	)
	label.name = node_name
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label


func _make_detail_button(text: String, data: Dictionary, is_unit := false) -> Button:
	var button: Button = UIFactoryScript.button(text, Callable(), "", false)
	button.set("semantic", 1)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# 角色行与物品行数据都带 id 键，不能按 id 判路由；入口在按钮绑定处分流。
	if is_unit:
		button.pressed.connect(_on_show_unit_detail.bind(data))
	else:
		button.pressed.connect(_on_show_detail.bind(text, data))
	return button


func _fill_progress(profile: Dictionary, levels: Array) -> void:
	var total := levels.size()
	var completed_ids: Array = profile.get("completed_levels", []) if profile.get("completed_levels", []) is Array else []
	_progress_label.text = "已通关 %d / %d" % [completed_ids.size(), total]
	_progress_fill.max_value = maxf(1.0, float(total))
	_progress_fill.value = float(completed_ids.size())


## 金币说明从关卡数据算（不硬编码数值）；无数据时退化为引导文案。
func _update_gold_caption(levels: Array) -> void:
	if levels.is_empty():
		_gold_caption.text = "首胜/重复奖励见世界地图"
		return
	var first: Dictionary = levels[0] if levels[0] is Dictionary else {}
	var first_gold := CampaignFormatScript.as_int(first.get("reward_gold", 0), 0)
	var repeat_gold := CampaignFormatScript.as_int(first.get("reward_gold_repeat", 0), 0)
	_gold_caption.text = "首胜 %d · 重复通关 %d" % [first_gold, repeat_gold]


## 回基地时展示一次上次战斗结算（win/lose/abandon），随后清空防重复。
func _present_last_result() -> void:
	var session: Node = _main.call("session")
	var result: Dictionary = CampaignFormatScript.call_raw_dict(session, "get_last_result")
	if result.is_empty():
		return
	var outcome := CampaignFormatScript.as_text(result.get("result", ""), "")
	var level_name := CampaignFormatScript.as_text(result.get("level_name", ""), "上一场战斗")
	var title := ""
	var lines: Array[String] = ["关卡：%s" % level_name]
	match outcome:
		"win":
			title = "胜利！"
			var gold := CampaignFormatScript.as_int(result.get("gold", 0), 0)
			lines.append("获得金币：%d" % gold)
			# 固定通关奖励（items/items_awarded）空则整行省略；战场掉落（loot）
			# 在战斗胜利演出中分行展示，此处不合并。
			var win_items: Variant = result.get("items", [])
			if win_items is Array and not (win_items as Array).is_empty():
				lines.append("获得物品：%s" % CampaignFormatScript.items_line(win_items))
			if bool(result.get("first_clear", false)):
				lines.append("首次通关！")
			for line: String in CampaignFormatScript.level_up_lines(result.get("level_ups", [])):
				lines.append(line)
		"lose":
			title = "战败"
			lines.append("未发放奖励，队伍恢复出征前状态。")
		"abandon":
			title = "已撤退"
			lines.append("未发放奖励，队伍恢复出征前状态。")
		_:
			title = "战斗结束"
			lines.append("结果未识别（%s），奖励以存档数据为准。" % outcome)
	var modal: Control = _main.call(
		"open_modal",
		title,
		"\n".join(lines),
		[{"text": "继续", "semantic": 0, "id": "continue", "focus": true}]
	)
	modal.connect("chosen", Callable(self, "_on_result_closed"))
	CampaignFormatScript.call_void(session, "clear_last_result")


func _on_result_closed(_action_id: String) -> void:
	refresh()


## 有可继续关卡时显示关卡名并启用；否则禁用，避免点进未知关。
func _refresh_continue(session: Node) -> void:
	var last: Dictionary = CampaignFormatScript.call_raw_dict(session, "get_last_opened_level")
	var level_id := CampaignFormatScript.as_text(last.get("id", ""), "")
	var level_name := CampaignFormatScript.as_text(last.get("name", ""), "")
	if level_id == "" or level_name == "" or not bool(last.get("unlocked", false)):
		_continue_btn.text = "继续上次战斗"
		_continue_btn.disabled = true
		_continue_btn.tooltip_text = "还没有可继续的关卡"
		return
	_continue_btn.text = "继续：%s" % level_name
	_continue_btn.disabled = false
	_continue_btn.tooltip_text = "直接进入上次打开的关卡，不再确认"


func _on_continue_last() -> void:
	var session: Node = _main.call("session")
	var last: Dictionary = CampaignFormatScript.call_raw_dict(session, "get_last_opened_level")
	var level_id := CampaignFormatScript.as_text(last.get("id", ""), "")
	if level_id == "" or not bool(last.get("unlocked", false)):
		_continue_btn.disabled = true
		return
	_main.call("request_battle", level_id)


func _on_save_now() -> void:
	var session: Node = _main.call("session")
	var result: Dictionary = CampaignFormatScript.call_dict(session, "save_current")
	if bool(result.get("ok", false)):
		_main.call(
			"open_modal",
			"已保存",
			"当前冒险进度已写入磁盘。",
			[{"text": "关闭", "semantic": 0, "id": "close", "focus": true}]
		)
	else:
		_main.call(
			"open_error",
			"保存失败",
			"%s\n进度仍保留在内存中，可重试「立即保存」。" % CampaignFormatScript.as_text(result.get("error", ""), "未知错误")
		)


func _on_open_map() -> void:
	_main.call("go_levels")


func _on_open_shop() -> void:
	_main.call("go_shop")


func _on_switch_profile() -> void:
	var session: Node = _main.call("session")
	CampaignFormatScript.call_void(session, "leave_profile")
	_main.call("go_save_select")


func _on_show_unit_detail(data: Dictionary) -> void:
	# 角色行入口：打开装备弹层（四槽查看/装卸）。与弹窗共用 _modal_layer，
	# 获得 modal_open() 互斥与 ESC 屏级守卫；已有弹层时忽略本次点击。
	if bool(_main.call("modal_open")):
		return
	var equipment: Control = EquipmentPanelScript.new()
	equipment.build(String(data.get("id", "")), _main, self)
	_main.call("mount_overlay", equipment)
	equipment.open()
	equipment.connect("closed", Callable(self, "_on_equipment_closed"))


func _on_show_detail(title: String, data: Dictionary) -> void:
	var body: String = CampaignFormatScript.detail_lines(data)
	if body == "":
		body = "（无更多信息）"
	_main.call(
		"open_modal",
		title,
		body,
		[{"text": "关闭", "semantic": 0, "id": "close", "focus": true}]
	)


func _on_equipment_closed() -> void:
	# 装卸成功已由 changed 事件驱动 refresh()；这里只确认焦点回到本屏按钮
	# （弹层 close() 已还原打开前焦点，正常情况下此处是幂等兜底）。
	if CampaignFormatScript.can_grab_focus(_save_btn):
		_save_btn.grab_focus()

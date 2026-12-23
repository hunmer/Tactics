## battle/result_presentation.gd — 战前胜负条件与胜负/章节末结算演出
##
## 纯表现层：只展示调用方传入的单位、loot/exp/gold，不生成或发放奖励。
## 结算时间轴可通过 Space/Enter/Escape/点击或 skip() 跳过；每次播放只发一次完成信号。
class_name BattleResultPresentation
extends Control

signal loot_shown(entry: Dictionary, index: int)
signal cheer_requested(unit: Dictionary)
signal collapse_requested(unit: Dictionary)
signal sound_requested(cue: StringName)
signal opening_finished(skipped: bool)
signal result_finished(result: StringName, skipped: bool)

const LOOT_INTERVAL := 0.20
const LOOT_FADE_DURATION := 0.12
const ROLL_DURATION := 0.65
const CHAPTER_HOLD_DURATION := 0.35
const DEFEAT_FADE_DURATION := 0.55

const RESULT_WIN := &"win"
const RESULT_LOSE := &"lose"

const UIThemeScript = preload("res://scripts/ui/ui_theme.gd")
const UIFactoryScript = preload("res://scripts/ui/ui_factory.gd")
const ComponentThemeScript = preload("res://ui/theme/component_theme.gd")
const PixelPanelScene = preload("res://ui/components/pixel_panel.tscn")
const CampaignModal = preload("res://scripts/scenes/campaign_modal.gd")
const SrpgUiScript = preload("res://ui/srpg/srpg_ui.gd")
const CampaignFormatScript = preload("res://scripts/scenes/campaign_format.gd")

var _generation := 0
var _active_kind: StringName = &""
@onready var _stage: Control = $Stage
@onready var _skip_button: Button = $SkipButton
var _tweens: Array[Tween] = []

var _opening_modal: CampaignModal

@onready var _result_root: Control = $Result
var _result_data: Dictionary = {}
var _survivors: Array = []
var _defeated: Array = []
var _cheer_sent: Array[bool] = []
var _collapse_sent: Array[bool] = []
var _loot_entries: Array[Dictionary] = []
var _loot_rows: Array[PanelContainer] = []
var _loot_sent: Array[bool] = []
@onready var _exp_value: Label = %ExpValue
@onready var _gold_value: Label = %GoldValue
@onready var _chapter_card: PanelContainer = %ChapterCard
@onready var _fade_material: ShaderMaterial = $Result/DefeatFade.material


func _ready() -> void:
	_result_root.hide()
	_skip_button.hide()
	resized.connect(_fit_result_layout)
	%ResultRewards.minimum_size_changed.connect(_fit_result_layout)


func is_playing() -> bool:
	return _active_kind != &""


func _input(event: InputEvent) -> void:
	if not is_playing() or is_showing_objectives():
		return
	if event is InputEventKey:
		var key := event as InputEventKey
		if key.pressed and not key.echo and key.keycode in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER, KEY_ESCAPE]:
			get_viewport().set_input_as_handled()
			skip()
	elif event is InputEventMouseButton:
		var mouse := event as InputEventMouseButton
		if mouse.pressed and mouse.button_index == MOUSE_BUTTON_LEFT:
			get_viewport().set_input_as_handled()
			skip()


func is_showing_objectives() -> bool:
	return _active_kind == &"opening"


## 战前确认由按钮或键盘焦点处理，遮罩点击不结束开场。
func play_opening(victory: String, defeat: String, background: Node = null) -> void:
	var run_id := _begin(&"opening")
	_skip_button.hide()
	var conditions := SrpgUiScript.vbox(12)
	_add_condition(conditions, "VictoryCondition", "胜利条件", victory, UIThemeScript.SRPG_DARK_GOLD)
	_add_condition(conditions, "DefeatCondition", "失败条件", defeat, UIThemeScript.ERROR)
	_opening_modal = CampaignModal.new()
	_opening_modal.srpg_style = true
	_opening_modal.build("战斗目标", "", [
		{ "id": "start", "text": "开始战斗", "semantic": 0, "focus": true },
	], background, false, "", "", false, [], "", { "body": conditions, "ornate": true })
	_stage.add_child(_opening_modal)
	_opening_modal.chosen.connect(func(action: String) -> void: _finish(run_id, action != "start"))
	_opening_modal.open()
	await opening_finished


func confirm_opening() -> void:
	if is_showing_objectives():
		_opening_modal.close("start")


func _add_condition(parent: Container, node_name: String, heading: String, text: String, color: Color) -> void:
	var card := SrpgUiScript.info_card(Color(color, 0.60), 3, 10)
	var row := SrpgUiScript.vbox(4)
	var caption := SrpgUiScript.label(heading, ComponentThemeScript.SRPG_GOLD)
	caption.add_theme_color_override("font_color", color)
	row.add_child(caption)
	var description := SrpgUiScript.label(text, ComponentThemeScript.SRPG_TEXT, true)
	description.name = node_name
	row.add_child(description)
	card.add_child(row)
	parent.add_child(card)


## result 接受现有战斗的 win/lose（也兼容 victory/defeat）。
## data: { loot:Array, exp:int, gold:int, chapter_end:bool, chapter_title:String,
##         title:String, return_hint:String, level_ups:Array }；仅读取，
## 不改写逻辑数据。loot/level_ups 空时对应分节整体省略，不渲染占位行。
func play_result(result: StringName, data: Dictionary = {}, survivors: Array = [], defeated: Array = []) -> void:
	var normalized := _normalize_result(result)
	_result_data = data.duplicate(true)
	_survivors = survivors.duplicate()
	_defeated = defeated.duplicate()
	var run_id := _begin(normalized)
	_build_result(normalized)
	print("[result_presentation] result=%s exp=%d gold=%d chapter=%s" % [normalized, int(_result_data.get(&"exp", 0)), int(_result_data.get(&"gold", 0)), str(bool(_result_data.get(&"chapter_end", false)))])
	if normalized == RESULT_LOSE:
		await _play_defeat(run_id)
	else:
		await _play_victory(run_id)


## 章节末是胜利结算的附加标题卡，不另造一套奖励流程。
func play_chapter_result(data: Dictionary = {}, survivors: Array = []) -> void:
	var chapter_data := data.duplicate(true)
	chapter_data[&"chapter_end"] = true
	await play_result(RESULT_WIN, chapter_data, survivors)


## 立即落到当前演出的最终状态并发出唯一完成信号；重复调用安全。
func skip() -> void:
	if not is_playing():
		return
	if is_showing_objectives():
		_opening_modal.close("skip")
		return
	_finish(_generation, true)


func _normalize_result(result: StringName) -> StringName:
	if result in [&"win", &"victory"]:
		return RESULT_WIN
	if result in [&"lose", &"defeat"]:
		return RESULT_LOSE
	push_warning("未知战斗结果 '%s'，按 lose 演出处理" % result)
	return RESULT_LOSE


func _begin(kind: StringName) -> int:
	if is_playing():
		skip()
	_generation += 1
	_active_kind = kind
	_clear_stage()
	mouse_filter = Control.MOUSE_FILTER_STOP
	_skip_button.show()
	return _generation


func _is_current(run_id: int) -> bool:
	return is_playing() and run_id == _generation


func _finish(run_id: int, skipped: bool) -> void:
	if not _is_current(run_id):
		return
	var finished_kind := _active_kind
	_active_kind = &""
	_generation += 1
	_kill_tweens()
	_skip_button.hide()
	print("[result_presentation] finished kind=%s skipped=%s" % [finished_kind, str(skipped)])
	if finished_kind == &"opening":
		_opening_modal = null
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		opening_finished.emit(skipped)
	else:
		_finalize_result(finished_kind)
		# 结果面板保留到场景退出；屏蔽棋盘点击，但不再响应跳过键。
		mouse_filter = Control.MOUSE_FILTER_STOP
		result_finished.emit(finished_kind, skipped)


func _clear_stage() -> void:
	_result_root.hide()
	SrpgUiScript.clear_children(%LootList)
	SrpgUiScript.clear_children(%GrowthList)
	for child in _stage.get_children():
		(child as Control).hide()
		# 立即脱离当前舞台，避免新演出同帧找到/显示上一轮的节点。
		_stage.remove_child(child)
		child.queue_free()


func _track(tween: Tween) -> void:
	_tweens.append(tween)


func _kill_tweens() -> void:
	for tween in _tweens:
		if tween != null and tween.is_valid():
			tween.kill()
	_tweens.clear()


# ============================================================
# 胜利 / 失败 / 章节末
# ============================================================
func _build_result(kind: StringName) -> void:
	_loot_entries.clear()
	_loot_rows.clear()
	_loot_sent.clear()
	_cheer_sent.clear()
	_collapse_sent.clear()
	for _unit in _survivors:
		_cheer_sent.append(false)
	for _unit in _defeated:
		_collapse_sent.append(false)

	var won := kind == RESULT_WIN
	$Result/VictoryDim.visible = won
	$Result/BackBufferCopy.visible = not won
	$Result/DefeatFade.visible = not won
	_set_defeat_fade(0.0)
	%ResultTitle.text = String(_result_data.get(&"title", "胜利！" if won else "败北…"))
	%ResultTitle.add_theme_color_override("font_color", UIThemeScript.TOAST_COLOR if won else UIThemeScript.ERROR)
	%ReturnHint.visible = not won
	%ResultScroll.visible = won
	_chapter_card.hide()
	if won:
		_build_victory_widgets()
		%ResultScroll.scroll_vertical = 0
	else:
		%ReturnHint.text = String(_result_data.get(&"return_hint", "战斗结束 · 返回战场…"))
	_result_root.show()
	_fit_result_layout()


## 结果卡随视口缩放，长奖励列表在卡片内滚动。
func _fit_result_layout() -> void:
	if not _result_root.visible:
		return
	var space := ComponentThemeScript.SPACE_LG
	var width := clampf(size.x - space * 4.0, 0.0, space * 22.0)
	%ResultPanel.custom_minimum_size.x = width
	var available := maxf(space * 3.0, size.y - space * 10.0)
	%ResultScroll.custom_minimum_size = Vector2(
		maxf(width - ComponentThemeScript.CARD_MARGIN * 4.0, 0.0),
		clampf(%ResultRewards.get_combined_minimum_size().y, space * 3.0, available))


func _build_victory_widgets() -> void:
	_exp_value.text = "0"
	_gold_value.text = "0"
	%ChapterName.text = String(_result_data.get(&"chapter_title", ""))
	_loot_entries = _normalized_loot()
	%LootTitle.visible = not _loot_entries.is_empty()
	%LootList.visible = %LootTitle.visible
	for index in range(_loot_entries.size()):
		var row := _add_reward_row(%LootList, "Loot%d" % index, _loot_text(_loot_entries[index]))
		row.hide()
		row.modulate.a = 0.0
		_loot_rows.append(row)
		_loot_sent.append(false)

	# 成长差分来自真实收据，和 Hub 使用同一文案。
	var growth_lines := CampaignFormatScript.level_up_lines(_result_data.get(&"level_ups", []))
	%GrowthTitle.visible = not growth_lines.is_empty()
	%GrowthList.visible = %GrowthTitle.visible
	for index in range(growth_lines.size()):
		_add_reward_row(%GrowthList, "LevelUp_%d" % index, String(growth_lines[index]))


func _add_reward_row(parent: Container, row_name: String, text: String) -> PanelContainer:
	var row := PixelPanelScene.instantiate() as PixelPanel
	row.name = row_name
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(row)
	var label := UIFactoryScript.label(text, ComponentThemeScript.FONT_BODY, UIThemeScript.TEXT_MAIN)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	row.get_content_slot().add_child(label)
	return row


func _play_victory(run_id: int) -> void:
	sound_requested.emit(&"victory")
	if not _is_current(run_id):
		return
	for index in range(_survivors.size()):
		if not _is_current(run_id):
			return
		_emit_cheer(index)
	for index in range(_loot_rows.size()):
		if not _is_current(run_id):
			return
		_reveal_loot(index, true)
		await get_tree().create_timer(LOOT_INTERVAL).timeout
	if not _is_current(run_id):
		return
	_roll_rewards()
	await get_tree().create_timer(ROLL_DURATION).timeout
	if not _is_current(run_id):
		return
	_set_reward_values_final()
	if bool(_result_data.get(&"chapter_end", false)):
		_chapter_card.show()
		sound_requested.emit(&"chapter_end")
		await get_tree().create_timer(CHAPTER_HOLD_DURATION).timeout
	if _is_current(run_id):
		_finish(run_id, false)


func _play_defeat(run_id: int) -> void:
	sound_requested.emit(&"defeat")
	if not _is_current(run_id):
		return
	for index in range(_defeated.size()):
		if not _is_current(run_id):
			return
		_emit_collapse(index)
	var tween := create_tween()
	tween.tween_method(_set_defeat_fade, 0.0, 1.0, DEFEAT_FADE_DURATION)
	_track(tween)
	await get_tree().create_timer(DEFEAT_FADE_DURATION).timeout
	if _is_current(run_id):
		_set_defeat_fade(1.0)
		_finish(run_id, false)


func _emit_cheer(index: int) -> void:
	if index < 0 or index >= _survivors.size() or _cheer_sent[index]:
		return
	_cheer_sent[index] = true
	var unit: Dictionary = _survivors[index]
	cheer_requested.emit(unit)


func _emit_collapse(index: int) -> void:
	if index < 0 or index >= _defeated.size() or _collapse_sent[index]:
		return
	_collapse_sent[index] = true
	var unit: Dictionary = _defeated[index]
	collapse_requested.emit(unit)


func _reveal_loot(index: int, with_sound: bool) -> void:
	if index < 0 or index >= _loot_rows.size():
		return
	var row := _loot_rows[index]
	if _loot_sent[index]:
		if not with_sound:
			row.show()
			row.modulate.a = 1.0
			row.scale = Vector2.ONE
		return
	_loot_sent[index] = true
	row.show()
	if with_sound:
		row.modulate.a = 0.0
		row.scale = Vector2(0.96, 0.96)
		var tween := create_tween()
		tween.set_parallel(true)
		tween.tween_property(row, "modulate:a", 1.0, LOOT_FADE_DURATION)
		tween.tween_property(row, "scale", Vector2.ONE, LOOT_FADE_DURATION)
		_track(tween)
	else:
		row.modulate.a = 1.0
		row.scale = Vector2.ONE
	var run_id := _generation
	loot_shown.emit(_loot_entries[index], index)
	if with_sound and _is_current(run_id):
		sound_requested.emit(&"loot")


func _roll_rewards() -> void:
	_exp_value.text = "0"
	_gold_value.text = "0"
	var tween := create_tween()
	tween.set_parallel(true)
	tween.tween_method(_set_exp_display, 0.0, float(int(_result_data.get(&"exp", 0))), ROLL_DURATION).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_method(_set_gold_display, 0.0, float(int(_result_data.get(&"gold", 0))), ROLL_DURATION).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_track(tween)


func _set_exp_display(value: float) -> void:
	if is_instance_valid(_exp_value):
		_exp_value.text = str(int(round(value)))


func _set_gold_display(value: float) -> void:
	if is_instance_valid(_gold_value):
		_gold_value.text = str(int(round(value)))


func _set_reward_values_final() -> void:
	if is_instance_valid(_exp_value):
		_exp_value.text = str(int(_result_data.get(&"exp", 0)))
	if is_instance_valid(_gold_value):
		_gold_value.text = str(int(_result_data.get(&"gold", 0)))


func _set_defeat_fade(value: float) -> void:
	if _fade_material != null:
		_fade_material.set_shader_parameter("fade_amount", clampf(value, 0.0, 1.0))


func _finalize_result(kind: StringName) -> void:
	if kind == RESULT_LOSE:
		for index in range(_defeated.size()):
			_emit_collapse(index)
		_set_defeat_fade(1.0)
		return
	for index in range(_survivors.size()):
		_emit_cheer(index)
	for index in range(_loot_rows.size()):
		_reveal_loot(index, false)
	_set_reward_values_final()
	if bool(_result_data.get(&"chapter_end", false)) and is_instance_valid(_chapter_card):
		_chapter_card.show()


func _normalized_loot() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var raw_loot: Variant = _result_data.get(&"loot", [])
	if not raw_loot is Array:
		return result
	for raw in raw_loot:
		if raw is Dictionary:
			result.append((raw as Dictionary).duplicate(true))
		else:
			result.append({&"name": String(raw), &"count": 1})
	return result


func _loot_text(entry: Dictionary) -> String:
	var item_name := String(entry.get(&"name", entry.get(&"item_name", entry.get(&"id", entry.get(&"item_id", "战利品")))))
	var count := int(entry.get(&"count", entry.get(&"quantity", entry.get(&"amount", 1))))
	return "%s ×%d" % [item_name, count]

## scenes/skill_list.gd — 技能图鉴：从技能配置生成列表，选择后查看图标与战斗信息。
## 可独立运行 SkillList.tscn；返回按钮与 ESC 回到标题菜单。
extends Control

const Tokens = preload("res://ui/theme/component_theme.gd")
const Palette = preload("res://scripts/ui/ui_theme.gd")
const PixelButtonScript = preload("res://ui/components/pixel_button.gd")
const TYPE_NAMES: Dictionary = {&"damage": "单体伤害", &"aoe": "范围伤害", &"heal": "治疗", &"buff": "增益", &"debuff": "减益"}
const ELEMENT_NAMES: Dictionary = {&"physical": "物理", &"fire": "火", &"ice": "冰", &"holy": "神圣", &"dark": "暗", &"wind": "风"}
const TARGET_NAMES: Dictionary = {&"self": "自身", &"enemy": "单个敌人", &"ally": "单个友方（不含自身）", &"aoe_enemy": "射程内所有敌人", &"aoe_ally": "射程内所有友方"}
const STAT_NAMES: Dictionary = {&"str": "力量", &"mag": "魔力", &"def": "防御", &"res": "魔抗", &"spd": "速度", &"skl": "技巧", &"luk": "幸运"}

var selected_skill_id: StringName = &""
var _buttons: Dictionary = {}
var _group: ButtonGroup = ButtonGroup.new()
var _extra_fields: Array[Label] = []

@onready var _detail_icon: TextureRect = %SkillIcon
@onready var _detail_title: Label = %SkillName
@onready var _detail_type: Label = %SkillType
@onready var _description: Label = %SkillDescription
@onready var _fields: GridContainer = %Stats
@onready var _effect: Label = %Effect
@onready var _detail_scroll: ScrollContainer = %DetailScroll


func _ready() -> void:
	SkillData.refresh_builtin()
	theme = Tokens.create()
	%SkillCount.text = "全部技能 · %d" % SkillData.SKILL_LIST.size()
	_populate_skills()
	if SkillData.SKILL_LIST.is_empty():
		_detail_scroll.hide()
		return
	var first: StringName = SkillData.SKILL_LIST[0][&"id"]
	select_skill(first)
	(_buttons[first] as Button).grab_focus()


func _populate_skills() -> void:
	var list: VBoxContainer = %SkillButtons
	for skill: Dictionary in SkillData.SKILL_LIST:
		var sid: StringName = skill[&"id"]
		var button := PixelButtonScript.new()
		button.name = String(sid)
		button.text = String(skill[&"name"])
		button.icon = SkillData.skill_icon(sid)
		button.expand_icon = true
		button.icon_size = Tokens.SPACE_LG + Tokens.SPACE_SM
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.toggle_mode = true
		button.button_group = _group
		button.semantic = 1
		button.pressed.connect(select_skill.bind(sid))
		button.focus_entered.connect(select_skill.bind(sid))
		list.add_child(button)
		_buttons[sid] = button


## 无效 ID 保留当前选择。
func select_skill(skill_id: StringName) -> bool:
	if not _buttons.has(skill_id):
		return false
	selected_skill_id = skill_id
	var skill: Dictionary = SkillData.get_skill(skill_id)
	(_buttons[skill_id] as Button).set_pressed_no_signal(true)
	_detail_icon.texture = SkillData.skill_icon(skill_id)
	_detail_title.text = String(skill[&"name"])
	_detail_type.text = "%s · %s" % [TYPE_NAMES.get(skill[&"type"], skill[&"type"]), ELEMENT_NAMES.get(skill[&"element"], skill[&"element"])]
	_description.text = String(skill[&"desc"])
	for child in _extra_fields:
		_fields.remove_child(child)
		child.queue_free()
	_extra_fields.clear()
	%ManaValue.text = "%d MP" % int(skill[&"mpCost"])
	%CooldownValue.text = "%d 回合" % int(skill[&"cooldown"]) if int(skill[&"cooldown"]) > 0 else "无冷却"
	var reach: Array = skill[&"range"]
	%ReachValue.text = "%d–%d 格" % [int(reach[0]), int(reach[1])]
	var target := String(TARGET_NAMES.get(skill.targetType, skill.targetType))
	if skill.get(&"areaRadius", 0) > 0:
		target = "%s · 范围 %d 格 · %s" % [SkillData.AREA_NAMES[skill.areaShape], skill.areaRadius, "敌人" if skill.targetType == &"aoe_enemy" else "友方"]
	%TargetValue.text = target
	match skill[&"type"]:
		&"buff", &"debuff":
			_effect.text = "%s %+d，持续 %d 回合。" % [STAT_NAMES.get(skill[&"stat"], skill[&"stat"]), int(skill[&"buffValue"]), int(skill[&"buffTurns"])]
		&"heal":
			_add_field("基础治疗", str(int(skill[&"power"])))
			_effect.text = "实际恢复量受施法者魔力加成，且不会超过目标生命上限。"
		_:
			_add_field("技能威力", str(int(skill[&"power"])))
			_add_field("基础命中", "%d%%" % int(skill[&"hitBonus"]))
			_effect.text = "实际伤害与命中率受施法者和目标属性影响。" + SkillSystem.describe_effects(skill.onHit)
	_detail_scroll.scroll_vertical = 0
	return true


func _add_field(caption: String, value: String) -> void:
	for label in [_label(caption, Palette.TEXT_DIM), _label(value, Palette.TEXT_MAIN)]:
		_fields.add_child(label)
		_extra_fields.append(label)


func _label(text: String, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.add_theme_font_size_override("font_size", Tokens.FONT_BODY)
	label.add_theme_color_override("font_color", color)
	return label


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_go_back()


func _go_back() -> void:
	get_tree().change_scene_to_file("res://scenes/Campaign.tscn")

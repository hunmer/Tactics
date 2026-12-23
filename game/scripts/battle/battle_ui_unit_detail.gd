## battle/battle_ui_unit_detail.gd — 真实单位的只读属性、技能与背包卡片。
class_name BattleUiUnitDetail
extends RefCounted

const Widgets = preload("res://scripts/battle/battle_ui_status_widgets.gd")
const Tokens = preload("res://ui/theme/component_theme.gd")
const Palette = preload("res://scripts/ui/ui_theme.gd")

var _ui = null
var _panel: Control = null
const FACTION_NAME := {player = "我方", enemy = "敌方", ally = "友军", other = "中立"}

func setup(p_ui) -> void:
	_ui = p_ui

## 详情的宽高由视口锚点限定，内容只纵向滚动，关闭按钮固定在滚动区之外。
func open_unit_detail(u: Dictionary) -> void:
	close_unit_detail()
	var frame := preload("res://ui/layouts/unit_detail.tscn").instantiate() as Control
	frame.theme = Tokens.create()
	_ui.preview_container.add_child(frame)
	_panel = frame
	frame.get_node("%UnitDetailTitle").text = "%s · %s" % [String(FACTION_NAME.get(u.get(&"faction", &""), "单位")), String(u.get(&"name", ""))]
	frame.get_node("%Summary").text = "%s · Lv.%d · %s" % [ProfessionData.profession_name(u.get(&"classId", &"")), int(u.get(&"level", 1)), "已行动" if bool(u.get(&"hasActed", false)) else "未行动"]
	var column := frame.get_node("%UnitDetailContent") as VBoxContainer
	var stats: Dictionary = u.get(&"stats", {})
	var resources := (frame.get_node("%UnitResourcesCard") as PixelPanel).get_content_slot()
	_set_bar("Hp", int(u.get(&"hp", 0)), maxi(1, EquipmentData.capacity_hp(u)))
	_set_bar("Mp", int(u.get(&"mp", 0)), maxi(0, EquipmentData.capacity_mp(u)))
	_set_bar("Exp", int(u.get(&"exp", 0)), WeaponData.exp_to_next(int(u.get(&"level", 1))))
	var grid := frame.get_node("%UnitDetailStats") as GridContainer
	for label: Label in grid.get_children():
		label.text = label.text.replace("—", str(int(stats.get(label.name, 0))))
	frame.get_node("%AttackRange").text = "攻击射程 %s" % str(ProfessionData.unit_attack_range(u))
	var weapon = WeaponData.unit_weapon(u)
	if weapon is Dictionary and not weapon.is_empty():
		resources.add_child(Widgets.label("武器 · %s" % String(weapon.get(&"name", weapon.get(&"id", ""))), true, Palette.ACCENT))
	var weapons := (frame.get_node("%UnitWeaponsCard") as PixelPanel).get_content_slot()
	weapons.add_child(Widgets.label(WeaponData.mastery_text(u), true, Palette.ACCENT))
	for entry in u.get(&"weaponBag", []):
		weapons.add_child(Widgets.label("%s · 耐久 %s" % [WeaponData.display_name(entry), WeaponData.durability_text(entry)], true, Palette.TEXT_DIM))
	for item_id in u.get(&"equipped", []):
		var definition: Dictionary = ItemData.get_item(StringName(item_id))
		resources.add_child(Widgets.label("已装备 · %s · %s" % [ItemData.item_name(StringName(item_id)), String(definition.get(&"desc", ""))], true, Palette.ACCENT))
	_build_skills(u)
	_build_bag(u)
	_build_status(column, u)
	frame.get_node("%Close").pressed.connect(close_unit_detail)


func _set_bar(key: String, current: int, maximum: int) -> void:
	var bar := _panel.get_node("%UnitDetail" + key) as ProgressBar
	_panel.get_node("%" + key + "Text").text = "%s %d/%d" % [key.to_upper(), current, maximum]
	bar.max_value = maxi(maximum, 1)
	bar.value = clampi(current, 0, maximum)


func _build_skills(u: Dictionary) -> void:
	var skills: Array = u.get(&"skills", [])
	var card := _panel.get_node("%UnitSkillsCard") as PixelPanel
	card.title = "技能 · %d" % skills.size()
	var slot := card.get_content_slot()
	if skills.is_empty():
		slot.add_child(Widgets.label("未习得技能", true, Palette.TEXT_DIM))
		return
	var cooldowns: Dictionary = u.get(&"skillCooldowns", {})
	for sid in skills:
		var definition: Dictionary = SkillData.get_skill(StringName(sid))
		var skill := Widgets.card(slot, SkillData.skill_name(StringName(sid)), "Skill_" + String(sid), SkillData.skill_icon(StringName(sid)))
		var remaining := int(cooldowns.get(sid, 0))
		var cost := int(definition.get(&"mpCost", 0))
		var availability := "冷却 %d 回合" % remaining if remaining > 0 else "MP 不足" if int(u.get(&"mp", 0)) < cost else "就绪"
		skill.add_child(Widgets.label("MP %d · 射程 %s · %s" % [cost, str(definition.get(&"range", [])), availability], true, Palette.TEXT_DIM))
		skill.add_child(Widgets.label(String(definition.get(&"desc", "")), true))

## 背包只展示运行时条目，不补画廊演示空槽，也不提供绕过行动流程的使用按钮。
func _build_bag(u: Dictionary) -> void:
	var items: Array = u.get(&"items", [])
	var card := _panel.get_node("%BattleBagCard") as PixelPanel
	card.title = "背包 · %d 件" % items.size()
	var bag := card.get_content_slot()
	if items.is_empty():
		bag.add_child(Widgets.label("背包为空", true, Palette.TEXT_DIM))
		return
	for index in items.size():
		var entry: Dictionary = items[index]
		var item_id := StringName(entry.get(&"id", &""))
		var definition: Dictionary = ItemData.get_item(item_id)
		var item := Widgets.card(bag, ItemData.item_name(item_id), "BattleBagSlot%d" % index)
		item.add_child(Widgets.label("剩余 %d/%d" % [int(entry.get(&"uses", 0)), int(definition.get(&"uses", 0))], true, Palette.TEXT_DIM))
		item.add_child(Widgets.label(String(definition.get(&"desc", "")), true))
		if definition.has(&"range"):
			item.add_child(Widgets.label("射程 %s" % str(definition[&"range"]), true, Palette.TEXT_DIM))

func _build_status(parent: Node, u: Dictionary) -> void:
	var buffs: Array = u.get(&"buffs", [])
	if not buffs.is_empty():
		var slot := Widgets.card(parent, "临时状态", "UnitBuffsCard")
		for buff: Dictionary in buffs:
			slot.add_child(Widgets.label("%s %+d · 剩余 %d 回合" % [String(buff.get(&"label", buff.get(&"stat", ""))), int(buff.get(&"value", 0)), int(buff.get(&"turns", 0))], true))
	if _ui.grid != null:
		var cell: Vector2i = u.get(&"position", Vector2i.ZERO)
		var tile: Dictionary = _ui.grid.tile_at(cell.x, cell.y)
		if not tile.is_empty():
			var terrain := Widgets.card(parent, "地形", "UnitTerrainCard")
			terrain.add_child(Widgets.label("%s · 防御 +%d · 回避 +%d" % [String(tile.get("type", "")), int(tile.get("def_bonus", 0)), int(tile.get("avoid_bonus", 0))], true))

func close_unit_detail() -> void:
	if is_instance_valid(_panel):
		_panel.queue_free()
	_panel = null

func is_unit_detail_open() -> bool:
	return is_instance_valid(_panel)

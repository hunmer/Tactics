## battle/battle_ui_unit_detail.gd — 真实单位的只读属性、技能与背包卡片。
class_name BattleUiUnitDetail
extends RefCounted

const CharacterNames := preload("res://scripts/story/character_names.gd")

const Entry = preload("res://ui/layouts/unit_detail_entry.tscn")
const Tokens = preload("res://ui/theme/component_theme.gd")

var _ui = null
var _panel: Control = null
var _page_counts: Dictionary[StringName, int] = {}
const FACTION_NAME := {player = "我方", enemy = "敌方", ally = "友军", other = "中立"}

func setup(p_ui) -> void:
	_ui = p_ui

## 左栏保留单位资料，右栏独立切换列表。
func open_unit_detail(u: Dictionary) -> void:
	close_unit_detail()
	var frame := preload("res://ui/layouts/unit_detail.tscn").instantiate() as Control
	frame.theme = Tokens.create()
	_ui.preview_container.add_child(frame)
	var tile: Dictionary = {}
	if _ui.grid != null:
		var cell: Vector2i = u.get(&"position", Vector2i.ZERO)
		tile = _ui.grid.tile_at(cell.x, cell.y)
	bind_sheet(frame, u, tile)
	frame.get_node("%Close").pressed.connect(close_unit_detail)


## 战斗与画廊共用同一份布局和数据绑定，宿主负责关闭行为。
func bind_sheet(frame: Control, u: Dictionary, tile: Dictionary) -> void:
	_panel = frame
	frame.resized.connect(_fit_sheet)
	_fit_sheet()
	frame.get_node("%UnitDetailTitle").text = "%s · %s" % [String(FACTION_NAME.get(u.get(&"faction", &""), "单位")), CharacterNames.display(String(u.get(&"name", "")))]
	frame.get_node("%Summary").text = "%s · Lv.%d · %s" % [ProfessionData.profession_name(u.get(&"classId", &"")), int(u.get(&"level", 1)), "已行动" if bool(u.get(&"hasActed", false)) else "未行动"]
	var portrait: String = SrpgBattleAdapter.portrait_for(u, true).portrait
	var picture := frame.get_node("%Portrait") as TextureRect
	picture.texture = SrpgAssets.portrait(portrait, true)
	picture.flip_h = SrpgAssets.should_flip(portrait, "left")
	var stats: Dictionary = u.get(&"stats", {})
	_set_bar("Hp", int(u.get(&"hp", 0)), maxi(1, EquipmentData.capacity_hp(u)))
	_set_bar("Mp", int(u.get(&"mp", 0)), maxi(0, EquipmentData.capacity_mp(u)))
	_set_bar("Exp", int(u.get(&"exp", 0)), WeaponData.exp_to_next(int(u.get(&"level", 1))))
	var grid := frame.get_node("%UnitDetailStats") as GridContainer
	for label: Label in grid.get_children():
		label.text = label.text.replace("—", str(int(stats.get(label.name, 0))))
	frame.get_node("%AttackRange").text = "攻击射程 %s" % _range_text(ProfessionData.unit_attack_range(u))
	var weapon := WeaponData.unit_weapon(u)
	if not weapon.is_empty():
		frame.get_node("%WeaponMight").text = "威力       %d" % weapon.get("might", 0)
		frame.get_node("%WeaponHit").text = "命中       %d" % weapon.get("hit", 0)
		frame.get_node("%WeaponCrit").text = "必杀       %d" % weapon.get("crit", 0)
		frame.get_node("%Weapon").text = "武器 · %s" % weapon.get(&"name", weapon.get(&"id", ""))
	_build_skills(u)
	_build_equipment(u)
	_build_bag(u)
	_build_status(u, tile)
	for button: SrpgButton in frame.get_node("%Categories").get_children():
		button.pressed.connect(_select_page.bind(button.get_index()))
	_select_page(0)


func _range_text(value: Variant) -> String:
	if value is Array:
		if value.is_empty():
			return "—"
		if value.size() == 2 and value[0] != value[1]:
			return "%s–%s 格" % [value[0], value[1]]
		value = value[0] if value.size() <= 2 else "、".join(value)
	return "%s 格" % value


func _fit_sheet() -> void:
	var card := _panel.get_node("%UnitDetailCard") as Control
	var available := _panel.size - 2.0 * card.position
	var ratio := minf(available.x / 1160.0, available.y / 760.0)
	if ratio > 0.0:
		card.scale = Vector2.ONE * ratio
		card.size = available / ratio


func _select_page(index: int) -> void:
	var tabs := _panel.get_node("%Categories")
	for button: SrpgButton in tabs.get_children():
		button.skin = Tokens.SRPG_TAB_ACTIVE if button.get_index() == index else Tokens.SRPG_TAB
	var pages := _panel.get_node("%Pages")
	for page: Control in pages.get_children():
		page.visible = page.get_index() == index
	var current := tabs.get_child(index) as Button
	var count := " · %d" % _page_counts[current.name] if _page_counts.has(current.name) else ""
	_panel.get_node("%Section").text = "◆   " + current.text + count
	_panel.get_node("%UnitDetailScroll").scroll_vertical = 0


func _add_entry(parent: Node, title: String, meta := "", description := "", icon: Texture2D = null) -> Control:
	var row := Entry.instantiate() as Control
	row.get_node("%Name").text = title
	row.get_node("%Icon").texture = icon
	row.get_node("%Icon").visible = icon != null
	row.get_node("%Meta").text = meta
	row.get_node("%Meta").visible = not meta.is_empty()
	row.get_node("%Description").text = description
	row.get_node("%Description").visible = not description.is_empty()
	parent.add_child(row)
	return row


func _build_equipment(u: Dictionary) -> void:
	var gear := _panel.get_node("%UnitWeaponsCard")
	var mastery := _add_entry(gear, "武器熟练度", WeaponData.mastery_text(u), "", SrpgAssets.ui_texture("icon_swords.png"))
	mastery.get_node("%Icon").self_modulate = Color("795239")
	for entry in u.get(&"weaponBag", []):
		_add_entry(gear, WeaponData.display_name(entry), "耐久 " + WeaponData.durability_text(entry))
	for item_id in u.get(&"equipped", []):
		var definition: Dictionary = ItemData.get_item(StringName(item_id))
		_add_entry(gear, ItemData.item_name(item_id), "已装备", definition.get(&"desc", ""), ItemData.item_icon(item_id))


func _set_bar(key: String, current: int, maximum: int) -> void:
	var bar := _panel.get_node("%UnitDetail" + key) as ProgressBar
	_panel.get_node("%" + key + "Text").text = "%s %d/%d" % [key.to_upper(), current, maximum]
	bar.max_value = maxi(maximum, 1)
	bar.value = clampi(current, 0, maximum)


func _build_skills(u: Dictionary) -> void:
	var skills := SkillData.owned_skills(u)
	var slot := _panel.get_node("%UnitSkillsCard")
	_page_counts[&"Skills"] = skills.size()
	if skills.is_empty():
		_add_entry(slot, "未习得技能")
		return
	var cooldowns: Dictionary = u.get(&"skillCooldowns", {})
	for definition: Dictionary in skills:
		var sid: StringName = definition.id
		var remaining := int(cooldowns.get(sid, 0))
		var cost := int(definition.get(&"mpCost", 0))
		var availability := "冷却 %d 回合" % remaining if remaining > 0 else "MP 不足" if int(u.get(&"mp", 0)) < cost else "就绪"
		var meta := "MP %d · 射程 %s · %s" % [cost, _range_text(definition.get(&"range", [])), availability]
		var skill := _add_entry(slot, SkillData.skill_name(sid), meta, definition.get(&"desc", ""), SkillData.skill_icon(sid))
		skill.name = "Skill_" + String(sid)


func _build_bag(u: Dictionary) -> void:
	var items: Array = u.get(&"items", [])
	var bag := _panel.get_node("%BattleBagCard")
	_page_counts[&"Items"] = items.size()
	if items.is_empty():
		_add_entry(bag, "背包为空")
	for index in items.size():
		var entry: Dictionary = items[index]
		var item_id := StringName(entry.get(&"id", &""))
		var definition: Dictionary = ItemData.get_item(item_id)
		var meta := "剩余 %d/%d" % [int(entry.get(&"uses", 0)), int(definition.get(&"uses", 0))]
		if definition.has(&"range"):
			meta += " · 射程 " + _range_text(definition[&"range"])
		var item := _add_entry(bag, ItemData.item_name(item_id), meta, definition.get(&"desc", ""), ItemData.item_icon(item_id))
		item.name = "BattleBagSlot%d" % index


func _build_status(u: Dictionary, tile: Dictionary) -> void:
	var lines := PackedStringArray()
	if not tile.is_empty():
		var kind := String(tile.get("type", ""))
		_panel.get_node("%TerrainName").text = "地形       %s" % SrpgCampaignAdapter.TERRAIN_LABELS.get(kind, kind)
		_panel.get_node("%TerrainDefense").text = "防御       %+d" % tile.get("def_bonus", 0)
		_panel.get_node("%TerrainAvoid").text = "回避       %+d" % tile.get("avoid_bonus", 0)
	for buff: Dictionary in u.get(&"buffs", []):
		lines.append("%s %+d · 剩余 %d 回合" % [buff.get(&"label", buff.get(&"stat", "")), buff.get(&"value", 0), buff.get(&"turns", 0)])
	if u.get(&"buffs", []).is_empty():
		lines.append("暂无临时状态")
	_panel.get_node("%Status").text = "\n".join(lines)


func close_unit_detail() -> void:
	if is_instance_valid(_panel):
		_panel.queue_free()
	_panel = null

func is_unit_detail_open() -> bool:
	return is_instance_valid(_panel)

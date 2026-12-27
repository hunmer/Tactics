## 战场演出与战役结算共用的动态奖励行，只读取传入的结算数据。
extends RefCounted

const Format = preload("res://scripts/scenes/campaign_format.gd")
const Tokens = preload("res://ui/theme/component_theme.gd")


static func reward(entry: Dictionary) -> PanelContainer:
	if entry.get("kind") == "recruit":
		var portrait := SrpgUi.portrait(entry.portrait, false, "left", false, Vector2(48, 48))
		portrait.name = "RecruitPortrait"
		portrait.texture = SrpgAssets.head_texture(portrait.texture)
		return _row(portrait, entry.name, "新入队", "")
	var gold: bool = entry.get("kind", "") == "gold"
	var item_id := StringName(str(entry.get("id", entry.get("item_id", ""))))
	var title := str(entry.get("name", entry.get("item_name", "")))
	if title.is_empty():
		title = str(entry.get("label", item_id if item_id != &"" else "战利品"))
	var icon := SrpgUi.icon("icon_crown.png" if gold else "icon_scroll.png", Color("e1ba60"), 30)
	if not gold and item_id != &"" and ItemData.get_item(item_id).get("id") == item_id:
		icon.texture = ItemData.item_icon(item_id)
		icon.self_modulate = Color.WHITE
	var amount := int(entry.get("count", entry.get("quantity", entry.get("amount", 1))))
	var value := "+%d G" % amount if gold else "×%d" % amount
	return _row(icon, title, value, "")


static func growth(entry: Dictionary) -> PanelContainer:
	var title := str(entry.get("name", ""))
	if title.is_empty():
		title = str(entry.get("id", "未知单位"))
	var before := int(entry.get("level_before", entry.get("from_level", 0)))
	var after := int(entry.get("level_after", entry.get("to_level", 0)))
	var changes := "   ".join(Format.stat_growth_labels(entry.get("stat_deltas", {})))
	if changes.is_empty():
		changes = str(entry.get("stat_deltas_text", ""))
	var icon := SrpgUi.icon("icon_crystal.png", Color("86dabb"), 30)
	return _row(icon, title, "Lv.%d → Lv.%d" % [before, after], changes)


static func _row(icon: TextureRect, title: String, amount: String, detail: String) -> PanelContainer:
	var card := SrpgUi.info_card(Color(icon.self_modulate, 0.42), 3, 8)
	var line := SrpgUi.hbox(10)
	card.add_child(line)
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(icon)
	var body := SrpgUi.vbox(4)
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(body)
	var caption := SrpgUi.label(title, Tokens.SRPG_TEXT, true)
	caption.name = "EntryName"
	body.add_child(caption)
	if not detail.is_empty():
		var changes := SrpgUi.label(detail, Tokens.SRPG_GREEN, true)
		changes.name = "StatChanges"
		body.add_child(changes)
	var value := SrpgUi.label(amount, Tokens.SRPG_GOLD)
	value.name = "EntryValue"
	line.add_child(value)
	return card

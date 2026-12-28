## 出击名册与整备页签，装备替换走弹层。
extends SrpgView

const PrepTabs := preload("res://ui/srpg/prep_tabs.gd")
const SILVER_HEADING := preload("res://ui/layouts/prep_heading_silver.tres")
const GradientHeading := preload("res://ui/layouts/gradient_heading.tscn")
const Ui = preload("res://ui/srpg/srpg_ui.gd")
const Assets = preload("res://ui/srpg/srpg_assets.gd")
const UIThemeScript = preload("res://scripts/ui/ui_theme.gd")
const StatIcons := preload("res://ui/srpg/srpg_stat_icons.gd")
const Wardrobe = preload("res://ui/srpg/wardrobe_dialog.gd")
const Riding = preload("res://scripts/characters/riding_frames.gd")
const ELEMENT_ATLAS := preload("res://assets/ui/skill_elements.svg")
const ELEMENT_NAMES := {"physical": "物理", "fire": "火", "ice": "冰", "lightning": "雷", "wind": "风", "holy": "神圣", "dark": "暗"}
const STAT_LABELS := StatIcons.LABELS
const GRADE_THRESHOLDS := {
	"hp": [16, 22, 28, 36, 45],
	"mp": [6, 10, 15, 21, 28],
	"mov": [4, 5, 6, 7, 8],
	"default": [3, 6, 9, 12, 16],
}
const EQUIPMENT_SLOT_ORDER: Array[String] = ["weapon", "shield", "staff", "relic"]
const SLOT_ICONS := {
	"weapon": "icon_swords.png", "shield": "icon_shield.png",
	"staff": "icon_crystal.png", "relic": "icon_scroll.png",
}
const SKILL_TYPE_ICONS := {
	"attack": "icon_flame.png", "heal": "icon_heart.png",
	"support": "icon_crystal.png", "debuff": "icon_skull.png",
}
const INVENTORY_CELL_SIZE := 72
const INVENTORY_MAX_COLUMNS := 6
const ITEM_TYPES := {"": "全部物品", "consumable": "消耗品", "throwable": "投掷物", "buff": "增益品", "equip": "装备品", "camp": "营地道具"}

var _chapter: Label
var _deployment: Label
var _roster: PixelVBox
var _tabs: PrepTabs
var _tab_content: PixelVBox
var _inspector: Control
var _rows := preload("res://ui/srpg/views/prep_roster_row.gd").new()
var _back: SrpgCommandTag
var _town_button: SrpgCommandTag
var _deploy: SrpgCommandTag
var _launch: SrpgCommandTag
var _item_detail: PanelContainer
var _content_transition: Tween
var _inventory: HBoxContainer
var _warehouse: HBoxContainer
var _inventory_filter: OptionButton
var _inventory_search: LineEdit
var _inventory_scroll: ScrollContainer
var _inventory_grid: PixelGrid
var _picker_layer: ColorRect
var _picker_frame: Control
var _picker_opener: Control


func _init(id := "prep") -> void:
	super._init()
	screen_id = id
	var layout := preload("res://ui/layouts/prep.tscn").instantiate()
	add_child(layout)
	_touch_size(layout.get_node("%FooterDescription"), 0, 0, ComponentThemeScript.FONT_DIALOGUE)
	_chapter = layout.get_node("%Chapter")
	_back = layout.get_node("%Back")
	_town_button = layout.get_node("%PrepTownButton")
	_town_button.pressed.connect(func(): emit_action("prep.town"))
	_deploy = layout.get_node("%PrepDeployButton")
	_deploy.pressed.connect(func(): emit_action("prep.deploy"))
	_launch = layout.get_node("%PrepLaunchButton")
	_deployment = layout.get_node("%Deployment")
	_touch_size(_deployment, 0, 0, ComponentThemeScript.FONT_DIALOGUE)
	_roster = layout.get_node("%Roster")
	_tabs = layout.get_node("%Tabs")
	for button: SrpgButton in _tabs.get_children():
		_touch_size(button, 80, 0, ComponentThemeScript.FONT_DIALOGUE)
		button.pressed.connect(_select_tab.bind(str(button.name)))
	_tab_content = layout.get_node("%TabContent")
	_item_detail = layout.get_node("%ItemDetail")
	layout.get_node("%UseReclassSeal").pressed.connect(func():
		emit_action("prep.use_seal", {"unit_id": _selected_unit().id}))
	_inventory = layout.get_node("%PrepInventory")
	_warehouse = layout.get_node("%PrepWarehouse")
	_warehouse.discard_requested.connect(func(item_id: StringName, count: int):
		emit_action("prep.discard", {item_id = item_id, count = count}))
	_inventory.get_node("%SwitchOutfit").pressed.connect(func(): emit_action("prep.open_wardrobe"))
	_inventory_filter = _inventory.get_node("%InventoryFilter")
	_inventory_search = _inventory.get_node("%InventorySearch")
	_inventory_scroll = _inventory.get_node("%InventoryScroll")
	_inventory_grid = _inventory.get_node("%PrepInventoryGrid")
	for kind: String in ITEM_TYPES:
		_inventory_filter.add_item(ITEM_TYPES[kind])
		_inventory_filter.set_item_metadata(_inventory_filter.item_count - 1, kind)
	_inventory_filter.item_selected.connect(_on_inventory_filter_changed.unbind(1))
	_inventory_search.text_changed.connect(_on_inventory_filter_changed.unbind(1))
	_inventory_scroll.resized.connect(_update_inventory_columns)
	_inventory_scroll.get_v_scroll_bar().visibility_changed.connect(_update_inventory_columns)
	var skilltree := layout.get_node("%SkillTreeButton") as SrpgCommandTag
	var shop := layout.get_node("%ShopButton") as SrpgCommandTag
	for tag: SrpgCommandTag in [skilltree, shop, _deploy, _launch, _town_button, _back]:
		tag.get_node("Art/Caption").remove_theme_font_override("font")
		tag.get_node("Art/Key").remove_theme_font_override("font")
	var roster_frame := layout.get_node("%PrepRoster") as Control
	_inspector = layout.get_node("%PrepInspector")
	var profile := layout.get_node("%Profile") as VBoxContainer
	var portrait_fit := profile.get_node("PortraitFit") as AspectRatioContainer
	profile.resized.connect(func(): portrait_fit.custom_maximum_size.y = profile.size.x)
	if screen_id == "evolution":
		_tab_content.size_flags_vertical = Control.SIZE_EXPAND_FILL
		_tab_content.alignment = BoxContainer.ALIGNMENT_CENTER
		layout.get_node("%PrepTitle").text = "营地"
		layout.get_node("%RosterTitle").text = "队伍名单"
		layout.get_node("%FooterDescription").text = "选择进化路线，查看熟练度要求和能力变化"
		_deployment.hide()
		_tabs.hide()
		_inspector.hide()
		skilltree.hide()
		shop.hide()
	var content := roster_frame.get_parent() as HBoxContainer
	_launch.pressed.connect(func() -> void: emit_action("prep.launch", {
		"chapter_id": str(model.get("chapter", {}).get("id", "")),
		"unit_ids": _deployed_ids(),
	}))
	content.resized.connect(_layout_body)
	_back.pressed.connect(func() -> void: emit_action("prep.back"))
	skilltree.pressed.connect(func() -> void: emit_action("prep.skilltree", {"unit_id": str(model.get("selected_unit_id", ""))}))
	shop.pressed.connect(func() -> void: emit_action("prep.shop", {"chapter_id": str(model.get("chapter", {}).get("id", ""))}))


func animate_in() -> void:
	_finish_content_transition()
	super.animate_in()


func _layout_body() -> void:
	var frame := _roster.get_node("%PrepRoster") as Control
	var body := frame.get_parent() as HBoxContainer
	_inspector.custom_minimum_size.x = clampf(body.size.x * 0.20, 168.0, 280.0)
	frame.custom_minimum_size.x = 360.0 if _phone else clampf(body.size.x * 0.214, 238.0, 265.0)


func refresh_content(value: Dictionary, reduced: bool) -> void:
	var unit_changed := str(value.get("selected_unit_id", "")) != str(model.get("selected_unit_id", ""))
	var tab_changed := str(value.get("active_tab", "units")) != str(model.get("active_tab", "units"))
	if tab_changed or unit_changed:
		_tab_content.get_parent().scroll_vertical = 0
		_inventory.get_node("%EquipmentScroll").scroll_vertical = 0
	if tab_changed:
		_inventory_scroll.scroll_vertical = 0
	set_model(value)
	reduce_motion = reduced
	if reduce_motion or unit_changed or tab_changed:
		finish_entry_transition()
		_finish_content_transition()
	if reduce_motion or not (unit_changed or tab_changed):
		return
	_content_transition = create_tween().set_parallel()
	var body: Control = _inventory if _inventory.visible else _tab_content
	if _warehouse.visible:
		body = _warehouse
	body.modulate.a = 0.0
	_content_transition.tween_property(body, "modulate:a", 1.0, ComponentThemeScript.SRPG_TRANSITION_SECONDS)


func _finish_content_transition() -> void:
	if _content_transition != null and _content_transition.is_valid():
		_content_transition.kill()
	_tab_content.modulate.a = 1.0
	_inventory.modulate.a = 1.0
	_warehouse.modulate.a = 1.0


func _rebuild() -> void:
	var chapter: Dictionary = model.get("chapter", {})
	_chapter.text = str(chapter.get("name", "未选择章节"))
	if chapter.has("number"):
		_chapter.text = "第 %s 章 · %s" % [str(chapter["number"]), _chapter.text]
	_back.caption = "返回营地" if model.get("town", false) else "返回沙盘"
	_launch.visible = screen_id == "prep" and not model.get("town", false)
	_town_button.visible = _launch.visible and model.get("can_return_town", false)
	_launch.disabled = not bool(model.get("can_launch", false))
	_deploy.visible = _launch.visible
	_deploy.disabled = _launch.disabled
	_rebuild_roster()
	if _inspector.visible:
		_refresh_inspector(_selected_unit())
	_rebuild_tabs()
	_deployment.text = "出征 %d / %d" % [model.get("deployed_count", 0), model.get("deployment_limit", 0)]


func _refresh_inspector(unit: Dictionary) -> void:
	_inspector.get_node("%Profile").visible = not unit.is_empty()
	if unit.is_empty():
		return
	_inspector.get_node("%PrepPortrait/Portrait").texture = _rows.face(unit)
	_inspector.get_node("%PrepName").text = unit.get("name", "")
	_inspector.get_node("%PrepClass").text = "Lv.%s · %s" % [unit.get("level", "—"), unit.get("class_name", "—")]
	for key in ["hp", "mp"]:
		var current := int(unit.get(key, 0))
		var capacity := int(unit.get("max_" + key, 0))
		var field := "%Prep" + str(key).capitalize()
		_inspector.get_node(field).text = "%s   %d / %d" % [key.to_upper(), current, capacity]
		var bar := _inspector.get_node(field + "Bar") as ProgressBar
		bar.max_value = maxi(1, capacity)
		bar.value = current
	_refresh_weapon_ranks(unit.get("weapon_ranks", []))


func _refresh_weapon_ranks(ranks: Array) -> void:
	for cell: PanelContainer in _inspector.get_node("%PrepWeaponRanks").get_children():
		var index := cell.get_index()
		cell.visible = index < ranks.size()
		if not cell.visible:
			continue
		var rank: Dictionary = ranks[index]
		cell.get_node("Row/Icon").texture = Assets.ui_texture("res://assets/ui/weapon_types/%s.svg" % rank.type)
		cell.get_node("Row/Values/Level").text = "Lv.%d" % rank.level
		var mastery := cell.get_node("Row/Values/Mastery") as ProgressBar
		mastery.max_value = WeaponData.MAX_MASTERY
		mastery.value = rank.points
		cell.tooltip_text = "%s · 武器等级 %d · 熟练度 %d/%d" % [
			WeaponData.TYPE_NAMES[rank.type], rank.level, rank.points, WeaponData.MAX_MASTERY]


func _selected_unit() -> Dictionary:
	var selected_id := str(model.get("selected_unit_id", ""))
	var selected: Variant = model.get("selected_unit")
	if selected is Dictionary and not selected.is_empty() and (selected_id.is_empty() or str(selected.get("id", "")) == selected_id):
		return selected
	for value: Variant in model.get("units", []):
		if value is Dictionary and str(value.get("id", "")) == selected_id:
			return value
	return {}


func _deployed_ids() -> Array[String]:
	var ids: Array[String] = []
	for value: Variant in model.get("units", []):
		if value is Dictionary and bool(value.get("deployed", false)):
			ids.append(str(value.get("id", "")))
	return ids


func _rebuild_roster() -> void:
	Ui.clear_children(_roster)
	var units: Array = model.get("units", [])
	if units.is_empty():
		_roster.add_child(Ui.placeholder("暂无可出战单位"))
		return
	for value: Variant in units:
		if not value is Dictionary:
			continue
		var unit: Dictionary = value
		var unit_id := str(unit.get("id", ""))
		var selected := unit_id == str(model.get("selected_unit_id", ""))
		var button := _rows.create(unit, selected, "", _touch_size)
		button.pressed.connect(_select_unit.bind(unit_id))
		_roster.add_child(button)


func _select_unit(unit_id: String) -> void:
	if str(model.get("selected_unit_id", "")) != unit_id:
		var previous := model
		emit_action("prep.select_unit", {"unit_id": unit_id})
		if is_same(model, previous):
			var next := model.duplicate()
			next["selected_unit_id"] = unit_id
			refresh_content(next, reduce_motion)


func _select_tab(tab_id: String) -> void:
	if screen_id != "prep" or not _tabs.has_node(tab_id) or tab_id == str(model.get("active_tab", "units")):
		return
	var previous := model
	emit_action("prep.tab", {"tab_id": tab_id})
	if is_same(model, previous):
		var next := model.duplicate()
		next["active_tab"] = tab_id
		refresh_content(next, reduce_motion)


func _rebuild_tabs() -> void:
	Ui.clear_children(_tab_content)
	var active := str(model.get("active_tab", "units"))
	var unit := _selected_unit()
	var in_inventory := active == "inventory" and screen_id == "prep" and not unit.is_empty()
	_inventory.visible = in_inventory
	_item_detail.visible = in_inventory
	_warehouse.visible = active == "warehouse" and screen_id == "prep"
	_tab_content.get_parent().visible = not in_inventory and not _warehouse.visible
	_tabs.set_active(active)
	if _warehouse.visible:
		_warehouse.set_items(model.get("inventory", []))
		return
	if unit.is_empty():
		_tab_content.add_child(Ui.placeholder("从名册选择单位"))
		return
	if screen_id == "evolution":
		_rebuild_promotions(unit)
		return
	match active:
		"inventory":
			_rebuild_inventory(unit)
			_rebuild_outfit_preview(unit)
			_rebuild_equipment(unit)
		_:
			_rebuild_stats(unit)
			_add_skill_section(unit)
			_touch_labels(_tab_content)


func _add_unit_heading(node_name: String, icon_file: String, caption: String) -> PixelHBox:
	var heading := GradientHeading.instantiate() as Label
	heading.add_theme_stylebox_override("normal", SILVER_HEADING)
	heading.name = node_name
	heading.text = ""
	_tab_content.add_child(heading)
	var header := Ui.hbox(8)
	heading.add_child(Ui.full_rect(header))
	header.offset_left = 8
	header.offset_right = -4
	var icon := Ui.icon(icon_file)
	icon.name = "HeadingIcon"
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(icon)
	var title := Ui.label(caption)
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title.add_theme_font_size_override("font_size", heading.get_theme_font_size("font_size"))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	return header


func _rebuild_stats(unit: Dictionary) -> void:
	_add_unit_heading("StatsHeading", "icon_shield.png", "%s · 角色属性" % unit.get("name", ""))
	var stats: Variant = unit.get("stats", {})
	if not stats is Dictionary or stats.is_empty():
		_tab_content.add_child(Ui.placeholder("属性数据未接入"))
		return
	_add_stat_grid(_tab_content, stats, unit.get("stat_bonuses", {}), unit.get("equipment", {}))
	var description := str(unit.get("description", ""))
	if not description.is_empty():
		_tab_content.add_child(Ui.label(description, ComponentThemeScript.SRPG_TEXT, true))


## 背包页签：条目按自适应网格平铺（1–6 列，列数随可用宽度重算）。
func _on_inventory_filter_changed() -> void:
	_inventory_scroll.scroll_vertical = 0
	_rebuild_inventory(_selected_unit())


func _rebuild_inventory(unit: Dictionary) -> void:
	Ui.clear_children(_inventory_grid)
	var items: Array = model.get("inventory", [])
	var kind := str(_inventory_filter.get_item_metadata(_inventory_filter.selected))
	var query := _inventory_search.text.strip_edges()
	var heading := _item_detail.get_node("Body/Heading") as Label
	var description := _item_detail.get_node("Body/Description") as Label
	var selected := false
	for value: Variant in items:
		if not value is Dictionary or (not kind.is_empty() and value.get("type", "") != kind):
			continue
		var item_name := str(value.get("name", ""))
		var effect := str(value.get("description", value.get("desc", "")))
		if not query.is_empty() and item_name.findn(query) < 0 and effect.findn(query) < 0:
			continue
		var cell := _make_inventory_cell(value, unit)
		_inventory_grid.add_child(cell)
		if value.get("id") == model.get("selected_entry_id", ""):
			selected = true
			cell.skin = ComponentThemeScript.SRPG_ROSTER_SELECTED
			heading.text = "%s · %s" % [item_name, _inventory_caption(value)]
			description.text = effect
	var count := _inventory_grid.get_child_count()
	if kind.is_empty() and query.is_empty():
		var style := _inventory_grid.get_theme_stylebox("normal", ComponentThemeScript.SRPG_PICKER_ROW)
		for index in range(count, ItemData.inventory_slot_count()):
			var slot := Panel.new()
			slot.name = "EmptySlot_%d" % index
			slot.custom_minimum_size = Vector2.ONE * INVENTORY_CELL_SIZE
			slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
			slot.add_theme_stylebox_override("panel", style)
			_inventory_grid.add_child(slot)
	var empty := _inventory.get_node("%InventoryEmpty") as Label
	empty.text = "背包为空" if items.is_empty() else "没有符合条件的物品"
	empty.visible = _inventory_grid.get_child_count() == 0
	_inventory_scroll.visible = not empty.visible
	var use_seal := _item_detail.get_node("%UseReclassSeal") as Button
	use_seal.visible = selected and model.get("selected_entry_id", "") == ItemData.RECLASS_SEAL
	if use_seal.visible:
		use_seal.disabled = not unit.get("can_transfer", false)
		use_seal.text = "当前角色无法同阶转职" if use_seal.disabled else "对%s使用转职证" % unit.name
	if not selected:
		heading.text = "共享背包 · %d 种物品" % count
		description.text = "选择物品查看效果" if count else ("调整筛选或搜索条件" if not items.is_empty() else "暂无物品")
	heading.tooltip_text = heading.text if selected else ""
	description.tooltip_text = description.text if selected else ""
	_update_inventory_columns()


func _update_inventory_columns() -> void:
	if not _inventory_scroll.visible:
		return
	var width := _inventory_scroll.size.x
	var scrollbar := _inventory_scroll.get_v_scroll_bar()
	if scrollbar.visible:
		width -= scrollbar.get_combined_minimum_size().x
	if width <= 0.0:
		return
	var step := INVENTORY_CELL_SIZE + _inventory_grid.h_gap
	var columns := clampi(int((width + _inventory_grid.h_gap) / step), 1, INVENTORY_MAX_COLUMNS)
	columns = clampi(columns, 1, maxi(1, _inventory_grid.get_child_count()))
	if _inventory_grid.columns != columns:
		_inventory_grid.columns = columns


func _make_inventory_cell(entry: Dictionary, unit: Dictionary) -> SrpgButton:
	var entry_id := str(entry.get("id", ""))
	var button := Ui.button("", "", ComponentThemeScript.SRPG_PICKER_ROW)
	button.name = "SelectEntry_%s" % entry_id
	button.custom_minimum_size = Vector2.ONE * INVENTORY_CELL_SIZE
	button.tooltip_text = "%s · %s" % [entry.get("name", entry_id), _inventory_caption(entry)]
	var effect := str(entry.get("description", entry.get("desc", "")))
	if not effect.is_empty():
		button.tooltip_text += "\n" + effect
	button.pressed.connect(func() -> void:
		emit_action("prep.select_entry", {"unit_id": str(unit.get("id", "")), "entry_id": entry_id}))
	var art := _entry_icon(entry, "icon_potion.png", 52)
	art.name = "ItemIcon"
	button.add_child(art)
	art.set_anchors_preset(Control.PRESET_CENTER)
	art.offset_left = -art.custom_minimum_size.x / 2
	art.offset_top = -art.custom_minimum_size.y / 2
	art.offset_right = -art.offset_left
	art.offset_bottom = -art.offset_top
	var amount := Ui.label(_inventory_caption(entry), ComponentThemeScript.SRPG_CAPTION)
	amount.name = "StackCount"
	amount.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	amount.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	amount.add_theme_color_override("font_color", Color.WHITE)
	amount.add_theme_color_override("font_outline_color", Color.BLACK)
	amount.add_theme_constant_override("outline_size", 4)
	button.add_child(amount)
	amount.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	amount.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	amount.grow_vertical = Control.GROW_DIRECTION_BEGIN
	amount.offset_left = -INVENTORY_CELL_SIZE + 5
	amount.offset_top = -24
	amount.offset_right = -5
	amount.offset_bottom = -3
	return button


func _card_captions(button: Button, art: TextureRect) -> PixelVBox:
	var margin := PixelMargin.new()
	margin.set_margin_all(8)
	margin.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED
	button.add_child(Ui.full_rect(margin))
	var line := Ui.hbox(8)
	margin.add_child(line)
	art.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(art)
	var captions := Ui.vbox(2)
	captions.alignment = BoxContainer.ALIGNMENT_CENTER
	captions.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(captions)
	return captions


func _inventory_caption(entry: Dictionary) -> String:
	return "×%d" % int(entry.get("count", 1))


func _entry_icon(entry: Dictionary, fallback_file: String, extent: int) -> TextureRect:
	var art := Ui.icon(fallback_file, UIThemeScript.SRPG_DARK_GOLD, extent)
	var icon: Variant = entry.get("icon", null)
	if icon is Texture2D:
		art.texture = icon
		art.self_modulate = Color.WHITE
		art.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	return art


func _add_stat_grid(parent: PixelVBox, stats: Dictionary, bonuses: Dictionary, equipment: Dictionary) -> void:
	var grid := Ui.grid(2)
	grid.h_gap = 8
	grid.v_gap = 5
	parent.add_child(grid)
	var keys := STAT_LABELS.keys()
	for index in keys.size():
		var key: String = keys[index]
		var label: String = STAT_LABELS[key]
		if not stats.has(key) and not stats.has(label):
			continue
		var base := int(stats.get(key, stats.get(label, 0)))
		var bonus := int(bonuses.get(key, 0))
		var total := base + bonus
		var thresholds: Array = GRADE_THRESHOLDS.get(key, GRADE_THRESHOLDS.default)
		var grade := thresholds.bsearch(total, false)
		var edge := Color(UIThemeScript.SRPG_DARK_GOLD, 0.6) if bonus else Color(UIThemeScript.SRPG_PARCHMENT, 0.16)
		var cell := Ui.info_card(edge, 3 if bonus else 1, 4)
		cell.name = "PrepStat_" + key
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(cell)
		var values := Ui.hbox(6)
		cell.add_child(values)
		values.add_child(StatIcons.icon(index))
		var caption := Ui.label(label)
		caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		values.add_child(caption)
		values.add_child(Ui.label(str(base)))
		if bonus:
			var amount := Ui.label("%+d" % bonus, ComponentThemeScript.SRPG_GREEN if bonus > 0 else ComponentThemeScript.SRPG_RED)
			amount.name = "Bonus"
			amount.tooltip_text = _bonus_tooltip(key, equipment)
			amount.mouse_filter = Control.MOUSE_FILTER_PASS
			values.add_child(amount)
		var badge := StatIcons.icon(keys.size() + grade)
		badge.name = "Grade"
		badge.tooltip_text = "%s %d · %s 级" % [label, total, StatIcons.GRADES[grade]]
		values.add_child(badge)


func _bonus_tooltip(key: String, equipment: Dictionary) -> String:
	var lines := PackedStringArray()
	for slot in _equipment_slots(equipment):
		var entry: Dictionary = equipment[slot]
		var stats: Dictionary = entry.get("stats", {})
		if int(stats.get(key, 0)) != 0:
			lines.append("%s　%s" % [entry.name, _equipment_changes({}, stats)])
	return "\n".join(lines)


func _rebuild_outfit_preview(unit: Dictionary) -> void:
	var host := _inventory.get_node("%OutfitPreview") as Control
	var weapon_id := StringName(unit.get("equipped_weapon_id", ""))
	var look := [unit.get("id"), unit.get("look"), unit.get("mount_id"), weapon_id]
	if host.get_meta("look", []) == look:
		return
	host.set_meta("look", look)
	Ui.clear_children(host)
	var held := {}
	if WeaponData.WEAPONS.has(weapon_id):
		var weapon: Dictionary = WeaponData.WEAPONS[weapon_id]
		if weapon_id == &"steelSword" and not weapon.has("assetId"):
			weapon = weapon.merged({assetId = "weapon_greatsword"})
		var actor := {classId = unit.class_id, characterId = unit.character_id,
			jobOutfit = unit.job_outfit, mountId = unit.mount_id, weapon = weapon}
		held = preload("res://scripts/iso/weapon_visual.gd").resolve(actor, model.get("chapter", {}))
	host.add_child(Ui.full_rect(Ui.unit_preview(unit, Vector2.ZERO, held)))
	_inventory.get_node("%SwitchOutfit").disabled = not unit.get("can_customize", true)


func show_outfit_picker(roster: Array, leader_id: String, require_flight: bool) -> void:
	if not _inventory.is_visible_in_tree() or _picker_layer != null:
		return
	var party := Wardrobe.party_members(roster, leader_id)
	var selected := str(_selected_unit().id)
	var index := party.find_custom(func(u): return str(u.id) == selected)
	if index < 0:
		return
	var member: Dictionary = party[index]
	var opener := _inventory.get_node("%SwitchOutfit") as Button
	var layer := _picker_panel(preload("res://ui/layouts/prep_equipment.tscn"), opener)
	layer.get_node("%Heading").text = "◆   %s · 切换外观" % member.name
	layer.get_node("%Current").hide()
	var close := layer.get_node("%PrepPickerClose") as Button
	close.tooltip_text = "关闭换装"
	close.pressed.connect(_close_picker)
	var tabs := layer.get_node("%OutfitTabs") as HBoxContainer
	tabs.show()
	var outfits := tabs.get_node("Outfits") as SrpgButton
	var mounts := tabs.get_node("Mounts") as SrpgButton
	outfits.disabled = not FreeCharacterSheet.can_dress(member)
	mounts.disabled = not Riding.supports(member)
	var locked: bool = require_flight and member.townLeader
	outfits.pressed.connect(_list_looks.bind(party, member, false, locked))
	mounts.pressed.connect(_list_looks.bind(party, member, true, locked))
	_list_looks(party, member, outfits.disabled, locked)


func _list_looks(party: Array, member: Dictionary, mounts: bool, locked: bool) -> void:
	var tabs := _picker_layer.get_node("%OutfitTabs")
	tabs.get_node("Outfits").skin = ComponentThemeScript.SRPG_TAB if mounts else ComponentThemeScript.SRPG_TAB_ACTIVE
	tabs.get_node("Mounts").skin = ComponentThemeScript.SRPG_TAB_ACTIVE if mounts else ComponentThemeScript.SRPG_TAB
	var list := _picker_layer.get_node("%Options") as VBoxContainer
	Ui.clear_children(list)
	_picker_layer.get_node("%PrepPickerScroll").scroll_vertical = 0
	var ids := Riding.MOUNTS if mounts else [""] + FreeCharacterSheet.Outfits.JOBS.keys()
	var current := String(member.get("outfitId", member.classId)) if member.get("jobOutfit", false) else ""
	if mounts:
		current = Riding.selected(member)
	for id: String in ids:
		var label: String = Riding.LABELS[id] if mounts else Wardrobe.outfit_name(id, member)
		var thumbnail := _look_thumbnail(member, id, mounts)
		var row := Ui.button(label + ("　· 当前" if current == id else ""), thumbnail, ComponentThemeScript.SRPG_PICKER_ROW)
		row.name = ("PrepMount_" if mounts else "PrepOutfit_") + (id if not id.is_empty() else "default")
		row.custom_minimum_size.y = 120
		row.alignment = HORIZONTAL_ALIGNMENT_LEFT
		row.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		row.expand_icon = true
		row.icon_size = 104
		row.disabled = mounts and locked and not Riding.is_flying_mount(id)
		if row.disabled:
			row.tooltip_text = "空中队长须骑飞龙或天马"
		if current == id:
			row.pressed.connect(_close_picker)
			_focus_if_visible.call_deferred(row)
		else:
			row.pressed.connect(_apply_look.bind(party, member, id, mounts))
		list.add_child(row)


func _look_thumbnail(member: Dictionary, id: String, mounts: bool) -> Texture2D:
	var preview := member.duplicate()
	if not mounts:
		Wardrobe.set_outfit(preview, id)
	var look := FreeCharacterSheet.look_for_unit(preview)
	if mounts and not id.is_empty():
		return Riding.frame(look, 0 if Riding.is_horse(id) else 2, 1, 0, id)
	return FreeCharacterSheet.atlas_cell(look, 10, 0)


func _apply_look(party: Array, member: Dictionary, id: String, mounts: bool) -> void:
	if mounts:
		Wardrobe.set_mount(member, id)
	else:
		Wardrobe.set_outfit(member, id)
	_close_picker()
	emit_action("prep.apply_wardrobe", {"members": party})


func _rebuild_equipment(unit: Dictionary) -> void:
	var slots := _inventory.get_node("%EquipmentSlots") as VBoxContainer
	Ui.clear_children(slots)
	var equipment: Variant = unit.get("equipment", {})
	if not equipment is Dictionary or equipment.is_empty():
		slots.add_child(Ui.placeholder("装备数据未接入"))
		return
	for slot: String in _equipment_slots(equipment):
		var entry: Variant = equipment.get(slot, {})
		if not entry is Dictionary:
			entry = {}
		slots.add_child(_make_slot_row(slot, entry, unit))


func _equipment_slots(equipment: Dictionary) -> Array[String]:
	var slots: Array[String] = []
	for slot: String in EQUIPMENT_SLOT_ORDER:
		if equipment.has(slot):
			slots.append(slot)
	for key: Variant in equipment:
		var slot := str(key)
		if not slots.has(slot):
			slots.append(slot)
	return slots


func _make_slot_row(slot: String, entry: Dictionary, unit: Dictionary) -> SrpgButton:
	var slot_label := str(entry.get("slot_label", slot))
	var button := Ui.button("", "", ComponentThemeScript.SRPG_PICKER_ROW)
	button.name = "PrepSlot_%s" % slot
	button.custom_minimum_size.y = 64
	var equipped_id := str(entry.get("id", ""))
	var current_name := str(entry.get("name", ""))
	if current_name.is_empty() or current_name == "（未装备）":
		current_name = "空槽"
	button.tooltip_text = "%s：%s\n%s" % [slot_label, current_name,
		"点击选择替换装备" if not equipped_id.is_empty() else "点击选择装备"]
	button.pressed.connect(func() -> void: _open_equipment_picker(slot, unit, button))
	var art := _entry_icon(entry, str(SLOT_ICONS.get(slot, "icon_scroll.png")), 32)
	art.name = "PrepSlotIcon_%s" % slot
	if equipped_id.is_empty():
		art.self_modulate = Color(UIThemeScript.SRPG_PARCHMENT, 0.45)
	var captions := _card_captions(button, art)
	var caption := Ui.label(slot_label, ComponentThemeScript.SRPG_GOLD)
	caption.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	captions.add_child(caption)
	var item := Ui.label(current_name, ComponentThemeScript.SRPG_MUTED if equipped_id.is_empty() else ComponentThemeScript.SRPG_TEXT)
	item.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	captions.add_child(item)
	return button


## 单位页技能区：左图标右信息的只读列表。
func _add_skill_section(unit: Dictionary) -> void:
	var header := _add_unit_heading("SkillsHeading", "icon_flame.png", "技能")
	var skills: Variant = unit.get("skills", [])
	if not skills is Array or skills.is_empty():
		header.add_child(Ui.label("0 项", ComponentThemeScript.SRPG_CAPTION))
		_tab_content.add_child(Ui.placeholder("技能数据未接入"))
		return
	header.add_child(Ui.label("%d 项" % skills.size(), ComponentThemeScript.SRPG_CAPTION))
	var grid := Ui.grid(2)
	_tab_content.add_child(grid)
	for value: Variant in skills:
		var card := _make_skill_row(value) if value is Dictionary else Ui.label(str(value), ComponentThemeScript.SRPG_TEXT, true)
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(card)
	if skills.size() == 1:
		grid.add_child(Ui.spacer(false))


func _make_skill_row(skill: Dictionary) -> Control:
	var card := Ui.info_card(Color(UIThemeScript.SRPG_PARCHMENT, 0.12), 1, 8)
	card.name = "PrepSkillRow_%s" % str(skill.get("id", ""))
	var body := Ui.vbox(5)
	card.add_child(body)
	var header := Ui.hbox(8)
	body.add_child(header)
	var icon := _entry_icon(skill, str(SKILL_TYPE_ICONS.get(str(skill.get("type", "")), "icon_scroll.png")), 32)
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(icon)
	var info := Ui.vbox(2)
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(info)
	var title := Ui.hbox(4)
	info.add_child(title)
	var skill_name := Ui.label(str(skill.get("name", "")), ComponentThemeScript.SRPG_TEXT, true)
	skill_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_child(skill_name)
	var element := str(skill.get("element", ""))
	if ELEMENT_NAMES.has(element):
		var texture := AtlasTexture.new()
		texture.atlas = ELEMENT_ATLAS
		texture.region = Rect2(ELEMENT_NAMES.keys().find(element) * 32, 0, 32, 32)
		var badge := TextureRect.new()
		badge.name = "SkillElement"
		badge.texture = texture
		badge.custom_minimum_size = Vector2(18, 18)
		badge.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		badge.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		badge.tooltip_text = ELEMENT_NAMES[element] + "属性"
		badge.mouse_filter = Control.MOUSE_FILTER_PASS
		title.add_child(badge)
	info.add_child(Ui.label(_skill_caption(skill), ComponentThemeScript.SRPG_CAPTION, true))
	var desc := Ui.label(str(skill.get("desc", "")), ComponentThemeScript.SRPG_CAPTION, true)
	desc.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	desc.max_lines_visible = 2
	desc.mouse_filter = Control.MOUSE_FILTER_PASS
	desc.tooltip_text = desc.text
	body.add_child(desc)
	return card


func _skill_caption(skill: Dictionary) -> String:
	var parts: Array[String] = []
	var mp := int(skill.get("mp_cost", 0))
	if mp > 0:
		parts.append("MP %d" % mp)
	var cooldown := int(skill.get("cooldown", 0))
	if cooldown > 0:
		parts.append("冷却 %d" % cooldown)
	var range_value: Variant = skill.get("range", null)
	if range_value is Array and not (range_value as Array).is_empty():
		var values: Array = range_value
		if values.size() >= 2 and str(values[0]) == str(values[1]):
			parts.append("射程 %s" % str(values[0]))
		elif values.size() >= 2:
			parts.append("射程 %s-%s" % [str(values[0]), str(values[1])])
		else:
			parts.append("射程 %s" % str(values[0]))
	if parts.is_empty():
		parts.append(str(skill.get("type", "技能")))
	return " · ".join(parts)


func _rebuild_promotions(unit: Dictionary) -> void:
	if unit.get("promotions", []).is_empty():
		var highest := ProfessionData.ADVANCED_BASE.has(unit.get("class_id", ""))
		_tab_content.add_child(Ui.placeholder("%s · 已达到最高阶" % unit.class_name if highest else "暂无进化方向"))
		return
	_build_job_tree(_tab_content, unit, unit.promotions)


func show_transfer_picker(options: Array) -> void:
	if _picker_layer != null or not _inventory.is_visible_in_tree() or options.is_empty():
		return
	var unit := _selected_unit()
	var layer := _picker_panel(preload("res://ui/layouts/prep_transfer.tscn"), _item_detail.get_node("%UseReclassSeal"))
	layer.get_node("%Heading").text = "◆   %s · 同阶转职" % unit.name
	layer.get_node("%PrepPickerClose").pressed.connect(_close_picker)
	_build_job_tree(layer.get_node("%Options"), unit, options)


func _build_job_tree(host: Control, unit: Dictionary, options: Array) -> void:
	var layer := preload("res://ui/layouts/prep_promotion.tscn").instantiate()
	host.add_child(layer)
	var source := layer.get_node("%Source") as VBoxContainer
	var links := layer.get_node("%Links") as Control
	var branches := layer.get_node("%PromotionBranches") as VBoxContainer
	var detail := layer.get_node("%Detail") as VBoxContainer
	var first: Dictionary = options.front()
	var preview := Ui.unit_preview(unit, Vector2(88, 88))
	preview.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	source.add_child(preview)
	var current := Ui.label(unit.class_name, ComponentThemeScript.SRPG_GOLD)
	current.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	source.add_child(current)
	source.add_child(Ui.label("转职证 ×%d" % first.seals if first.transfer else "%s熟练度 %d/%d" % [WeaponData.TYPE_NAMES[first.kind], first.points, WeaponData.MAX_MASTERY], ComponentThemeScript.SRPG_CAPTION))
	var group := ButtonGroup.new()
	var selected := 0
	for index in options.size():
		var option: Dictionary = options[index]
		var advanced: bool = not option.transfer and ProfessionData.ADVANCED_BASE.has(option.id)
		var label := ("进阶 · " if advanced else "") + str(option.name)
		var button := Ui.button(label, ProfessionVisual.profession_icon(option.id), ComponentThemeScript.SRPG_BLADE_BUTTON)
		button.name = "Path_" + str(option.id)
		button.expand_icon = true
		button.add_theme_constant_override("icon_max_width", 26)
		button.custom_minimum_size.y = 60
		button.toggle_mode = true
		button.button_group = group
		button.tooltip_text = "同阶转职消耗一张转职证，持有 %d 张" % option.seals if option.transfer else "%s熟练度 %d / %d" % [WeaponData.TYPE_NAMES[option.kind], option.points, option.required]
		var cost := Ui.label("转职证" if option.transfer else "%s %d" % [WeaponData.TYPE_NAMES[option.kind], option.required], ComponentThemeScript.SRPG_GOLD if option.available else ComponentThemeScript.SRPG_CAPTION)
		cost.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		cost.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		cost.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		cost.offset_right = -18
		button.add_child(cost)
		if option.available and not option.transfer:
			selected = index
		elif not option.available:
			button.self_modulate = Color(0.72, 0.75, 0.82)
		branches.add_child(button)
		button.pressed.connect(func() -> void:
			_show_promotion(detail, unit, option)
			links.queue_redraw())
	links.draw.connect(func() -> void:
		var start := Vector2(0, links.size.y * 0.5)
		var joint := start + Vector2(links.size.x * 0.48, 0)
		for active in [false, true]:
			for branch: Button in branches.get_children():
				if not branch.visible or branch.button_pressed != active:
					continue
				var end := Vector2(links.size.x, branch.get_rect().get_center().y)
				var color := UIThemeScript.SRPG_DARK_GOLD if active else Color("535460")
				links.draw_polyline(PackedVector2Array([start, joint, Vector2(joint.x, end.y), end]), color, 3 if active else 1))
	branches.sort_children.connect(links.queue_redraw)
	var pager := layer.get_node("%BranchPage") as Button
	var page_count := ceili(options.size() / 5.0)
	pager.visible = page_count > 1
	var select_branch := func(index: int) -> void:
		var page := floori(index / 5.0)
		pager.text = "翻页 %d/%d" % [page + 1, page_count]
		for branch in branches.get_children():
			branch.visible = floori(branch.get_index() / 5.0) == page
		var active := branches.get_child(index) as Button
		active.button_pressed = true
		_show_promotion(detail, unit, options[index])
		links.queue_redraw()
	pager.pressed.connect(func() -> void:
		var page := floori(group.get_pressed_button().get_index() / 5.0)
		select_branch.call(((page + 1) % page_count) * 5))
	select_branch.call(selected)


func _show_promotion(detail: VBoxContainer, unit: Dictionary, option: Dictionary) -> void:
	Ui.clear_children(detail)
	var job := ProfessionData.get_profession(option.id)
	var movement := {"foot": "步行", "armor": "重甲", "cavalry": "乘骑", "flying": "飞行"}
	detail.add_child(Ui.label("%s · %s" % [job.name, job.title], ComponentThemeScript.SRPG_TITLE))
	detail.add_child(Ui.label("%s  /  %s  /  射程 %d–%d" % [WeaponData.TYPE_NAMES[job.weaponType],
		movement[job.moveType], job.attackRange[0], job.attackRange[1]], ComponentThemeScript.SRPG_GOLD))
	var skills := SkillData.default_skills_for(job).map(func(id): return SkillData.skill_name(id))
	detail.add_child(Ui.label("职业技能  " + ("、".join(skills) if not skills.is_empty() else "无"), ComponentThemeScript.SRPG_CAPTION, true))
	detail.add_child(Ui.divider())
	detail.add_child(Ui.label("基础能力变化（不含装备）", ComponentThemeScript.SRPG_CAPTION))
	var grid := Ui.grid(2)
	grid.name = "PromotionStats"
	detail.add_child(grid)
	for key in STAT_LABELS:
		var before := int(unit.stats.get(key, 0))
		var after := int(option.stats[key])
		var stat := Ui.label("%s  %d → %d" % [STAT_LABELS[key], before, after])
		stat.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if before != after:
			stat.add_theme_color_override("font_color", Color("87debb") if after > before else Color("ff9987"))
		grid.add_child(stat)
	detail.add_child(Ui.spacer())
	var text := "进化为" + str(job.name) if option.available else "%s熟练度还差 %d 点" % [WeaponData.TYPE_NAMES[option.kind], option.required - option.points]
	if option.transfer:
		text = "转职为%s · 消耗转职证 ×1" % job.name
	var confirm := preload("res://ui/components/modal_action.tscn").instantiate() as Button
	confirm.text = text
	confirm.icon = Assets.ui_texture("icon_check.png" if option.available else "icon_lock.png")
	confirm.name = "ConfirmTransfer" if option.transfer else "ConfirmPromotion"
	confirm.disabled = not option.available
	confirm.pressed.connect(func() -> void:
		if option.available:
			if option.transfer:
				_close_picker()
			emit_action("prep.transfer" if option.transfer else "prep.appearance", {"unit_id": unit.id, "job": option.id, "job_outfit": unit.job_outfit}))
	detail.add_child(confirm)


## 装备替换面板、遮罩及焦点恢复。
func _picker_panel(scene: PackedScene, opener: Control) -> ColorRect:
	_close_picker()
	var layer := scene.instantiate() as ColorRect
	var frame := layer.get_child(0) as SrpgFrame
	var bounds := frame.size
	add_child(layer)
	layer.gui_input.connect(_on_picker_layer_input)
	_picker_layer = layer
	_picker_opener = opener if opener != null and is_instance_valid(opener) else null
	_picker_frame = frame
	var fit := func() -> void:
		var available := layer.size - Vector2.ONE * (2.0 * ComponentThemeScript.SRPG_SCREEN_MARGIN)
		frame.size = available.clamp(Vector2.ZERO, bounds)
		frame.position = (layer.size - frame.size) * 0.5
	layer.resized.connect(fit)
	fit.call()
	return layer


func _open_equipment_picker(slot: String, unit: Dictionary, opener: Control = null) -> void:
	var unit_id := str(unit.get("id", ""))
	var equipment: Variant = unit.get("equipment", {})
	var current: Dictionary = {}
	if equipment is Dictionary and equipment.has(slot) and equipment.get(slot) is Dictionary:
		current = equipment.get(slot)
	var slot_label := str(current.get("slot_label", slot))
	var current_id := str(current.get("id", ""))
	var current_name := str(current.get("name", ""))
	if current_name.is_empty() or current_name == "（未装备）":
		current_name = "空槽"
	var layer := _picker_panel(preload("res://ui/layouts/prep_equipment.tscn"), opener)
	layer.get_node("%Heading").text = "◆   %s · 替换装备" % slot_label
	layer.get_node("%Current").text = "%s · 当前：%s" % [str(unit.get("name", "未命名")), current_name]
	var close := layer.get_node("%PrepPickerClose") as Button
	close.pressed.connect(_close_picker)
	var list := layer.get_node("%Options") as VBoxContainer
	if not current_id.is_empty():
		var unequip := preload("res://ui/components/modal_action.tscn").instantiate() as Button
		unequip.text = "卸下当前装备"
		unequip.name = "PrepPickerUnequip"
		unequip.tooltip_text = "%s · %s" % [slot_label, current_name]
		unequip.disabled = not bool(current.get("can_unequip", true))
		unequip.pressed.connect(func() -> void:
			_close_picker()
			emit_action("prep.unequip", {"unit_id": unit_id, "slot": slot}))
		list.add_child(unequip)
	var catalog: Variant = unit.get("catalog", model.get("catalog", []))
	var shown := 0
	if catalog is Array:
		for value: Variant in catalog:
			if not value is Dictionary:
				continue
			var entry: Dictionary = value
			var entry_slot := str(entry.get("slot", ""))
			if not entry_slot.is_empty() and entry_slot != slot:
				continue
			list.add_child(_make_picker_row(entry, unit_id, current))
			shown += 1
	if shown == 0 and current_id.is_empty():
		list.add_child(Ui.placeholder("该槽位暂无可选装备"))
	_focus_if_visible.call_deferred(close)


func _equipment_changes(current: Dictionary, candidate: Dictionary) -> String:
	var changes: Array[String] = []
	for key: String in STAT_LABELS:
		var diff := int(candidate.get(key, 0)) - int(current.get(key, 0))
		if diff != 0:
			changes.append("%s %+d" % [STAT_LABELS[key], diff])
	return "  ".join(changes)


func _make_picker_row(entry: Dictionary, unit_id: String, current: Dictionary) -> Control:
	var entry_id := str(entry.get("id", ""))
	var equipped := bool(entry.get("equipped", false))
	var can_equip := bool(entry.get("can_equip", false))
	var status_text := "可装备"
	var status_variation: StringName = ComponentThemeScript.SRPG_GOLD
	var button := Ui.button("", "", ComponentThemeScript.SRPG_PICKER_ROW)
	button.name = "PrepPick_%s" % entry_id
	button.custom_minimum_size.y = 48
	var replace_broken := bool(entry.get("replace_broken", false))
	button.disabled = (equipped and not replace_broken) or not can_equip
	if replace_broken and can_equip:
		status_text = "补领"
	elif equipped:
		status_text = "已装备"
		status_variation = ComponentThemeScript.SRPG_GREEN
	elif not can_equip:
		status_text = "不可装备"
		status_variation = ComponentThemeScript.SRPG_MUTED
	button.tooltip_text = str(entry.get("reason", "")) if not can_equip else str(entry.get("description", entry.get("desc", "")))
	button.pressed.connect(func() -> void:
		_close_picker()
		var id := str(entry.get("weapon_id", entry_id)) if replace_broken else entry_id
		emit_action("prep.equip", {"unit_id": unit_id, "entry_id": id, "replace_broken": replace_broken}))
	var margin := PixelMargin.new()
	margin.set_margin_all(8)
	margin.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED
	button.add_child(Ui.full_rect(margin))
	var line := Ui.hbox(8)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(line)
	line.add_child(_entry_icon(entry, str(SLOT_ICONS.get(str(entry.get("slot", "")), "icon_swords.png")), 30))
	var name_label := Ui.label(str(entry.get("name", entry_id)))
	var durability := str(entry.get("durability", ""))
	if not durability.is_empty():
		name_label.text += " · " + durability
		var note := "应急补领一件放入背包" if replace_broken else button.tooltip_text
		button.tooltip_text = "耐久 " + durability + (" · " + note if not note.is_empty() else "")
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var body := Ui.vbox(2)
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(body)
	body.add_child(name_label)
	if not equipped and not replace_broken and entry.has("stats"):
		var changes := _equipment_changes(current.get("stats", {}), entry["stats"])
		if not changes.is_empty():
			var delta := Ui.label(changes, ComponentThemeScript.SRPG_CAPTION, true)
			delta.name = "EquipmentChanges"
			body.add_child(delta)
			button.custom_minimum_size.y = 16 + body.get_combined_minimum_size().y
			body.minimum_size_changed.connect(func():
				button.custom_minimum_size.y = maxf(48, 16 + body.get_combined_minimum_size().y))
	var status := Ui.label(status_text, status_variation)
	status.custom_minimum_size.x = 68
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	line.add_child(status)
	return button


func _close_picker() -> void:
	var opener := _picker_opener
	_picker_opener = null
	if is_instance_valid(_picker_layer):
		var layer := _picker_layer
		_picker_layer = null
		_picker_frame = null
		layer.queue_free()
	if is_instance_valid(opener):
		_focus_if_visible.call_deferred(opener)


func _on_picker_layer_input(event: InputEvent) -> void:
	if not is_instance_valid(_picker_layer) or not is_instance_valid(_picker_frame):
		return
	if event is InputEventMouseButton and event.pressed:
		var click := event as InputEventMouseButton
		if not _picker_frame.get_global_rect().has_point(click.global_position):
			_close_picker()


func blocks_footer_input(_button: BaseButton) -> bool:
	return _picker_layer != null


func _unhandled_input(event: InputEvent) -> void:
	if _picker_layer == null or not visible:
		return
	if event.is_action_pressed(&"ui_cancel"):
		_close_picker()
		get_viewport().set_input_as_handled()


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and not visible:
		_close_picker()


func _exit_tree() -> void:
	_close_picker()
	super._exit_tree()

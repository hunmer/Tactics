## 出击名册与整备页签，装备替换走弹层。
extends SrpgView

const Ui = preload("res://ui/srpg/srpg_ui.gd")
const Assets = preload("res://ui/srpg/srpg_assets.gd")
const UIThemeScript = preload("res://scripts/ui/ui_theme.gd")
const StatIcons := preload("res://ui/srpg/srpg_stat_icons.gd")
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
const INVENTORY_CELL_WIDTH := 168
const INVENTORY_CELL_HEIGHT := 76
const INVENTORY_MAX_COLUMNS := 6

var _chapter: Label
var _deployment: Label
var _roster: PixelVBox
var _tabs: HFlowContainer
var _tab_content: PixelVBox
var _inspector: Control
var _faces: Dictionary = {}
var _back: SrpgButton
var _deploy: SrpgButton
var _launch: SrpgButton
var _item_detail: PanelContainer
var _content_transition: Tween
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
	var skilltree := layout.get_node("%SkillTreeButton") as Button
	var shop := layout.get_node("%ShopButton") as Button
	var roster_frame := layout.get_node("%PrepRoster") as Control
	_inspector = layout.get_node("%PrepInspector")
	var profile := layout.get_node("%Profile") as VBoxContainer
	var portrait_fit := profile.get_node("PortraitFit") as AspectRatioContainer
	profile.resized.connect(func(): portrait_fit.custom_maximum_size.y = profile.size.x)
	if screen_id == "evolution":
		layout.get_node("%PrepTitle").text = "营地"
		layout.get_node("%RosterTitle").text = "队伍名单"
		layout.get_node("%FooterDescription").text = "选择职业分支，比较转职前后的能力"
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
	_tab_content.resized.connect(_update_inventory_columns)


func animate_in() -> void:
	_finish_content_transition()
	super.animate_in()


func _layout_body() -> void:
	var frame := _roster.get_node("%PrepRoster") as Control
	var body := frame.get_parent() as HBoxContainer
	_inspector.custom_minimum_size.x = clampf(body.size.x * 0.20, 168.0, 280.0)
	frame.custom_minimum_size.x = 360.0 if _phone else clampf(body.size.x * 0.214, 208.0, 265.0)


func refresh_content(value: Dictionary, reduced: bool) -> void:
	var unit_changed := str(value.get("selected_unit_id", "")) != str(model.get("selected_unit_id", ""))
	var tab_changed := str(value.get("active_tab", "units")) != str(model.get("active_tab", "units"))
	if tab_changed or unit_changed:
		_tab_content.get_parent().scroll_vertical = 0
	# 换装一次应用全队，切换名册时保留尚未提交的服装、坐骑和队列。
	if unit_changed and not tab_changed and value.get("active_tab") == "wardrobe":
		var wardrobe := _tab_content.get_node_or_null("Wardrobe")
		if wardrobe != null:
			value = value.duplicate()
			value["wardrobe_roster"] = wardrobe.members
	set_model(value)
	reduce_motion = reduced
	if reduce_motion or unit_changed or tab_changed:
		finish_entry_transition()
		_finish_content_transition()
	if reduce_motion or not (unit_changed or tab_changed):
		return
	_content_transition = create_tween().set_parallel()
	_tab_content.modulate.a = 0.0
	_content_transition.tween_property(_tab_content, "modulate:a", 1.0, ComponentThemeScript.SRPG_TRANSITION_SECONDS)


func _finish_content_transition() -> void:
	if _content_transition != null and _content_transition.is_valid():
		_content_transition.kill()
	_tab_content.modulate.a = 1.0


func _rebuild() -> void:
	var chapter: Dictionary = model.get("chapter", {})
	_chapter.text = str(chapter.get("name", "未选择章节"))
	if chapter.has("number"):
		_chapter.text = "第 %s 章 · %s" % [str(chapter["number"]), _chapter.text]
	_back.text = "返回营地" if model.get("town", false) else "返回沙盘"
	_launch.visible = screen_id == "prep" and not model.get("town", false)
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
	_inspector.get_node("%PrepPortrait/Portrait").texture = _roster_face(unit)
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
		var skin := ComponentThemeScript.SRPG_TAB_ACTIVE if selected else ComponentThemeScript.SRPG_TAB
		var button := Ui.button("", "", skin)
		button.name = "PrepUnit_%s" % unit_id
		button.custom_minimum_size.y = 72
		_touch_size(button, 104)
		button.tooltip_text = str(unit.get("name", unit_id))
		var critical: bool = unit.get("critical", false) and unit.get("deployed", false)
		if critical:
			button.tooltip_text += " · 阵亡即战败"
		button.pressed.connect(_select_unit.bind(unit_id))
		_roster.add_child(button)
		var row := Ui.hbox(6)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		button.add_child(row)
		row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		row.offset_left = 12
		row.offset_right = -12
		var head := _roster_icon("PrepRosterPreview_" + unit_id, _roster_face(unit), 50)
		if not unit.get("deployed", false):
			head.self_modulate = Color(1, 1, 1, 0.55)
		row.add_child(head)
		var labels := Ui.vbox(2)
		labels.mouse_filter = Control.MOUSE_FILTER_IGNORE
		labels.alignment = BoxContainer.ALIGNMENT_CENTER
		labels.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(labels)
		var tag := " · 缺席" if unit.get("absent", false) else (" · 关键" if critical else "")
		var unit_name := Ui.label(str(unit.get("name", "未命名")) + tag,
			ComponentThemeScript.SRPG_GOLD if selected else ComponentThemeScript.SRPG_TEXT)
		unit_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		labels.add_child(unit_name)
		_touch_size(unit_name, 0, 0, ComponentThemeScript.FONT_TITLE)
		var profession := Ui.label("Lv.%s · %s" % [unit.get("level", "—"), unit.get("class_name", "—")], ComponentThemeScript.SRPG_CAPTION)
		profession.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		labels.add_child(profession)
		_touch_size(profession, 0, 0, ComponentThemeScript.FONT_DIALOGUE)
		var class_id := StringName(unit.get("class_id", ""))
		if class_id != &"":
			row.add_child(_roster_icon("PrepProfession_" + unit_id, ProfessionVisual.profession_icon(class_id), 24))


func _roster_icon(node_name: String, texture: Texture2D, side: int) -> TextureRect:
	var icon := TextureRect.new()
	icon.name = node_name
	icon.texture = texture
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.custom_minimum_size = Vector2.ONE * side
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return icon


func _roster_face(unit: Dictionary) -> Texture2D:
	var entry := FreeCharacterSheet.character_entry(unit.get("character_id", ""))
	var path := str(entry.get("expressions", ""))
	if not path.is_empty():
		if not _faces.has(path):
			var sheet := FreeCharacterSheet.Resolver.load_texture(path)
			if sheet != null and sheet.get_width() * 3 == sheet.get_height() * 4:
				var side := sheet.get_width() / 4
				var image := sheet.get_image().get_region(Rect2i(0, 0, side, side))
				image.resize(256, 256, Image.INTERPOLATE_LANCZOS)
				image.generate_mipmaps()
				_faces[path] = ImageTexture.create_from_image(image)
		if _faces.has(path):
			return _faces[path]
	var fallback := Assets.portrait(str(unit.get("portrait", unit.id)))
	return fallback if fallback != null else Assets.ui_texture("icon_helmet.png")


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
	_inventory_grid = null
	_item_detail.hide()
	var active := str(model.get("active_tab", "units"))
	for button: SrpgButton in _tabs.get_children():
		var selected := button.name == active
		button.skin = ComponentThemeScript.SRPG_TAB_ACTIVE if selected else ComponentThemeScript.SRPG_TAB
		button.get_node("Underline").visible = selected
	var unit := _selected_unit()
	if unit.is_empty():
		_tab_content.add_child(Ui.placeholder("从名册选择单位"))
		return
	if screen_id == "evolution":
		_rebuild_promotions(unit)
		return
	match active:
		"inventory":
			_rebuild_inventory(unit)
			_add_equipment_section(unit)
		"wardrobe":
			_rebuild_wardrobe(unit)
		_:
			_rebuild_stats(unit)
			_add_skill_section(unit)
			_touch_labels(_tab_content)


func _rebuild_stats(unit: Dictionary) -> void:
	_tab_content.add_child(Ui.label("%s · 角色属性" % unit.get("name", ""), ComponentThemeScript.SRPG_GOLD))
	_tab_content.add_child(Ui.label("基础值 + 装备加成　·　按总值评级 E～S", ComponentThemeScript.SRPG_CAPTION))
	var stats: Variant = unit.get("stats", {})
	if not stats is Dictionary or stats.is_empty():
		_tab_content.add_child(Ui.placeholder("属性数据未接入"))
		return
	_add_stat_grid(_tab_content, stats, unit.get("stat_bonuses", {}), unit.get("equipment", {}))
	var description := str(unit.get("description", ""))
	if not description.is_empty():
		_tab_content.add_child(Ui.label(description, ComponentThemeScript.SRPG_TEXT, true))


## 背包页签：条目按自适应网格平铺（1–6 列，列数随可用宽度重算）。
func _rebuild_inventory(unit: Dictionary) -> void:
	var items: Variant = model.get("inventory", [])
	if not items is Array or items.is_empty():
		_tab_content.add_child(Ui.placeholder("背包为空"))
		return
	_item_detail.show()
	var heading := _item_detail.get_node("Body/Heading") as Label
	var description := _item_detail.get_node("Body/Description") as Label
	heading.text = "共享背包 · %d 种物品" % items.size()
	heading.tooltip_text = ""
	description.text = "选择物品查看效果"
	description.tooltip_text = ""
	_inventory_grid = Ui.grid(1)
	_inventory_grid.name = "PrepInventoryGrid"
	_inventory_grid.h_gap = ComponentThemeScript.SPACE_MD
	_inventory_grid.v_gap = ComponentThemeScript.SPACE_MD
	_tab_content.add_child(_inventory_grid)
	for value: Variant in items:
		if not value is Dictionary:
			continue
		var cell := _make_inventory_cell(value, unit)
		_inventory_grid.add_child(cell)
		if value.get("id") == model.get("selected_entry_id", ""):
			cell.skin = ComponentThemeScript.SRPG_ROSTER_SELECTED
			heading.text = "%s · %s" % [value.get("name", ""), _inventory_caption(value)]
			heading.tooltip_text = heading.text
			description.text = str(value.get("description", value.get("desc", "")))
			description.tooltip_text = description.text
	_update_inventory_columns()


func _update_inventory_columns() -> void:
	if not is_instance_valid(_inventory_grid) or not _inventory_grid.is_inside_tree():
		return
	var width := _tab_content.size.x
	if width <= 0.0:
		return
	var step := INVENTORY_CELL_WIDTH + _inventory_grid.h_gap
	var columns := clampi(int((width + _inventory_grid.h_gap) / step), 1, INVENTORY_MAX_COLUMNS)
	columns = clampi(columns, 1, maxi(1, _inventory_grid.get_child_count()))
	if _inventory_grid.columns != columns:
		_inventory_grid.columns = columns


func _make_inventory_cell(entry: Dictionary, unit: Dictionary) -> SrpgButton:
	var entry_id := str(entry.get("id", ""))
	var button := Ui.button("", "", ComponentThemeScript.SRPG_PICKER_ROW)
	button.name = "SelectEntry_%s" % entry_id
	button.custom_minimum_size = Vector2(INVENTORY_CELL_WIDTH, INVENTORY_CELL_HEIGHT)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.tooltip_text = str(entry.get("description", entry.get("desc", "")))
	if button.tooltip_text.is_empty():
		button.tooltip_text = str(entry.get("name", entry_id))
	button.pressed.connect(func() -> void:
		emit_action("prep.select_entry", {"unit_id": str(unit.get("id", "")), "entry_id": entry_id}))
	var margin := PixelMargin.new()
	margin.set_margin_all(8)
	margin.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED
	button.add_child(Ui.full_rect(margin))
	var line := Ui.hbox(8)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(line)
	var art := _entry_icon(entry, "icon_potion.png", 40)
	art.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(art)
	var captions := Ui.vbox(2)
	captions.alignment = BoxContainer.ALIGNMENT_CENTER
	captions.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(captions)
	var name_label := Ui.label(str(entry.get("name", entry_id)))
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	captions.add_child(name_label)
	var amount := Ui.label(_inventory_caption(entry), ComponentThemeScript.SRPG_CAPTION)
	amount.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	captions.add_child(amount)
	var capacity := int(entry.get("max_uses", 0)) * int(entry.get("count", 1))
	if capacity > 0:
		var remaining := int(entry.get("total_uses", entry.get("uses", 0)))
		var bar := Ui.progress(remaining, capacity, ComponentThemeScript.SRPG_EXP_BAR, 6)
		bar.name = "RemainingUses"
		captions.add_child(bar)
		if remaining <= 0:
			amount.theme_type_variation = ComponentThemeScript.SRPG_RED
	return button


func _inventory_caption(entry: Dictionary) -> String:
	var count := int(entry.get("count", 1))
	var capacity := int(entry.get("max_uses", 0)) * count
	if capacity <= 0:
		return "持有 ×%d" % count
	var remaining := int(entry.get("total_uses", entry.get("uses", 0)))
	return "×%d · %d/%d 次" % [count, remaining, capacity]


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


func _rebuild_wardrobe(unit: Dictionary) -> void:
	var roster: Array = model.get("wardrobe_roster", [])
	if roster.is_empty():
		_tab_content.add_child(Ui.placeholder("暂无可换装角色"))
		return
	var wardrobe := preload("res://ui/srpg/wardrobe_dialog.gd").new()
	wardrobe.require_flight = model.get("require_flight", false)
	wardrobe.hidden_members = model.get("chapter", {}).get("reinforcement_ids", {})
	wardrobe.member_selected.connect(_select_unit)
	_tab_content.add_child(wardrobe)
	wardrobe.open_inline(_tab_content, roster, unit.id, model.get("leader_id", ""), func(members: Array):
		emit_action("prep.apply_wardrobe", {"members": members}))


func _add_equipment_section(unit: Dictionary) -> void:
	var header := Ui.hbox(8)
	_tab_content.add_child(header)
	header.add_child(Ui.icon("icon_swords.png"))
	var title := Ui.label("装备", ComponentThemeScript.SRPG_GOLD)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	header.add_child(Ui.label("点击替换", ComponentThemeScript.SRPG_CAPTION))
	var equipment: Variant = unit.get("equipment", {})
	if not equipment is Dictionary or equipment.is_empty():
		_tab_content.add_child(Ui.placeholder("装备数据未接入"))
		return
	var row := Ui.grid(4)
	_tab_content.add_child(row)
	for slot: String in _equipment_slots(equipment):
		var entry: Variant = equipment.get(slot, {})
		if not entry is Dictionary:
			entry = {}
		row.add_child(_make_slot_stack(slot, entry, unit))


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


func _make_slot_stack(slot: String, entry: Dictionary, unit: Dictionary) -> Control:
	var stack := Ui.vbox(4)
	stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var slot_label := str(entry.get("slot_label", slot))
	var button := Ui.button("", "", ComponentThemeScript.SRPG_ICON_BUTTON)
	button.name = "PrepSlot_%s" % slot
	button.custom_minimum_size = Vector2(52, 52)
	button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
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
	var margin := PixelMargin.new()
	margin.set_margin_all(6)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(Ui.full_rect(margin))
	margin.add_child(art)
	stack.add_child(button)
	var caption := Ui.label(slot_label, ComponentThemeScript.SRPG_GOLD)
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stack.add_child(caption)
	var item := Ui.label(current_name, ComponentThemeScript.SRPG_MUTED if equipped_id.is_empty() else ComponentThemeScript.SRPG_TEXT)
	item.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	item.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	stack.add_child(item)
	return stack


## 单位页技能区：左图标右信息的只读列表。
func _add_skill_section(unit: Dictionary) -> void:
	var header := Ui.hbox(8)
	_tab_content.add_child(header)
	header.add_child(Ui.icon("icon_flame.png"))
	var title := Ui.label("技能", ComponentThemeScript.SRPG_GOLD)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	var skills: Variant = unit.get("skills", [])
	if not skills is Array or skills.is_empty():
		header.add_child(Ui.label("0 项", ComponentThemeScript.SRPG_CAPTION))
		_tab_content.add_child(Ui.placeholder("技能数据未接入"))
		return
	header.add_child(Ui.label("%d 项" % skills.size(), ComponentThemeScript.SRPG_CAPTION))
	for value: Variant in skills:
		if value is Dictionary:
			_tab_content.add_child(_make_skill_row(value))
		else:
			_tab_content.add_child(Ui.label(str(value), ComponentThemeScript.SRPG_TEXT))


func _make_skill_row(skill: Dictionary) -> Control:
	var card := Ui.info_card(Color(UIThemeScript.SRPG_PARCHMENT, 0.12), 1, 8)
	card.name = "PrepSkillRow_%s" % str(skill.get("id", ""))
	var body := Ui.hbox(8)
	card.add_child(body)
	body.add_child(_entry_icon(skill, str(SKILL_TYPE_ICONS.get(str(skill.get("type", "")), "icon_scroll.png")), 32))
	var info := Ui.vbox(2)
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(info)
	var title_row := Ui.hbox()
	info.add_child(title_row)
	var name_label := Ui.label(str(skill.get("name", "")))
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_row.add_child(name_label)
	title_row.add_child(Ui.label(_skill_caption(skill), ComponentThemeScript.SRPG_GOLD))
	var desc := Ui.label(str(skill.get("desc", "")), ComponentThemeScript.SRPG_CAPTION, true)
	desc.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	desc.max_lines_visible = 2
	desc.tooltip_text = desc.text
	info.add_child(desc)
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
		_tab_content.add_child(Ui.placeholder("暂无进化方向"))
		return
	var layer := preload("res://ui/layouts/prep_promotion.tscn").instantiate()
	_tab_content.add_child(layer)
	var source := layer.get_node("%Source") as VBoxContainer
	var links := layer.get_node("%Links") as Control
	var branches := layer.get_node("%PromotionBranches") as VBoxContainer
	var detail := layer.get_node("%Detail") as VBoxContainer
	var options: Array = unit.promotions
	var first: Dictionary = options.front()
	var preview := Ui.unit_preview(unit, Vector2(88, 88))
	preview.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	source.add_child(preview)
	var current := Ui.label(unit.class_name, ComponentThemeScript.SRPG_GOLD)
	current.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	source.add_child(current)
	source.add_child(Ui.label("%s熟练度 %d/%d" % [WeaponData.TYPE_NAMES[first.kind], first.points, WeaponData.MAX_MASTERY], ComponentThemeScript.SRPG_CAPTION))
	var group := ButtonGroup.new()
	var selected := 0
	for index in options.size():
		var option: Dictionary = options[index]
		var advanced := ProfessionData.ADVANCED_BASE.has(option.id)
		var label := ("进阶 · " if advanced else "") + str(option.name)
		var button := Ui.button(label, ProfessionVisual.profession_icon(option.id), ComponentThemeScript.SRPG_BLADE_BUTTON)
		button.name = "Path_" + str(option.id)
		button.expand_icon = true
		button.add_theme_constant_override("icon_max_width", 26)
		button.custom_minimum_size.y = 60
		button.toggle_mode = true
		button.button_group = group
		button.tooltip_text = "%s熟练度 %d / %d" % [WeaponData.TYPE_NAMES[option.kind], option.points, option.required]
		var cost := Ui.label("%s %d" % [WeaponData.TYPE_NAMES[option.kind], option.required], ComponentThemeScript.SRPG_GOLD if option.available else ComponentThemeScript.SRPG_CAPTION)
		cost.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		cost.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		cost.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		cost.offset_right = -18
		button.add_child(cost)
		if option.available:
			selected = index
		else:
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
				if branch.button_pressed != active:
					continue
				var end := Vector2(links.size.x, branch.get_rect().get_center().y)
				var color := UIThemeScript.SRPG_DARK_GOLD if active else Color("535460")
				links.draw_polyline(PackedVector2Array([start, joint, Vector2(joint.x, end.y), end]), color, 3 if active else 1))
	branches.sort_children.connect(links.queue_redraw)
	var initial: Button = branches.get_child(selected)
	initial.button_pressed = true
	_show_promotion(detail, unit, options[selected])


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
	var text := "转职为" + str(job.name) if option.available else "%s熟练度还差 %d 点" % [WeaponData.TYPE_NAMES[option.kind], option.required - option.points]
	var confirm := Ui.button(text, "icon_check.png" if option.available else "icon_lock.png")
	confirm.name = "ConfirmPromotion"
	confirm.disabled = not option.available
	confirm.pressed.connect(func() -> void:
		if option.available:
			emit_action("prep.appearance", {"unit_id": unit.id, "job": option.id, "job_outfit": unit.job_outfit}))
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
	layer.get_node("%Icon").texture = Assets.ui_texture(str(SLOT_ICONS.get(slot, "icon_scroll.png")))
	layer.get_node("%Heading").text = "%s · 替换装备" % slot_label
	layer.get_node("%Current").text = "%s · 当前：%s" % [str(unit.get("name", "未命名")), current_name]
	var close := layer.get_node("%PrepPickerClose") as Button
	close.pressed.connect(_close_picker)
	var list := layer.get_node("%Options") as VBoxContainer
	if not current_id.is_empty():
		var unequip := Ui.button("卸下当前装备", "", ComponentThemeScript.SRPG_PLAQUE_DANGER)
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


func blocks_footer_input(_button: Button) -> bool:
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

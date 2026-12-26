## srpg_worldmap_view.gd — 章节地图与右侧权威简报；不在 UI 判断解锁或发奖
extends SrpgView

const Ui = preload("res://ui/srpg/srpg_ui.gd")
const Palette = preload("res://scripts/ui/ui_theme.gd")

var _topology: SrpgMapTopology
var _briefing: PixelVBox
var _enter: Button
var _funds: Label


func _init() -> void:
	super._init()
	screen_id = "worldmap"
	var layout := preload("res://ui/layouts/worldmap.tscn").instantiate()
	add_child(layout)
	_enter = layout.get_node("%EnterChapterButton")
	_enter.pressed.connect(func() -> void: emit_action("map.enter", {"chapter_id": str(_selected_chapter().get("id", ""))}))
	_funds = layout.get_node("%Funds")
	_topology = layout.get_node("%WorldMap")
	_briefing = layout.get_node("%Briefing")
	var side_frame := layout.get_node("%ChapterDetail") as Control
	var content := side_frame.get_parent() as PixelHBox
	var studio := layout.get_node("%MapStudioProjectsButton") as Button
	studio.visible = not OS.has_feature("web_sample")
	var settings := layout.get_node("%MapSettingsButton") as Button
	var back := layout.get_node("%BackButton") as Button
	content.resized.connect(_layout_body)
	studio.pressed.connect(func() -> void: emit_action("studio.projects"))
	settings.pressed.connect(func() -> void: emit_action("map.settings"))
	back.pressed.connect(func() -> void: emit_action("map.back"))
	_topology.chapter_selected.connect(_on_chapter_selected)
	_topology.chapter_entered.connect(func(id: String) -> void: emit_action("map.enter", {"chapter_id": id}))


func _layout_body() -> void:
	var side := _briefing.get_node("%ChapterDetail") as Control
	var body := side.get_parent() as PixelHBox
	side.custom_minimum_size.x = 540.0 if _phone else clampf((body.size.x - body.gap) / 2.62, 0.0, 460.0)


func _rebuild() -> void:
	_funds.text = "资金 %s" % str(model.get("funds", "—"))
	_topology.set_model(model)
	_rebuild_briefing()


func _selected_chapter() -> Dictionary:
	if str(model.get("selected_chapter_id", "")).is_empty() and model.get("current_chapter") is Dictionary:
		return model["current_chapter"]
	var selected_id := str(model.get("selected_chapter_id", model.get("current_chapter_id", "")))
	for value: Variant in model.get("chapters", []):
		if value is Dictionary and str(value.get("id", "")) == selected_id:
			return value
	return {}


func _on_chapter_selected(chapter_id: String) -> void:
	model["selected_chapter_id"] = chapter_id
	_rebuild_briefing()
	emit_action("map.select", {"chapter_id": chapter_id})


func _rebuild_briefing() -> void:
	Ui.clear_children(_briefing)
	# 未标注的关卡也可从简报切换，避免影响原战役推进。
	if not model.get("world_map", {}).is_empty():
		var picker := OptionButton.new()
		for item: Dictionary in model.get("chapters", []):
			picker.add_item(item.name)
			if item.id == model.get("current_chapter_id"):
				picker.select(picker.item_count - 1)
		picker.fit_to_longest_item = false
		picker.item_selected.connect(func(i: int) -> void: _on_chapter_selected(model.chapters[i].id))
		_briefing.add_child(picker)
	var chapter := _selected_chapter()
	if chapter.is_empty():
		_enter.disabled = true
		_briefing.add_child(Ui.placeholder("选择章节查看简报"))
		return
	var chapter_id := str(chapter.get("id", ""))
	var status := str(chapter.get("status", "locked"))
	var unlocked := bool(chapter.get("unlocked", status != "locked"))
	_enter.disabled = not unlocked
	var heading := Ui.hbox(12)
	_briefing.add_child(heading)
	var banner := Ui.icon("banner_04.png", Palette.SRPG_DARK_GOLD, 42)
	banner.custom_minimum_size.y = 58
	heading.add_child(banner)
	var titles := Ui.vbox(4)
	titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	titles.alignment = BoxContainer.ALIGNMENT_CENTER
	heading.add_child(titles)
	var region := str(chapter.get("region", ""))
	if chapter.has("number"):
		region = "第 %s 章 · %s" % [str(chapter["number"]), region]
	titles.add_child(Ui.label(region, ComponentThemeScript.SRPG_GOLD, true))
	titles.add_child(Ui.label(str(chapter.get("name", chapter_id)), ComponentThemeScript.SRPG_TITLE, true))
	_briefing.add_child(Ui.divider("divider_05.png"))
	_briefing.add_child(Ui.label(str(chapter.get("summary", "暂无简报")), ComponentThemeScript.SRPG_TEXT, true))
	var facts := Ui.grid(2)
	facts.name = "ChapterFacts"
	_briefing.add_child(facts)
	var status_text := "已通关" if status == "completed" else "可出击" if unlocked else "未解锁"
	_add_fact(facts, "章节状态", status_text, Palette.SRPG_DARK_GOLD)
	var enemy_levels := str(chapter.get("enemy_levels", ""))
	var map_size := str(chapter.get("size", "—"))
	_add_fact(facts, "敌军等级 / 规模", map_size if enemy_levels.is_empty() else "%s · %s" % [enemy_levels, map_size], Palette.SRPG_DARK_GOLD)
	_add_fact(facts, "胜利条件", str(chapter.get("victory", "—")), Palette.SRPG_EMERALD)
	_add_fact(facts, "败北条件", str(chapter.get("defeat", "—")), Palette.SRPG_BLOOD_RED)
	var intel := Ui.info_card(Color(Palette.SRPG_PARCHMENT, 0.12))
	_briefing.add_child(intel)
	var intel_body := Ui.vbox(6)
	intel.add_child(intel_body)
	var boss := Ui.hbox()
	intel_body.add_child(boss)
	boss.add_child(Ui.icon("icon_skull_emblem.png", Palette.SRPG_BLOOD_RED, 16))
	var boss_name := Ui.label("守关统帅 · %s" % str(chapter.get("boss", "—")), ComponentThemeScript.SRPG_GOLD, true)
	boss_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	boss.add_child(boss_name)
	intel_body.add_child(Ui.label("地形情报 · %s" % str(chapter.get("terrain_note", "—")), ComponentThemeScript.SRPG_CAPTION, true))
	_touch_labels(_briefing)


func _add_fact(grid: PixelGrid, caption: String, value: String, tint: Color) -> void:
	var card := Ui.info_card(tint, 2)
	var style := card.get_theme_stylebox("panel") as StyleBoxFlat
	style.set_border_width_all(0)
	style.border_width_left = 2
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_child(card)
	var labels := Ui.vbox(2)
	card.add_child(labels)
	labels.add_child(Ui.label(caption, ComponentThemeScript.SRPG_CAPTION, true))
	labels.add_child(Ui.label(value, ComponentThemeScript.SRPG_TEXT, true))

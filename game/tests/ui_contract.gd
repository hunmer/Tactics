## tests/ui_contract.gd — 统一 UI 主题（ui_theme.gd）与工厂（ui_factory.gd）契约
##
## 跑法：godot --headless --path . --script res://tests/ui_contract.gd
## 覆盖：
##   1. UITheme：配色常量关键值、flat_style/各面板样式构建器返回 StyleBoxFlat
##      且结构参数正确；style_button 三态 + focus 覆盖齐全。
##   2. UIFactory：button/label/shadow_label/outline_label/line_edit/
##      option_button/check_button/tab_container/add_tab/log_label/center_row
##      的类型、名称、默认配置与信号接线（add_tab 产 "<标题>Scroll/<标题>Tab"
##      结构，与 map_editor/battle_ui 既有契约一致）；按钮族由 ui/components
##      像素组件创建（PixelButton/PixelOptionButton/PixelCheckButton），且
##      PixelButton 自带音效禁用（全局 Sfx autoload 负责发声，防双声）。
##   3. 迁移接线（静态源检查）：迁移文件引用工厂/主题且不再保留被删除的本地
##      样式 helper 定义；一方源码不再裸创建按钮（Button/CheckButton/
##      OptionButton .new() 一律走组件/工厂；tests 原生夹具与 addons 除外）。

extends SceneTree

const UIThemeScript = preload("res://scripts/ui/ui_theme.gd")
const UIFactoryScript = preload("res://scripts/ui/ui_factory.gd")
const PixelButtonScript = preload("res://ui/components/pixel_button.gd")
const PixelOptionButtonScript = preload("res://ui/components/pixel_option_button.gd")
const PixelCheckButtonScript = preload("res://ui/components/pixel_check_button.gd")

var failures: Array[String] = []


func _expect(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)


func _initialize() -> void:
	call_deferred("_run")


func _check_source(path: String, must_have: Array, must_not_have: Array) -> void:
	var src := FileAccess.open(path, FileAccess.READ)
	if src == null:
		_expect(false, "%s 可读" % path)
		return
	var text := src.get_as_text()
	src.close()
	for needle in must_have:
		_expect(text.contains(needle), "%s 应包含 %s" % [path, needle])
	for needle in must_not_have:
		_expect(not text.contains(needle), "%s 不应再包含 %s" % [path, needle])


# 固定布局单独打开时必须可实例化，关键节点在入树及注入数据前就存在。
func _check_layouts() -> void:
	var battle_hud := preload("res://scenes/BattleHud.tscn").instantiate()
	_expect(battle_hud.get_node_or_null("BattleTurnOrderBar/%RoundNumber") is Label and battle_hud.get_node_or_null("BattleTurnOrderBar/%MapTime") is Label, "行动顺序栏应预置轮数和地图时间")
	_expect(battle_hud.get_node_or_null("BattleMinimap/Content/Zoom/In") is Button and battle_hud.get_node_or_null("BattleMinimap/Content/Zoom/Out") is Button, "小地图预置缩放按钮")
	var warning := battle_hud.get_node_or_null("BattleTurnControls/%ReinforcementWarning") as Label
	_expect(warning != null and not warning.visible, "战场应预置默认隐藏的增援警告")
	battle_hud.free()
	var result_page := preload("res://scenes/BattleResult.tscn").instantiate()
	_expect(result_page.get_node("SkipButton") is PixelButtonScript, "跳过演出使用场景预置像素按钮")
	_expect(result_page.get_node_or_null("%VictoryConfirm") is SrpgButton, "胜利结算预置主要操作按钮")
	result_page.free()
	var battle_settings := preload("res://scenes/BattleSettings.tscn").instantiate()
	_expect(battle_settings.get_node_or_null("%BattleShakeFlashToggle") is CheckButton, "战场应预置画面震动与闪光开关")
	battle_settings.free()
	var required := {
		"title": "%StartButton", "prep": "%PrepLaunchButton", "prep_deployment": "Sidebar/Column/Confirm", "dialogue": "%DialogueAdvance",
		"prep_equipment": "%PrepPickerClose", "prep_transfer": "%Options", "prep_promotion": "%PromotionBranches",
		"immersive_hud": "%SkillName", "critical_portrait": "Card/Fit/Bust", "studio": "%InstallProgress",
		"level_up": "%LevelPortrait", "battle_objectives": "%VictoryCondition", "battle_trade": "%Columns",
		"unit_summary": "Accent/UnitName", "unit_detail": "%UnitDetailStats", "tutorial": "%TutorialPanel", "tutorial_tip": "%TipText",
		"system_menu": "Action_save", "town_hint": "%Hint", "town_environment": "Rows/Row/fog", "hint_ribbon": "Face", "key_prompt": "%Key", "command_tag": "Art/Plate",
		"item_panel": "Accent", "paper_border": "Accent",
		"star_moon_portrait": "Portrait", "ornament_meter": "Bar", "ornament_meter_sample": "MP/Bar",
		"ornament_title": "Accent",
		"lily_meter": "Accent", "lily_meter_sample": "MP/Bar",
		"skilltree_attribute": "Direction",
		"prep_weapon_rank": "Row/Values/Level",
		"prep_inventory": "%InventorySearch", "prep_smart_equip": "SmartEquipAll",
		"prep_warehouse": "%StockList",
		"town_letterbox": "Bottom", "town_tracker": "%Progress", "town_quest_dialog": "%Confirm", "town_journal": "%Track", "town_shortcuts": "RightShortcuts/music", "reload_prompt": "%BattleHotReloadApply",
	}
	var pixel_font := preload("res://assets/fonts/fusion-pixel-12px-proportional-zh_hans.ttf")
	_expect(is_zero_approx(pixel_font.oversampling), "像素字体应允许按视口和节点比例采样")
	var scaled_text := {
		"command_tag.tscn": ["Art"], "unit_summary.tscn": ["Accent"], "level_up_badge.tscn": ["Accent"],
		"unit_detail.tscn": ["UnitDetailCard"], "immersive_hud.tscn": ["Left", "Right", "SkillBanner"],
	}
	var directory := "res://ui/layouts/"
	for file in DirAccess.get_files_at(directory):
		if not file.ends_with(".tscn"):
			continue
		var packed := load(directory + file) as PackedScene
		_expect(packed != null, file + " 可以直接加载")
		if packed == null:
			continue
		var layout := packed.instantiate()
		for path: String in scaled_text.get(file, []):
			var layer := layout.get_node_or_null(path) as CanvasItem
			_expect(layer != null and layer.oversampling_with_scale == CanvasItem.OVERSAMPLING_WITH_SCALE_ENABLED,
				"%s/%s 字体采样跟随图层缩放" % [file, path])
		if file == "level_up.tscn":
			for field in ["%GrowthCard", "%ClassIcon", "%UnitName", "%ClassName", "%StatsLeft", "%StatsRight", "%ContinueButton"]:
				_expect(layout.has_node(field), "升级卡缺少 " + field)
		if file == "turn_card.tscn":
			_expect(layout.get_node_or_null("Frame/Profession") is TextureRect
				and layout.get_node_or_null("Window/Emblem") is TextureRect, "手牌应预置职业和国徽图层")
		if file == "boss_card.tscn":
			_expect(layout is CanvasLayer and layout.get_node_or_null("Panel") is PanelContainer, "首领卡片应在独立画布层显示面板")
			for field in ["%Name", "%Title", "%Health"]:
				_expect(layout.get_node_or_null(field) is Label, "首领卡片缺少 " + field)
		else:
			_expect(layout is Control, file + " 根节点为 Control")
		var key := file.get_basename()
		if key == "prep":
			_expect(layout.get_node_or_null("%UseReclassSeal") is Button, "背包详情预置使用转职证按钮")
			_expect(layout.get_node("%SmartEquipActions/SmartEquip") is Button, "整备预置智能穿戴")
			var inventory := layout.get_node("%PrepInventory")
			_expect(inventory.get_node("%InventoryFilter") is OptionButton
				and inventory.get_node("%InventorySearch") is LineEdit
				and inventory.get_node("%OutfitPreview") is Control
				and inventory.get_node("%SwitchOutfit") is Button
				and inventory.get_node("%EquipmentSlots") is VBoxContainer, "整备预置物品筛选、搜索、换装和装备栏")
			_expect(layout.get_node_or_null("%PrepPortrait/Portrait") is TextureRect
				and layout.get_node("%PrepWeaponRanks").columns == 2
				and layout.get_node("%PrepWeaponRanks").get_child_count() == Enums.WEAPON_TYPES.size()
				and layout.find_child("PrepTabBorder", true, false) is ColorRect
				and layout.get_node_or_null("%PrepHpBar") is ProgressBar
				and layout.get_node_or_null("%PrepMpBar") is ProgressBar, "整备预置角色头像与个人生命法力条")
		if key == "town_hint":
			_expect(not layout.visible and layout.get_node("%Close") is Button, "快捷键弹窗默认隐藏")
		if key == "town_shortcuts":
			_expect(layout.has_node("RightShortcuts/help") and layout.has_node("RightShortcuts/environment"), "城镇帮助和环境入口")
			_expect(layout.get_node_or_null("LeftShortcuts/evolution") is Button, "营地预置角色进化入口")
		if key == "dialogue":
			var popup := layout.get_node_or_null("%ChoicePopup") as ScrollContainer
			var choices := layout.get_node_or_null("%Choices") as VBoxContainer
			_expect(popup != null and not popup.visible and choices != null and popup.is_ancestor_of(choices),
				"对话选项应在默认隐藏的独立弹窗中纵向排列")
		if key == "immersive_hud":
			_expect(layout.has_node("%WeaponIcon"), "出招卡应预置武器图标")
		if key == "town_environment":
			for mode in ["clear", "rain", "snow", "fog", "sandstorm"]:
				_expect(layout.has_node("Rows/Row/" + mode), "漫步面板应预置天气按钮 " + mode)
			var level := layout.get_node_or_null("Rows/Lantern/WeatherLevel/Slider") as HSlider
			_expect(level != null and level.min_value == 1 and level.max_value == 5 and level.step == 1
				and level.value == 3 and level.tick_count == 5, "天气强度应有五档，默认三级")
		if required.has(key):
			_expect(layout.has_node(required[key]), file + " 缺少固定控件 " + required[key])
			required.erase(key)
		layout.free()
	_expect(required.is_empty(), "缺少固定布局 %s" % [required.keys()])


func _check_skill_card() -> void:
	var hud = preload("res://ui/layouts/immersive_hud.tscn").instantiate()
	root.add_child(hud)
	var banner: Control = hud.get_node("SkillBanner")
	var icon: Control = hud.get_node("%WeaponIcon")
	for enemy in [false, true]:
		hud._from_right = enemy
		hud.announce({"impacts": [{}], "skill_name": "暴风雪"})
		hud._title_tween.custom_step(0.10)
		var rect := banner.get_global_rect()
		_expect(rect.position.x >= 0 and rect.end.x <= hud.size.x and not rect.has_point(hud.size * 0.5),
			"出招卡停在屏幕内且避开交战中心")
		_expect((rect.get_center().x > hud.size.x / 2) == enemy and (icon.position.x > banner.size.x / 2) == enemy,
			"出招卡与武器图标均靠近发动者一侧")
		hud.finish_announcement()
		hud._title_tween.custom_step(0.7)
		_expect(not banner.visible, "出招卡应自动退场")
	hud.free()


func _check_button_list_wrap() -> void:
	var list := VBoxContainer.new()
	root.add_child(list)
	for i in 6:
		list.add_child(Button.new())
	list.get_child(0).disabled = true
	list.get_child(4).hide()
	list.get_child(5).focus_mode = Control.FOCUS_NONE
	var first := list.get_child(1) as Button
	for index in [3, 2]:
		first.grab_focus()
		var event := InputEventKey.new()
		event.keycode = KEY_UP
		event.pressed = true
		root.push_input(event, true)
		event.pressed = false
		root.push_input(event, true)
		_expect(root.gui_get_focus_owner() == list.get_child(index), "竖列首项按 ↑ 应聚焦当前最后一个可用按钮")
		event.keycode = KEY_DOWN
		event.pressed = true
		root.push_input(event, true)
		event.pressed = false
		root.push_input(event, true)
		_expect(root.gui_get_focus_owner() == first, "竖列末项按 ↓ 应聚焦首个可用按钮")
		list.get_child(index).disabled = true
	list.free()


func _check_font_test() -> void:
	var preview := preload("res://scenes/test/FontTest.tscn").instantiate()
	root.add_child(preview)
	var zoom := preview.get_node("%Zoom") as HSlider
	var input := preview.get_node("%Sample") as LineEdit
	input.text = "战术 123"
	input.text_changed.emit(input.text)
	zoom.value = 125
	_expect(preview.samples.size() == 12, "两种字体各有三组采样对照")
	for index in range(0, preview.samples.size(), 2):
		var left: Label = preview.samples[index]
		var right: Label = preview.samples[index + 1]
		_expect(left.text == input.text and right.text == input.text and left.scale == Vector2.ONE * 1.25
			and left.scale == right.scale and left.oversampling_with_scale == CanvasItem.OVERSAMPLING_WITH_SCALE_DISABLED
			and right.oversampling_with_scale == CanvasItem.OVERSAMPLING_WITH_SCALE_ENABLED, "两列同步文字和倍率，采样模式不同")
	preview.get_node("%Reset").pressed.emit()
	_expect(zoom.value == 100 and preview.samples[0].scale == Vector2.ONE, "恢复字体原始比例")
	preview.free()


func _run() -> void:
	_check_font_test()
	_check_button_list_wrap()
	_check_skill_card()
	_check_layouts()
	# ---- 1. UITheme ----
	_expect(UIThemeScript.BG is Color and UIThemeScript.BG.a < 1.0,
		"BG 为半透明色")
	_expect(UIThemeScript.ACCENT is Color and UIThemeScript.ACCENT.g > 0.5,
		"ACCENT 为亮青色系")
	_expect(UIThemeScript.ICON_DIR.begins_with("res://addons/at-icons/"),
		"ICON_DIR 指向 at-icons 库")
	var flat := UIThemeScript.flat_style(UIThemeScript.BG, UIThemeScript.PANEL_BORDER)
	_expect(flat is StyleBoxFlat, "flat_style 返回 StyleBoxFlat")
	_expect(flat.bg_color == UIThemeScript.BG and flat.border_color == UIThemeScript.PANEL_BORDER,
		"flat_style 底色/边色按参数")
	_expect(flat.corner_radius_top_left == 6, "flat_style 默认圆角 6")
	_expect(flat.content_margin_left < 0.0, "flat_style 默认不设 content margin")
	var flat_m := UIThemeScript.flat_style(UIThemeScript.BG, UIThemeScript.PANEL_BORDER, 2, 4, 8.0)
	_expect(flat_m.border_width_top == 2 and flat_m.corner_radius_top_left == 4
		and flat_m.content_margin_left == 8.0,
		"flat_style 参数化边宽/圆角/边距")
	for builder: Callable in [
			UIThemeScript.overlay_panel_style, UIThemeScript.dock_panel_style,
			UIThemeScript.rail_style, UIThemeScript.float_panel_style,
			UIThemeScript.tab_panel_style, UIThemeScript.menu_panel_style]:
		var sb: StyleBoxFlat = builder.call()
		_expect(sb is StyleBoxFlat, "%s 返回 StyleBoxFlat" % builder.get_method())
	var menu_sb := UIThemeScript.menu_panel_style()
	_expect(menu_sb.bg_color.a < 0.95 and menu_sb.border_color == Color.WHITE,
		"menu_panel_style 半透明黑底白边（演出面板）")
	var dock_sb := UIThemeScript.dock_panel_style()
	_expect(dock_sb.bg_color == UIThemeScript.BG, "dock_panel_style 用主题 BG")

	# ---- 2. UIFactory.button ----
	var cb_called := [false]
	var btn := UIFactoryScript.button("确定", func(): cb_called[0] = true)
	_expect(btn is Button, "button 返回 Button")
	_expect(btn.get_script() == PixelButtonScript, "button 由 PixelButton 组件创建")
	_expect(not btn.get("hover_sfx_enabled"), "button 组件悬停音效已禁用（全局 Sfx 挂接）")
	_expect(not btn.get("click_sfx_enabled"), "button 组件点击音效已禁用（全局 Sfx 挂接）")
	_expect(btn.text == "确定", "button 文本")
	btn.pressed.emit()
	_expect(cb_called[0], "button 信号接线")
	# 工厂已内置 style_button 覆盖（不必再显式调用）；主题兼容：逐控件
	# override 优先于组件主题/variation，观感与迁移前一致。
	_expect(btn.get_theme_stylebox("normal") is StyleBoxFlat, "button normal 样式")
	_expect(btn.get_theme_stylebox("hover") is StyleBoxFlat, "button hover 样式")
	_expect(btn.get_theme_stylebox("pressed") is StyleBoxFlat, "button pressed 样式")
	_expect(btn.get_theme_stylebox("disabled") is StyleBoxFlat, "button disabled 样式")
	_expect(btn.get_theme_stylebox("focus") is StyleBoxFlat, "button focus 样式")
	_expect(btn.get_theme_font_size("font_size") == 12, "button 字号 12")
	_expect(btn.get_theme_color("font_color") == UIThemeScript.TEXT_MAIN, "button 字色")
	_expect(btn.get_theme_color("font_focus_color") == UIThemeScript.ACCENT,
		"button focus 字色高亮")
	btn.queue_free()

	# ---- 3. UIFactory 其余控件 ----
	var lbl := UIFactoryScript.label("文本", 14, UIThemeScript.ACCENT)
	_expect(lbl is Label and lbl.text == "文本", "label 文本")
	_expect(lbl.get_theme_font_size("font_size") == 14, "label 字号")
	_expect(lbl.get_theme_color("font_color") == UIThemeScript.ACCENT, "label 字色")
	lbl.queue_free()

	var shadow := UIFactoryScript.shadow_label("阴影", 13, UIThemeScript.TEXT_MAIN)
	_expect(shadow is Label, "shadow_label 返回 Label")
	_expect(shadow.get_theme_constant("shadow_offset_x") == 1, "shadow_label 阴影偏移")
	shadow.queue_free()

	var outline := UIFactoryScript.outline_label("描边", 13, UIThemeScript.TOAST_COLOR, 4)
	_expect(outline is Label, "outline_label 返回 Label")
	_expect(outline.get_theme_constant("outline_size") == 4, "outline_label 描边宽度")
	_expect(outline.get_theme_color("font_color") == UIThemeScript.TOAST_COLOR,
		"outline_label 字色")
	outline.queue_free()

	var edit := UIFactoryScript.line_edit("占位")
	_expect(edit is LineEdit and edit.placeholder_text == "占位", "line_edit 占位文本")
	_expect(edit.clear_button_enabled, "line_edit 清除按钮")
	edit.queue_free()

	var opt := UIFactoryScript.option_button()
	_expect(opt is OptionButton, "option_button 返回 OptionButton")
	_expect(opt.get_script() == PixelOptionButtonScript,
		"option_button 由 PixelOptionButton 组件创建")
	opt.queue_free()

	var check := UIFactoryScript.check_button("开关", "提示")
	_expect(check is CheckButton and check.text == "开关", "check_button 文本")
	_expect(check.tooltip_text == "提示", "check_button 提示")
	_expect(check.get_script() == PixelCheckButtonScript,
		"check_button 由 PixelCheckButton 组件创建")
	check.queue_free()

	# ---- 4. tab_container / add_tab / log_label / center_row ----
	var tabs := UIFactoryScript.tab_container("ToolTabs")
	_expect(tabs is TabContainer and tabs.name == "ToolTabs", "tab_container 名称")
	UIThemeScript.apply_tab_styles(tabs)
	_expect(tabs.get_theme_stylebox("panel") is StyleBoxFlat, "tab 面板底样式")
	var body := UIFactoryScript.add_tab(tabs, "地形", "terrain")
	_expect(tabs.get_tab_count() == 1, "add_tab 加入一页")
	_expect(tabs.get_tab_title(0) == "地形", "add_tab 页标题")
	_expect(tabs.has_node("地形Scroll"), "add_tab 产 <标题>Scroll")
	_expect(tabs.has_node("地形Scroll/地形Tab"), "add_tab 产 <标题>Tab")
	_expect(body is VBoxContainer
		and body.get_theme_constant("separation") == 6, "add_tab VBox separation 6")
	# 缺失图标名容错：不崩溃，返回 null Texture2D
	var missing_tex := UIThemeScript.icon("definitely-missing-icon")
	_expect(missing_tex == null or missing_tex is Texture2D,
		"icon 缺失名容错（Texture2D 或 null）")

	var log := UIFactoryScript.log_label()
	_expect(log is RichTextLabel and log.name == "LogLabel", "log_label 名称 LogLabel")
	_expect(log.bbcode_enabled and log.scroll_following, "log_label bbcode/滚动跟随")
	_expect(log.text == "（等待日志…）", "log_label 默认文本")
	_expect(log.get_theme_color("default_color") == Color(0.85, 0.9, 0.9),
		"log_label 默认字色")
	log.queue_free()

	var row := HBoxContainer.new()
	UIFactoryScript.center_row(row)
	_expect(row.get_child_count() == 0, "center_row 只调标志位、不改结构")
	var flag_child := Label.new()
	row.add_child(flag_child)
	UIFactoryScript.center_row(row)
	_expect(flag_child.size_flags_vertical == Control.SIZE_SHRINK_CENTER,
		"center_row 子控件垂直居中标志")
	row.queue_free()
	tabs.queue_free()

	# ---- 5. 迁移接线（静态源检查） ----
	_check_source("res://scripts/ui/ui_factory.gd",
		["PixelButtonScript.new()", "PixelOptionButtonScript.new()",
			"PixelCheckButtonScript.new()"],
		["Button.new(", "CheckButton.new(", "OptionButton.new("])
	_check_source("res://scripts/battle/battle_ui.gd",
		["UIFactoryScript.button(", "BattleUiPreviewScript.new()"],
		["func _btn_styles(", "func _make_panel_style(", "func _sidebar_panel_style(",
			"func _detail_label(", "func _tab_styles("])
	_check_source("res://scripts/battle/battle_pref_panel.gd",
		["UIFactoryScript.option_button(", "UIThemeScript.menu_panel_style("],
		["func _make_panel_style("])
	_check_source("res://scripts/scenes/game_entry.gd",
		["UIFactoryScript.button("], [])
	# 一方源码不再裸创建按钮：按钮族一律经 ui/components 组件 / UIFactory
	# 创建（tests 原生夹具与 addons 第三方不在其列）。
	for path: String in [
		"res://scripts/scenes/battle.gd",
		"res://scripts/scenes/game_entry.gd",
		"res://ui/srpg/views/srpg_dialogue_view.gd",
		"res://scripts/scenes/ui_component_gallery.gd",
		"res://scripts/ui_gallery/ui_gallery_widgets.gd",
		"res://scripts/ui_gallery/ui_gallery_basic_pages.gd",
		"res://scripts/ui_gallery/ui_gallery_layout_page.gd",
		"res://scripts/ui_gallery/ui_gallery_cursor_page.gd",
		"res://scripts/ui_gallery/ui_gallery_battle_page.gd",
		"res://scripts/battle/battle_ui.gd",
		"res://scripts/battle/battle_settings_tab.gd",
		"res://scripts/battle/battle_fx.gd",
		"res://scripts/battle/battle_pref_panel.gd",
		"res://scripts/battle/result_presentation.gd",
	]:
		_check_source(path, [], ["Button.new(", "CheckButton.new(", "OptionButton.new("])

	await _check_showcase()
	await _check_game_ui_gallery()
	_expect(await preload("res://tests/fixtures/sfx_cleanup.gd").release(self), "释放交互音效播放实例")
	_finish()


func _check_circle_centers(samples: Node) -> void:
	var count := 0
	var portraits := 0
	var has_star_moon := false
	for card in samples.get_children():
		var head := card.preview.get_node_or_null("Portrait") as TextureRect
		if head != null:
			portraits += 1
			var ring := card.preview as SrpgArtwork
			_expect(head.texture != null and ring.texture != null and head.material is ShaderMaterial
				and head.show_behind_parent, "光环覆盖圆形头像")
			_expect(head.get_rect().get_center().is_equal_approx(ring.size * 0.5)
				and head.size.x > 0 and head.size.x < ring.size.x, "头像缩放后与光环同心")
			_expect(head.self_modulate == Color.WHITE, "光环换色不影响头像")
			if ring.scene_file_path == "res://ui/layouts/star_moon_portrait.tscn":
				has_star_moon = true
				_expect(ring.texture.resource_path == "res://assets/ui/portrait_frames/star_moon_c1.png"
					and ring.stretch_mode == TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "C1 星月绳结使用等比边框")
				_expect(head.size.is_equal_approx(ring.size * 0.76), "头像贴合 C1 内圈")
				var frame := ring.texture.get_image()
				_expect(frame.get_pixel(512, 512).a == 0 and frame.get_pixel(0, 0).a == 0, "C1 中心和外角透明")
		var circle := card.preview as SrpgMagicCircle
		if circle == null:
			continue
		count += 1
		var center := circle.size * 0.5
		var expected := circle.position + center
		var angle := circle.rotation
		circle.rotation += PI / 2.0
		var actual := circle.get_transform() * center
		circle.rotation = angle
		_expect(actual.is_equal_approx(expected), "%s 旋转后中心应为 %s，实际 %s" % [circle.texture.resource_path.get_file(), expected, actual])
	_expect(portraits == 1 and has_star_moon, "画廊头像只保留 C1 星月绳结")
	_expect(count == 4, "检查四个旋转法阵")
	_expect(samples.get_child_count() == 5, "星盘与法阵仅展示 C1 和四个旋转法阵")


func _check_command_tags(gallery: Control, samples: Control) -> void:
	_expect(samples.get_child_count() == 8 and gallery.get_node("%TagColors").is_visible_in_tree(), "指令牌两组共八种，显示分层配色")
	var glyphs := {}
	for card in samples.get_children():
		var tag := card.preview as SrpgCommandTag
		var art := tag.get_node("Art") as Control
		var plate := art.get_node("Plate") as TextureRect
		var glyph := art.get_node("Symbol") as TextureRect
		var word := art.get_node("Caption") as Label
		var key_label := art.get_node("Key") as Label
		_expect(word.visible and word.text == SrpgCommandTag.CAPTIONS[tag.preset] and word.get_theme_font("font") is SystemFont, "指令牌使用系统字体 " + word.text)
		_expect(word.get_theme_font("font").get_string_size(word.text, HORIZONTAL_ALIGNMENT_LEFT, -1, word.get_theme_font_size("font_size")).x <= word.size.x, "预设文案完整显示 " + word.text)
		_expect(art.size == plate.texture.get_size() and art.scale.x == art.scale.y and art.scale.x > 0, "指令牌按原图比例缩放")
		_expect((art.position + art.size * art.scale / 2).is_equal_approx(tag.size / 2) and art.position.x >= -0.01 and art.position.y >= -0.01, "指令牌完整居中")
		_expect(plate.texture.get_image().get_pixel(0, 0).a == 0, "底板去底")
		if tag.preset < 4:
			_expect(key_label.visible and key_label.text == ["A", "B", "Y", "X"][tag.preset] and key_label.get_theme_font("font") is SystemFont and not glyph.visible, "系统字体绘制按键字母")
		else:
			glyphs[glyph.texture.resource_path] = true
			_expect(glyph.visible and not key_label.visible and glyph.size == glyph.texture.get_size() and glyph.texture.get_image().detect_alpha() == Image.ALPHA_BLEND, "功能图标保持原生尺寸与透明边缘")
	_expect(glyphs.size() == 4, "四张独立功能图标")
	var first := samples.get_child(0).preview as SrpgCommandTag
	var probe := preload("res://ui/layouts/command_tag.tscn").instantiate() as SrpgCommandTag
	root.add_child(probe)
	probe.custom_icon = samples.get_child(4).preview.get_node("Art/Symbol").texture
	_expect(probe.get_node("Art/Symbol").visible and not probe.get_node("Art/Key").visible, "自定义图标替代按键字母")
	probe.preset = 7
	probe.caption = "查看地图"
	_expect(probe.get_node("Art/Caption").text == "查看地图", "自定义文案即时更新")
	var canvas := probe.get_node("Art") as Control
	var symbol := probe.get_node("Art/Symbol") as TextureRect
	_expect(symbol.texture == probe.custom_icon and symbol.stretch_mode == TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "替换的图标保持比例")
	for bounds: Vector2 in [Vector2(800, 90), Vector2(320, 200)]:
		probe.size = bounds
		var ratio := minf(bounds.x / 1082.0, bounds.y / 257.0)
		_expect(canvas.scale.is_equal_approx(Vector2.ONE * ratio) and (canvas.position * 2 + canvas.size * ratio).is_equal_approx(bounds), "宽窄容器等比居中 " + str(bounds))
	probe.free()
	for key: String in ["TagInset", "TagPlate", "TagIcon", "TagText"]:
		var picker := gallery.get_node("%" + key) as ColorPickerButton
		picker.color = {"TagInset": Color.BLUE, "TagPlate": Color.AQUA, "TagIcon": Color.RED, "TagText": Color.BLACK}[key]
		picker.color_changed.emit(picker.color)
	_expect(first.get_node("Art/Inset").self_modulate == Color.BLUE and first.get_node("Art/Plate").self_modulate == Color.AQUA
		and first.get_node("Art/Key").self_modulate == Color.RED and first.get_node("Art/Caption").self_modulate == Color.BLACK, "四个图层独立调色")
	gallery.get_node("%TagChinese").button_pressed = true
	var label := first.get_node("Art/Caption") as Label
	_expect(label.visible and label.text == "确认" and label.self_modulate == Color.BLACK, "切换中文保留文字颜色")
	first.pressed.emit()
	_expect(gallery.get_node("%Status").text.contains("确认"), "指令牌点击反馈")
	gallery.get_node("%Reset").pressed.emit()
	_expect(first.inset_color == SrpgCommandTag.DEFAULT_INSET and first.icon_color == Color.WHITE and first.plate_color == Color.WHITE
		and first.text_color == SrpgCommandTag.DEFAULT_INK and label.visible and label.text == "Confirm", "重置指令牌")


func _check_item_panels(gallery: Control, samples: Control) -> void:
	var shape := gallery.get_node("%PanelShape") as OptionButton
	var panels := samples.get_children().filter(func(card): return card.preview.scene_file_path == "res://ui/layouts/item_panel.tscn")
	_expect(panels.size() == 2 and shape.is_visible_in_tree(), "纸张装饰展示 A2 和 B3 及比例选择")
	if panels.size() != 2:
		return
	var paper := samples.get_child(0).preview as SrpgFrame
	var paper_size := paper.size
	var files := ["silverleaf_a2.png", "laurel_b3.png"]
	for i in panels.size():
		var panel := panels[i].preview as Control
		var accent := panel.get_node("Accent") as Panel
		var style := accent.get_theme_stylebox("panel") as StyleBoxTexture
		_expect(style != null and style.texture.resource_path.get_file() == files[i], "底板匹配所选素材")
		if style == null:
			continue
		var image := style.texture.get_image()
		_expect(image.get_size() == Vector2i(404, 184), "九宫格按四分之一尺寸导入")
		var region := Rect2i(style.region_rect)
		for x in [region.position.x, region.end.x - 1]:
			for y in [region.position.y, region.end.y - 1]:
				_expect(image.get_pixel(x, y).v > 0.6, "九宫格取图排除黑边")
		_expect(style.get_minimum_size().x < 320 and style.get_minimum_size().y < 144, "最小预览保留可伸缩中段")
	for index in [1, 2]:
		shape.select(index)
		shape.item_selected.emit(index)
		await process_frame
		await process_frame
		var extent := Vector2(560, 180) if index == 1 else Vector2(400, 312)
		_expect(paper.size == paper_size, "切换底板比例不影响纸面装饰")
		for card in panels:
			var accent := card.preview.get_node("Accent") as Panel
			_expect(accent.size == extent and accent.scale == Vector2.ONE, "底板改变宽高，角花保持原比例")
	gallery.get_node("%TintChoice").select(3)
	gallery._apply_variants()
	var first := panels[0].preview.get_node("Accent") as Panel
	_expect(first.self_modulate == gallery.TINTS[3], "底板可换色")
	gallery._reset_variants()
	_expect(shape.selected == 0 and first.self_modulate == Color.WHITE, "底板重置比例和色调")


func _check_paper_borders(gallery: Control, samples: Control) -> void:
	var borders := samples.get_children().filter(func(card): return card.preview.scene_file_path == "res://ui/layouts/paper_border.tscn")
	_expect(borders.size() == 3, "纸张装饰包含三款花纹线")
	if borders.size() != 3:
		return
	var files := ["lattice_a2.png", "vine_b2.png", "braid_c2.png"]
	var shape := gallery.get_node("%PanelShape") as OptionButton
	gallery.get_node("%BackgroundChoice").select(3)
	gallery.get_node("%TintChoice").select(3)
	for index in [0, 1]:
		shape.select(index)
		shape.item_selected.emit(index)
		await process_frame
		await process_frame
		for i in borders.size():
			var border := borders[i].preview as ColorRect
			var art := border.get_node("Accent") as TextureRect
			_expect(art.texture.resource_path.get_file() == files[i], "平铺纹样 " + files[i])
			_expect(border.size == Vector2(400 if index == 0 else 560, 48) and border.clip_contents, "花纹线按宽度裁切")
			_expect(art.stretch_mode == TextureRect.STRETCH_TILE and art.scale.x == art.scale.y
				and is_equal_approx(art.texture.get_height() * art.scale.y, 48.0), "花纹线加宽时保持高度和比例")
			_expect(art.position.x <= 0 and is_equal_approx(2 * art.position.x + art.size.x * art.scale.x, border.size.x), "花纹线对称铺满")
			_expect(border.color.a == 0 and art.self_modulate == gallery.TINTS[3], "透明底保留花纹和独立色调")
	gallery._reset_variants()
	var first := borders[0].preview as ColorRect
	_expect(first.color == Color.WHITE and first.get_node("Accent").self_modulate == first.ink_color, "花纹线重置底色和墨色")


func _check_stat_icons(samples: Node, tint: Color, extent: int) -> void:
	var labels := ["生命", "法力", "力量", "魔力", "技巧", "速度", "幸运", "防御", "抗性", "移动", "E", "D", "C", "B", "A", "S"]
	for index in labels.size():
		var card := samples.get_child(index)
		var art := card.preview as TextureRect
		var tile := art.texture as AtlasTexture
		var title := ("属性 · " if index < 10 else "评级 · ") + str(labels[index])
		_expect(card.get_node("Body/Header/Title").text == title and tile != null
			and tile.atlas == preload("res://assets/ui/prep_stats.png")
			and tile.region == Rect2(index % 4 * 256, index / 4 * 256, 256, 256), "整备图集位置 " + title)
		_expect(art.custom_minimum_size == Vector2.ONE * extent and art.stretch_mode == TextureRect.STRETCH_KEEP_ASPECT_CENTERED,
			"整备图标等比缩放 " + title)
		_expect(art.self_modulate == (tint if index < 10 else Color.WHITE), "属性换色不影响评级 " + title)
		if index >= 10:
			_expect(not art.flip_h and not art.flip_v, "评级保持正向 " + title)


func _check_weapon_icons(samples: Node, tint: Color, extent: int, flipped: bool) -> void:
	for index in Enums.WEAPON_TYPES.size():
		var kind := Enums.WEAPON_TYPES[index]
		var card := samples.get_child(16 + index)
		var art := card.preview as SrpgArtwork
		_expect(card.get_node("Body/Header/Title").text == "武器 · " + WeaponData.TYPE_NAMES[kind]
			and art != null and art.texture != null
			and art.texture.resource_path == "res://assets/ui/weapon_types/%s.svg" % kind, "武器类型与图标对应 " + kind)
		if art != null:
			_expect(art.stretch_mode == TextureRect.STRETCH_KEEP_ASPECT_CENTERED and art.custom_minimum_size == Vector2.ONE * extent
				and art.self_modulate == tint and art.flip_h == flipped and art.flip_v == flipped, "武器图标样式 " + kind)


func _check_game_ui_gallery() -> void:
	var gallery := preload("res://scenes/test/gameuicomponentgallery.tscn").instantiate()
	var tabs := gallery.get_node("%Tabs") as TabContainer
	var toggle := gallery.get_node("%DisableSamples") as Button
	_expect(tabs.get_tab_count() == 10, "游戏 UI 画廊预置十个分类")
	root.add_child(gallery)
	var copied := [""]
	gallery._write_clipboard = func(value: String): copied[0] = value
	_expect(gallery.get_node("%CopySheet").icon != null, "双栏复制图标")
	gallery.get_node("%CopySheet").pressed.emit()
	_expect(copied[0].contains("res://ui/layouts/unit_detail.tscn"), "复制双栏卡片场景")
	for page: String in ["按钮", "面板", "图标", "分隔与装饰", "星盘与法阵", "纸张装饰", "技能与物品", "资源与状态", "指令牌"]:
		var samples := tabs.get_node(page + "/Samples") as HFlowContainer
		_expect(samples.get_child_count() > 0, page + "包含实际组件")
		for card in samples.get_children():
			var file := (card.get_node("Body/File") as Label).tooltip_text
			copied[0] = ""
			var copy := card.get_node("Body/Header/Copy") as Button
			_expect(copy.icon != null and copy.text.is_empty(), "使用复制图标")
			copy.pressed.emit()
			_expect(copied[0].contains(page + " / " + card.get_node("Body/Header/Title").text)
				and copied[0].contains(file) and copied[0].contains(gallery.get_script().resource_path)
				and copied[0].contains("第 %d 张" % (card.get_index() + 1)), "复制组件定位信息 " + file)
			_expect(ResourceLoader.exists(file) or StatusIcons.Resolver.exists(file), "画廊素材存在 " + file)
	var copy_button := tabs.get_node("按钮/Samples").get_child(0).get_node("Body/Header/Copy") as Button
	gallery.get_node("%ScaleChoice").select(2)
	gallery.get_node("%OpacityChoice").select(1)
	gallery.get_node("%TintChoice").select(3)
	gallery._apply_variants()
	copy_button.pressed.emit()
	_expect(copied[0].contains("缩放 120%") and copied[0].contains("不透明度 75%")
		and copied[0].contains("#" + gallery.TINTS[3].to_html()), "复制最新尺寸、颜色和不透明度")
	gallery._reset_variants()
	copy_button.pressed.emit()
	_expect(copied[0].contains("缩放 100%") and copied[0].contains("不透明度 100%")
		and copied[0].contains("主题原色"), "复制已重置的参数")
	var heading := tabs.get_node("分隔与装饰/Samples").get_child(0).preview as Label
	_expect(heading != null and heading.scene_file_path == "res://ui/layouts/gradient_heading.tscn", "画廊展示共用渐变标题栏")
	if heading != null:
		var style := heading.get_theme_stylebox("normal") as StyleBoxTexture
		var fade := (style.texture as GradientTexture2D).gradient
		_expect(fade.sample(0).a > 0.9 and fade.sample(1).a == 0, "标题栏从左向右淡出")
	var ribbon := tabs.get_node("分隔与装饰/Samples").get_child(1).preview as Label
	_expect(ribbon.scene_file_path == "res://ui/layouts/hint_ribbon.tscn" and ribbon.horizontal_alignment == HORIZONTAL_ALIGNMENT_CENTER, "画廊展示居中折带提示栏")
	var folds := ribbon.get_node("Accent") as NinePatchRect
	var badge = tabs.get_node("分隔与装饰/Samples").get_child(2).preview
	var wings := badge.get_node("Accent") as TextureRect
	var digits := wings.get_node("Level") as Label
	_expect(wings.texture.get_size() == Vector2(1728, 688) and digits.text == "3", "B1 原始翼饰和独立等级")
	badge.level = 88
	_expect(digits.text == "88" and digits.get_theme_font_size("font_size") < 244, "两位等级缩小字号")
	badge.level = 3
	for index in 2:
		var result := tabs.get_node("分隔与装饰/Samples").get_child(3 + index).preview as TextureRect
		var file: String = ["victory_b1.png", "defeat.png"][index]
		_expect(result.texture.resource_path.get_file() == file and result.texture.get_size() == Vector2(2176, 544)
			and result.stretch_mode == TextureRect.STRETCH_KEEP_ASPECT_CENTERED and result.self_modulate == Color.WHITE,
			"胜负标题原色等比显示 " + file)
	var face := ribbon.get_node("Face") as NinePatchRect
	var framed_titles: Array[Label] = []
	for card in tabs.get_node("分隔与装饰/Samples").get_children():
		if card.preview.scene_file_path == gallery.OrnamentTitle.resource_path:
			framed_titles.append(card.preview)
	_expect(framed_titles.size() == 2, "B2 与 C1 作为文字框展示")
	for i in framed_titles.size():
		var label := framed_titles[i]
		var art := label.get_node("Accent") as NinePatchRect
		_expect(label.text == ["战前整备", "敌军阶段"][i] and label.get_theme_font("font") is SystemFont
			and label.horizontal_alignment == HORIZONTAL_ALIGNMENT_CENTER and label.vertical_alignment == VERTICAL_ALIGNMENT_CENTER,
			"文字框用居中系统文字")
		_expect(art.texture.resource_path.get_file() == ["lily_b2.webp", "raven_c1.webp"][i]
			and art.material is ShaderMaterial and art.show_behind_parent, "文字框对应原图与去底材质")
	var original_tint := folds.self_modulate
	var surface := face.texture.get_image()
	_expect(surface.get_pixel(160, 28).a == 1 and surface.get_pixel(56, 28).a > 0.9 and surface.get_pixel(80, 28).a < 0.8, "白色中段、星饰和透明渐变")
	var buttons := tabs.get_node("按钮/Samples").get_children().map(func(card): return card.preview)
	_expect(not buttons.is_empty(), "画廊包含示例按钮")
	var sfx := root.get_node("Sfx")
	var sample_button: PixelButton = buttons[0]
	_expect(not sample_button.hover_sfx_enabled and not sample_button.click_sfx_enabled, "画廊不重复播放组件音效")
	sfx._last_play_at.clear()
	var cursor: int = sfx._pool_cursor
	sample_button.mouse_entered.emit()
	_expect(sfx._last_play_at.has(&"ui_focus"), "画廊悬停音")
	sample_button.button_down.emit()
	_expect(sfx._last_play_at.has(&"ui_press"), "画廊按下音")
	sample_button.button_up.emit()
	sample_button.pressed.emit()
	_expect(sfx._last_play_at.has(&"ui_confirm") and sfx._pool_cursor == (cursor + 3) % sfx.POOL_SIZE,
		"画廊有效松开确认，三个阶段各播放一次")
	var bounce: Tween = gallery._press_tweens[sample_button]
	bounce.custom_step(0.056)
	_expect(sample_button.pivot_offset_ratio == Vector2(0.5, 0.5) and sample_button.scale.x < 1.0,
		"快速点击仍从中心缩小")
	bounce.custom_step(0.085)
	_expect(sample_button.scale.x > 1.0, "松开略微放大")
	sample_button.button_down.emit()
	_expect(not bounce.is_valid(), "连点打断上一次回弹")
	gallery._press_tweens[sample_button].custom_step(0.15)
	_expect(sample_button.scale.is_equal_approx(gallery.PRESS_SCALE), "长按保持缩小")
	sample_button.button_up.emit()
	gallery._press_tweens[sample_button].custom_step(0.3)
	_expect(sample_button.scale == Vector2.ONE and not gallery._press_tweens.has(sample_button), "回弹后准确复位")
	sample_button.button_down.emit()
	gallery._press_tweens[sample_button].custom_step(0.03)
	for disabled in [true, false]:
		toggle.button_pressed = disabled
		if disabled:
			sfx._last_play_at.clear()
			sample_button.mouse_entered.emit()
			sample_button.button_down.emit()
			sample_button.pressed.emit()
			_expect(sfx._last_play_at.is_empty(), "禁用按钮静音")
			_expect(sample_button.scale == Vector2.ONE and not gallery._press_tweens.has(sample_button), "禁用中止缩放")
		_expect(not tabs.get_node("按钮/Samples").get_child(0).get_node("Body/Header/Copy").disabled, "禁用示例时仍可复制")
		for button: Button in buttons:
			_expect(button.disabled == disabled, "画廊按钮禁用状态同步")
	for index in range(tabs.get_tab_count()):
		tabs.current_tab = index
		await process_frame
		await process_frame
		var scroll := tabs.get_current_tab_control() as ScrollContainer
		if scroll.name == "双栏卡片":
			var sheet := gallery.get_node("%SheetSample")
			var profile := sheet.get_node("%Profile") as Control
			var details := sheet.get_node("%Details") as Control
			_expect(profile.get_global_rect().end.x < details.global_position.x, "画廊双栏分开排版")
			_expect(sheet.get_node("%Identity").text.contains("单位资料") and sheet.get_node("%TerrainName").text.contains("森林"), "双栏卡片展示多标题和地形")
			for tab in sheet.get_node("%Categories").get_children():
				tab.pressed.emit()
				_expect(tab.text == ["技能", "装备", "背包"][tab.get_index()], "详情页签只显示名称 " + tab.text)
				var page := sheet.get_node("%Pages").get_child(tab.get_index()) as Control
				_expect(profile.is_visible_in_tree() and page.is_visible_in_tree() and page.get_child_count() > 0, "画廊卡片切换 " + tab.text)
				for button: SrpgButton in sheet.get_node("%Categories").get_children():
					var skin := button.get_theme_stylebox("normal") as StyleBoxTexture
					var selected := button == tab
					var asset := "unit_tab_active.png" if selected else "unit_tab.svg"
					_expect(not button.paper_enabled and skin != null and skin.texture.resource_path.ends_with(asset), "详情页签菱形底纹 " + button.text)
					if skin != null:
						var extent := button.size + Vector2(skin.expand_margin_left + skin.expand_margin_right, skin.expand_margin_top + skin.expand_margin_bottom)
						_expect(extent == Vector2.ONE * (74 if selected else 56), "详情页签菱形等比显示 " + str(extent))
						if selected:
							var material := button.material as ShaderMaterial
							_expect(skin.modulate_color == Color.WHITE and material != null and material.shader == preload("res://ui/srpg/unit_tab.gdshader"), "选中底纹使用白色遮罩材质")
							var art := skin.texture.get_image()
							var center := art.get_pixelv(art.get_size() / 2)
							_expect(center.a * center.b > 0 and center.a * center.b < 0.5 and art.get_pixel(0, 0).a == 0, "选中底纹中心半透明，边角留空")
			gallery._reset_variants()
			_expect(sheet.get_node("%UnitSkillsCard").visible, "重置双栏卡片恢复技能页")
		if scroll.name == "星盘与法阵":
			_check_circle_centers(scroll.get_node("Samples"))
		if scroll.name == "指令牌":
			_check_command_tags(gallery, scroll.get_node("Samples"))
		if scroll.name == "纸张装饰":
			await _check_item_panels(gallery, scroll.get_node("Samples"))
			await _check_paper_borders(gallery, scroll.get_node("Samples"))
		_expect(scroll.size.y > 0 and scroll.get_child(0).size.x <= scroll.size.x, "画廊分类宽度适配 " + scroll.name)
	tabs.current_tab = 0
	await process_frame
	await process_frame
	for sample in tabs.get_node("按钮/Samples").get_children():
		var control: SrpgButton = sample.preview
		if control.skin == ComponentTheme.SRPG_ICON_BUTTON:
			_expect(control.icon != null and control.icon_alignment == HORIZONTAL_ALIGNMENT_CENTER
				and control.vertical_icon_alignment == VERTICAL_ALIGNMENT_CENTER, "纯图标按钮双轴居中")
		var layer := control.get_node("ButtonPaper") as Control
		var paper := layer.get_node("Surface") as Polygon2D
		_expect(paper != null and paper.visible and layer.show_behind_parent
			and layer.mouse_filter == Control.MOUSE_FILTER_IGNORE
			and paper.texture == ComponentTheme.KRAFT_PAPER, "按钮底纹 " + control.skin)
		if paper != null:
			_expect(paper.uv == paper.polygon and Geometry2D.triangulate_polygon(paper.polygon).size() > 0,
				"按钮底纹轮廓可绘制 " + control.skin)
	tabs.current_tab = tabs.get_node("纸张装饰").get_index()
	var button: SrpgButton = tabs.get_node("按钮/Samples").get_child(0).preview
	var frame: SrpgFrame = tabs.get_node("面板/Samples").get_child(0).preview
	var icon_samples := tabs.get_node("图标/Samples")
	_check_stat_icons(icon_samples, Color.WHITE, 48)
	_check_weapon_icons(icon_samples, Color.WHITE, 48, false)
	var icon: SrpgArtwork = icon_samples.get_child(16 + Enums.WEAPON_TYPES.size()).preview
	var prompt: HBoxContainer = tabs.get_node("图标/Samples").get_child(-1).preview
	var cap := prompt.get_node("Accent") as TextureRect
	var caption := prompt.get_node("%Caption") as Label
	_expect(prompt.get_node("%Key").text == "X" and caption.text == "详情", "画廊展示 X 详情按键提示")
	var status := tabs.get_node("星盘与法阵/Samples").get_child(0).preview.get_node("Status") as SrpgPortraitStatus
	_expect(not status.selected and status.hp_ratio < 0, "C1 默认隐藏选中环和血环")
	var circle: SrpgMagicCircle = tabs.get_node("星盘与法阵/Samples").get_child(-1).preview
	var slots := tabs.get_node("技能与物品/Samples")
	var skill: SrpgActionSlot = slots.get_child(0).preview
	var item: SrpgActionSlot = slots.get_child(4).preview
	_expect(not skill.disabled and not item.disabled, "技能和物品默认可用")
	cursor = sfx._pool_cursor
	skill.pressed.emit()
	item.pressed.emit()
	_expect(sfx._pool_cursor == (cursor + 2) % sfx.POOL_SIZE, "冷却和耗尽前各播放一次确认音")
	_expect(skill.disabled and item.disabled and item.get_node("Reason").text == "耗尽", "点击触发冷却和耗尽")
	var preset := gallery.get_node("%BattleStateChoice") as OptionButton
	var rows := tabs.get_node("资源与状态/Samples")
	var summary: Control = rows.get_child(-1).preview
	_expect(summary.scene_file_path == gallery.UnitSummary.resource_path, "资源与状态展示单位简报")
	var plate := summary.get_node("Accent") as TextureRect
	var hp_text := plate.get_node("Health") as Label
	var portrait := plate.get_node("Portrait") as TextureRect
	var initial_portrait := portrait.texture
	var initial_skin := plate.texture
	var ring := plate.get_node("ClassRing") as TextureRect
	var job_icon := plate.get_node("ClassIcon") as TextureRect
	var initial_ring := ring.texture
	var ring_fill := plate.get_node("ClassRingFill") as Panel
	var fill_choice := gallery.get_node("%RingFillChoice") as OptionButton
	_expect(not ring_fill.visible and ring_fill.get_index() < ring.get_index()
		and ring_fill.get_rect().get_center() == ring.get_rect().get_center(), "职业环默认镂空，填充在环下方")
	_expect(ring.get_index() < job_icon.get_index() and ring.get_rect().get_center() == job_icon.get_rect().get_center()
		and ring.get_rect().encloses(job_icon.get_rect()), "职业图标居中叠在圆环前方")
	_expect(plate.texture.get_image().get_pixel(0, 0).a == 0 and initial_portrait != null, "简报底图透明，头像独立")
	tabs.current_tab = tabs.get_node("资源与状态").get_index()
	var faction_choice := gallery.get_node("%FactionChoice") as OptionButton
	_expect(faction_choice.is_visible_in_tree(), "资源与状态展示阵营菜单")
	_expect(fill_choice.is_visible_in_tree(), "资源与状态展示职业环填充菜单")
	fill_choice.select(1)
	fill_choice.item_selected.emit(1)
	for i in range(1, faction_choice.item_count):
		faction_choice.select(i)
		faction_choice.item_selected.emit(i)
		var path := "res://assets/ui/unit_summary_%s.png" % gallery.FACTIONS[i]
		var ring_image := ring.texture.get_image()
		_expect(ring_fill.visible and ring_fill.get_theme_stylebox("panel").bg_color == Color.WHITE,
			"换肤保留白色职业环填充")
		_expect(ring.texture.resource_path == "res://assets/ui/class_ring_%s.png" % gallery.FACTIONS[i]
			and ring_image.get_pixel(0, 0).a == 0 and ring_image.get_pixelv(ring_image.get_size() / 2).a == 0,
			"职业环随阵营切换，外角和圆心透明")
		_expect(plate.texture.resource_path == path and plate.texture.get_size() == plate.size
			and plate.texture.get_image().get_pixel(0, 0).a == 0, "透明简报皮肤 " + path)
		_expect(portrait.texture == initial_portrait and hp_text.text == "23/31", "换肤保持角色与生命")
		rows.get_child(-1).get_node("Body/Header/Copy").pressed.emit()
		_expect(rows.get_child(-1).get_node("Body/File").tooltip_text == path
			and copied[0].contains(path) and copied[0].contains(faction_choice.text), "简报文件和复制参数同步阵营")
	var selected_skin := plate.texture
	var selected_ring := ring.texture
	plate.get_node("Next").pressed.emit()
	_expect(ring.texture == selected_ring and job_icon.texture != null, "切换角色保留职业环")
	_expect(portrait.texture != initial_portrait and hp_text.text == "19/26" and plate.texture == selected_skin, "下一位同步头像与生命并保留阵营")
	plate.get_node("Previous").pressed.emit()
	_expect(portrait.texture == initial_portrait and hp_text.text == "23/31", "上一位恢复原单位")
	var meter: SrpgResourceMeter = rows.get_child(0).preview
	var objective: SrpgInfoRow = rows.get_child(5).preview
	var status_choice := gallery.get_node("%StatusFillChoice") as OptionButton
	var goal_texture: Texture2D = objective.get_node("Accent").texture
	_expect(status_choice.is_visible_in_tree(), "资源与状态显示状态图标样式")
	for mode in [SrpgInfoRow.StatusFill.HOLLOW, SrpgInfoRow.StatusFill.SOLID]:
		status_choice.select(mode)
		status_choice.item_selected.emit(mode)
		for index in [3, 4]:
			var status_row: SrpgInfoRow = rows.get_child(index).preview
			var pixels: Image = status_row.get_node("Accent").texture.get_image()
			_expect(status_row.status_fill == mode and pixels.get_pixel(0, 0).a == 0
				and pixels.get_pixel(8, 32).a == (0.0 if mode == SrpgInfoRow.StatusFill.HOLLOW else 1.0)
				and pixels.get_pixel(2, 32).a > 0.9, "增减益图标切换填充并保留菱形边界")
		_expect(objective.get_node("Accent").texture == goal_texture, "状态样式不改变任务图标")
	var pairs: Array[Control] = []
	var frames := {}
	for card in rows.get_children():
		if card.preview.scene_file_path == gallery.LilyMeterSample.resource_path:
			pairs.append(card.preview)
			var health := card.preview.get_node("HP/Bar") as ProgressBar
			var mana := card.preview.get_node("MP/Bar") as ProgressBar
			_expect(health.value == 72 and mana.value == 40 and health.self_modulate != mana.self_modulate,
				"B2 生命法力示例独立填充")
			for bar in [health, mana]:
				var rim := bar.get_node("Accent") as NinePatchRect
				_expect(not rim.draw_center and rim.texture.resource_path.ends_with("lily_b2.webp")
					and rim.material is ShaderMaterial and bar.get_theme_stylebox("background") is StyleBoxEmpty,
					"B2 百合卷草保留镂空内槽")
			continue
		if card.preview.scene_file_path != gallery.MeterSample.resource_path:
			continue
		var pair: Control = card.preview
		pairs.append(pair)
		var hp := pair.get_node("HP") as NinePatchRect
		var mp := pair.get_node("MP") as NinePatchRect
		frames[hp.texture] = true
		var art := hp.texture.get_image()
		_expect(hp.texture == mp.texture and not hp.draw_center and not mp.draw_center
			and art.get_region(Rect2i(18, 6, 184, 10)).get_used_rect().has_area() == false,
			"状态条中间透明 " + hp.texture.resource_path)
		_expect(hp.get_node("Bar").value == 72 and mp.get_node("Bar").value == 40
			and hp.get_node("Bar").self_modulate != mp.get_node("Bar").self_modulate, "状态条红蓝示例")
	_expect(frames.size() == 5 and pairs.size() == 6, "五款矢量边框与 B2 百合卷草状态条")
	preset.select(1)
	preset.item_selected.emit(1)
	for pair in pairs:
		_expect(pair.get_node("HP/Bar").value == 100 and pair.get_node("MP/Bar").value == 100, "开局满槽")
	_expect(not skill.disabled and not item.disabled and meter.get_node("Body/Bar").ratio == 1.0, "开局恢复资源")
	preset.select(2)
	preset.item_selected.emit(2)
	_expect(hp_text.text == "4/31", "后期简报显示低生命值")
	for pair in pairs:
		_expect(pair.get_node("HP/Bar").value == 12 and pair.get_node("MP/Bar").value == 0, "后期低血量、空法力槽")
	_expect(skill.disabled and item.disabled and objective.get_node("Detail").text == "已完成", "后期预设完成目标")
	var paper_cards := tabs.get_node("纸张装饰/Samples")
	_expect(paper_cards.get_child_count() == 11, "三种组合、三种单层纸面、两款底板与三款花纹线")
	var decorated: SrpgFrame = paper_cards.get_child(0).preview
	var decor: SrpgPaperDecor = decorated.get_node("PaperDecor")
	_expect(decor.visible and not decorated.get_node("Border").visible, "纸面装饰替换原边框")
	_expect(decor.mouse_filter == Control.MOUSE_FILTER_IGNORE, "装饰不拦截输入")
	for layer: Texture2D in [SrpgPaperDecor.FLORAL, SrpgPaperDecor.GOLD, SrpgPaperDecor.SHADOW]:
		_expect(layer.get_image().detect_alpha() == Image.ALPHA_BLEND, "装饰含半透明像素 " + layer.resource_path)
	var paper_image := ComponentTheme.KRAFT_PAPER.get_image()
	_expect(paper_image.detect_alpha() == Image.ALPHA_BLEND, "导入的牛皮纸含半透明像素")
	for skin: StringName in [&"SrpgPanelBg", &"SrpgDialogBg"]:
		var paper := frame.theme.get_stylebox("panel", skin) as StyleBoxTexture
		_expect(paper != null and paper.texture == ComponentTheme.KRAFT_PAPER, "默认背景使用透明牛皮纸 " + skin)
		_expect(paper != null and paper.axis_stretch_horizontal == StyleBoxTexture.AXIS_STRETCH_MODE_TILE
			and paper.axis_stretch_vertical == StyleBoxTexture.AXIS_STRETCH_MODE_TILE, "牛皮纸双轴平铺 " + skin)
	var original := button.get_theme_stylebox("normal") as StyleBoxTexture
	var original_color := original.modulate_color
	var choices := {"ScaleChoice": 3, "TintChoice": 3, "OpacityChoice": 2, "AlignChoice": 3,
		"BackgroundChoice": 3, "MirrorChoice": 3, "MotionChoice": 4, "FactionChoice": 3, "HealthChoice": 4, "SelectedChoice": 1, "FloralChoice": 1, "GoldChoice": 4, "ShadowChoice": 3}
	for key: String in choices:
		var option := gallery.get_node("%" + key) as OptionButton
		option.select(choices[key])
		_expect(option.item_selected.is_connected(gallery._apply_variants), "参数接线 " + key)
	gallery._apply_variants()
	await process_frame
	await process_frame
	_expect(icon.custom_minimum_size == Vector2(72, 72) and icon.flip_h and icon.flip_v, "图标缩放和翻转")
	_expect(icon.modulate.a == 0.5 and icon.self_modulate == UIThemeScript.SRPG_LEY_BLUE, "透明度与色调独立")
	tabs.current_tab = tabs.get_node("图标").get_index()
	await process_frame
	await process_frame
	_check_stat_icons(icon_samples, UIThemeScript.SRPG_LEY_BLUE, 72)
	_check_weapon_icons(icon_samples, UIThemeScript.SRPG_LEY_BLUE, 72, true)
	_expect(cap.self_modulate == UIThemeScript.SRPG_LEY_BLUE and caption.self_modulate == Color.WHITE, "按键提示只给键帽换色")
	_expect(cap.size == Vector2(90, 63) and caption.position.x == cap.size.x and caption.size.y == cap.size.y, "放大按键提示时尖头等比且标签对齐 " + str(cap.size))
	_expect(button.alignment == HORIZONTAL_ALIGNMENT_RIGHT, "按钮文字对齐")
	tabs.current_tab = 0
	await process_frame
	await process_frame
	var scaled_size := button.size
	button.button_down.emit()
	gallery._press_tweens[button].custom_step(0.04)
	_expect(button.scale.x < 1.0 and button.size == scaled_size, "下压不改变画廊设置的布局尺寸")
	tabs.current_tab = tabs.get_node("纸张装饰").get_index()
	_expect(button.scale == Vector2.ONE and not gallery._press_tweens.has(button), "切页清除未完成的缩放")
	_expect(button.get_theme_stylebox("normal") != original and original.modulate_color == original_color, "换色隔离共享主题")
	_expect(frame.get_node("Background").theme_type_variation == &"SrpgClearBg", "切换面板透明底")
	_expect(decor.size == decorated.size and decor.size.x > 320, "放大后纸面装饰覆盖整个面板")
	tabs.current_tab = tabs.get_node("分隔与装饰").get_index()
	await process_frame
	await process_frame
	_expect(folds.self_modulate == UIThemeScript.SRPG_LEY_BLUE and face.self_modulate == Color.WHITE, "折带换色保留白色底面")
	for label in framed_titles:
		var art := label.get_node("Accent") as NinePatchRect
		_expect(art.self_modulate == UIThemeScript.SRPG_LEY_BLUE and label.self_modulate == Color.WHITE, "文字框独立换色")
		_expect(art.scale == Vector2(0.25, 0.25) and art.size * art.scale == Vector2(816, 112)
			and art.patch_margin_left == art.patch_margin_right and art.patch_margin_left >= 560, "加宽文字框保留端饰比例")
	_expect(wings.self_modulate == UIThemeScript.SRPG_LEY_BLUE and digits.self_modulate == Color.WHITE, "翼饰换色独立于等级")
	_expect(wings.scale.is_equal_approx(Vector2.ONE * 0.375) and digits.get_rect().get_center() == Vector2(859, 402), "B1 放大保持原比例，数字居中")
	for layer: NinePatchRect in [folds, face]:
		_expect(layer.size == Vector2(912, 52) and layer.patch_margin_left == layer.patch_margin_right and layer.patch_margin_left >= 68, "加宽折带时保留两端比例 " + str(layer.size))
	# 隐藏页的容器延迟排版，显示法阵页后再验证旋转中心。
	tabs.current_tab = tabs.get_node("星盘与法阵").get_index()
	await process_frame
	await process_frame
	_check_circle_centers(tabs.get_node("星盘与法阵/Samples"))
	_expect(status.selected and status.hp_ratio == 0.25
		and status.faction_color == UnitSprite3D.FACTION_COLOR.enemy, "C1 敌方四分之一血量，显示选中环")
	_expect(not circle.clockwise and circle.seconds_per_turn == 12.0 and circle.pivot_offset == circle.size / 2, "法阵转速、方向和轴心")
	_expect(decor.floral_opacity == 0 and decor.gold_corner == 48 and is_equal_approx(decor.shadow_opacity, 0.6), "独立设置纸面三层")
	_expect(gallery.get_node("%Reset").pressed.is_connected(gallery._reset_variants), "重置接线")
	gallery._reset_variants()
	_expect(hp_text.text == "23/31" and plate.self_modulate == Color.WHITE and plate.texture == initial_skin, "简报重置生命、颜色与阵营")
	_expect(ring.texture == initial_ring and not ring_fill.visible, "简报恢复原版镂空职业环")
	_expect(rows.get_child(3).preview.get_node("Accent").texture == StatusIcons.get_texture(&"power_up")
		and rows.get_child(4).preview.get_node("Accent").texture == StatusIcons.get_texture(&"defense_down"),
		"重置恢复原始状态贴图")
	_expect(folds.self_modulate == original_tint and ribbon.custom_minimum_size.x == 608, "重置折带颜色和宽度")
	_check_stat_icons(icon_samples, Color.WHITE, 48)
	_check_weapon_icons(icon_samples, Color.WHITE, 48, false)
	_expect(not skill.disabled and not item.disabled and meter.get_node("Body/Bar").value == 72
		and objective.get_node("Detail").text == "1 / 3", "恢复战斗数据")
	_expect(not status.selected and status.hp_ratio < 0 and status.faction_color == Color.WHITE, "重置 C1 头像状态")
	_expect(is_equal_approx(decor.floral_opacity, 0.45) and decor.gold_corner == 32 and is_equal_approx(decor.shadow_opacity, 0.65), "恢复纸面预设")
	decorated.set_paper_decor(false)
	_expect(not decor.visible and decorated.get_node("Border").visible, "恢复主题边框")
	_expect(icon.custom_minimum_size == Vector2(48, 48) and not icon.flip_h and not icon.flip_v, "恢复图标尺寸和方向")
	_expect(button.get_theme_stylebox("normal") == original and button.alignment == HORIZONTAL_ALIGNMENT_LEFT, "恢复按钮主题")
	_expect(frame.background_variation == &"SrpgPanelBg" and circle.clockwise and circle.seconds_per_turn == 24.0, "恢复面板和法阵")
	gallery.free()


func _finish() -> void:
	if failures.is_empty():
		print("UI_CONTRACT_OK")
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		quit(1)


func _fills_divider_width(line: Control) -> bool:
	return line.size == Vector2(line.get_parent().size.x, 16) and line.size.x > 0


func _check_showcase() -> void:
	var gallery: Control = load("res://scenes/test/GameUIShowcase.tscn").instantiate()
	root.add_child(gallery)
	var groups: TabBar = gallery.get_node("%Groups")
	var tabs: TabBar = gallery.get_node("%Tabs")
	_expect(groups.tab_count == 8 and tabs.tab_count >= 3, "画廊应加载分组和组件标签")
	for group in groups.tab_count:
		groups.current_tab = group
		for tab in tabs.tab_count:
			tabs.current_tab = tab
			await process_frame
			await process_frame
			var page: Node = gallery.current
			var title := tabs.get_tab_title(tab)
			_expect(page != null and page.is_inside_tree(), title + " 应挂载真实页面")
			if page is Control:
				_expect(page.is_visible_in_tree() and page.size.x > 0 and page.size.y > 0, title + " 应可见且有尺寸")
			match title:
				"预览结束":
					_expect(page.find_child("Action_next", true, false).text == "下一场景"
						and page.find_child("Action_cancel", true, false).text == "关闭预览", "预览结束弹窗提供续播和关闭")
				"影片字幕":
					_expect(page.text == "是带着石粉味的灰雪。" and page.get_theme_color("font_color").to_html(false) == "e0ccff", "影片字幕以浅紫色展示真实 SRT 示例")
				"更新确认":
					_expect(page.get_node("%Heading").scene_file_path.ends_with("/gradient_heading.tscn")
						and _fills_divider_width(page.get_node("%Divider"))
						and page.get_node("%BattleHotReloadApply").get_theme_stylebox("focus") is StyleBoxEmpty,
						"更新确认沿用弹窗标题、分隔线与无描边按钮")
				"关卡简报":
					var heading := page.find_child("ModalTitle", true, false) as Label
					var line := page.find_child("ModalDivider", true, false) as Control
					_expect(heading.is_visible_in_tree() and heading.text.contains("松风村")
						and heading.scene_file_path.ends_with("/gradient_heading.tscn") and heading.size == Vector2(288, 38), "简报使用渐变标题栏")
					_expect(line.is_visible_in_tree() and line.scene_file_path.ends_with("/modal_divider.tscn")
						and _fills_divider_width(line) and line.self_modulate.is_equal_approx(Color("d4d4d4")), "简报分隔线尺寸与颜色")
					for action in ["Action_cancel", "Action_enter"]:
						var option := page.find_child(action, true, false) as Button
						_expect(option.theme_type_variation == &"SrpgPlaqueSecondary"
							and option.get_theme_stylebox("focus") is StyleBoxEmpty, "简报选项使用相同按钮，无焦点描边")
				"升级":
					var ribbon := page.get_node("%UnitName") as Label
					_expect(ribbon.scene_file_path == "res://ui/layouts/hint_ribbon.tscn"
						and ribbon.size == Vector2(608, 52) and ribbon.scale == Vector2.ONE
						and ribbon.modulate == Color.WHITE and ribbon.get_global_rect().position.x >= 0,
						"升级姓名使用原色折带提示栏，左端不裁切")
					_expect(page.get_node("%LevelUpBadge").level == 4 and page.get_node("%UnitName").text == "莉娅"
						and not page.get_node("%ClassName").text.is_empty(), "升级预览使用正式徽章、姓名和职业")
					_expect(page.get_node("%StatsLeft/hp/Cells/Delta").text == "+1 ↑"
						and page.get_node("%StatsRight/spd/Cells/Delta").text.is_empty()
						and page.get_node("%LevelPortrait").texture != null, "升级卡区分变化与未变化属性并展示立绘")
				"单位整备":
					var camp := page.find_child("PrepTownButton", true, false) as SrpgCommandTag
					_expect(camp.is_visible_in_tree() and camp.caption == "返回营地" and camp.hotkey == "R",
						"战前整备底栏提供返回营地入口")
				"智能穿戴":
					_expect(page.get_node("SmartEquip").text == "智能穿戴"
						and page.get_node("SmartEquipAll").text == "智能穿戴所有", "智能穿戴区分当前角色和所有角色")
				"物品与装备":
					var smart := page.find_child("SmartEquipActions", true, false) as Control
					_expect(smart.is_visible_in_tree() and smart.get_parent().get_global_rect().encloses(smart.get_global_rect()), "智能穿戴位于背包详情行内")
					var grid := page.find_child("PrepInventoryGrid", true, false) as GridContainer
					var slot := grid.get_child(-1) as Panel
					_expect(grid.get_child_count() == ItemData.inventory_slot_count() and slot != null
						and slot.size == grid.get_child(0).size and slot.mouse_filter == Control.MOUSE_FILTER_IGNORE
						and slot.get_theme_stylebox("panel") is StyleBoxFlat, "背包空格与物品等大，不能点击")
					var preview := page.find_child("OutfitPreview", true, false)
					var idle := preview.find_child("IdleSprite", true, false) as AnimatedSprite2D
					var held := idle.get_node_or_null("HeldWeapon") as Sprite2D
					_expect(held != null and held.is_visible_in_tree() and not held.texture.get_image().is_invisible(),
						"背包预览显示手持铁剑")
					if held != null:
						idle.frame = 0
						var first := held.texture
						idle.frame = 1
						_expect(held.texture != first, "武器图层跟随待机帧")
						var prep := page.get_view("prep") as Control
						var member: Dictionary = prep.model.selected_unit.duplicate()
						member.equipped_weapon_id = &"steelSword"
						prep._rebuild_outfit_preview(member)
						var steel := preview.find_child("HeldWeapon", true, false) as Sprite2D
						_expect(steel != null and steel.texture.get_image().get_data() != first.get_image().get_data(),
							"同一角色由铁剑换成钢剑时更新武器外观")
						member.equipped_weapon_id = &""
						prep._rebuild_outfit_preview(member)
						_expect(preview.find_child("HeldWeapon", true, false) == null, "清空装备后不残留旧武器")
				"仓库":
					var stock := page.get_node("%StockList") as PixelGrid
					var potion := stock.get_node("StockEntry_hpPotion") as Button
					_expect(not page.get_node("Details").visible and potion.get_node("StackCount").text == "×2"
						and stock.has_node("EmptySlot_3"), "仓库网格合并同类物品，初始隐藏详情")
					potion.pressed.emit()
					_expect(page.get_node("%Info").text.contains("×2"), "仓库显示选中物品数量")
					potion.pressed.emit()
					_expect(not page.get_node("Details").visible, "再次点击收起仓库详情")
					potion.pressed.emit()
					page.get_node("%Discard").pressed.emit()
					page.get_node("%Confirm").pressed.emit()
					_expect(page.get_node("%Info").text.contains("×1"), "画廊丢弃只修改样例")
					var category := page.get_node("%StockFilter") as OptionButton
					var search := page.get_node("%StockSearch") as LineEdit
					category.select(2)
					category.item_selected.emit(2)
					_expect(stock.get_child_count() == 1 and stock.get_child(0).tooltip_text.contains("炸弹"), "仓库按类别过滤")
					search.text = "药剂"
					search.text_changed.emit(search.text)
					_expect(stock.get_child_count() == 0 and not page.get_node("%Withdraw").visible, "仓库名称与分类叠加过滤")
					category.select(0)
					category.item_selected.emit(0)
					_expect(stock.get_child_count() == 1 and stock.get_child(0).tooltip_text.contains("生命药剂"), "切换分类保留名称过滤")
					search.clear()
					search.text_changed.emit("")
					stock.get_node("StockEntry_reclassSeal").pressed.emit()
					_expect(page.get_node("%Discard").disabled and page.get_node("%Info").text.contains("重要道具"),
						"转职证禁止丢弃")
					page.set_items([])
					_expect(stock.get_child_count() == 0 and not page.get_node("%Discard").visible
						and page.get_node("%StockEmpty").text == "仓库为空", "空仓库清除详情和丢弃入口")
				"整备页签":
					var units := page.get_node("units/Heading") as Label
					var bag := page.get_node("inventory/Heading") as Label
					var purple := units.get_theme_stylebox("normal")
					var silver := preload("res://ui/layouts/prep_heading_silver.tres")
					_expect(units.scene_file_path == "res://ui/layouts/gradient_heading.tscn"
						and bag.scene_file_path == units.scene_file_path and units.size == Vector2(288, 38)
						and bag.size == units.size and purple != silver and bag.get_theme_stylebox("normal") == silver,
						"整备页签默认单位为紫色")
					page.get_node("inventory").pressed.emit()
					_expect(units.get_theme_stylebox("normal") == silver and bag.get_theme_stylebox("normal") == purple,
						"点击背包后切换渐变颜色")
					page.get_node("warehouse").pressed.emit()
					_expect(page.get_node("warehouse/Heading").get_theme_stylebox("normal") == purple
						and bag.get_theme_stylebox("normal") == silver, "仓库复用渐变页签")
				"营地快捷按钮":
					var shortcut := page as Button
					_expect(shortcut.scene_file_path == "res://ui/layouts/camp_shortcut.tscn"
						and shortcut.icon != null and shortcut.text == "整备", "画廊使用带图文的正式营地按钮")
					shortcut.button_pressed = true
					_expect(shortcut.get_draw_mode() == BaseButton.DRAW_PRESSED
						and shortcut.get_theme_stylebox("pressed") != shortcut.get_theme_stylebox("normal"),
						"营地按钮预览可切换到高亮状态")
				"系统菜单":
					var menu := page.find_child("SystemMenu", true, false)
					_expect(menu is VBoxContainer and menu.get_child_count() == 6, "系统菜单纵向展示六项操作")
					for action in ["cancel", "load", "save", "settings", "title", "quit"]:
						_expect(menu.get_node("Action_" + action) is Button, "系统菜单入口 " + action)
				"城镇快捷栏":
					var shortcuts := page.get_node("LeftShortcuts").get_children() + page.get_node("RightShortcuts").get_children()
					_expect(shortcuts.size() == 9 and page.get_node("LeftShortcuts/deploy").text == "整备"
						and not page.has_node("LeftShortcuts/units") and not page.has_node("RightShortcuts/inventory"),
						"营地队员和背包合并到整备入口")
				"城镇快捷键":
					_expect(page.visible and "WASD" in page.get_node("%Hint").text, "展示城镇快捷键")
					page.get_node("%Close").pressed.emit()
					_expect(not page.visible, "关闭快捷键弹窗")
				"职业进化":
					var branches := page.find_child("PromotionBranches", true, false)
					_expect(branches != null and branches.get_child_count() == 1 and branches.has_node("Path_swordmaster"), "剑士进化只展示剑圣")
				"同阶转职":
					var branches := page.find_child("PromotionBranches", true, false)
					_expect(branches != null and branches.get_child_count() == 10 and not branches.has_node("Path_swordmaster"), "剑士转职只展示十个同阶职业")
					var pager := page.find_child("BranchPage", true, false) as Button
					if branches != null and pager != null:
						pager.pressed.emit()
						await process_frame
						_expect(not branches.get_child(0).visible and branches.get_child(5).visible and branches.get_child(5).button_pressed, "翻页展示下一组并选中首项")
						_expect(page.find_child("ConfirmTransfer", true, false).text.contains("转职证"), "确认按钮说明转职消耗")
				"委托接取":
					var paper := page.get_node("Paper") as Control
					_expect(paper.get_global_rect().size.is_equal_approx(Vector2(600, 270)) and paper.get_node("Accent").theme_type_variation == &"SilverleafPanel", "委托银叶纸放大到 150%")
					var items := page.get_node("%LampItems") as Control
					var reward := page.get_node("%LampReward") as Control
					_expect(items.get_global_rect().end.y <= reward.global_position.y and items.global_position.x == reward.global_position.x,
						"所需与报酬分行左对齐")
					for icon in ["PaperIcon", "OilIcon", "BrushIcon", "PendantIcon"]:
						var item := page.find_child(icon, true, false) as TextureRect
						_expect(item.is_visible_in_tree() and item.texture != null and paper.get_global_rect().encloses(item.get_global_rect()), "委托物品 " + icon)
					_expect("补一盏河灯" in page.get_node("%Title").text and "画笔" in page.get_node("%Body").text
						and not page.get_node("%Cancel").visible and page.get_node("%Confirm").text == "确定", "接取结果显示清单和确认按钮")
					page.present("《补一盏河灯》", "帮我找灯纸、灯油和画笔。", true, "13")
					await process_frame
					_expect(not reward.get_global_rect().intersects(page.get_node("%Cancel").get_global_rect())
						and paper.get_global_rect().encloses(page.get_node("%Confirm").get_global_rect()), "报酬与接取按钮互不遮挡")
				"邀请访客":
					_expect(page.z_index > 50, "城镇对话框位于头顶标志和气泡上方")
					_expect(page.get("_choice_list").get_child_count() == 2, "访客列表展示可接与进行中的委托")
				"胜利结算", "失败结算", "战斗结算":
					var frame := page.find_child("ResultFrame", true, false) as SrpgFrame
					var decor := frame.get_node("PaperDecor") as SrpgPaperDecor
					_expect(decor.is_visible_in_tree() and is_equal_approx(decor.floral_opacity, 0.68) and decor.gold_corner == 48 and is_equal_approx(decor.shadow_opacity, 0.9), title + " 使用王室重金边框")
					var buttons := ["ContinueButton", "RetryButton"] if title == "战斗结算" else ["VictoryConfirm"]
					for key in buttons:
						var action := page.find_child(key, true, false) as SrpgButton
						var phone_footer := title == "战斗结算" and preload("res://scripts/ui/mobile_layout.gd").is_phone(action.get_window().size)
						_expect(action.theme_type_variation == &"SrpgPlaqueButton" and action.custom_minimum_size == Vector2(240, 84 if phone_footer else 44), title + " 使用主要操作按钮")
						_expect(action.is_visible_in_tree() == (title != "失败结算"), title + " 保留按钮显示规则")
						if title == "战斗结算":
							var cap := action.get_node("Keycap") as Control
							_expect(cap.visible == (not phone_footer), key + " 手机布局隐藏键帽")
							if not phone_footer:
								_expect(cap.position.x >= 40 and cap.get_rect().end.x < action.get_theme_stylebox("normal").content_margin_left, key + " 键帽避开边框和文字")
								_expect(is_equal_approx(cap.get_rect().get_center().y, action.size.y * 0.5), key + " 键帽垂直居中")
				"行动指令菜单":
					var menu := page.find_child("SrpgBattleActionMenu", true, false)
					_expect(menu != null and menu.get_node("%BattleMenuList").get_child_count() > 0, "行动指令应有可用列表")
					_expect(menu != null and menu.get_child(0) == menu.get_node("%BattleActionScroll"), "行动指令预览顶部直接显示列表")
				"战场小地图":
					var minimap := page.get_node("Content/Map") as SrpgMinimap
					_expect(minimap.cells.size() >= 6, "小地图显示战场单位")
					var initial := minimap.custom_minimum_size
					page.get_node("Content/Zoom/In").pressed.emit()
					_expect(minimap.custom_minimum_size == initial * 1.25, "小地图按钮放大")
					page.get_node("Content/Zoom/Out").pressed.emit()
					_expect(minimap.custom_minimum_size == initial, "小地图按钮缩小")
				"行动顺序候选":
					_expect(page is SrpgRingAvatar and page.unit_id == "hero", "候选应使用正式头像按钮")
					page.pressed.emit()
					_expect(page.unit_id == "soldier", "点击候选切换到下一位单位")
				"行动顺序栏":
					_expect(page.size.x > page.size.y, "行动栏应横向展示")
					var row := page.get_node("%BattleTurnOrder")
					_expect(row.get_child_count() == 6, "显示全部候选")
					var second: Button = row.get_child(1)
					second.pressed.emit()
					_expect(page.model.selected_unit_id != "hero", "切换候选同步行动栏")
				"战技选择", "物品选择", "装备选择":
					var equipment := title == "装备选择"
					var picker := page.find_child("PrepEquipPickerPanel" if equipment else "SrpgBattlePicker", true, false)
					_expect(picker != null, title + " 应展开选择器")
					if picker != null:
						var heading := picker.find_child("Heading", true, false) as Label
						var line := picker.find_child("Divider", true, false) as Control
						_expect(heading.scene_file_path.ends_with("/gradient_heading.tscn") and heading.size == Vector2(288, 38)
							and line.scene_file_path.ends_with("/modal_divider.tscn") and _fills_divider_width(line), title + " 共用标题与分隔线")
						if equipment:
							_expect(picker.find_child("PrepPick_*", true, false) != null, "装备预览列出候选装备")
						if title == "战技选择":
							_expect(_fills_divider_width(page.find_child("SkillDetails", true, false).get_node("%Divider")), "战技说明使用统一分隔线")
				"交战预测", "预测详情":
					_expect(page.srpg_hud.forecast.visible, title + " 显示交战数据")
					var forecast: Control = page.srpg_hud.forecast
					var stats := forecast.find_child("ForecastStats", true, false)
					_expect(stats.get_child_count() == 3 and stats.has_node("LeftHit") and stats.has_node("Damage") and stats.has_node("RightHit"), "预测只保留命中和伤害行")
					for side in ["Left", "Right"]:
						var meter := forecast.find_child("ForecastHp" + side, true, false) as SrpgForecastGauge
						_expect(meter.texture.resource_path == "res://assets/ui/star_meter.svg" and meter.size == Vector2(220, 22), "预测使用星月血条 " + side)
						var bar := meter.get_node("Bar") as ProgressBar
						_expect(bar.value == meter.remaining_hp and bar.max_value == meter.maximum_hp, "星月血条显示预计剩余 HP " + side)
	gallery.queue_free()
	await process_frame

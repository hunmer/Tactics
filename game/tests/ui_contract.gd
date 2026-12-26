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
	var warning := battle_hud.get_node_or_null("%ReinforcementWarning") as Label
	_expect(warning != null and not warning.visible, "战场应预置默认隐藏的增援警告")
	battle_hud.free()
	var battle_settings := preload("res://scenes/BattleSettings.tscn").instantiate()
	_expect(battle_settings.get_node_or_null("%BattleShakeFlashToggle") is CheckButton, "战场应预置画面震动与闪光开关")
	battle_settings.free()
	var required := {
		"title": "%StartButton", "prep": "%PrepLaunchButton", "prep_deployment": "Sidebar/Column/Confirm", "dialogue": "%DialogueAdvance",
		"prep_equipment": "%PrepPickerClose", "prep_promotion": "%PromotionBranches",
		"immersive_hud": "%SkillName", "studio": "%InstallProgress",
		"battle_objectives": "%VictoryCondition", "battle_trade": "%Columns",
		"unit_detail": "%UnitDetailStats", "tutorial": "%TutorialPanel",
		"town_environment": "Rows/Row/fog",
		"town_letterbox": "Bottom", "town_tracker": "%Progress", "town_journal": "%Track", "town_shortcuts": "RightShortcuts/music", "reload_prompt": "%BattleHotReloadApply",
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
		if file == "boss_card.tscn":
			_expect(layout is CanvasLayer and layout.get_node_or_null("Panel") is PanelContainer, "首领卡片应在独立画布层显示面板")
			for field in ["%Name", "%Title", "%Health"]:
				_expect(layout.get_node_or_null(field) is Label, "首领卡片缺少 " + field)
		else:
			_expect(layout is Control, file + " 根节点为 Control")
		var key := file.get_basename()
		if key == "immersive_hud":
			_expect(layout.has_node("%SkillPortrait"), "出招卡应预置发动者头像")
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
	var portrait: Control = hud.get_node("%SkillPortrait")
	for enemy in [false, true]:
		hud._from_right = enemy
		hud.announce({"impacts": [{}], "skill_name": "暴风雪"})
		hud._title_tween.custom_step(0.10)
		var rect := banner.get_global_rect()
		_expect(rect.position.x >= 0 and rect.end.x <= hud.size.x and not rect.has_point(hud.size * 0.5),
			"出招卡停在屏幕内且避开交战中心")
		_expect((rect.get_center().x > hud.size.x / 2) == enemy and (portrait.position.x > banner.size.x / 2) == enemy,
			"出招卡与头像均靠近发动者一侧")
		hud.finish_announcement()
		hud._title_tween.custom_step(0.7)
		_expect(not banner.visible, "出招卡应自动退场")
	hud.free()


func _run() -> void:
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
	var result_page := preload("res://scenes/BattleResult.tscn").instantiate()
	_expect(result_page.get_node("SkipButton") is PixelButtonScript, "跳过演出使用场景预置像素按钮")
	result_page.free()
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

	await _check_game_ui_gallery()
	_expect(await preload("res://tests/fixtures/sfx_cleanup.gd").release(self), "释放交互音效播放实例")
	_finish()


func _check_circle_centers(samples: Node) -> void:
	var count := 0
	var portraits := 0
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
	_expect(portraits == 3, "三种节点光环头像")
	_expect(count == 4, "检查四个旋转法阵")


func _check_game_ui_gallery() -> void:
	var gallery := preload("res://scenes/test/gameuicomponentgallery.tscn").instantiate()
	var tabs := gallery.get_node("%Tabs") as TabContainer
	var toggle := gallery.get_node("%DisableSamples") as Button
	_expect(tabs.get_tab_count() == 9, "游戏 UI 画廊预置九个分类")
	root.add_child(gallery)
	for page: String in ["按钮", "面板", "图标", "分隔与装饰", "星盘与法阵", "纸张装饰", "技能与物品", "资源与状态"]:
		var samples := tabs.get_node(page + "/Samples") as HFlowContainer
		_expect(samples.get_child_count() > 0, page + "包含实际组件")
		for card in samples.get_children():
			var file := (card.get_node("Body/File") as Label).tooltip_text
			_expect(ResourceLoader.exists(file) or StatusIcons.Resolver.exists(file), "画廊素材存在 " + file)
	var heading := tabs.get_node("分隔与装饰/Samples").get_child(0).preview as Label
	_expect(heading != null and heading.scene_file_path == "res://ui/layouts/gradient_heading.tscn", "画廊展示共用渐变标题栏")
	if heading != null:
		var style := heading.get_theme_stylebox("normal") as StyleBoxTexture
		var fade := (style.texture as GradientTexture2D).gradient
		_expect(fade.sample(0).a > 0.9 and fade.sample(1).a == 0, "标题栏从左向右淡出")
	var buttons := tabs.get_node("按钮").find_children("*", "Button", true, false)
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
				var page := sheet.get_node("%Pages").get_child(tab.get_index()) as Control
				_expect(profile.is_visible_in_tree() and page.is_visible_in_tree() and page.get_child_count() > 0, "画廊卡片切换 " + tab.text)
			gallery._reset_variants()
			_expect(sheet.get_node("%UnitSkillsCard").visible, "重置双栏卡片恢复技能页")
		if scroll.name == "星盘与法阵":
			_check_circle_centers(scroll.get_node("Samples"))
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
	var icon: SrpgArtwork = tabs.get_node("图标/Samples").get_child(0).preview
	var status := tabs.get_node("星盘与法阵/Samples").get_child(0).preview.get_node("Status") as SrpgPortraitStatus
	_expect(status.selected and status.hp_ratio == 1.0, "首个头像默认选中且满血")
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
	var meter: SrpgResourceMeter = rows.get_child(0).preview
	var objective: SrpgInfoRow = rows.get_child(5).preview
	preset.select(1)
	preset.item_selected.emit(1)
	_expect(not skill.disabled and not item.disabled and meter.get_node("Body/Bar").ratio == 1.0, "开局恢复资源")
	preset.select(2)
	preset.item_selected.emit(2)
	_expect(skill.disabled and item.disabled and objective.get_node("Detail").text == "已完成", "后期预设完成目标")
	var paper_cards := tabs.get_node("纸张装饰/Samples")
	_expect(paper_cards.get_child_count() == 6, "三种组合与三种单层纸面")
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
		"BackgroundChoice": 3, "MirrorChoice": 3, "MotionChoice": 4, "FactionChoice": 3, "HealthChoice": 4, "SelectedChoice": 2, "FloralChoice": 1, "GoldChoice": 4, "ShadowChoice": 3}
	for key: String in choices:
		var option := gallery.get_node("%" + key) as OptionButton
		option.select(choices[key])
		_expect(option.item_selected.is_connected(gallery._apply_variants), "参数接线 " + key)
	gallery._apply_variants()
	await process_frame
	await process_frame
	_expect(icon.custom_minimum_size == Vector2(72, 72) and icon.flip_h and icon.flip_v, "图标缩放和翻转")
	_expect(icon.modulate.a == 0.5 and icon.self_modulate == UIThemeScript.SRPG_LEY_BLUE, "透明度与色调独立")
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
	# 隐藏页的容器延迟排版，显示法阵页后再验证旋转中心。
	tabs.current_tab = tabs.get_node("星盘与法阵").get_index()
	await process_frame
	await process_frame
	_check_circle_centers(tabs.get_node("星盘与法阵/Samples"))
	_expect(not status.selected and status.hp_ratio == 0.25
		and status.faction_color == UnitSprite3D.FACTION_COLOR.enemy, "敌方四分之一血量，关闭选中环")
	_expect(not circle.clockwise and circle.seconds_per_turn == 12.0 and circle.pivot_offset == circle.size / 2, "法阵转速、方向和轴心")
	_expect(decor.floral_opacity == 0 and decor.gold_corner == 48 and is_equal_approx(decor.shadow_opacity, 0.6), "独立设置纸面三层")
	_expect(gallery.get_node("%Reset").pressed.is_connected(gallery._reset_variants), "重置接线")
	gallery._reset_variants()
	_expect(not skill.disabled and not item.disabled and meter.get_node("Body/Bar").value == 72
		and objective.get_node("Detail").text == "1 / 3", "恢复战斗数据")
	_expect(status.selected and status.hp_ratio == 1.0 and status.faction_color == UnitSprite3D.FACTION_COLOR.player, "重置头像状态")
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

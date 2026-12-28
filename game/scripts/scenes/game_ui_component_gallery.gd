@tool
extends "res://ui/srpg/screen_layout.gd"

const Ui := preload("res://ui/srpg/srpg_ui.gd")
const StatIcons := preload("res://ui/srpg/srpg_stat_icons.gd")
const Palette := preload("res://scripts/ui/ui_theme.gd")
const Sample := preload("res://ui/layouts/game_ui_sample.tscn")
const Heading := preload("res://ui/layouts/gradient_heading.tscn")
const HintRibbon := preload("res://ui/layouts/hint_ribbon.tscn")
const OrnamentTitle := preload("res://ui/layouts/ornament_title.tscn")
const LevelUpBadge := preload("res://ui/layouts/level_up_badge.tscn")
const KeyPrompt := preload("res://ui/layouts/key_prompt.tscn")
const CommandTag := preload("res://ui/layouts/command_tag.tscn")
const ItemPanel := preload("res://ui/layouts/item_panel.tscn")
const StarMoonPortrait := preload("res://ui/layouts/star_moon_portrait.tscn")
const UnitSummary := preload("res://ui/layouts/unit_summary.tscn")
const SUMMARY_UNITS := [
	["瑟兰", "天马骑士", 5, [23, 31, 4], preload("res://srpg-ui-prototype/assets/portraits/seran_head.png"), preload("res://assets/ui/pegasus_knight.svg")],
	["莉雅", "星辉祭司", 8, [19, 26, 3], preload("res://srpg-ui-prototype/assets/portraits/liya_head.png"), preload("res://assets/ui/weapon_types/staff.svg")],
	["艾尔文", "剑士", 7, [28, 36, 5], preload("res://srpg-ui-prototype/assets/portraits/elwin_head.png"), preload("res://assets/ui/weapon_types/sword.svg")],
]
const MeterSample := preload("res://ui/layouts/ornament_meter_sample.tscn")
const LilyMeterSample := preload("res://ui/layouts/lily_meter_sample.tscn")
const METER_FRAMES := {
	"A · 星月": preload("res://assets/ui/star_meter.svg"),
	"B · 月桂": preload("res://assets/ui/laurel_meter.svg"),
	"C · 霜翼": preload("res://assets/ui/wing_meter.svg"),
	"D · 铁壁": preload("res://assets/ui/bastion_meter.svg"),
	"E · 蔷薇": preload("res://assets/ui/rose_meter.svg"),
}
const PaperBorder := preload("res://ui/layouts/paper_border.tscn")
const BORDER_NAMES := ["花纹线 A2 · 银灰花格", "花纹线 B2 · 铃花藤蔓", "花纹线 C2 · 白银绳结"]
const PANEL_SKINS := {&"SilverleafPanel": "A2 · 银叶藏书纸", &"LaurelPanel": "B3 · 月桂窗棂"}
const PANEL_SHAPES := [Vector2(400, 180), Vector2(560, 180), Vector2(400, 312)]
const TAG_NAMES := ["确认", "返回", "切换", "菜单", "技能", "装备", "物品", "地图"]
const PRESS_TIME := 0.055
const PRESS_SCALE := Vector2.ONE * 0.96
const SCALES := [1.0, 0.8, 1.2, 1.5]
const TINTS := [Color.TRANSPARENT, Palette.SRPG_DARK_GOLD, Palette.SRPG_BONE,
	Palette.SRPG_LEY_BLUE, Palette.SRPG_BLOOD_RED, Palette.SRPG_EMERALD]
const BACKGROUNDS := [
	&"", Tokens.SRPG_GRADIENT_BG, Tokens.SRPG_SOLID_BG, Tokens.SRPG_CLEAR_BG,
	Tokens.SRPG_PANEL_BG, Tokens.SRPG_DIALOG_BG,
]
const PERIODS := [24.0, 12.0, 48.0, -24.0, -12.0, 0.0]
# 花饰不透明度、银边角饰宽度、纸影不透明度。
const PAPER_PRESETS := {
	"古卷 · 标准": Vector3(0.45, 32, 0.65),
	"手札 · 轻饰": Vector3(0.24, 20, 0.35),
	"王室 · 重金": Vector3(0.68, 48, 0.90),
	"暗纹花饰": Vector3(0.90, 0, 0),
	"磨损银边": Vector3(0, 40, 0),
	"纸缘阴影": Vector3(0, 0, 0.95),
}
const FLORAL_VALUES := [0.0, 0.0, 0.25, 0.55, 0.90]
const GOLD_VALUES := [0.0, 0.0, 20.0, 32.0, 48.0]
const SHADOW_VALUES := [0.0, 0.0, 0.30, 0.60, 0.95]
const FACTIONS := ["", "player", "ally", "enemy", "other"]
const HEALTH := [-1, 100, 75, 50, 25, 0]
const BUTTONS := {
	Tokens.SRPG_BLADE_BUTTON: ["剑形菜单", "开始冒险", "02"],
	Tokens.SRPG_PLAQUE_BUTTON: ["主要操作", "出击", "09"],
	Tokens.SRPG_PLAQUE_SECONDARY: ["次要操作", "返回", "13"],
	Tokens.SRPG_PLAQUE_DANGER: ["危险操作", "放弃战斗", "09"],
	Tokens.SRPG_TAB: ["普通页签", "装备", "20"],
	Tokens.SRPG_TAB_ACTIVE: ["选中页签", "技能", "20"],
	Tokens.SRPG_ICON_BUTTON: ["图标按钮", "", "18"],
	Tokens.SRPG_DIFFICULTY_CARD: ["难度卡片", "困难", "04"],
}
const FRAMES := {
	Tokens.SRPG_PANEL: ["通用面板", "01"],
	Tokens.SRPG_DIALOG_PANEL: ["对话框", "01"],
	Tokens.SRPG_HUD_PANEL: ["战场信息", "01"],
	Tokens.SRPG_PANEL_RED: ["警告面板", "01"],
	Tokens.SRPG_MAP_BOARD: ["世界地图", "04"],
	Tokens.SRPG_PREP_HEADER: ["整备标题", "07"],
	Tokens.SRPG_PREP_ROSTER: ["队伍列表", "04"],
	Tokens.SRPG_PREP_WORKBENCH: ["整备工作台", "02"],
	Tokens.SRPG_PREP_INSPECTOR: ["单位详情", "08"],
	Tokens.SRPG_PICKER_PANEL: ["选择列表", "02"],
	Tokens.SRPG_SHOP_FRAME: ["商店", "05"],
}
const ICONS := {
	"swords": "攻击", "shield": "防御", "helmet": "整备", "heart": "生命",
	"potion": "药剂", "crystal": "水晶", "scroll": "卷轴", "flame": "火焰",
	"flags": "旗帜", "crown": "王冠", "trophy": "胜利", "hourglass": "时间",
	"skull": "骷髅", "skull_emblem": "首领", "vortex": "漩涡", "mail": "信件",
	"check": "确认", "close": "关闭", "lock": "锁定", "settings": "设置",
}

var _write_clipboard := DisplayServer.clipboard_set
var _sheet := BattleUiUnitDetail.new()
var _summary_index := 0
var _battle_presets: Array[Callable] = []
var _buttons: Array[Button] = []
var _press_tweens: Dictionary[BaseButton, Tween] = {}
var _samples: Array[PanelContainer] = []
var _paper_samples: Dictionary[SrpgPaperDecor, Vector3] = {}


func _ready() -> void:
	if Engine.is_editor_hint():
		return
	if theme == null:
		theme = Tokens.create()
	for skin: StringName in BUTTONS:
		var spec: Array = BUTTONS[skin]
		var icon := "icon_settings.png" if skin == Tokens.SRPG_ICON_BUTTON else ""
		var button := Ui.button(spec[1], icon, skin)
		button.custom_minimum_size.x = 56 if icon else 240
		if skin == Tokens.SRPG_DIFFICULTY_CARD:
			button.custom_minimum_size.y = 104
		button.pressed.connect(_on_pressed.bind(spec[0], skin))
		_buttons.append(button)
		var prefix := "frame_" if skin == Tokens.SRPG_DIFFICULTY_CARD else "button_"
		_sample("按钮", spec[0], prefix + spec[2] + ".png", button, 288, 120)
	%DisableSamples.toggled.connect(_toggle_buttons)
	%Tabs.tab_changed.connect(_on_tab_changed)

	for skin: StringName in FRAMES:
		var spec: Array = FRAMES[skin]
		var bg := Tokens.SRPG_DIALOG_BG if skin == Tokens.SRPG_DIALOG_PANEL else Tokens.SRPG_PANEL_BG
		var frame := Ui.frame(skin, bg, 32)
		frame.custom_minimum_size = Vector2(272, 144)
		var label := Ui.label(skin, Tokens.SRPG_TEXT)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.size_flags_vertical = Control.SIZE_EXPAND_FILL
		frame.get_content_slot().add_child(label)
		_sample("面板", spec[0], "frame_" + spec[1] + ".png", frame, 304, 160)

	var stat_names := StatIcons.LABELS.values()
	for index in stat_names.size():
		var stat := StatIcons.icon(index, 48)
		_sample("图标", "属性 · " + stat_names[index], StatIcons.SHEET.resource_path, stat, 192, 72)
	for index in StatIcons.GRADES.size():
		var grade := StatIcons.icon(stat_names.size() + index, 48)
		_sample("图标", "评级 · " + StatIcons.GRADES[index], StatIcons.SHEET.resource_path, grade, 192, 72)
	for kind in Enums.WEAPON_TYPES:
		var file := "res://assets/ui/weapon_types/%s.svg" % kind
		var weapon_icon := Ui.icon(file, Color.WHITE, 48)
		weapon_icon.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		_sample("图标", "武器 · " + WeaponData.TYPE_NAMES[kind], file, weapon_icon, 192, 72)
	for key: String in ICONS:
		var file := "icon_%s.png" % key
		_sample("图标", ICONS[key], file, Ui.icon(file, Palette.SRPG_DARK_GOLD, 48), 192, 72)
	for entry in [["星盘 · 星点", "star_point"], ["职业 · 天马骑士", "pegasus_knight"]]:
		var file := "res://assets/ui/%s.svg" % entry[1]
		_sample("图标", entry[0], file, Ui.icon(file, Color.WHITE, 48), 192, 72)
	_sample("图标", "按键提示", KeyPrompt.resource_path, KeyPrompt.instantiate(), 192, 72)
	var heading := Heading.instantiate() as Label
	heading.custom_minimum_size.x = 288
	_sample("分隔与装饰", "渐变标题栏", Heading.resource_path, heading, 320, 80)
	var ribbon := HintRibbon.instantiate() as Label
	ribbon.custom_minimum_size.x = 608
	_sample("分隔与装饰", "折带提示栏", HintRibbon.resource_path, ribbon, 640, 80)
	_sample("分隔与装饰", "B1 · 银纹白翼升级", LevelUpBadge.resource_path, LevelUpBadge.instantiate(), 448, 224)
	for result in [["战斗胜利 · B1", "victory_b1"], ["战斗失败 · 绯红", "defeat"]]:
		var file := "res://assets/ui/battle_results/%s.png" % result[1]
		var title_art := Ui.artwork(file, Vector2(480, 120), Color.WHITE)
		title_art.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		_sample("分隔与装饰", result[0], file, title_art, 496, 136)
	for index in 2:
		var caption := OrnamentTitle.instantiate()
		caption.preset = index
		caption.text = ["战前整备", "敌军阶段"][index]
		var title: String = ["文字框 B2 · 百合卷草", "文字框 C1 · 紫晶鸦翼"][index]
		_sample("分隔与装饰", title, caption.FRAMES[index].resource_path, caption, 560, 120)
	for id in ["01", "02", "03", "04", "05", "07", "08"]:
		var file := "divider_%s.png" % id
		var divider := Ui.divider(file, Palette.SRPG_DARK_GOLD, Vector2(288, 32))
		_sample("分隔与装饰", "分隔线", file, divider, 320, 80)
	for file: String in ["corner_02.png", "corner_04.png", "banner_04.png", "sparkle_02.png"]:
		var extent := Vector2(280, 72) if file.begins_with("banner") else Vector2(72, 72)
		var art := Ui.artwork(file, extent)
		_sample("分隔与装饰", "装饰", file, art, 320, 80)
	var star_moon := StarMoonPortrait.instantiate() as SrpgArtwork
	_sample("星盘与法阵", "C1 · 星月绳结", star_moon.texture.resource_path, star_moon, 240, 192)
	for id in ["01", "02", "04", "05"]:
		var file := "magic_circle_%s.png" % id
		_sample("星盘与法阵", "旋转法阵", file, Ui.magic_circle(file, Palette.SRPG_DARK_GOLD, 152), 240, 192)

	for title: String in PAPER_PRESETS:
		var frame := Ui.frame()
		frame.custom_minimum_size = Vector2(320, 192)
		var decor := frame.set_paper_decor(true)
		var preset: Vector3 = PAPER_PRESETS[title]
		_paper_samples[decor] = preset
		var file := Tokens.KRAFT_PAPER.resource_path
		if preset.x == 0 and preset.y == 0:
			file = decor.SHADOW.resource_path
		elif preset.x == 0:
			file = decor.GOLD.resource_path
		elif preset.y == 0:
			file = decor.FLORAL.resource_path
		_sample("纸张装饰", title, file, frame, 328, 200)
	for skin: StringName in PANEL_SKINS:
		var panel := ItemPanel.instantiate()
		var accent := panel.get_node("Accent") as Panel
		accent.theme_type_variation = skin
		var style := accent.theme.get_stylebox("panel", skin) as StyleBoxTexture
		_sample("纸张装饰", PANEL_SKINS[skin], style.texture.resource_path, panel, 320, 144)
	for index in BORDER_NAMES.size():
		var border := PaperBorder.instantiate()
		border.preset = index
		_sample("纸张装饰", BORDER_NAMES[index], border.TILES[index].resource_path, border, 320, 64)
	_apply_paper_variants()

	_build_battle_samples()
	_build_sheet_sample()
	for index in TAG_NAMES.size():
		var tag := CommandTag.instantiate() as SrpgCommandTag
		tag.preset = index
		var title := ("按键 · " if index < 4 else "菜单 · ") + String(TAG_NAMES[index])
		tag.pressed.connect(_on_pressed.bind(title, &"CommandTag"))
		_sample("指令牌", title, CommandTag.resource_path, tag, 304, 96)
	_reset_tags()
	for picker: ColorPickerButton in [%TagInset, %TagPlate, %TagIcon, %TagText]:
		picker.color_changed.connect(_apply_tags.unbind(1))
	%TagChinese.toggled.connect(_apply_tags.unbind(1))
	%BattleStateChoice.item_selected.connect(_apply_battle_preset)
	for choice: OptionButton in $Body/Parameters.get_children():
		choice.item_selected.connect(_apply_variants)
	%Reset.pressed.connect(_reset_variants)
	# 统一走 Sfx 的系统音量，避免 PixelButton 同时在 Master 重播。
	for button: BaseButton in find_children("*", "BaseButton", true, false):
		button.add_to_group(&"ui_press_feedback")
		button.pivot_offset_ratio = Vector2(0.5, 0.5)
		button.button_down.connect(_press_button.bind(button))
		button.button_up.connect(_release_button.bind(button))
		button.visibility_changed.connect(_reset_button_scale.bind(button))
		if button is PixelButton:
			button.hover_sfx_enabled = false
			button.click_sfx_enabled = false


func _press_button(button: BaseButton) -> void:
	if button.disabled:
		return
	if _press_tweens.has(button):
		_press_tweens[button].kill()
	var tween := button.create_tween()
	_press_tweens[button] = tween
	tween.tween_property(button, "scale", PRESS_SCALE, PRESS_TIME).set_trans(Tween.TRANS_QUAD)


func _release_button(button: BaseButton) -> void:
	if not _press_tweens.has(button):
		return
	# 快速点击也先完成下压，长按时从已停留的缩小状态回弹。
	var press := _press_tweens[button]
	var remaining := PRESS_TIME - press.get_total_elapsed_time()
	press.kill()
	var tween := button.create_tween()
	_press_tweens[button] = tween
	if remaining > 0.0:
		tween.tween_property(button, "scale", PRESS_SCALE, remaining).set_trans(Tween.TRANS_QUAD)
	tween.tween_property(button, "scale", Vector2.ONE * 1.02, 0.085).set_trans(Tween.TRANS_QUAD)
	tween.tween_property(button, "scale", Vector2.ONE, 0.09).set_trans(Tween.TRANS_SINE)
	tween.finished.connect(func(): _press_tweens.erase(button))


func _reset_button_scale(button: BaseButton) -> void:
	if _press_tweens.has(button):
		_press_tweens[button].kill()
		_press_tweens.erase(button)
		button.scale = Vector2.ONE


func _build_sheet_sample() -> void:
	var unit := {
		name = "帝国西岸弓手", faction = &"enemy", classId = &"archer", assetId = "unit_crossbowman",
		level = 2, hp = 11, mp = 8, exp = 48, attackRange = [2, 3],
		stats = {hp = 18, mp = 12, str = 6, mag = 0, skl = 8, spd = 7, def = 3, res = 1, luk = 5, mov = 5},
		weapon = WeaponData.WEAPONS[&"ironBow"], weaponBag = [{id = &"ironBow", uses = 41}],
		skills = [&"piercing_arrow", &"venom_arrow"],
		items = [{id = &"hpPotion", uses = 2}, {id = &"shuriken", uses = 4}],
		buffs = [{label = "防御", value = 2, turns = 3}],
	}
	_sheet.bind_sheet(%SheetSample, unit, TerrainData.get_tile(&"forest"))
	%SheetSample.get_node("%Close").hide()
	_bind_copy(%CopySheet, "双栏卡片", %SheetSample, "_build_sheet_sample")


func _build_battle_samples() -> void:
	for spec in [["火球术", &"11", 6, 0], ["重击", &"37", 4, 1], ["治疗术", &"32", 5, 0]]:
		var image := SkillIcons.get_texture(spec[1])
		var slot := Ui.skill_slot(image, spec[2], spec[3])
		# 入树挂接确认音后再连接业务回调，避免先进入冷却而吞掉确认音。
		_sample("技能与物品", "技能 · " + spec[0], "square_frame_04.png", slot, 216, 148)
		slot.pressed.connect(slot.set_skill.bind(image, spec[2], 1))
		_battle_presets.append(func(i: int): slot.set_skill(image, spec[2], [spec[3], 0, 2][i]))
	for spec in [["生命药剂", &"01", 3, 3], ["法力药剂", &"02", 2, 1], ["解毒药", &"03", 2, 0]]:
		var image := ItemIcons.get_texture(spec[1])
		var slot := Ui.item_slot(image, spec[3])
		_sample("技能与物品", "物品 · " + spec[0], "square_frame_04.png", slot, 216, 148)
		var stock := {"count": spec[3]}
		slot.pressed.connect(func():
			stock.count = maxi(0, stock.count - 1)
			slot.set_item(image, stock.count)
		)
		_battle_presets.append(func(i: int):
			stock.count = [spec[3], spec[2], 0][i]
			slot.set_item(image, stock.count)
		)
	for spec in [["生命", "icon_heart.png", Tokens.SRPG_HP_BAR, 100, [72, 100, 12]],
			["魔力", "icon_crystal.png", Tokens.SRPG_MP_BAR, 40, [16, 40, 0]],
			["经验", "icon_crown.png", Tokens.SRPG_EXP_BAR, 100, [48, 0, 96]]]:
		var meter := Ui.resource_meter(spec[0], Ui.Assets.ui_texture(spec[1]), spec[2], spec[4][0], spec[3])
		_battle_presets.append(func(i: int): meter.set_amount(spec[4][i], spec[3]))
		_sample("资源与状态", "资源 · " + spec[0], spec[1], meter, 296, 92)
	for spec in [["力量提升", &"power_up", true, 3], ["防御降低", &"defense_down", false, 2]]:
		var image := StatusIcons.get_texture(spec[1])
		var row := Ui.status_badge(spec[0], image, spec[3], spec[2])
		_battle_presets.append(func(i: int): row.set_status(spec[0], image, [spec[3], 4, 1][i], spec[2]))
		_sample("资源与状态", "增益" if spec[2] else "减益", StatusIcons.icon_path(spec[1]), row, 296, 92)
	for spec in [["占领据点", 1, 3], ["护送村民", 2, 2]]:
		var row := Ui.objective(spec[0], spec[1], spec[2])
		_battle_presets.append(func(i: int): row.set_objective(spec[0], [spec[1], 0, spec[2]][i], spec[2]))
		_sample("资源与状态", "任务目标", "icon_flags.png", row, 296, 92)
	var lilies := LilyMeterSample.instantiate()
	var lily_frame := lilies.get_node("HP/Bar/Accent") as NinePatchRect
	_sample("资源与状态", "状态条 B2 · 百合卷草", lily_frame.texture.resource_path, lilies, 296, 92)
	_set_meter_sample(0, lilies)
	_battle_presets.append(_set_meter_sample.bind(lilies))
	for title: String in METER_FRAMES:
		var pair := MeterSample.instantiate()
		var frame: Texture2D = METER_FRAMES[title]
		for rim: NinePatchRect in pair.get_children():
			rim.texture = frame
		_sample("资源与状态", "状态条 " + title, frame.resource_path, pair, 296, 92)
		_set_meter_sample(0, pair)
		_battle_presets.append(_set_meter_sample.bind(pair))
	var summary := UnitSummary.instantiate()
	_sample("资源与状态", "单位简报", summary.get_node("Accent").texture.resource_path, summary, 596, 176)
	summary.get_node("Accent/ClassIcon").self_modulate = Palette.SRPG_LEY_BLUE
	summary.get_node("Accent/Emblem").self_modulate = Palette.SRPG_BLOOD_RED
	summary.switch_requested.connect(func(direction: int):
		_summary_index = posmod(_summary_index + direction, SUMMARY_UNITS.size())
		_set_summary(%BattleStateChoice.selected, summary)
	)
	_battle_presets.append(_set_summary.bind(summary))
	_set_summary(0, summary)


func _set_summary(index: int, summary: Control) -> void:
	var unit: Array = SUMMARY_UNITS[_summary_index]
	summary.set_unit(unit[0], unit[1], unit[2], unit[3][index], unit[3][1], unit[4], unit[5],
		preload("res://srpg-ui-prototype/assets/ui/icon_shield.png"))


func _set_meter_sample(index: int, pair: Control) -> void:
	pair.get_node("HP/Bar").value = [72, 100, 12][index]
	pair.get_node("MP/Bar").value = [40, 100, 0][index]


func _apply_battle_preset(index: int) -> void:
	for apply in _battle_presets:
		apply.call(index)


func _sample(page: String, title: String, file: String, preview: Control, width: int, height: int) -> void:
	var card := Sample.instantiate()
	card.setup(title, file, preview, Vector2(width, height))
	%Tabs.get_node(page + "/Samples").add_child(card)
	_samples.append(card)
	var label := "%s / %s（第 %d 张）" % [page, title, card.get_index() + 1]
	var source := "_build_battle_samples" if page in ["技能与物品", "资源与状态"] else "_ready"
	_bind_copy(card.get_node("Body/Header/Copy"), label, preview, source, SrpgAssets.ui_path(file), page)


func _bind_copy(button: Button, label: String, component: Control, source: String, asset := "", category := "") -> void:
	var lines := PackedStringArray(["GameUI 组件  " + label, "画廊  " + scene_file_path,
		"示例代码  " + get_script().resource_path + "  " + source + "()"])
	if component.scene_file_path:
		lines.append("组件场景  " + component.scene_file_path)
	var script := component.get_script() as Script
	if script:
		lines.append("组件脚本  " + script.resource_path)
	var location := "\n".join(lines)
	button.pressed.connect(func():
		var current_asset := asset
		if component.scene_file_path == UnitSummary.resource_path:
			current_asset = component.get_node("Accent").texture.resource_path
		var resource_line := "\n资源  " + current_asset if current_asset and current_asset != component.scene_file_path else ""
		_write_clipboard.call(location + resource_line + "\n当前参数  " + _preview_parameters(component, category))
		%Status.text = "已复制  " + label
	)


func _preview_parameters(component: Control, category: String) -> String:
	var params := PackedStringArray(["尺寸 %s px" % Vector2i(component.size)])
	if component == %SheetSample:
		for page in ["UnitSkillsCard", "UnitWeaponsCard", "BattleBagCard"]:
			if component.get_node("%" + page).visible:
				params.append("当前页 " + page)
		return "，".join(params)

	params.append("缩放 %d%%" % roundi(SCALES[%ScaleChoice.selected] * 100))
	params.append("不透明度 %d%%" % roundi(component.modulate.a * 100))
	var scene := component.scene_file_path
	if component is SrpgCommandTag:
		params.append("内衬 #%s，底板 #%s，图标 #%s，文字 #%s" % [
			component.inset_color.to_html(), component.plate_color.to_html(),
			component.icon_color.to_html(), component.text_color.to_html()])
		params.append("英文" if component.caption.is_empty() else component.caption)
	elif component is SrpgArtwork:
		params.append("颜色 #" + component.self_modulate.to_html())
		params.append(%MirrorChoice.text)
		if component is SrpgMagicCircle:
			params.append(%MotionChoice.text)
		elif scene == StarMoonPortrait.resource_path:
			params.append_array([%FactionChoice.text, %HealthChoice.text, %SelectedChoice.text])
	elif component is SrpgButton or component is SrpgFrame or component.has_node("Accent") or scene in [MeterSample.resource_path, LilyMeterSample.resource_path]:
		var tint: Color = TINTS[%TintChoice.selected]
		params.append("颜色 " + %TintChoice.text if tint == Color.TRANSPARENT else "颜色 #" + tint.to_html())
		if component is SrpgButton:
			params.append("皮肤 %s，%s" % [component.skin, %AlignChoice.text])
			params.append("禁用" if component.disabled else "启用")
		elif component is SrpgFrame:
			params.append("背景 " + str(component.background_variation))
			var decor := component.get_node("PaperDecor") as SrpgPaperDecor
			if decor.visible:
				params.append("暗纹 %s，银边 %s，纸影 %s" % [decor.floral_opacity, decor.gold_corner, decor.shadow_opacity])
		elif scene in [ItemPanel.resource_path, PaperBorder.resource_path]:
			params.append(%PanelShape.text)
			if scene == PaperBorder.resource_path:
				params.append("透明底" if component.color.a == 0 else "有底色")
	if component is SrpgInfoRow and component.is_status():
		params.append(%StatusFillChoice.text)
	if scene == UnitSummary.resource_path:
		params.append_array([%FactionChoice.text, %RingFillChoice.text])
		params.append(component.get_node("Accent/UnitName").text + " HP " + component.get_node("Accent/Health").text)
	if category in ["技能与物品", "资源与状态"]:
		params.append(%BattleStateChoice.text)
	return "，".join(params)


func _apply_variants(_index: int = 0) -> void:
	_apply_paper_variants()
	var period: float = PERIODS[%MotionChoice.selected]
	var mirror: int = %MirrorChoice.selected
	for card in _samples:
		card.apply_style(SCALES[%ScaleChoice.selected], TINTS[%TintChoice.selected], 1.0 - %OpacityChoice.selected * 0.25)
		var preview: Control = card.preview
		if preview is SrpgButton:
			card.set_alignment_variant(%AlignChoice.selected)
		elif preview is SrpgFrame:
			card.set_background_variant(BACKGROUNDS[%BackgroundChoice.selected])
		elif preview is SrpgArtwork:
			preview.flip_h = mirror in [1, 3]
			preview.flip_v = mirror in [2, 3]
			if preview is SrpgMagicCircle:
				preview.set_motion(absf(period), period >= 0, period == 0)
			elif preview.scene_file_path == StarMoonPortrait.resource_path:
				_apply_portrait_variants(preview)
		elif preview is SrpgInfoRow and preview.is_status():
			preview.status_fill = %StatusFillChoice.selected
		elif preview.scene_file_path == UnitSummary.resource_path:
			preview.set_faction(FACTIONS[%FactionChoice.selected])
			preview.class_ring_filled = %RingFillChoice.selected == 1
			card.set_asset(preview.get_node("Accent").texture.resource_path)
		elif preview.scene_file_path == OrnamentTitle.resource_path:
			preview.custom_minimum_size.y = 112
		elif preview.scene_file_path == ItemPanel.resource_path:
			preview.custom_minimum_size = (PANEL_SHAPES[%PanelShape.selected] * SCALES[%ScaleChoice.selected]).round()
		elif preview.scene_file_path in [MeterSample.resource_path, LilyMeterSample.resource_path]:
			for row in preview.get_children():
				var rim := row.get_node("Bar/Accent") if preview.scene_file_path == LilyMeterSample.resource_path else row
				rim.self_modulate = Color.WHITE if %TintChoice.selected == 0 else TINTS[%TintChoice.selected]
		elif preview.scene_file_path == PaperBorder.resource_path:
			preview.custom_minimum_size.x = roundf(PANEL_SHAPES[%PanelShape.selected].x * SCALES[%ScaleChoice.selected])
			preview.color.a = 0.0 if BACKGROUNDS[%BackgroundChoice.selected] == Tokens.SRPG_CLEAR_BG else 1.0


func _apply_portrait_variants(portrait: SrpgArtwork) -> void:
	var faction: String = FACTIONS[%FactionChoice.selected]
	var color: Color = Color.WHITE if faction.is_empty() else UnitSprite3D.FACTION_COLOR[faction]
	if %TintChoice.selected == 0:
		portrait.self_modulate = color
	var hp: int = HEALTH[%HealthChoice.selected]
	var status := portrait.get_node("Status") as SrpgPortraitStatus
	status.set_status(color, hp, 100 if hp >= 0 else 0, %SelectedChoice.selected == 1)


func _apply_paper_variants() -> void:
	var floral: int = %FloralChoice.selected
	var gold: int = %GoldChoice.selected
	var shadow: int = %ShadowChoice.selected
	for decor: SrpgPaperDecor in _paper_samples:
		var preset := _paper_samples[decor]
		decor.floral_opacity = preset.x if floral == 0 else FLORAL_VALUES[floral]
		decor.gold_corner = preset.y if gold == 0 else GOLD_VALUES[gold]
		decor.shadow_opacity = preset.z if shadow == 0 else SHADOW_VALUES[shadow]


func _apply_tags() -> void:
	for card in %Tabs.get_node("指令牌/Samples").get_children():
		var tag := card.preview as SrpgCommandTag
		tag.inset_color = %TagInset.color
		tag.plate_color = %TagPlate.color
		tag.icon_color = %TagIcon.color
		tag.text_color = %TagText.color
		tag.caption = TAG_NAMES[tag.preset] if %TagChinese.button_pressed else ""


func _reset_tags() -> void:
	%TagInset.color = SrpgCommandTag.DEFAULT_INSET
	%TagPlate.color = Color.WHITE
	%TagIcon.color = Color.WHITE
	%TagText.color = SrpgCommandTag.DEFAULT_INK
	%TagChinese.set_pressed_no_signal(false)
	_apply_tags()


func _reset_variants() -> void:
	_summary_index = 0
	%SheetSample.get_node("%Skills").pressed.emit()
	_reset_tags()
	for choice: OptionButton in $Body/Parameters.get_children():
		choice.select(0)
	_apply_battle_preset(0)
	%DisableSamples.button_pressed = false
	_apply_variants()
	for card in _samples:
		if card.preview is SrpgMagicCircle:
			card.preview.rotation = 0.0
	_on_tab_changed(%Tabs.current_tab)


func _on_pressed(title: String, skin: StringName) -> void:
	%Status.text = "已点击  %s  ·  %s" % [title, skin]


func _toggle_buttons(disabled: bool) -> void:
	for button in _buttons:
		if disabled:
			_reset_button_scale(button)
		button.disabled = disabled
	%DisableSamples.text = "启用示例按钮" if disabled else "禁用示例按钮"
	_on_tab_changed(%Tabs.current_tab)


func _on_tab_changed(index: int) -> void:
	$Body/Parameters.visible = index != 8
	%TagColors.visible = index == 9
	%TintChoice.visible = index != 9
	%DisableSamples.visible = index == 0
	%AlignChoice.visible = index == 0
	%BackgroundChoice.visible = index in [1, 5]
	%MirrorChoice.visible = index in [2, 3, 4]
	%MotionChoice.visible = index == 4
	%FactionChoice.visible = index in [4, 7]
	%RingFillChoice.visible = index == 7
	%StatusFillChoice.visible = index == 7
	%HealthChoice.visible = index == 4
	%SelectedChoice.visible = index == 4
	%PanelShape.visible = index == 5
	%FloralChoice.visible = index == 5
	%GoldChoice.visible = index == 5
	%ShadowChoice.visible = index == 5
	%BattleStateChoice.visible = index in [6, 7]
	if index == 0:
		%Status.text = "示例按钮已禁用" if %DisableSamples.button_pressed else "悬停或按下按钮查看状态"
	elif index == 2:
		%Status.text = "属性和武器图标可换色、翻转，评级印章保留原色和方向。"
	elif index == 4:
		%Status.text = "金色外圈表示选中，内圈显示剩余生命。自选色调只改变光环，血环保留阵营色。"
	elif index == 5:
		%Status.text = "横向加宽可对比底板和花纹线。选择透明底可单独查看花纹，色调控制墨色。"
	elif index == 6:
		%Status.text = "点击技能进入冷却，点击物品消耗一次。切换战斗预设或重置可恢复。"
	elif index == 7:
		%Status.text = "增益和减益图标可切换原图、镂空或实心。底部单位简报可切换阵营和职业环。"
	elif index == 8:
		%Status.text = "双栏卡片 · 左侧固定资料，右侧切换技能、装备和背包。布局文件 unit_detail.tscn"
	elif index == 9:
		%Status.text = "指令牌 · 按键和文案使用系统字体。可切换中英文、独立换色，重置恢复英文和初始配色。"
	else:
		%Status.text = Ui.Assets.UI_DIR


func _unhandled_key_input(event: InputEvent) -> void:
	if not Engine.is_editor_hint() and event.is_action_pressed("ui_cancel") and get_tree().current_scene == self:
		get_tree().quit()

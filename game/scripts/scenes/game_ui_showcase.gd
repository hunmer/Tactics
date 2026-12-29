## 正式界面预览。只创建当前页，战斗菜单放在单独视口，避免 CanvasLayer 遮住页签。
extends Control

const GROUPS := {
	"战场组件": {
		"行动指令菜单": "actions", "战场小地图": "battle_minimap", "行动顺序候选": "turn_card",
		"行动顺序栏": "battle_turn_order", "回合控制": "battle_turn_controls",
		"单位悬停卡": "battle_hover_unit", "快捷指令": "battle_commands", "完整 HUD": "battle",
	},
	"行动与预测": {
		"战技选择": "skills", "物品选择": "items", "背包交换": "trade", "单位详情": "unit_detail",
		"交战预测": "forecast", "预测详情": "preview", "沉浸对战": "immersive_hud", "暴击立绘": "critical_portrait",
	},
	"战场情报": {
		"战场菜单": "intel", "回合": "回合", "地形情报": "情报", "托管": "托管",
		"战场设置": "设置", "战斗日志": "日志", "行动记录": "记录",
	},
	"战役": {
		"标题": "title", "新冒险": "new_adventure", "冒险存档": "saves",
		"世界地图": "worldmap", "关卡简报": "map_brief", "剧情对白": "dialogue", "预览结束": "preview_end", "影片字幕": "video_subtitles", "游戏设置": "settings",
	},
	"队伍与整备": {
		"单位整备": "prep", "整备页签": "prep_tabs", "物品与装备": "inventory", "智能穿戴": "prep_smart_equip", "装备选择": "prep_equipment", "仓库": "prep_warehouse",
		"出征部署": "prep_deployment", "换装与队列": "wardrobe", "职业进化": "evolution", "同阶转职": "transfer",
		"星盘": "skilltree", "商店": "shop",
	},
	"城镇与教学": {
		"系统菜单": "system_menu", "城镇快捷栏": "town_shortcuts", "营地快捷按钮": "camp_shortcut", "环境控制": "town_environment",
		"任务追踪": "town_tracker", "任务日志": "town_journal", "委托接取": "town_quest_dialog", "邀请访客": "town_visitors",
		"城镇快捷键": "town_hint", "教学提示": "tutorial_tip", "战术教学": "tutorial",
	},
	"提示与结算": {
		"胜败条件": "battle_objectives", "首领登场": "boss_card", "战场通知": "battle_toast", "升级": "level_up",
		"胜利横幅": "victory", "失败横幅": "defeat", "战斗结算": "results",
		"胜利结算": "result_win", "失败结算": "result_lose",
	},
	"其他组件": {
		"战场更新角标": "reload_corner", "更新确认": "reload_prompt",
		"战棋控件": "gameuicomponentgallery", "通用控件": "UIComponentGallery",
	},
}
const BATTLE_PAGES := {
	"actions": "battle_actions", "skills": "battle_skill", "items": "battle_picker",
	"trade": "battle_trade", "forecast": "forecast", "preview": "battle_preview",
	"intel": "battle_intel",
}
const LAYOUT := "res://ui/layouts/%s.tscn"

@onready var groups: TabBar = %Groups
@onready var tabs: TabBar = %Tabs
@onready var stage: Control = %Stage
@onready var center: CenterContainer = %Center
@onready var viewport: SubViewport = %Viewport
var current: Node
var _sheet := BattleUiUnitDetail.new()
var _terrain := []
var _grid: GridSystem
var _turn: TurnManager
var _chapter := {victory = {type = &"defend_turns", turns = 5}}
var _model: Dictionary


func _ready() -> void:
	theme = ComponentTheme.create()
	stage.theme = theme
	_prepare_battle()
	for title: String in GROUPS:
		groups.add_tab(title)
	groups.tab_changed.connect(_group_changed)
	tabs.tab_changed.connect(_tab_changed)
	_group_changed(0)


func _prepare_battle() -> void:
	for y in 10:
		var row := []
		for x in 14:
			row.append(&"forest" if x + y < 5 else (&"water" if x == 8 and y != 5 else &"plain"))
		_terrain.append(row)
	_grid = GridSystem.new(14, 10, _terrain)
	var units := []
	for entry in [
		[&"hero", "艾尔文", &"swordsman", Vector2i(6, 5)],
		[&"soldier", "帝国卫兵", &"swordsman", Vector2i(7, 5)],
		[&"mage", "莉雅", &"mage", Vector2i(4, 4)],
		[&"guard", "前哨守卫", &"swordsman", Vector2i(10, 3)],
		[&"scout", "斥候", &"swordsman", Vector2i(3, 7)],
		[&"captain", "守备队长", &"swordsman", Vector2i(12, 6)],
	]:
		var faction := &"player" if units.size() % 2 == 0 else &"enemy"
		var unit := UnitFactory.create_random_unit(entry[0], entry[1], faction, 5, entry[3], ProfessionData.get_profession(entry[2]))
		if faction == &"enemy":
			unit.assetId = &"unit_imperial_soldier"
		units.append(unit)
		_grid.units[unit.id] = unit
	var hero: Dictionary = units[0]
	hero.characterId = &"hero"
	hero.skills = [&"smite", &"fireball"]
	hero.items = [{id = &"hpPotion", uses = 2}]
	hero.hp -= 4
	_turn = TurnManager.new(units, _grid)
	add_child(_turn)
	_model = SrpgBattleAdapter.hud_model(_turn, _grid, _chapter, hero,
		SrpgBattleAdapter.commands_model(hero, [units[1]], true, true, true), true, true, true, false)
	_model.erase("forecast")


func _group_changed(index: int) -> void:
	tabs.set_block_signals(true)
	tabs.clear_tabs()
	for title: String in GROUPS[groups.get_tab_title(index)]:
		tabs.add_tab(title)
	tabs.current_tab = 0
	tabs.set_block_signals(false)
	_tab_changed(0)


func _tab_changed(index: int) -> void:
	if is_instance_valid(current):
		current.get_parent().remove_child(current)
		current.queue_free()
	var group := groups.get_tab_title(groups.current_tab)
	var id: String = GROUPS[group][tabs.get_tab_title(index)]
	var battle_page := BATTLE_PAGES.has(id) or group == "战场情报"
	var read_only := battle_page or id in ["prep_deployment", "wardrobe", "town_visitors"]
	viewport.gui_disable_input = read_only
	var source := LAYOUT % id
	if battle_page:
		_show_battle(id)
		source = LAYOUT % BATTLE_PAGES.get(id, "battle_intel")
	elif id in ["gameuicomponentgallery", "UIComponentGallery"]:
		source = "res://scenes/test/%s.tscn" % id
		current = load(source).instantiate()
		stage.add_child(current)
		current.set_process_unhandled_input(false)
	elif id == "system_menu":
		var menu := preload("res://scripts/scenes/campaign_modal.gd").new()
		menu.build_system_menu(null)
		current = menu
		stage.add_child(menu)
		menu.open()
	elif id == "preview_end":
		source = LAYOUT % "modal"
		var modal := preload("res://scripts/scenes/story_flow_preview.gd").build_preview_end(null, true)
		current = modal
		stage.add_child(modal)
		modal.open()
	elif id == "map_brief":
		source = LAYOUT % "modal"
		var brief := preload("res://scripts/scenes/world_map.gd").build_brief("松风村", {
			"name": "第三章 · 东境 · 松风村", "summary": "进入整备时自动检查并下载本关内容。"
		}, null)
		current = brief
		stage.add_child(brief)
		brief.open()
	elif id in ["result_win", "result_lose"]:
		var result := preload("res://scenes/BattleResult.tscn").instantiate()
		current = result
		source = result.scene_file_path
		stage.add_child(result)
		result.play_result(&"win" if id == "result_win" else &"lose", {
			"exp": 90, "gold": 447, "loot": [{"name": "生命药剂", "count": 1}, {"name": "力量之戒", "count": 2}],
		})
		result.skip()
	elif id == "boss_card":
		current = preload("res://ui/layouts/boss_card.tscn").instantiate()
		viewport.add_child(current)
		current.get_node("%Title").text = "敌军统帅"
		current.get_node("%Name").text = _turn.units.back().name
		current.get_node("%Health").text = "HP  %d / %d" % [_turn.units.back().hp, EquipmentData.capacity_hp(_turn.units.back())]
	elif id == "town_quest_dialog":
		source = LAYOUT % id
		current = load(source).instantiate()
		stage.add_child(current)
		var quests := preload("res://scripts/campaign/town_sidequests.gd")
		current.present("已接下《补一盏河灯》", quests.detail("13", {"13": {"state": "active"}}).text, false, "13")
	elif id == "town_visitors":
		var visitors := preload("res://scripts/scenes/town_dialogue.gd").new()
		current = visitors
		source = LAYOUT % "dialogue"
		stage.add_child(visitors)
		var choices := preload("res://scripts/campaign/town_sidequests.gd").visitor_choices(
			{"chapter": 3, "records": {"04": {"state": "active"}}},
			{"npc_aman": {"unit": {"name": "阿满"}}, "npc_lantern_elder": {"unit": {"name": "河灯老人"}}})
		visitors.present("松溪行营", "军需书记官", "请选择委托。新访客会替换上一次邀请的人。", "", choices)
		visitors.set_process_input(false)
	elif id == "wardrobe":
		var dialog := preload("res://ui/srpg/wardrobe_dialog.gd").new()
		current = dialog
		viewport.add_child(dialog)
		dialog.open(_turn.units.filter(func(unit): return unit.faction == &"player"), "hero", "hero", func(_party): pass)
	elif id in SrpgScreen.SCREEN_IDS or id in ["inventory", "transfer", "prep_equipment"]:
		var screen := SrpgScreen.new()
		current = screen
		stage.add_child(screen)
		screen.transition_enabled = false
		var route := "prep" if id in ["inventory", "transfer", "prep_equipment"] else id
		screen.show_screen(route, _screen_model("inventory" if id in ["transfer", "prep_equipment"] else id))
		source = "res://scenes/BattleHud.tscn" if route == "battle" else LAYOUT % ("prep_promotion" if route == "evolution" else route)
		if id == "prep_equipment":
			source = LAYOUT % id
			screen.get_view("prep").find_child("PrepSlot_weapon", true, false).pressed.emit()
		if id == "transfer":
			source = LAYOUT % "prep_transfer"
			var profile := {roster = _turn.units, inventory = [{id = ItemData.RECLASS_SEAL, uses = 1}]}
			screen.get_view("prep").show_transfer_picker(SrpgCampaignAdapter.transfer_options(profile, _turn.units[0].id))
	else:
		if id in ["victory", "defeat"]:
			source = LAYOUT % "result_banner"
		_show_layout(id, load(source))
	%Source.text = ("只读预览    ·    " if read_only else "") + source


func _show_battle(id: String) -> void:
	var ui := BattleUI.new()
	current = ui
	ui.setup(null, _grid, {}, _turn)
	ui.chapter = _chapter
	ui.on_set_mode = func(_mode): pass
	ui.on_clear_pending_move_undo = func(): pass
	viewport.add_child(ui)
	var noop := func(): pass
	ui.build(noop, noop, noop)
	ui.srpg_hud.hide()
	var hero: Dictionary = _turn.units[0]
	var enemy: Dictionary = _turn.units[1]
	match id:
		"actions": ui.open_unit_menu(hero, hero.position, hero.position)
		"skills": ui.open_skill_picker(hero)
		"items": ui.open_item_picker(hero)
		"trade": ui._menu._open_trade_item_picker(hero, _turn.units[2])
		"forecast", "preview":
			ui.srpg_hud.show()
			ui.srpg_hud.set_model(_model)
			ui.srpg_hud.set_intel_open(true)
			ui.set_preview_detail(id == "preview")
			ui._show_preview_panel(hero, enemy, CombatSystem.preview(hero, enemy, 0, 0))
		"记录":
			ui.refresh_action_history(["艾尔文 · 移动", "莉雅 · 待机"], 3)
			ui.open_action_history()
		_:
			ui.set_sidebar_visible(true)
			if id != "intel":
				ui.show_info_at(hero.position.x, hero.position.y)
				var pages: TabContainer = ui.get_sidebar().get_node("%InfoTabs")
				ui._hud.show_intel_page(pages.get_tab_idx_from_control(pages.get_node(id + "Scroll")))


func _show_layout(id: String, scene: PackedScene) -> void:
	var view: Control = scene.instantiate()
	current = view
	if id in ["battle_commands", "reload_corner", "battle_minimap", "turn_card", "battle_turn_controls", "battle_hover_unit",
			"battle_objectives", "victory", "defeat", "camp_shortcut", "prep_tabs", "prep_smart_equip", "prep_warehouse", "town_tracker", "tutorial_tip"]:
		center.add_child(view)
	else:
		stage.add_child(view)
	view.show()
	match id:
		"video_subtitles":
			view.load_srt("1\n00:00:00,000 --> 00:00:02,000\n是带着石粉味的灰雪。")
		"prep_warehouse":
			view.custom_minimum_size = Vector2(640, 408)
			var sample := SrpgCampaignAdapter._inventory_model([{id = "hpPotion"}, {id = "hpPotion"},
				{id = "bomb"}, {id = ItemData.RECLASS_SEAL}])
			view.set_items(sample, "示例队员")
			var remove_item := func(item_id, count):
				for item in sample:
					if item.id == item_id:
						item.count -= count
						if item.count == 0:
							sample.erase(item)
						break
				view.set_items(sample, "示例队员")
			view.discard_requested.connect(remove_item)
			view.withdraw_requested.connect(func(item_id): remove_item.call(item_id, 1))
		"prep_smart_equip":
			var party := _turn.units.filter(func(u): return u.faction == &"player").duplicate(true)
			for button: Button in view.get_children():
				button.pressed.connect(func():
					var count := 0
					for unit in party:
						count += preload("res://scripts/campaign/campaign_equipment.gd").smart_equip(unit, CampaignRoster.gear_owners(party))
						if button.name == &"SmartEquip":
							break
					%Source.text = "示例队伍已更换 %d 件    ·    " % count + LAYOUT % id)
		"prep_tabs":
			view.custom_minimum_size.x = 3 * 288 + 16
			for button: Button in view.get_children():
				button.pressed.connect(view.set_active.bind(button.name))
		"camp_shortcut":
			# 在画廊里允许锁定按下态，便于对照两种纹理。
			(view as Button).toggle_mode = true
		"battle_commands": view.set_model(_model)
		"reload_prompt":
			view.get_node("%BattleHotReloadSummary").text = "河谷守卫战 · 初始部署已更新"
			view.get_node("%BattleHotReloadBody").text = "重新部署后，当前战斗将从第一回合开始。"
		"battle_minimap":
			var map := view.get_node("Content/Map") as SrpgMinimap
			map.set_model(_model.minimap)
			map.fit_to_edge(320.0)
		"turn_card":
			view.custom_minimum_size = Vector2(ComponentTheme.SRPG_TURN_CARD_WIDTH, ComponentTheme.SRPG_TURN_BAR_HEIGHT)
			view.set_unit(_model.units[0], true)
			view.pressed.connect(func():
				var next: int = (int(view.get_meta("index", 0)) + 1) % _model.units.size()
				view.set_meta("index", next)
				view.set_unit(_model.units[next], next == 0))
		"battle_turn_order":
			view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			view.anchor_top = 0.5
			view.anchor_bottom = 0.5
			view.custom_minimum_size.y = ComponentTheme.SRPG_TURN_BAR_HEIGHT
			view.grow_vertical = Control.GROW_DIRECTION_BOTH
			view.set_model(_model)
			view.set_map_time(0.375)
			view.action_requested.connect(func(_action, payload):
				var next := _model.duplicate()
				next.selected_unit_id = payload.unit_id
				view.set_model(next))
		"battle_turn_controls": view.set_model(_model)
		"battle_hover_unit": view.set_hovered_unit(_model.units[0])
		"battle_objectives":
			view.get_node("%VictoryCondition").text = "坚守 5 回合"
			view.get_node("%DefeatCondition").text = "我方全灭"
		"level_up":
			preload("res://scripts/tests/layout_samples.gd").new().populate(id, view)
		"battle_toast": view.text = "已保存本回合进度"
		"town_hint": view.get_node("%Hint").text = "河灯镇\n点击 / WASD 移动  ·  Shift 奔跑  ·  K 菜单\nE 交谈\nZ/X 旋转  ·  V 切换视角（当前正交）\nSpace + 左键拖拽  ·  捏合 / Ctrl + 滚轮缩放\nP 换装与队列  ·  F 队伍跟随（关）"
		"town_tracker": view.custom_minimum_size = Vector2(360, 156)
		"tutorial_tip": view.custom_minimum_size = Vector2(368, 88)
		"tutorial": view.find_child("TutorialBody", true, false).text = "选择我方单位，点击蓝色地格移动。再次点击单位可原地行动。"
		"victory", "defeat":
			view.custom_minimum_size.x = 480
			view.show_outcome(id)
		"unit_detail":
			view.get_node("%UnitDetailCard").set_anchors_preset(Control.PRESET_TOP_LEFT, true)
			_sheet.bind_sheet(view, _turn.units[0], _grid.tile_at(6, 5))
		"critical_portrait": view.play(_turn.units[0], true, 1.0)
		"prep_deployment":
			var chapter := {width = _grid.width, height = _grid.height, map = _terrain,
				playerUnits = [_turn.units[0], _turn.units[2]]}
			var slots := [Vector2i(6, 5), Vector2i(4, 4), Vector2i(5, 5)]
			var options := {required = 1, cells = {hero = slots, mage = slots, scout = slots}}
			view.setup({chapter = chapter, options = options}, _screen_model("prep").units)
		"immersive_hud":
			view.show_pair(_grid.units, {source_id = &"hero", target_id = &"soldier"})


func _screen_model(id: String) -> Dictionary:
	var chapter := {id = "bridge", name = "河谷守卫战", region = "北境", unlocked = true,
		position = Vector2(0.4, 0.5), summary = "在援军到来前守住桥头。", victory = "坚守 5 回合", defeat = "我方全灭"}
	var profile := {id = "camp", name = "北境远征", gold = 1250, completed_count = 2, level_count = 6,
		loadable = true, is_recent = true, chapter_name = chapter.name, difficulty_label = "普通", saved_at_text = "08:30"}
	match id:
		"battle": return _model
		"title": return {can_continue = true, profile_summary = profile}
		"saves": return {can_create = true, profiles = [profile]}
		"new_adventure":
			var options := CampaignDifficulty.catalog()
			return {difficulty_options = options.presets, default_difficulty = options.default, can_create = true}
		"worldmap": return {chapters = [chapter], selected_chapter_id = chapter.id, funds = profile.gold}
		"dialogue":
			return {chapter_title = chapter.name, speaker = "莉雅", speaker_title = "祭司",
				text = "桥那头有火光。等他们过河，我们就点亮信号灯。", left_portrait = "kyle",
				right_portrait = "liya", can_advance = true, can_skip = true}
		"prep", "inventory", "evolution":
			var units := []
			for unit: Dictionary in _turn.units:
				if unit.faction == &"player":
					if id == "inventory" and units.is_empty():
						unit = unit.duplicate()
						unit.equipment = {weapon = &"ironSword"}
					units.append(SrpgCampaignAdapter._unit_model(unit, profile.gold))
			if id == "evolution":
				var source: Dictionary = _turn.units[0].duplicate(true)
				source.weaponMastery = {&"sword": 15}
				units[0].promotions = ProfessionData.promotion_options(source)
				for option in units[0].promotions:
					option.stats = CampaignRoster.reclass_stats(source, option.id)
			return {chapter = chapter, units = units, selected_unit_id = units[0].id, selected_unit = units[0],
				active_tab = "inventory" if id == "inventory" else "units", can_launch = true, can_return_town = true, deployment_limit = 4,
				inventory = units[0].items, warehouse = SrpgCampaignAdapter._inventory_model([{id = "hpPotion"}, {id = "bomb"}])}
		"shop":
			return {gold = profile.gold, stock = [{id = "hpPotion", name = "回复药", price = 50,
				remaining = 5, description = "恢复生命值。", icon = SrpgAssets.ui_texture("icon_potion.png"), can_buy = true}]}
		"skilltree":
			return {unit_id = "hero", unit_name = "艾尔文", nodes = [
				{id = "root", name = "剑术", state = "unlocked", r = 0.1, deg = 90.0},
				{id = "smite", name = "重击", state = "available", r = 0.6, deg = 150.0},
				{id = "guard", name = "格挡", state = "locked", r = 0.6, deg = 30.0}]}
		"settings":
			return {can_change = true, settings = [{id = "music_volume", tab = "sound", label = "音乐音量",
				description = "调整音乐音量。", kind = "volume", value = 80, options = [{id = 80, label = "80%"}]}]}
		"results":
			return {outcome = "win", title = "战斗胜利", summary = "成功守住河谷大桥。", can_continue = true,
				rewards = [{name = "金币", label = "奖励", amount = 300}],
				unit_gains = [{name = "艾尔文", level_before = 5, level_after = 6, level_up = true, stat_deltas_text = "力量 +1"}]}
	return {}
